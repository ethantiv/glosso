import AppKit
import Foundation
import Testing
@testable import Glosso

@MainActor
@Suite("Reader toolbar")
struct ReaderToolbarTests {
    @Test("segment indexes map to the mode the page is told to show, both ways")
    func modeMapsToSegmentIndex() {
        #expect(ReaderMode(segmentIndex: 0) == .translated)
        #expect(ReaderMode(segmentIndex: 1) == .original)
        // Out of range can only come from a control that grew a segment; showing the translation is the safe read.
        #expect(ReaderMode(segmentIndex: 7) == .translated)
        #expect(ReaderMode.translated.jsValue == "translated")
        #expect(ReaderMode.original.jsValue == "original")
    }

    @Test("every default toolbar identifier builds an item, and every item is named for VoiceOver")
    func toolbarBuildsEveryDefaultItem() {
        let defaults = TestDefaults()
        let controller = ReaderController(llm: FakeLLMClient(), settings: SettingsStore(defaults: defaults))
        let proxy = ReaderToolbarProxy(controller: controller)
        let toolbar = NSToolbar(identifier: "test")

        for identifier in ReaderToolbarProxy.itemIdentifiers where !identifier.rawValue.hasPrefix("NSToolbar") {
            let item = proxy.toolbar(toolbar, itemForItemIdentifier: identifier, willBeInsertedIntoToolbar: false)
            #expect(item != nil, "no item for \(identifier.rawValue)")
            #expect(item?.label.isEmpty == false, "\(identifier.rawValue) has no accessibility label")
        }
    }

    @Test("with speech off the toolbar loses the read-aloud group and leaves no doubled space")
    func identifiersWithoutSpeech() {
        let all = ReaderToolbarProxy.itemIdentifiers
        let quiet = ReaderToolbarProxy.itemIdentifiers(speech: false)

        #expect(ReaderToolbarProxy.itemIdentifiers(speech: true) == all)
        #expect(quiet.count == all.count - 3)
        #expect(!quiet.contains(.glossoSpeak))
        #expect(!quiet.contains(.glossoSpeakStop))
        #expect(!zip(quiet, quiet.dropFirst()).contains { $0 == .space && $1 == .space })

        let controller = ReaderController(llm: FakeLLMClient(), settings: SettingsStore(defaults: TestDefaults()))
        let proxy = ReaderToolbarProxy(controller: controller)
        proxy.speechVisible = false
        #expect(proxy.toolbarDefaultItemIdentifiers(NSToolbar(identifier: "test")) == quiet)
    }

    @Test("switching speech off and on removes and restores the group in an open toolbar")
    func speechGroupFollowsTheSetting() {
        let controller = ReaderController(llm: FakeLLMClient(), settings: SettingsStore(defaults: TestDefaults()))
        let proxy = ReaderToolbarProxy(controller: controller)
        let toolbar = NSToolbar(identifier: "test-speech")
        toolbar.delegate = proxy
        // In a window, or the toolbar never builds its items.
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 760, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.toolbar = toolbar
        window.layoutIfNeeded()
        #expect(toolbar.items.map(\.itemIdentifier) == ReaderToolbarProxy.itemIdentifiers)

        proxy.setSpeechVisible(false, in: toolbar)
        proxy.setSpeechVisible(false, in: toolbar)
        #expect(toolbar.items.map(\.itemIdentifier) == ReaderToolbarProxy.itemIdentifiers(speech: false))

        proxy.setSpeechVisible(true, in: toolbar)
        #expect(toolbar.items.map(\.itemIdentifier) == ReaderToolbarProxy.itemIdentifiers)
    }
}
