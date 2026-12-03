import Foundation
import Synchronization

enum PrimaryLanguage: String, CaseIterable, Sendable {
    case polish = "pl"
    case english = "en"

    var displayName: String {
        switch self {
        case .polish: "Polski"
        case .english: "English"
        }
    }

    var englishName: String {
        switch self {
        case .polish: "Polish"
        case .english: "English"
        }
    }

    var code: String {
        switch self {
        case .polish: "PL"
        case .english: "EN"
        }
    }

    var counterpart: PrimaryLanguage {
        switch self {
        case .polish: .english
        case .english: .polish
        }
    }

    var asSecond: SecondLanguage {
        switch self {
        case .polish: .polish
        case .english: .english
        }
    }
}

enum L10n {
    @TaskLocal static var override: PrimaryLanguage?
    private static let box = Mutex(
        Locale.preferredLanguages.first?.hasPrefix("pl") == true ? PrimaryLanguage.polish : .english
    )
    static var current: PrimaryLanguage { override ?? box.withLock { $0 } }
}

func loc(_ pl: String, _ en: String) -> String {
    L10n.current == .polish ? pl : en
}
