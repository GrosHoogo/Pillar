import ApplicationServices
import AppKit
import CoreAudio
import PillarCore
import os

/// Optional: takes over the keyboard volume/mute keys so macOS' own HUD no longer appears.
///
/// macOS has no setting to hide its volume HUD; the only public way is an event tap that consumes the
/// media-key events and changes the volume itself. That needs the **Accessibility** permission, so this
/// module is off by default. It inspects only volume-up / volume-down / mute system events — no other
/// key is read, stored or forwarded.
@MainActor
final class VolumeKeysModule: NSObject, PillarModule {
    let descriptor = ModuleDescriptor(
        id: "volumekeys", name: "Replace System Volume HUD", systemImage: "speaker.badge.exclamationmark",
        summary: "Hides Apple's volume popup by handling the volume keys itself. Needs Accessibility permission; reads only volume keys. Off by default.",
        defaultEnabled: false)

    private var context: ModuleContext?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// Lets this module show a HUD when the regular Volume module is off.
    var isVolumeHUDActive: () -> Bool = { false }

    nonisolated static let soundUp = 0, soundDown = 1, mute = 7
    private static let step = 1.0 / 16.0

    private var permissionWait: Task<Void, Never>?
    private let log = Logger(subsystem: "app.pillar.Pillar", category: "volumekeys")

    func start(context: ModuleContext) {
        self.context = context
        if AXIsProcessTrusted() { installTap(); return }
        // Ask once, then wait for the user to grant it and install the tap automatically.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        context.presentNotice(IslandNotice(
            title: "Accessibility permission needed",
            subtitle: "Allow Pillar in System Settings › Privacy & Security › Accessibility",
            systemImage: "hand.raised.fill"))
        log.info("Waiting for Accessibility permission")
        permissionWait = Task { [weak self] in
            for _ in 0..<80 { // ~2 minutes
                try? await Task.sleep(for: .milliseconds(1500))
                guard !Task.isCancelled else { return }
                if AXIsProcessTrusted() { self?.installTap(); return }
            }
        }
    }

    private func installTap() {
        guard tap == nil, let context else { return }
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let module = Unmanaged<VolumeKeysModule>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                MainActor.assumeIsolated { module.reenable() }
                return Unmanaged.passUnretained(event)
            }
            // Only volume/mute media keys are looked at; everything else is passed through untouched.
            guard let ns = NSEvent(cgEvent: event), ns.type == .systemDefined, ns.subtype.rawValue == 8 else {
                return Unmanaged.passUnretained(event)
            }
            let keyCode = Int((ns.data1 & 0xFFFF_0000) >> 16)
            let isDown = (((ns.data1 & 0x0000_FFFF) & 0xFF00) >> 8) == 0xA
            guard [VolumeKeysModule.soundUp, VolumeKeysModule.soundDown, VolumeKeysModule.mute].contains(keyCode) else {
                return Unmanaged.passUnretained(event)
            }
            if isDown { MainActor.assumeIsolated { module.apply(keyCode: keyCode) } }
            return nil // consume press and release
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(1 << 14), callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            log.error("CGEvent.tapCreate failed despite Accessibility trust")
            context.presentNotice(IslandNotice(title: "Could not intercept volume keys", subtitle: "Check the Accessibility permission",
                                               systemImage: "exclamationmark.triangle.fill"))
            return
        }
        self.tap = tap
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        source = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        log.info("Volume key tap installed")
        context.presentNotice(IslandNotice(title: "Volume keys handled by Pillar", systemImage: "checkmark.circle.fill"))
    }

    func stop() {
        permissionWait?.cancel()
        permissionWait = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        context = nil
    }

    private func reenable() { if let tap { CGEvent.tapEnable(tap: tap, enable: true) } }

    fileprivate func apply(keyCode: Int) {
        guard let state = OutputVolume.read() else { return }
        switch keyCode {
        case Self.mute:
            OutputVolume.setMuted(!state.muted)
        default:
            let delta = keyCode == Self.soundUp ? Self.step : -Self.step
            if state.muted { OutputVolume.setMuted(false) }
            OutputVolume.setLevel(min(max(state.level + delta, 0), 1))
        }
        if !isVolumeHUDActive(), let new = OutputVolume.read() {
            context?.presentNotice(IslandNotice(
                title: new.muted ? "Muted" : "Volume",
                systemImage: new.muted || new.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                level: new.muted ? 0 : new.level))
        }
    }
}

/// Reads/writes the default output device's volume and mute (public Core Audio API).
enum OutputVolume {
    private static let virtualMainVolume = AudioObjectPropertySelector(0x766D_7663) // 'vmvc'

    private static func defaultDevice() -> AudioObjectID? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    /// SF Symbol matching the current output device (built-in speakers, headphones, AirPlay, …).
    static func deviceSymbol() -> String {
        guard let dev = defaultDevice() else { return "speaker.wave.2" }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var type: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &type) == noErr else { return "speaker.wave.2" }
        switch type {
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "headphones"
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "display"
        case kAudioDeviceTransportTypeUSB: return "hifispeaker"
        default: return "speaker.wave.2"
        }
    }

    static func read() -> (level: Double, muted: Bool)? {
        guard let dev = defaultDevice() else { return nil }
        var level: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var a = address(virtualMainVolume)
        guard AudioObjectHasProperty(dev, &a), AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &level) == noErr else { return nil }
        var muted: UInt32 = 0
        var mSize = UInt32(MemoryLayout<UInt32>.size)
        var m = address(kAudioDevicePropertyMute)
        if AudioObjectHasProperty(dev, &m) { AudioObjectGetPropertyData(dev, &m, 0, nil, &mSize, &muted) }
        return (Double(level), muted != 0)
    }

    static func setLevel(_ level: Double) {
        guard let dev = defaultDevice() else { return }
        var value = Float32(level)
        var a = address(virtualMainVolume)
        guard AudioObjectHasProperty(dev, &a) else { return }
        AudioObjectSetPropertyData(dev, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    static func setMuted(_ muted: Bool) {
        guard let dev = defaultDevice() else { return }
        var value: UInt32 = muted ? 1 : 0
        var a = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(dev, &a) else { return }
        AudioObjectSetPropertyData(dev, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }
}
