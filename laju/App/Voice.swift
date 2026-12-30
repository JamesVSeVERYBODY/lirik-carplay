import AVFoundation

/// Says the kilometers and the zones, over the music.
@MainActor final class Voice: NSObject, @preconcurrency AVSpeechSynthesizerDelegate {
    var isOn = true
    private let speaker = AVSpeechSynthesizer()
    override init() { super.init(); speaker.delegate = self }

    func say(_ text: String) {
        guard isOn else { return }
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? audio.setActive(true)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        speaker.speak(u)
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        if !s.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}
