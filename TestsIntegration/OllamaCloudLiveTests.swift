import Foundation
import Testing
@testable import Glosso

@Suite struct OllamaCloudLiveTests {
    private var apiKey: String? {
        let env = ProcessInfo.processInfo.environment["OLLAMA_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (env?.isEmpty == false) ? env : nil
    }

    private func makeClient(_ key: String) -> OllamaClient {
        OllamaClient(endpointProvider: { OllamaCloudCatalog.baseURL }, keyProvider: { key })
    }

    @Test func translatesAgainstLiveOllamaCloud() async throws {
        let apiKey = try #require(apiKey, "Set OLLAMA_API_KEY to run this live suite")

        var output = ""
        for try await event in makeClient(apiKey).run("Dzień dobry", action: .translate, model: OllamaCloudCatalog.defaultModel, primary: .polish, second: .english, formality: .automatic, style: false) {
            if case let .token(value) = event { output += value }
        }

        #expect(!output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    @Test func theCloudAcceptsTheLockedGenerationOptions() async throws {
        let apiKey = try #require(apiKey, "Set OLLAMA_API_KEY to run this live suite")

        let result = try await makeClient(apiKey).translateBlock(
            html: "<p>Good morning, everyone.</p>", into: .polish, model: OllamaCloudCatalog.defaultModel)
        #expect(result.contains("<p>"))
    }

    @Test func theDefaultModelIsStillServed() async throws {
        let lister = OllamaModelLister(endpointProvider: { OllamaCloudCatalog.baseURL })
        let models = try await lister.availableModels()
        #expect(models.contains(OllamaCloudCatalog.defaultModel),
                "\(OllamaCloudCatalog.defaultModel) is not served by Ollama Cloud any more")
    }
}
