import Foundation

enum EmbeddedModelCatalog {
    struct Entry: Sendable, Identifiable, Equatable {
        let id: String
        let displayName: String
        let size: String
        let icon: String
    }

    static var models: [Entry] { [
        Entry(id: "gemma4:12b-mlx", displayName: loc("Szybki", "Fast"), size: loc("6,8 GB", "6.8 GB"), icon: "gauge.with.dots.needle.33percent"),
        Entry(id: "gemma4:26b-mlx", displayName: loc("Zrównoważony", "Balanced"), size: "17 GB", icon: "gauge.with.dots.needle.67percent"),
        Entry(id: "gemma4:31b-mlx", displayName: loc("Najdokładniejszy", "Most accurate"), size: "20 GB", icon: "gauge.with.dots.needle.100percent"),
    ] }

    static func recommended(forRAMBytes ramBytes: UInt64) -> Entry {
        let gigabytes = Double(ramBytes) / 1_073_741_824
        if gigabytes >= 48 { return models[2] }
        if gigabytes >= 36 { return models[1] }
        return models[0]
    }

    static var recommended: Entry {
        recommended(forRAMBytes: ProcessInfo.processInfo.physicalMemory)
    }
}
