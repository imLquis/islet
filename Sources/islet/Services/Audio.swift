import AudioToolbox
import CoreAudio
import Foundation

struct AudioDevice: Identifiable, Equatable { let id: AudioDeviceID; let name: String }

/// Volume and devices of the output or the input, straight from CoreAudio, which reports
/// every change.
@MainActor @Observable final class Audio {
    static let output = Audio(kAudioObjectPropertyScopeOutput, kAudioHardwarePropertyDefaultOutputDevice)
    static let input = Audio(kAudioObjectPropertyScopeInput, kAudioHardwarePropertyDefaultInputDevice)

    private(set) var volume: Double? // nil: the device has no volume control
    private(set) var muted = false
    private(set) var devices: [AudioDevice] = []
    private(set) var current: AudioDeviceID = 0
    var canMute: Bool { hasMute || volume != nil }

    @ObservationIgnored private var watched: AudioDeviceID = 0
    @ObservationIgnored private var hasMute = false
    /// For devices without a mute switch. Kept over restarts, or a mic turned off before one
    /// would come back at full level.
    private var levelBeforeMute: Double {
        get { UserDefaults.standard.object(forKey: levelKey) as? Double ?? 0.75 }
        set { UserDefaults.standard.set(newValue, forKey: levelKey) }
    }
    private var levelKey: String { self === Audio.input ? "inputLevel" : "outputLevel" }
    @ObservationIgnored private var listener: AudioObjectPropertyListenerBlock = { _, _ in }

    private let scope: AudioObjectPropertyScope
    private let volumeKey, muteKey, defaultKey: AudioObjectPropertyAddress
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let devicesKey = address(kAudioHardwarePropertyDevices)

    private init(_ scope: AudioObjectPropertyScope, _ defaultDevice: AudioObjectPropertySelector) {
        self.scope = scope
        volumeKey = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope)
        muteKey = Self.address(kAudioDevicePropertyMute, scope)
        defaultKey = Self.address(defaultDevice)
    }

    func start() {
        listener = { [weak self] _, _ in MainActor.assumeIsolated { self?.update() } }
        for var key in [defaultKey, Self.devicesKey] {
            AudioObjectAddPropertyListenerBlock(Self.system, &key, .main, listener)
        }
        update()
    }

    func set(volume new: Double) {
        guard volume != nil else { return }
        if muted, hasMute { toggleMute() }
        volume = min(max(new, 0), 1)
        Self.write(current, volumeKey, Float32(volume!))
    }

    func toggleMute() {
        if hasMute {
            Self.write(current, muteKey, UInt32(muted ? 0 : 1))
        } else if let volume {
            if volume > 0 { levelBeforeMute = volume }
            Self.write(current, volumeKey, Float32(volume > 0 ? 0 : levelBeforeMute))
        }
    }

    func select(_ device: AudioDevice) { Self.write(Self.system, defaultKey, device.id) }

    private func update() {
        let device: AudioDeviceID = Self.read(Self.system, defaultKey) ?? 0
        if device != watched {
            for var key in [volumeKey, muteKey] {
                if watched != 0 { AudioObjectRemovePropertyListenerBlock(watched, &key, .main, listener) }
                if device != 0 { AudioObjectAddPropertyListenerBlock(device, &key, .main, listener) }
            }
            watched = device
        }
        let level = (Self.read(device, volumeKey) as Float32?).map(Double.init), mute: UInt32? = Self.read(device, muteKey)
        hasMute = mute != nil && Self.settable(device, muteKey)
        let silent = hasMute ? mute == 1 : level == 0
        let list = devicesNow()
        // Changed from elsewhere, such as the keys or the headphones: show it. Not for another
        // device's level, and not at the start.
        let show = self === Audio.output && current != 0 && current == device
            && (abs((level ?? 0) - (volume ?? 0)) > 0.005 || silent != muted)
        if current != device { current = device }
        if volume != level { volume = level }
        if muted != silent { muted = silent }
        if devices != list { devices = list }
        if show { HUD.shared.show(.volume) }
    }

    private func devicesNow() -> [AudioDevice] {
        var key = Self.devicesKey, size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Self.system, &key, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(Self.system, &key, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var streams = Self.address(kAudioDevicePropertyStreams, scope), bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0,
                  let name: CFString = Self.read(id, Self.address(kAudioObjectPropertyName)) else { return nil }
            return AudioDevice(id: id, name: name as String)
        }
    }

    // MARK: CoreAudio properties

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) -> T? {
        var key = address, size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(object, &key) else { return nil }
        let value = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { value.deallocate() }
        guard AudioObjectGetPropertyData(object, &key, 0, nil, &size, value) == noErr else { return nil }
        return value.move()
    }

    private static func settable(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Bool {
        var key = address, result = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(object, &key, &result) == noErr && result.boolValue
    }

    private static func write<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: T) {
        var key = address, value = value
        AudioObjectSetPropertyData(object, &key, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}
