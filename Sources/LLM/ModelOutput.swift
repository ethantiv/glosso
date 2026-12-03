import Foundation

enum ModelOutput {
    static func unwrap(_ text: String) -> String {
        var current = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for _ in 0..<3 {
            let before = current
            current = peelWrapper(peelFence(current))
            if current == before { break }
        }
        return current
    }

    private static func peelFence(_ text: String) -> String {
        guard text.hasPrefix("```") else { return text }
        var peeled = text.replacingOccurrences(
            of: #"\A```[a-zA-Z]*\s*"#, with: "", options: .regularExpression)
        peeled = peeled.replacingOccurrences(
            of: #"\s*```\z"#, with: "", options: .regularExpression)
        return peeled.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func peelWrapper(_ text: String) -> String {
        let peeled = text.replacingOccurrences(
            of: #"(?is)\A<\s*(block|text|article)\s*>\s*(.*?)\s*<\s*/\s*\1\s*>\z"#,
            with: "$2", options: .regularExpression)
        return peeled == text ? text : peeled.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
