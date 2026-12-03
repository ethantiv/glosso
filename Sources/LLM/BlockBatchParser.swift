import Foundation

enum BlockBatchParser {
    private static let pattern = #"(?is)<\s*seg\s+id\s*=\s*["']?(\d+)["']?\s*>(.*?)<\s*/\s*seg\s*>"#

    static func parse(_ text: String, ids: [Int]) -> [Int: String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let full = NSRange(text.startIndex..., in: text)
        var found: [Int] = []
        var blocks: [Int: String] = [:]
        for match in regex.matches(in: text, range: full) {
            guard let idRange = Range(match.range(at: 1), in: text),
                  let bodyRange = Range(match.range(at: 2), in: text),
                  let id = Int(text[idRange]) else { return nil }
            let body = text[bodyRange].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { return nil }
            found.append(id)
            blocks[id] = body
        }
        guard found == ids else { return nil }
        return blocks
    }
}
