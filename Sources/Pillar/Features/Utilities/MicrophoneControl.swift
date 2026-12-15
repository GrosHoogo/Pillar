import CoreAudio
import Foundation

/// Mutes/unmutes the default input device through Core Audio. Devices without a mute switch fall back
/// to setting their input volume to zero; devices with neither are reported as unsupported.
@MainActor
enum MicrophoneControl {
    private static var savedVolume: Float32 = 0.8

    private static func device() -> AudioObjectID? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    private static func addr(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
    }

    /// `nil` when the input device cannot be muted.
    static func isMuted() -> Bool? {
        guard let dev = device() else { return nil }
        var a = addr(kAudioDevicePropertyMute)
        if AudioObjectHasProperty(dev, &a) {
            var v: UInt32 = 0; var size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &v) == noErr ? v != 0 : nil
        }
        var vol = addr(kAudioDevicePropertyVolumeScalar)
        if AudioObjectHasProperty(dev, &vol) {
            var v: Float32 = 0; var size = UInt32(MemoryLayout<Float32>.size)
            return AudioObjectGetPropertyData(dev, &vol, 0, nil, &size, &v) == noErr ? v == 0 : nil
        }
        return nil
    }

    @discardableResult
    static func setMuted(_ muted: Bool) -> Bool {
        guard let dev = device() else { return false }
        var a = addr(kAudioDevicePropertyMute)
        if AudioObjectHasProperty(dev, &a) {
            var v: UInt32 = muted ? 1 : 0
            return AudioObjectSetPropertyData(dev, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr
        }
        var vol = addr(kAudioDevicePropertyVolumeScalar)
        guard AudioObjectHasProperty(dev, &vol) else { return false }
        if muted {
            var current: Float32 = 0; var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(dev, &vol, 0, nil, &size, &current) == noErr, current > 0 { savedVolume = current }
        }
        var v: Float32 = muted ? 0 : savedVolume
        return AudioObjectSetPropertyData(dev, &vol, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr
    }
}
