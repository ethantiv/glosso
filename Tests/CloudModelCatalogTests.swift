import Foundation
import Testing
@testable import Glosso

@Suite struct CloudModelCatalogTests {
    @Test func defaultIsTheAccurateGemmaEntry() {
        #expect(CloudModelCatalog.default.id == "gemma-4-31b-it")
        #expect(CloudModelCatalog.models.contains(CloudModelCatalog.default))
    }

    @Test func everyEntryCarriesItsOwnFreeTierLimits() {
        #expect(CloudModelCatalog.limits(for: "gemini-3.5-flash-lite") == .init(rpm: 15, tpm: 250_000, rpd: 500))
        #expect(CloudModelCatalog.limits(for: "gemma-4-26b-a4b-it") == .init(rpm: 30, tpm: 16_000, rpd: 14_400))
        #expect(CloudModelCatalog.limits(for: "gemma-4-31b-it") == .init(rpm: 30, tpm: 16_000, rpd: 14_400))
    }

    @Test func unknownModelResolvesToTheDefaultLimits() {
        #expect(CloudModelCatalog.limits(for: "not-a-model") == CloudModelCatalog.default.limits)
    }

    @Test func everyEntryAsksForAtLeastOneBlockPerRequest() {
        for entry in CloudModelCatalog.models {
            #expect(entry.batch >= 1, "\(entry.id) asks for \(entry.batch) blocks per request")
        }
        #expect(OllamaCloudCatalog.batch >= 1)
    }

    @Test func unknownModelResolvesToTheDefaultBatch() {
        #expect(CloudModelCatalog.batch(for: "not-a-model") == CloudModelCatalog.default.batch)
    }

    @Test func modelIDsAreUnique() {
        #expect(Set(CloudModelCatalog.models.map(\.id)).count == CloudModelCatalog.models.count)
    }

    @Test func readerHumanizerIsLightOnlyForGoogleGemma() {
        #expect(CloudModelCatalog.readerHumanizer(for: "gemma-4-31b-it") == .light)
        #expect(CloudModelCatalog.readerHumanizer(for: "gemma-4-26b-a4b-it") == .light)
        #expect(CloudModelCatalog.readerHumanizer(for: "gemini-3.5-flash-lite") == .full)
        #expect(CloudModelCatalog.readerHumanizer(for: "gemma4:31b") == .full)
        #expect(CloudModelCatalog.readerHumanizer(for: "gemma4:26b-mlx") == .full)
    }
}
