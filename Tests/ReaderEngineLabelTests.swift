import Testing
@testable import Glosso

@Suite struct ReaderEngineLabelTests {
    @Test func labelCarriesProviderAndModelID() {
        #expect(ReaderController.engineLabel(provider: .local, model: "gemma4:26b-mlx")
                    .contains("gemma4:26b-mlx"))
        #expect(ReaderController.engineLabel(provider: .cloud, model: "gemma-4-31b-it")
                    .contains("gemma-4-31b-it"))
        #expect(ReaderController.engineLabel(provider: .ollamaCloud, model: "gemma4:31b")
                    .contains("gemma4:31b"))
    }

    @Test func ageLabelSpeaksBothLanguages() {
        L10n.$override.withValue(.polish) {
            #expect(ReaderController.ageLabel(daysAgo: 0) == "dzisiaj")
            #expect(ReaderController.ageLabel(daysAgo: 1) == "wczoraj")
            #expect(ReaderController.ageLabel(daysAgo: 5) == "5 dni temu")
        }
        L10n.$override.withValue(.english) {
            #expect(ReaderController.ageLabel(daysAgo: 0) == "today")
            #expect(ReaderController.ageLabel(daysAgo: 1) == "yesterday")
            #expect(ReaderController.ageLabel(daysAgo: 5) == "5 days ago")
        }
    }

    @Test func labelDistinguishesTheThreeProviders() {
        let labels = LLMProvider.allCases.map { ReaderController.engineLabel(provider: $0, model: "m") }
        #expect(Set(labels).count == LLMProvider.allCases.count)
        for (provider, label) in zip(LLMProvider.allCases, labels) {
            #expect(label.hasPrefix(provider.displayName))
        }
    }
}
