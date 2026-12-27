import AudioToolbox
import CoreAudio

/// The volume of whatever is playing sound right now. Not every output has one: a monitor over HDMI often doesn't.
enum Volume {
    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static var output: AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var where_ = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &where_, 0, nil, &size, &device)
        return status == noErr && device != 0 ? device : nil
    }

    private static func isSettable(_ device: AudioDeviceID, _ where_: inout AudioObjectPropertyAddress) -> Bool {
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(device, &where_) && AudioObjectIsPropertySettable(device, &where_, &settable) == noErr && settable.boolValue
    }

    /// 0…1, or nil when this output has no volume of its own.
    static func read() -> Double? {
        guard let device = output else { return nil }
        var where_ = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard isSettable(device, &where_) else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &where_, 0, nil, &size, &value) == noErr else { return nil }
        return isMuted(device) ? 0 : Double(value)
    }

    static func write(_ level: Double) {
        guard let device = output else { return }
        var where_ = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard isSettable(device, &where_) else { return }
        var value = Float32(min(1, max(0, level)))
        AudioObjectSetPropertyData(device, &where_, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        // Sliding up from silence has to make sound; all the way down is silent, like the volume keys.
        let mute = level <= 0.001
        if isMuted(device) != mute { setMuted(device, mute) }
    }

    static func toggleMute() {
        guard let device = output else { return }
        setMuted(device, !isMuted(device))
    }

    #if DEBUG
    /// Exactly how it was, muted or not: read() says 0 for both "muted" and "all the way down".
    static func snapshot() -> () -> Void {
        guard let device = output else { return {} }
        let muted = isMuted(device)
        var where_ = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard isSettable(device, &where_), AudioObjectGetPropertyData(device, &where_, 0, nil, &size, &value) == noErr else { return {} }
        return {
            AudioObjectSetPropertyData(device, &where_, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
            setMuted(device, muted)
        }
    }
    #endif

    private static func isMuted(_ device: AudioDeviceID) -> Bool {
        var where_ = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &where_) else { return false }
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &where_, 0, nil, &size, &value) == noErr && value != 0
    }

    private static func setMuted(_ device: AudioDeviceID, _ muted: Bool) {
        var where_ = address(kAudioDevicePropertyMute)
        guard isSettable(device, &where_) else { return }
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(device, &where_, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }
}
