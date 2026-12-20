import Foundation

struct SpokenLine {
    let text: String
    let clip: URL?
}

#if canImport(AVFoundation)
import AVFoundation

/// Play each recorded line to completion, using system speech only where needed.
@MainActor final class SpeechSequence: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    private lazy var speaker = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var utterance: AVSpeechUtterance?
    private var delay: Task<Void, Never>?
    private var remaining: ArraySlice<SpokenLine> = []
    private var language = ""
    private var unavailable: (() -> Void)?

    func start(_ lines: [SpokenLine], language: String, unavailable: @escaping () -> Void) {
        stop()
        self.language = language
        self.unavailable = unavailable
        remaining = lines[...]
        next()
    }

    func stop() {
        remaining = []
        delay?.cancel()
        delay = nil
        player?.stop()
        player = nil
        if utterance != nil {
            utterance = nil
            speaker.stopSpeaking(at: .immediate)
        }
        unavailable = nil
    }

    private func next() {
        guard let line = remaining.first else { return }
        if let url = line.clip, let audio = try? AVAudioPlayer(contentsOf: url) {
            audio.delegate = self
            if audio.prepareToPlay() && audio.play() {
                player = audio
                return
            }
            audio.delegate = nil
            audio.stop()
        }
        synthesize()
    }

    private func synthesize() {
        guard let line = remaining.first else { return }
        guard let voice = AVSpeechSynthesisVoice(language: language) else {
            unavailable?()
            advance()
            return
        }
        let speech = AVSpeechUtterance(string: line.text)
        speech.voice = voice
        speech.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        utterance = speech
        speaker.delegate = self
        speaker.speak(speech)
    }

    private func advance() {
        remaining = remaining.dropFirst()
        guard !remaining.isEmpty else { unavailable = nil; return }
        delay = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if !Task.isCancelled { self?.next() }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish speech: AVSpeechUtterance) {
        let id = ObjectIdentifier(speech)
        Task { @MainActor [weak self] in
            guard let self, let current = utterance, ObjectIdentifier(current) == id else { return }
            utterance = nil
            advance()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(player, successfully: false)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ audio: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(audio)
        Task { @MainActor [weak self] in
            guard let self, let current = player, ObjectIdentifier(current) == id else { return }
            current.delegate = nil
            if !flag { current.stop() }
            player = nil
            if flag { advance() } else { synthesize() }
        }
    }
}
#endif
