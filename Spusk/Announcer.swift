import AVFoundation
import OSLog

/// Speaks Russian with the voice of the phone and lowers the music meanwhile. Also from the background
/// and with the ring switch off.
final class Announcer: NSObject, AVSpeechSynthesizerDelegate {
    private let log = Logger(subsystem: "app.spusk", category: "voice")
    private let synthesizer = AVSpeechSynthesizer()
    private var session: AVAudioSession { .sharedInstance() }

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    static var hasVoice: Bool { AVSpeechSynthesisVoice(language: "ru-RU") != nil }

    /// The usual Russian voice, or a better one if the user has downloaded it.
    private static var voice: AVSpeechSynthesisVoice? {
        let usual = AVSpeechSynthesisVoice(language: "ru-RU")
        let better = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language == "ru-RU" && $0.quality.rawValue > (usual?.quality.rawValue ?? 0)
        }
        return better.max { $0.quality.rawValue < $1.quality.rawValue } ?? usual
    }

    func say(_ text: String) {
        log.notice("say: \(text, privacy: .public)")
        do {
            try session.setCategory(
                .playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers]
            )
            try session.setActive(true)
        } catch {
            log.error("audio session: \(error)")
        }
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice
        synthesizer.speak(utterance)
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        log.notice("said")
        release()
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { release() }

    /// Gives the music its volume back.
    private func release() {
        DispatchQueue.main.async { [self] in
            if !synthesizer.isSpeaking { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }
}
