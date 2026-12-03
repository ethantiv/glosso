import Foundation

enum CloudModelCatalog {
    struct Entry: Sendable, Identifiable, Equatable {
        let id: String
        let displayName: String
        let icon: String
        let limits: GeminiRateLimiter.Limits
        let batch: Int
        let readerHumanizer: PromptBuilder.Humanizer
    }

    private static let defaultID = "gemma-4-31b-it"
    private static let gemmaLimits = GeminiRateLimiter.Limits(rpm: 30, tpm: 16_000, rpd: 14_400)
    private static let gemmaBatch = 10

    static var models: [Entry] { [
        Entry(id: "gemini-3.5-flash-lite", displayName: "Gemini Flash Lite", icon: "bolt",
              limits: GeminiRateLimiter.Limits(rpm: 15, tpm: 250_000, rpd: 500), batch: 20, readerHumanizer: .full),
        Entry(id: "gemma-4-26b-a4b-it", displayName: loc("Gemma (szybka)", "Gemma (fast)"),
              icon: "gauge.with.dots.needle.67percent", limits: gemmaLimits, batch: gemmaBatch, readerHumanizer: .light),
        Entry(id: defaultID, displayName: loc("Gemma (dokładna)", "Gemma (accurate)"),
              icon: "gauge.with.dots.needle.100percent", limits: gemmaLimits, batch: gemmaBatch, readerHumanizer: .light),
    ] }

    static var `default`: Entry { models.first { $0.id == defaultID } ?? models[0] }

    static func limits(for id: String) -> GeminiRateLimiter.Limits {
        models.first { $0.id == id }?.limits ?? `default`.limits
    }

    static func readerHumanizer(for id: String) -> PromptBuilder.Humanizer {
        models.first { $0.id == id }?.readerHumanizer ?? .full
    }

    static func batch(for id: String) -> Int {
        models.first { $0.id == id }?.batch ?? `default`.batch
    }
}
