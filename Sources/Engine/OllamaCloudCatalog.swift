import Foundation

enum OllamaCloudCatalog {
    static let baseURL = URL(string: "https://ollama.com/api/generate")!
    static let defaultModel = "gemma4:31b"
    static let batch = 5
}
