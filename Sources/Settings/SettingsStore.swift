import Foundation
import Observation

@MainActor
@Observable
final class SettingsStore {
    private enum Key {
        static let model = "llm.model"
        static let provider = "llm.provider"
        static let cloudModel = "llm.cloudModel"
        static let ollamaCloudModel = "llm.ollamaCloudModel"
        static let primaryLanguage = "app.primaryLanguage"
        static let secondLanguage = "translation.secondLanguage"
        static let formality = "translation.formality"
        static let fixChord = "shortcut.fixInPlace"
        static let translateInPlaceChord = "shortcut.translateInPlace"
        static let hasCompletedOnboarding = "app.hasCompletedOnboarding"
        static let lastNotifiedVersion = "update.lastNotifiedVersion"
        static let readerRetentionDays = "reader.retentionDays"
        static let keepAliveMinutes = "llm.keepAliveMinutes"
        static let readerCinemaMode = "reader.cinemaMode"
        static let speechVoice = "speech.voice"
        static let speechEnabled = "speech.enabled"
    }

    nonisolated static let retentionChoices = [7, 30, 90]

    static let keepAliveChoices = [5, 15, 30, 60, 120, -1]

    private static let autoSecond = "auto"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let loginItem: any LoginItemManaging
    @ObservationIgnored private let writeAPIKey: (String) -> Bool
    @ObservationIgnored private let writeOllamaAPIKey: (String) -> Bool
    @ObservationIgnored private let readAPIKey: () -> String?
    @ObservationIgnored private let readOllamaAPIKey: () -> String?
    @ObservationIgnored private var googleKeyLoaded = false
    @ObservationIgnored private var ollamaKeyLoaded = false
    @ObservationIgnored private var loadingKeys = false

    var modelName: String {
        didSet { defaults.set(modelName, forKey: Key.model) }
    }

    var provider: LLMProvider {
        didSet { defaults.set(provider.rawValue, forKey: Key.provider) }
    }

    var cloudModel: String {
        didSet { defaults.set(cloudModel, forKey: Key.cloudModel) }
    }

    var ollamaCloudModel: String {
        didSet { defaults.set(ollamaCloudModel, forKey: Key.ollamaCloudModel) }
    }

    var activeModel: String {
        switch provider {
        case .local: modelName
        case .cloud: cloudModel
        case .ollamaCloud: ollamaCloudModel
        }
    }

    var apiKey: String {
        didSet {
            guard !loadingKeys, apiKey != oldValue else { return }
            reportKeySave(succeeded: writeAPIKey(apiKey))
        }
    }

    var ollamaAPIKey: String {
        didSet {
            guard !loadingKeys, ollamaAPIKey != oldValue else { return }
            reportKeySave(succeeded: writeOllamaAPIKey(ollamaAPIKey))
        }
    }

    @ObservationIgnored private var keySaveFailureReported = false

    private func reportKeySave(succeeded: Bool) {
        if succeeded {
            keySaveFailureReported = false
            return
        }
        guard !keySaveFailureReported else { return }
        keySaveFailureReported = true
        SystemUserNotifier.post(loc("Nie udało się zapisać klucza API w pęku kluczy.",
                                    "Couldn't save the API key to the Keychain."),
                                identifier: "glosso.keychain-save")
    }

    func loadGoogleAPIKey() {
        guard !googleKeyLoaded else { return }
        googleKeyLoaded = true
        loadingKeys = true
        apiKey = readAPIKey() ?? ""
        loadingKeys = false
    }

    func loadOllamaAPIKey() {
        guard !ollamaKeyLoaded else { return }
        ollamaKeyLoaded = true
        loadingKeys = true
        ollamaAPIKey = readOllamaAPIKey() ?? ""
        loadingKeys = false
    }

    var primaryLanguage: PrimaryLanguage {
        didSet {
            defaults.set(primaryLanguage.rawValue, forKey: Key.primaryLanguage)
            if secondLanguage == primaryLanguage.asSecond {
                secondLanguage = primaryLanguage.counterpart.asSecond
            }
        }
    }

    var secondLanguage: SecondLanguage? {
        didSet { defaults.set(secondLanguage?.rawValue ?? Self.autoSecond, forKey: Key.secondLanguage) }
    }

    var formality: Formality {
        didSet { defaults.set(formality.rawValue, forKey: Key.formality) }
    }

    var fixChord: KeyChord {
        didSet { defaults.set(try? JSONEncoder().encode(fixChord), forKey: Key.fixChord) }
    }

    var translateInPlaceChord: KeyChord {
        didSet { defaults.set(try? JSONEncoder().encode(translateInPlaceChord), forKey: Key.translateInPlaceChord) }
    }

    var speechVoice: SpeechVoice {
        didSet { defaults.set(speechVoice.rawValue, forKey: Key.speechVoice) }
    }

    var speechEnabled: Bool {
        didSet {
            guard speechEnabled != oldValue else { return }
            defaults.set(speechEnabled, forKey: Key.speechEnabled)
            onSpeechEnabledChange?(speechEnabled)
        }
    }

    @ObservationIgnored var onSpeechEnabledChange: (@MainActor (Bool) -> Void)?

    var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Key.hasCompletedOnboarding) }
    }

    var lastNotifiedVersion: String {
        didSet { defaults.set(lastNotifiedVersion, forKey: Key.lastNotifiedVersion) }
    }

    var readerRetentionDays: Int {
        didSet { defaults.set(readerRetentionDays, forKey: Key.readerRetentionDays) }
    }

    var keepAliveMinutes: Int {
        didSet { defaults.set(keepAliveMinutes, forKey: Key.keepAliveMinutes) }
    }

    var keepAlive: String { keepAliveMinutes < 0 ? "-1" : "\(keepAliveMinutes)m" }

    var readerCinemaMode: Bool {
        didSet { defaults.set(readerCinemaMode, forKey: Key.readerCinemaMode) }
    }

    var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != loginItem.isEnabled else { return }
            do { try loginItem.setEnabled(launchAtLogin) }
            catch { launchAtLogin = oldValue }
        }
    }

    init(
        defaults: UserDefaults = .standard,
        loginItem: any LoginItemManaging = SMAppServiceLoginItem(),
        systemLanguages: [String] = Locale.preferredLanguages,
        readAPIKey: @escaping () -> String? = { APIKeyStore.read() },
        writeAPIKey: @escaping (String) -> Bool = { APIKeyStore.save($0) },
        readOllamaAPIKey: @escaping () -> String? = { APIKeyStore.read(account: APIKeyStore.ollamaAccount) },
        writeOllamaAPIKey: @escaping (String) -> Bool = { APIKeyStore.save($0, account: APIKeyStore.ollamaAccount) }
    ) {
        self.defaults = defaults
        self.loginItem = loginItem
        self.readAPIKey = readAPIKey
        self.readOllamaAPIKey = readOllamaAPIKey
        self.writeAPIKey = writeAPIKey
        self.writeOllamaAPIKey = writeOllamaAPIKey
        self.modelName = defaults.string(forKey: Key.model) ?? EmbeddedModelCatalog.recommended.id
        self.provider = defaults.string(forKey: Key.provider)
            .flatMap(LLMProvider.init(rawValue:)) ?? .local
        self.cloudModel = defaults.string(forKey: Key.cloudModel) ?? CloudModelCatalog.default.id
        self.ollamaCloudModel = defaults.string(forKey: Key.ollamaCloudModel) ?? OllamaCloudCatalog.defaultModel
        self.apiKey = ""
        self.ollamaAPIKey = ""
        let primary = defaults.string(forKey: Key.primaryLanguage)
            .flatMap(PrimaryLanguage.init(rawValue:))
            ?? (defaults.object(forKey: Key.hasCompletedOnboarding) != nil
                ? .polish
                : (systemLanguages.first?.hasPrefix("pl") == true ? .polish : .english))
        defaults.set(primary.rawValue, forKey: Key.primaryLanguage)
        self.primaryLanguage = primary
        let storedSecond = defaults.string(forKey: Key.secondLanguage)
        let second: SecondLanguage? = storedSecond == Self.autoSecond
            ? nil
            : storedSecond.flatMap(SecondLanguage.init(rawValue:)) ?? primary.counterpart.asSecond
        self.secondLanguage = second == primary.asSecond ? primary.counterpart.asSecond : second
        self.formality = defaults.string(forKey: Key.formality)
            .flatMap(Formality.init(rawValue:)) ?? .automatic
        self.fixChord = defaults.data(forKey: Key.fixChord)
            .flatMap { try? JSONDecoder().decode(KeyChord.self, from: $0) } ?? .fixGrammarDefault
        self.translateInPlaceChord = defaults.data(forKey: Key.translateInPlaceChord)
            .flatMap { try? JSONDecoder().decode(KeyChord.self, from: $0) } ?? .translateInPlaceDefault
        self.speechVoice = defaults.string(forKey: Key.speechVoice)
            .flatMap(SpeechVoice.init(rawValue:)) ?? .female
        self.speechEnabled = defaults.object(forKey: Key.speechEnabled) as? Bool ?? true
        self.hasCompletedOnboarding = defaults.bool(forKey: Key.hasCompletedOnboarding)
        self.lastNotifiedVersion = defaults.string(forKey: Key.lastNotifiedVersion) ?? ""
        let storedRetention = defaults.integer(forKey: Key.readerRetentionDays)
        self.readerRetentionDays = Self.retentionChoices.contains(storedRetention) ? storedRetention : 7
        let storedKeepAlive = defaults.object(forKey: Key.keepAliveMinutes) as? Int ?? 60
        self.keepAliveMinutes = Self.keepAliveChoices.contains(storedKeepAlive) ? storedKeepAlive : 60
        self.readerCinemaMode = defaults.object(forKey: Key.readerCinemaMode) as? Bool ?? true
        self.launchAtLogin = loginItem.isEnabled
    }

    func refreshLaunchAtLogin() {
        let actual = loginItem.isEnabled
        if launchAtLogin != actual { launchAtLogin = actual }
    }
}
