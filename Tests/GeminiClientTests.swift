import Foundation
import Testing
@testable import Glosso

@Suite struct GeminiClientTests {
    private let http = HTTPFixture()
    private func makeClient(key: String? = "test-key", limiter: GeminiRateLimiter? = nil) -> GeminiClient {
        let configuration = URLSessionConfiguration.ephemeral
        http.configure(configuration)
        return GeminiClient(
            session: URLSession(configuration: configuration),
            limiter: limiter ?? GeminiRateLimiter(store: DefaultsRef(TestDefaults())),
            keyProvider: { key },
            sleep: { _ in }
        )
    }

    private func respond(_ status: Int, _ body: String) {
        http.handler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (response, body.data(using: .utf8)!)
        }
    }

    private static func sse(_ lines: [String]) -> String {
        lines.map { "data: \($0)\n\n" }.joined()
    }

    @Test func streamsTokensAndStopsOnFinishReason() async throws {
        respond(200, Self.sse([
            #"{"candidates":[{"content":{"parts":[{"text":"Dzień "}]}}]}"#,
            #"{"candidates":[{"content":{"parts":[{"text":"dobry"}]},"finishReason":"STOP"}]}"#,
        ]))
        defer { http.handler = nil }

        var tokens: [String] = []
        for try await event in makeClient().run("Good morning", action: .translate, model: "gemma-4-31b-it", primary: .polish, second: .english, formality: .automatic, style: false) {
            if case let .token(value) = event { tokens.append(value) }
        }

        #expect(tokens == ["Dzień ", "dobry"])
    }

    @Test func streamEndingWithoutFinishReasonMapsToMalformedStream() async {
        respond(200, Self.sse([#"{"candidates":[{"content":{"parts":[{"text":"Dzień"}]}}]}"#]))
        defer { http.handler = nil }

        await #expect(throws: TranslationError.malformedStream) {
            for try await _ in makeClient().run("Good morning", action: .translate, model: "m", primary: .polish, second: .english, formality: .automatic, style: false) {}
        }
    }

    @Test func generateReturnsTheJoinedText() async throws {
        respond(200, #"{"candidates":[{"content":{"parts":[{"text":"<b>Cześć</b>"}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":12}}"#)
        defer { http.handler = nil }

        let result = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        #expect(result == "<b>Cześć</b>")
    }

    @Test func truncatedGenerationIsAnError() async {
        respond(200, #"{"candidates":[{"content":{"parts":[{"text":"<b>Cześć"}]},"finishReason":"MAX_TOKENS"}]}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.malformedStream) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func promptLevelRefusalIsNotABlankSuccess() async {
        respond(200, #"{"promptFeedback":{"blockReason":"SAFETY"}}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.contentBlocked("SAFETY")) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func emptyResponseWithoutAReasonIsMalformedNotBlocked() async {
        respond(200, #"{"candidates":[]}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.malformedStream) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func streamSurfacesAPromptLevelRefusal() async {
        respond(200, Self.sse([#"{"promptFeedback":{"blockReason":"PROHIBITED_CONTENT"}}"#]))
        defer { http.handler = nil }

        await #expect(throws: TranslationError.contentBlocked("PROHIBITED_CONTENT")) {
            for try await _ in makeClient().run("Hi", action: .translate, model: "m", primary: .polish, second: .english, formality: .automatic, style: false) {}
        }
    }

    @Test func missingKeyFailsWithoutTouchingTheNetwork() async {
        http.handler = { _ in
            Issue.record("no request should be sent without an API key")
            throw URLError(.unknown)
        }
        defer { http.handler = nil }

        await #expect(throws: TranslationError.missingAPIKey) {
            _ = try await makeClient(key: "  ").translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func badKeyIsReportedAsInvalidNotAsAGenericHTTPError() async {
        respond(400, #"{"error":{"code":400,"message":"API key not valid. Please pass a valid API key.","status":"INVALID_ARGUMENT","details":[{"reason":"API_KEY_INVALID"}]}}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.invalidAPIKey) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func rateLimitIsRetriedAndThenSucceeds() async throws {
        let attempts = Counter()
        http.handler = { request in
            let first = attempts.next() == 0
            let body = first
                ? #"{"error":{"code":429,"message":"quota","status":"RESOURCE_EXHAUSTED","details":[{"retryDelay":"2s"}]}}"#
                : #"{"candidates":[{"content":{"parts":[{"text":"Cześć"}]},"finishReason":"STOP"}]}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: first ? 429 : 200, httpVersion: nil, headerFields: nil)!
            return (response, body.data(using: .utf8)!)
        }
        defer { http.handler = nil }

        let result = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        #expect(result == "Cześć")
        #expect(attempts.value == 2)
    }

    @Test func persistentRateLimitSurfacesAsRateLimited() async {
        respond(429, #"{"error":{"code":429,"message":"quota","status":"RESOURCE_EXHAUSTED","details":[{"retryDelay":"2s"}]}}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.rateLimited(2)) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test(arguments: [500, 502, 503, 504]) func overloadedServerLooksLikeAnUnreachableCloud(status: Int) async {
        respond(status, #"{"error":{"code":503,"message":"The model is overloaded.","status":"UNAVAILABLE"}}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.cloudUnreachable) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
        #expect(RoutingLLMClient.fallsBack(.cloudUnreachable))
    }

    @Test func blockedGenerationIsAnErrorNotAnEmptyTranslation() async {
        respond(200, #"{"candidates":[{"finishReason":"SAFETY"}]}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.contentBlocked("SAFETY")) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func aRefusedRequestSpendsNoQuota() async {
        let limiter = GeminiRateLimiter(store: DefaultsRef(TestDefaults()))
        http.handler = { _ in
            Issue.record("no request should be sent without an API key")
            throw URLError(.unknown)
        }
        defer { http.handler = nil }

        _ = try? await makeClient(key: "", limiter: limiter).translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        let used = await limiter.quotaUsage(model: "m").used
        #expect(used == 0)
    }

    @Test func aLongRetryDelayFallsBackInsteadOfStalling() async {
        respond(429, #"{"error":{"code":429,"message":"quota","status":"RESOURCE_EXHAUSTED","details":[{"retryDelay":"40s"}]}}"#)
        defer { http.handler = nil }

        await #expect(throws: TranslationError.rateLimited(40)) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func requestPinsTemperatureAndDisablesThinking() async throws {
        let captured = BodyBox()
        http.handler = { request in
            captured.store(request.httpBodyStream.map { stream in
                stream.open()
                defer { stream.close() }
                var data = Data()
                var buffer = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable {
                    let read = stream.read(&buffer, maxLength: buffer.count)
                    if read <= 0 { break }
                    data.append(contentsOf: buffer[0..<read])
                }
                return data
            } ?? request.httpBody ?? Data())
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, #"{"candidates":[{"content":{"parts":[{"text":"ok"}]},"finishReason":"STOP"}]}"#.data(using: .utf8)!)
        }
        defer { http.handler = nil }

        _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        let body = String(decoding: captured.value, as: UTF8.self)
        #expect(body.contains(#""thinkingLevel":"minimal""#))
        #expect(body.contains(#""temperature":0"#))
    }

    @Test func networkFailureIsReportedAsCloudNotOllama() async {
        http.handler = { _ in throw URLError(.notConnectedToInternet) }
        defer { http.handler = nil }

        await #expect(throws: TranslationError.cloudUnreachable) {
            _ = try await makeClient().translateBlock(html: "<b>Hello</b>", into: .polish, model: "m")
        }
    }

    @Test func prewarmSendsNothing() async throws {
        http.handler = { _ in
            Issue.record("prewarm must not spend a request on the cloud")
            throw URLError(.unknown)
        }
        defer { http.handler = nil }

        try await makeClient().prewarm(model: "m")
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func next() -> Int { lock.withLock { defer { count += 1 }; return count } }
    var value: Int { lock.withLock { count } }
}

private final class BodyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func store(_ new: Data) { lock.withLock { data = new } }
    var value: Data { lock.withLock { data } }
}
