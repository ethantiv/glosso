import Foundation

struct GeminiRequest: Encodable, Sendable {
    struct Part: Encodable, Sendable { var text: String }
    struct Content: Encodable, Sendable { var parts: [Part] }
    struct ThinkingConfig: Encodable, Sendable { var thinkingLevel: String }

    struct GenerationConfig: Encodable, Sendable {
        var temperature: Double
        var maxOutputTokens: Int?
        var thinkingConfig = ThinkingConfig(thinkingLevel: "minimal")
    }

    var contents: [Content]
    var generationConfig: GenerationConfig

    init(prompt: String, temperature: Double, maxOutputTokens: Int?) {
        self.contents = [Content(parts: [Part(text: prompt)])]
        self.generationConfig = GenerationConfig(temperature: temperature, maxOutputTokens: maxOutputTokens)
    }
}

struct GeminiResponse: Decodable, Sendable {
    struct Part: Decodable, Sendable { var text: String? }
    struct Content: Decodable, Sendable { var parts: [Part]? }
    struct Candidate: Decodable, Sendable {
        var content: Content?
        var finishReason: String?
    }
    struct UsageMetadata: Decodable, Sendable { var promptTokenCount: Int? }
    struct PromptFeedback: Decodable, Sendable { var blockReason: String? }

    var candidates: [Candidate]?
    var usageMetadata: UsageMetadata?
    var promptFeedback: PromptFeedback?
    var error: GeminiErrorEnvelope.Failure?

    var text: String {
        (candidates?.first?.content?.parts ?? []).compactMap(\.text).joined()
    }

    var finishReason: String? { candidates?.first?.finishReason }

    var promptRefusal: String? { promptFeedback?.blockReason }
}

struct GeminiErrorEnvelope: Decodable, Sendable {
    struct Detail: Decodable, Sendable {
        var reason: String?
        var retryDelay: String?
    }
    struct Failure: Decodable, Sendable {
        var code: Int?
        var message: String?
        var status: String?
        var details: [Detail]?

        var translationError: TranslationError {
            if details?.contains(where: { $0.reason == "API_KEY_INVALID" }) == true { return .invalidAPIKey }
            switch code {
            case 429: return .rateLimited(nil)
            case .some(500...599): return .cloudUnreachable
            default: return .cloudError(message ?? status ?? "unknown error")
            }
        }
    }

    var error: Failure

    var message: String { error.message ?? error.status ?? "unknown error" }

    var isInvalidKey: Bool {
        error.details?.contains { $0.reason == "API_KEY_INVALID" } == true
    }

    var retryDelay: TimeInterval? {
        guard let raw = error.details?.compactMap(\.retryDelay).first else { return nil }
        return Double(raw.hasSuffix("s") ? String(raw.dropLast()) : raw)
    }
}

enum GeminiSSEParser {
    static func parse(line: String) -> GeminiResponse? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty, let data = payload.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(GeminiResponse.self, from: data)
    }
}
