import Foundation
import NaturalLanguage

@MainActor
final class Narrator {
    static let lookahead: TimeInterval = 20

    private let synthesizer: any SpeechSynthesizing
    private let player: any SpeechPlaying
    private let voice: @MainActor () -> SpeechVoice
    private var task: Task<Void, Never>?
    private var session = 0
    private var onState: (@MainActor (SpeechPlaybackState) -> Void)?

    private(set) var state: SpeechPlaybackState = .idle {
        didSet { if state != oldValue { onState?(state) } }
    }

    init(synthesizer: any SpeechSynthesizing, player: any SpeechPlaying, voice: @escaping @MainActor () -> SpeechVoice) {
        self.synthesizer = synthesizer
        self.player = player
        self.voice = voice
    }

    func start(language: NLLanguage? = nil,
               next: @escaping @MainActor () async -> String?,
               onState: @escaping @MainActor (SpeechPlaybackState) -> Void,
               onError: @escaping @MainActor (String) -> Void) {
        stop()
        session += 1
        let id = session
        self.onState = onState
        state = .preparing(nil)
        task = Task { @MainActor [weak self] in
            await self?.run(id: id, language: language, next: next, onError: onError)
        }
    }

    func pause() {
        guard state == .playing else { return }
        player.pause()
        state = .paused
    }

    func resume() {
        guard state == .paused else { return }
        player.resume()
        state = .playing
    }

    func stop() {
        task?.cancel()
        task = nil
        player.stop()
        state = .idle
        onState = nil
    }

    private func run(id: Int, language: NLLanguage?, next: @MainActor () async -> String?, onError: @MainActor (String) -> Void) async {
        do {
            try await synthesizer.prepare { @Sendable progress in
                Task { @MainActor in
                    guard self.session == id, case .preparing = self.state else { return }
                    self.state = .preparing(progress)
                }
            }
            while let text = await next() {
                try Task.checkCancellation()
                let textLanguage = language ?? NLLanguageRecognizer.dominantLanguage(for: text)
                for try await pcm in synthesizer.synthesize(
                    SpeechAudio.spellingOutNumbers(text, language: textLanguage),
                    voice: SpeechAudio.voice(language: textLanguage, gender: voice())) {
                    try Task.checkCancellation()
                    player.enqueue(pcm)
                    if case .preparing = state { state = .playing }
                }
                while player.queuedDuration > Self.lookahead {
                    try await Task.sleep(for: .milliseconds(250))
                }
            }
            try Task.checkCancellation()
            await player.drain()
            try Task.checkCancellation()
            finish(id)
        } catch {
            guard session == id, !Task.isCancelled else { return }
            player.stop()
            finish(id)
            if case TranslationError.cancelled = error { return }
            onError((error as? SpeechError)?.userMessage
                    ?? (error as? TranslationError)?.userMessage
                    ?? loc("Nie udało się odczytać tekstu na głos.", "Couldn't read the text aloud."))
        }
    }

    private func finish(_ id: Int) {
        guard session == id else { return }
        task = nil
        state = .idle
        onState = nil
    }
}
