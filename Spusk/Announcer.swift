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

    // Looking a voice up waits for the speech service of iOS: a moment on a phone, over a minute on a
    // busy simulator, and the screen froze meanwhile. So it is looked up on a background queue and kept;
    // these two are read and written on the main thread only. The start screen looks it up when the voice
    // is on, so it is known before the first run; otherwise `say` looks it up as before.
    private static var russian: AVSpeechSynthesisVoice?
    private static var checked = false

    /// Looks the voice up again, as the user may have downloaded one, and tells on the main thread
    /// whether the phone has a Russian voice.
    static func lookUp(then done: @escaping (Bool) -> Void = { _ in }) {
        DispatchQueue.global(qos: .utility).async {
            let voice = pick()
            DispatchQueue.main.async {
                russian = voice
                checked = true
                done(voice != nil)
            }
        }
    }

    /// The usual Russian voice, or a better one if the user has downloaded it.
    private static func pick() -> AVSpeechSynthesisVoice? {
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
        utterance.voice = Self.checked ? Self.russian : Self.pick()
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
