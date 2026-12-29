import AudioToolbox
import CoreAudio
import Foundation

struct AudioDevice: Identifiable, Equatable { let id: AudioDeviceID; let name: String }

/// Output volume and devices, straight from CoreAudio, which reports every change.
@MainActor @Observable final class Audio {
    static let shared = Audio()
    private(set) var volume: Double? // nil: the device has no volume control
    private(set) var muted = false
    private(set) var devices: [AudioDevice] = []
    private(set) var current: AudioDeviceID = 0
    @ObservationIgnored private var watched: AudioDeviceID = 0

    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let volumeKey = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
    private static let muteKey = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
    private static let defaultKey = address(kAudioHardwarePropertyDefaultOutputDevice)
    private static let devicesKey = address(kAudioHardwarePropertyDevices)
    private let listener: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { Audio.shared.update() } }

    func start() {
        for var key in [Self.defaultKey, Self.devicesKey] {
            AudioObjectAddPropertyListenerBlock(Self.system, &key, .main, listener)
        }
        update()
    }

    func set(volume new: Double) {
        guard volume != nil else { return }
        volume = min(max(new, 0), 1)
        Self.write(current, Self.volumeKey, Float32(volume!))
        if muted { toggleMute() }
    }

    func toggleMute() { Self.write(current, Self.muteKey, UInt32(muted ? 0 : 1)) }

    func select(_ device: AudioDevice) { Self.write(Self.system, Self.defaultKey, device.id) }

    private func update() {
        let device: AudioDeviceID = Self.read(Self.system, Self.defaultKey) ?? 0
        if device != watched {
            for var key in [Self.volumeKey, Self.muteKey] {
                if watched != 0 { AudioObjectRemovePropertyListenerBlock(watched, &key, .main, listener) }
                if device != 0 { AudioObjectAddPropertyListenerBlock(device, &key, .main, listener) }
            }
            watched = device
        }
        let level: Float32? = Self.read(device, Self.volumeKey), mute: UInt32? = Self.read(device, Self.muteKey)
        let list = Self.outputs()
        if current != device { current = device }
        if volume != level.map(Double.init) { volume = level.map(Double.init) }
        if muted != (mute == 1) { muted = mute == 1 }
        if devices != list { devices = list }
    }

    private static func outputs() -> [AudioDevice] {
        var key = devicesKey, size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &key, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput), bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0,
                  let name: CFString = read(id, address(kAudioObjectPropertyName)) else { return nil }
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

    private static func write<T: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: T) {
        var key = address, value = value
        AudioObjectSetPropertyData(object, &key, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}
