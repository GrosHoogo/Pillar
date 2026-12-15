import CoreAudio
import Foundation
import PillarCore

/// Volume / mute / output-device HUD using Core Audio property listeners (event-driven).
///
/// Limitation: macOS does not expose a public hook to *replace* the system volume HUD; Pillar shows its
/// own HUD in addition to the system one. Devices without a software volume control (some HDMI outputs)
/// produce no volume events.
@MainActor
final class VolumeModule: PillarModule {
    let descriptor = ModuleDescriptor(
        id: "volume", name: "Volume & Audio Output", systemImage: "speaker.wave.2.fill",
        summary: "Shows volume, mute and output-device changes.")

    private var context: ModuleContext?
    private var tracker = HUDLevelTracker()
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var systemListener: AudioObjectPropertyListenerBlock?
    private var observedAddresses: [AudioObjectPropertyAddress] = []

    private static let virtualMainVolume = AudioObjectPropertySelector(0x766D_7663) // 'vmvc'

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    func start(context: ModuleContext) {
        self.context = context
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.deviceChanged() }
        }
        systemListener = block
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block)
        attachToDefaultDevice(announce: false)
    }

    func stop() {
        detachFromDevice()
        if let systemListener {
            var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, systemListener)
        }
        systemListener = nil
        context = nil
    }

    // MARK: Device handling

    private func deviceChanged() {
        detachFromDevice()
        attachToDefaultDevice(announce: true)
    }

    private func attachToDefaultDevice(announce: Bool) {
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return }
        device = id
        tracker.reset()

        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.volumeChanged() }
        }
        deviceListener = block
        observedAddresses = [
            Self.address(Self.virtualMainVolume, scope: kAudioDevicePropertyScopeOutput),
            Self.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput),
        ]
        for var a in observedAddresses where AudioObjectHasProperty(id, &a) {
            AudioObjectAddPropertyListenerBlock(id, &a, .main, block)
        }
        _ = readState().map { tracker.update(level: $0.level, muted: $0.muted) } // baseline

        if announce, let name = deviceName(id) {
            context?.presentNotice(IslandNotice(
                title: name, subtitle: "Audio output", systemImage: Self.symbol(forDeviceNamed: name)))
        }
    }

    private func detachFromDevice() {
        guard device != kAudioObjectUnknown, let deviceListener else { return }
        for var a in observedAddresses where AudioObjectHasProperty(device, &a) {
            AudioObjectRemovePropertyListenerBlock(device, &a, .main, deviceListener)
        }
        observedAddresses = []
        self.deviceListener = nil
        device = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Reading

    private func volumeChanged() {
        guard let state = readState(),
              tracker.update(level: state.level, muted: state.muted) else { return }
        let icon: String
        if state.muted || state.level == 0 { icon = "speaker.slash.fill" }
        else if state.level < 0.34 { icon = "speaker.wave.1.fill" }
        else if state.level < 0.67 { icon = "speaker.wave.2.fill" }
        else { icon = "speaker.wave.3.fill" }
        context?.presentNotice(IslandNotice(
            title: state.muted ? "Muted" : "Volume", systemImage: icon, level: state.muted ? 0 : state.level))
    }

    private func readState() -> (level: Double, muted: Bool)? {
        var level: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var vAddr = Self.address(Self.virtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(device, &vAddr),
              AudioObjectGetPropertyData(device, &vAddr, 0, nil, &size, &level) == noErr else { return nil }
        var muted: UInt32 = 0
        var mSize = UInt32(MemoryLayout<UInt32>.size)
        var mAddr = Self.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
        if AudioObjectHasProperty(device, &mAddr) {
            AudioObjectGetPropertyData(device, &mAddr, 0, nil, &mSize, &muted)
        }
        return (Double(level), muted != 0)
    }

    private func deviceName(_ id: AudioObjectID) -> String? {
        var addr = Self.address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func symbol(forDeviceNamed name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods") { return "airpods" }
        if n.contains("headphone") || n.contains("beats") { return "headphones" }
        if n.contains("display") || n.contains("hdmi") { return "display" }
        return "hifispeaker.fill"
    }
}
