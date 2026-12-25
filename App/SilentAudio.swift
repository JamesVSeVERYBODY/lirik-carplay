import AVFAudio
import Foundation

/// Loops silence, mixed with other audio, so iOS keeps the app running while Spotify plays.
/// Fine for a personal build. App Review would reject it.
@MainActor
final class SilentAudio {
    private var player: AVAudioPlayer?
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return check() }
        let names: [Notification.Name] = [
            AVAudioSession.interruptionNotification,
            AVAudioSession.mediaServicesWereResetNotification,
            AVAudioSession.routeChangeNotification,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let wasReset = note.name == AVAudioSession.mediaServicesWereResetNotification
                Task { @MainActor in
                    if wasReset { self?.player = nil }
                    self?.check()
                }
            }
        }
        check()
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Restarts playback if a call, Siri or a route change stopped it.
    func check() {
        guard !observers.isEmpty, player?.isPlaying != true else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
            if player == nil {
                player = try AVAudioPlayer(data: Self.silence)
                player?.numberOfLoops = -1
            }
            player?.play()
        } catch {
            player = nil  // A call is probably active. The next check tries again.
        }
    }

    /// Ten seconds of 8 kHz, 16-bit mono silence as a WAV file.
    private static let silence: Data = {
        let rate: UInt32 = 8000
        let bytes = rate * 2 * 10
        var wav = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) }
        }
        wav.append(contentsOf: Array("RIFF".utf8)); append(36 + bytes)
        wav.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1)); append(rate); append(rate * 2)
        append(UInt16(2)); append(UInt16(16))
        wav.append(contentsOf: Array("data".utf8)); append(bytes)
        wav.append(Data(count: Int(bytes)))
        return wav
    }()
}
