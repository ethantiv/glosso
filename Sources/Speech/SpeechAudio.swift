import Foundation
import NaturalLanguage

enum SpeechVoice: String, CaseIterable, Sendable {
    case female
    case male

    var displayName: String {
        switch self {
        case .female: loc("Żeński", "Female")
        case .male: loc("Męski", "Male")
        }
    }
}

enum SpeechAudio {
    static let speechModel = "lfm3-audio"
    static let sampleRate = 24_000
    static let minimumEngineVersion = [0, 40, 12]
    static func isSpeechModel(_ name: String) -> Bool {
        name == speechModel || name.hasPrefix(speechModel + ":")
    }

    static let maxChunkLength = 400

    private static let voiceLanguages: [NLLanguage: String] = [
        .polish: "polish", .english: "american-english", .german: "german", .french: "french",
        .spanish: "spanish", .dutch: "dutch", .italian: "italian", .portuguese: "portuguese",
        .swedish: "swedish", .danish: "danish", .finnish: "finnish", .greek: "greek",
        .turkish: "turkish", .arabic: "arabic", .hebrew: "hebrew", .japanese: "japanese",
        .korean: "korean", .simplifiedChinese: "chinese",
    ]

    static func voice(language: NLLanguage?, gender: SpeechVoice) -> String {
        guard let language, let name = voiceLanguages[language] else { return gender.rawValue }
        return "\(gender.rawValue)-\(name)"
    }

    static func spellingOutNumbers(_ text: String, language: NLLanguage?) -> String {
        guard let language, language != .english else { return text }
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = Locale(identifier: language.rawValue)
        let withPercent = language == .polish ? text.replacingOccurrences(of: "%", with: " procent") : text
        return withPercent.replacing(/\d+(?:[.,]\d+)?/) { match in
            let value = Double(match.output.replacingOccurrences(of: ",", with: "."))
            return value.flatMap { formatter.string(from: NSNumber(value: $0)) } ?? String(match.output)
        }
    }

    static func chunks(_ text: String) -> [String] {
        let cleaned = text.replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
        var sentences: [String] = []
        cleaned.enumerateSubstrings(in: cleaned.startIndex..., options: .bySentences) { sentence, _, _, _ in
            let trimmed = sentence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { sentences.append(trimmed) }
        }
        return pack(sentences.flatMap(splitLong), separator: " ")
    }

    private static func splitLong(_ sentence: String) -> [String] {
        guard sentence.count > maxChunkLength else { return [sentence] }
        var words: [String] = []
        for word in sentence.split(separator: " ") {
            var word = String(word)
            while word.count > maxChunkLength {
                words.append(String(word.prefix(maxChunkLength)))
                word = String(word.dropFirst(maxChunkLength))
            }
            if !word.isEmpty { words.append(word) }
        }
        return pack(words, separator: " ")
    }

    private static func pack(_ parts: [String], separator: String) -> [String] {
        var packed: [String] = []
        var current = ""
        for part in parts {
            if !current.isEmpty, current.count + separator.count + part.count > maxChunkLength {
                packed.append(current)
                current = ""
            }
            current += current.isEmpty ? part : separator + part
        }
        if !current.isEmpty { packed.append(current) }
        return packed
    }

    static func isSupported(version: String) -> Bool {
        let core = version.split(separator: "-").first ?? ""
        let numbers = core.split(separator: ".").compactMap { Int($0) }
        guard !numbers.isEmpty else { return false }
        return !numbers.lexicographicallyPrecedes(minimumEngineVersion)
    }

    static func floatSamples(_ pcm: Data) -> [Float] {
        pcm.withUnsafeBytes { raw in
            (0..<(raw.count / 2)).map { index in
                Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self))) / 32768
            }
        }
    }
}
