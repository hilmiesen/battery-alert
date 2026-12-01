import AppKit
import AudioToolbox
import CoreAudio

/// Varsayılan çıkış aygıtının ses seviyesi.
struct OutputDevice {
    let id: AudioDeviceID

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        .init(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static let volumeAddr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    private static let muteAddr = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)

    static var current: OutputDevice? {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr,
              id != 0 else { return nil }
        return OutputDevice(id: id)
    }

    var volume: Float? {
        var a = Self.volumeAddr, v = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v : nil
    }
    func setVolume(_ value: Float) {
        var a = Self.volumeAddr, v = Float32(value)
        AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
    }
    var muted: Bool? {
        var a = Self.muteAddr, v = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v != 0 : nil
    }
    func setMuted(_ value: Bool) {
        var a = Self.muteAddr, v: UInt32 = value ? 1 : 0
        AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v)
    }
}

/// Sesi yalnızca gerekiyorsa yükseltir; restore() eski haline döndürür.
struct VolumeBoost {
    private let device: OutputDevice
    private let oldVolume: Float?
    private let wasMuted: Bool
    private let raised: Float?

    init?(target: Float) {
        guard let d = OutputDevice.current else { return nil }
        device = d
        oldVolume = d.volume
        wasMuted = d.muted ?? false
        if let v = oldVolume, v < target { d.setVolume(target); raised = target } else { raised = nil }
        // Ses 0'dan yükselirken sistem sessizi kendisi de kaldırabilir; sıra önemli.
        if wasMuted { d.setMuted(false) }
    }

    func restore() {
        // Kullanıcı uyarı sırasında sesi elle değiştirdiyse onun seçimine dokunma.
        if let raised, let oldVolume, let now = device.volume, abs(now - raised) < 0.04 {
            device.setVolume(oldVolume)
        }
        if wasMuted { device.setMuted(true) }
    }
}

@MainActor
final class AlarmPlayer {
    static let soundDir = "/System/Library/Sounds"
    static let sounds: [String] = ((try? FileManager.default.contentsOfDirectory(atPath: soundDir)) ?? [])
        .filter { $0.hasSuffix(".aiff") }.map { String($0.dropLast(5)) }.sorted()

    private var boost: VolumeBoost?
    private var sound: NSSound?
    private var previewSound: NSSound?
    private var cancelled = false
    private(set) var isPlaying = false

    private func load(_ name: String) -> NSSound? {
        NSSound(contentsOfFile: "\(Self.soundDir)/\(name).aiff", byReference: true)
            ?? NSSound(contentsOfFile: "\(Self.soundDir)/Glass.aiff", byReference: true)
    }

    func alarm(sound name: String, count: Int, volumePercent: Int) async {
        guard !isPlaying else { return }
        isPlaying = true
        cancelled = false
        boost = VolumeBoost(target: Float(volumePercent) / 100)
        for _ in 0..<count where !cancelled {
            guard let s = load(name) else { break }
            sound = s
            s.play()
            let end = Date().addingTimeInterval(s.duration + 0.15)
            while !cancelled && Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
        }
        stop()
        isPlaying = false
    }

    /// Çalan sesi keser ve ses seviyesini hemen geri alır.
    func stop() {
        cancelled = true
        sound?.stop()
        sound = nil
        boost?.restore()
        boost = nil
    }

    func preview(_ name: String) {
        previewSound?.stop()
        previewSound = load(name)
        previewSound?.play()
    }
}
