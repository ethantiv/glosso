import Foundation
import Testing
@testable import Glosso

@Suite struct ReaderAbortPolicyTests {
    @Test func aRefusedPassageDoesNotCountTowardTheAbort() {
        #expect(ReaderController.countsTowardAbort(TranslationError.contentBlocked("RECITATION")) == false)
        #expect(ReaderController.countsTowardAbort(TranslationError.contentBlocked("SAFETY")) == false)
    }

    @Test func engineFailuresStillCountTowardTheAbort() {
        #expect(ReaderController.countsTowardAbort(TranslationError.ollamaUnreachable))
        #expect(ReaderController.countsTowardAbort(TranslationError.cloudUnreachable))
        #expect(ReaderController.countsTowardAbort(TranslationError.quotaExhausted))
        #expect(ReaderController.countsTowardAbort(TranslationError.malformedStream))
        #expect(ReaderController.countsTowardAbort(URLError(.timedOut)))
    }

    @Test func onlyTheLocalEngineSendsOneBlockPerRequest() {
        #expect(ReaderController.batchSize(provider: .local, model: "gemma4:26b-mlx") == 1)
        #expect(ReaderController.batchSize(provider: .ollamaCloud, model: OllamaCloudCatalog.defaultModel) > 1)
        #expect(ReaderController.batchSize(provider: .cloud, model: CloudModelCatalog.default.id) > 1)
    }

    @Test func theTwoGeminiModelsDoNotShareABatchSize() {
        let flashLite = ReaderController.batchSize(provider: .cloud, model: "gemini-3.5-flash-lite")
        let gemma = ReaderController.batchSize(provider: .cloud, model: "gemma-4-31b-it")
        #expect(flashLite > gemma)
    }

    @Test func anUnknownCloudModelFallsBackToTheDefaultsBatch() {
        #expect(ReaderController.batchSize(provider: .cloud, model: "not-a-model") == CloudModelCatalog.default.batch)
        #expect(ReaderController.batchSize(provider: .ollamaCloud, model: "kimi-k3") == OllamaCloudCatalog.batch)
    }

    @Test func everyBatchSizeStaysUnderTheMeasuredCleanCeiling() {
        #expect(ReaderController.batchSize(provider: .cloud, model: "gemma-4-31b-it") <= 40)
        #expect(ReaderController.batchSize(provider: .cloud, model: "gemini-3.5-flash-lite") <= 80)
        #expect(ReaderController.batchSize(provider: .ollamaCloud, model: "gemma4:31b") <= 40)
    }
}
