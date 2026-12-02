import AppKit

/// Which side of the bilingual edition the reader shows. Swift owns it; the page only applies what it's told.
enum ReaderMode: Int, CaseIterable, Sendable {
    case translated = 0
    case original = 1

    var jsValue: String { self == .original ? "original" : "translated" }

    init(segmentIndex: Int) {
        self = ReaderMode(rawValue: segmentIndex) ?? .translated
    }
}

extension NSToolbarItem.Identifier {
    static let glossoRefresh = NSToolbarItem.Identifier("glosso.refresh")
    static let glossoPin = NSToolbarItem.Identifier("glosso.pin")
    static let glossoMode = NSToolbarItem.Identifier("glosso.mode")
    static let glossoCinema = NSToolbarItem.Identifier("glosso.cinema")
    static let glossoBrowse = NSToolbarItem.Identifier("glosso.browse")
    static let glossoChat = NSToolbarItem.Identifier("glosso.chat")
    static let glossoSpeak = NSToolbarItem.Identifier("glosso.speak")
    static let glossoSpeakStop = NSToolbarItem.Identifier("glosso.speakStop")
}

/// `ReaderController` is not an `NSObject`, so toolbar target/action goes through a proxy — the same shape as
/// `ReaderScriptMessageProxy` next door.
@MainActor
final class ReaderToolbarProxy: NSObject, NSToolbarDelegate {
    /// One leading flexible space, then the groups: a unified toolbar shares its row with the title and subtitle, so
    /// spreading the items across the whole width pushes the last one into the overflow menu. Adjacent items share one
    /// glass capsule; a `.space` between them splits the bar into separate pills — view, read aloud, article, panels.
    static let itemIdentifiers: [NSToolbarItem.Identifier] = [
        .flexibleSpace,
        .glossoMode, .glossoCinema, .space,
        .glossoSpeak, .glossoSpeakStop, .space,
        .glossoRefresh, .glossoPin, .space,
        .glossoBrowse, .glossoChat,
    ]

    /// The read-aloud pill: both buttons and the space that separates them from the next group.
    private static let speechGroup: [NSToolbarItem.Identifier] = [.glossoSpeak, .glossoSpeakStop, .space]

    static func itemIdentifiers(speech: Bool) -> [NSToolbarItem.Identifier] {
        guard !speech, let start = itemIdentifiers.firstIndex(of: .glossoSpeak) else { return itemIdentifiers }
        var identifiers = itemIdentifiers
        identifiers.removeSubrange(start..<start + speechGroup.count)
        return identifiers
    }

    /// False while speech is switched off in Settings. Set before the toolbar asks for its defaults.
    var speechVisible = true

    private weak var controller: ReaderController?
    private(set) var modeControl: NSSegmentedControl?
    private(set) var refreshItem: NSToolbarItem?
    private(set) var pinItem: NSToolbarItem?
    private(set) var cinemaItem: NSToolbarItem?
    private(set) var browseItem: NSToolbarItem?
    private(set) var chatItem: NSToolbarItem?
    private(set) var speakItem: NSToolbarItem?
    private(set) var speakStopItem: NSToolbarItem?

    init(controller: ReaderController) {
        self.controller = controller
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.itemIdentifiers(speech: speechVisible)
    }

    /// Inserts or removes the read-aloud group in a toolbar that is already on screen.
    func setSpeechVisible(_ visible: Bool, in toolbar: NSToolbar) {
        speechVisible = visible
        // Removal starts where the group actually sits, not where the default layout puts it.
        let shownAt = toolbar.items.firstIndex { $0.itemIdentifier == .glossoSpeak }
        guard visible != (shownAt != nil),
              let start = shownAt ?? Self.itemIdentifiers.firstIndex(of: .glossoSpeak),
              toolbar.items.count >= start + (visible ? 0 : Self.speechGroup.count) else { return }
        for (offset, identifier) in Self.speechGroup.enumerated() {
            if visible {
                toolbar.insertItem(withItemIdentifier: identifier, at: start + offset)
            } else {
                toolbar.removeItem(at: start)
            }
        }
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.itemIdentifiers
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier identifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch identifier {
        case .glossoRefresh:
            let item = button(identifier, symbol: "arrow.trianglehead.clockwise",
                              label: loc("Przetłumacz ponownie", "Translate again"),
                              action: #selector(refresh))
            // Only remember the item that actually goes into the bar; a palette copy would take the mutations meant
            // for the live one.
            if flag { refreshItem = item }
            return item
        case .glossoPin:
            let item = button(identifier, symbol: "pin",
                              label: loc("Przypnij artykuł", "Pin article"),
                              action: #selector(togglePin))
            // Nothing to pin until a complete entry exists; the controller enables it.
            item.isEnabled = false
            if flag { pinItem = item }
            return item
        case .glossoCinema:
            let item = button(identifier, symbol: "moon",
                              label: loc("Tryb kinowy", "Cinema mode"),
                              action: #selector(toggleCinema))
            if flag { cinemaItem = item }
            return item
        case .glossoBrowse:
            let item = button(identifier, symbol: "tray",
                              label: loc("Przeglądaj", "Browse"),
                              action: #selector(toggleBrowse))
            if flag { browseItem = item }
            return item
        case .glossoMode:
            let item = NSToolbarItem(itemIdentifier: identifier)
            let control = NSSegmentedControl(
                labels: [loc("Tłumaczenie", "Translation"), loc("Oryginał", "Original")],
                trackingMode: .selectOne, target: self, action: #selector(modeChanged))
            control.selectedSegment = ReaderMode.translated.rawValue
            item.view = control
            item.label = loc("Widok", "View")
            item.paletteLabel = item.label
            item.toolTip = loc("Przełącz oryginał i tłumaczenie", "Switch between original and translation")
            if flag { modeControl = control }
            return item
        case .glossoSpeak:
            // Play, pause and resume; the controller swaps the glyph as the narrator's state changes.
            let item = button(identifier, symbol: "play.fill",
                              label: loc("Czytaj na głos", "Read aloud"),
                              action: #selector(toggleReadAloud))
            if flag { speakItem = item }
            return item
        case .glossoSpeakStop:
            let item = button(identifier, symbol: "stop.fill",
                              label: loc("Zatrzymaj czytanie", "Stop reading"),
                              action: #selector(stopReadAloud))
            // Nothing to stop until reading starts; the controller enables it.
            item.isEnabled = false
            if flag { speakStopItem = item }
            return item
        case .glossoChat:
            let item = button(identifier, symbol: "bubble.left.and.text.bubble.right",
                              label: loc("Zapytaj artykuł", "Ask the article"),
                              action: #selector(toggleChat))
            if flag { chatItem = item }
            return item
        default:
            return nil
        }
    }

    /// The one place an item's glyph and wording change — the toggles swap both when their state flips.
    func set(_ item: NSToolbarItem?, symbol: String, label: String) {
        item?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        item?.label = label
        item?.paletteLabel = label
        item?.toolTip = label
    }

    private func button(
        _ identifier: NSToolbarItem.Identifier, symbol: String, label: String, action: Selector
    ) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: identifier)
        set(item, symbol: symbol, label: label)
        item.target = self
        item.action = action
        item.isBordered = true
        // The controller owns `isEnabled`. Left on, the toolbar's own validation re-enables any item whose target
        // answers its action — which this proxy does — and the refresh button would come back mid-translation.
        item.autovalidates = false
        return item
    }

    @objc private func refresh() {
        controller?.refreshCurrentArticle()
    }

    @objc private func modeChanged(_ sender: NSSegmentedControl) {
        controller?.setMode(ReaderMode(segmentIndex: sender.selectedSegment))
    }

    @objc private func togglePin() {
        controller?.togglePinCurrentArticle()
    }

    @objc private func toggleCinema() {
        controller?.toggleCinemaMode()
    }

    @objc private func toggleBrowse() {
        controller?.toggleBrowsePanel()
    }

    @objc private func toggleReadAloud() {
        controller?.toggleReadAloud()
    }

    @objc private func stopReadAloud() {
        controller?.stopReadAloud()
    }

    @objc private func toggleChat() {
        controller?.toggleChatPanel()
    }
}
