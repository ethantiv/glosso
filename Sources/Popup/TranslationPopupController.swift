import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class TranslationPopupController: TranslationPopupPresenting {
    var onDismiss: (@MainActor () -> Void)?
    var onSelectFormality: (@MainActor (Formality) -> Void)?
    var onSelectAction: (@MainActor (Action) -> Void)?
    var onFetchAlternatives: (@MainActor (_ word: String, _ translation: String) async -> [String])?
    var onPickAlternative: (@MainActor (_ original: String, _ chosen: String, _ translation: String) -> Void)?
    var onFetchExplanation: (@MainActor (_ word: String, _ translation: String) async -> String)?
    var onFetchFixReason: (@MainActor (_ before: String, _ after: String, _ corrected: String) async -> String)?
    var onFetchToneNote: (@MainActor (_ previous: String, _ current: String, _ from: Formality, _ to: Formality) async -> String)?
    var onReplace: (@MainActor (_ translation: String) -> Void)?
    var onRetranslate: (@MainActor (_ source: String) -> Void)?
    var onSourceChange: (@MainActor () -> Void)?
    var onUndo: (@MainActor () -> Void)?
    var onToggleSpeech: (@MainActor (_ text: String) -> Void)?
    var speechEnabled: @MainActor () -> Bool = { true }

    private var panel: FloatingPanel?
    /// The alternatives dropdown lives in its own child window: inside the panel it straddled the card's bottom edge,
    /// where the panel's own AppKit shadow turned any blur of its own into a hard ring.
    private var dropdownPanel: FloatingPanel?
    private var dropdownIdealSize: CGSize?
    private var dropdownAnchor: CGRect?
    private let model = PopupModel()
    private var contentIdealSize: CGSize?
    private var eventTap: CFMachPort?
    private var tapRunLoopSource: CFRunLoopSource?
    private var escMonitor: Any?
    private var escLocalMonitor: Any?
    private var outsideClickMonitor: Any?
    private var ownWindowClickMonitor: Any?
    private var closeObserver: NSObjectProtocol?
    private var moveObserver: NSObjectProtocol?
    private var sizeApplyScheduled = false
    private var isApplyingFrame = false
    // Destination of the in-flight resize animation, nil when settled.
    private var frameTarget: CGRect?
    private var frameAnimSeq = 0
    private var resizeStartDelta: CGSize?
    private var anchorTopLeft: CGPoint = .zero
    private var anchorScreenFrame: CGRect = .zero

    private static let defaultSize = CGSize(width: 561, height: 160)

    func openTranslator(formality: Formality) {
        if let panel {
            panel.orderFrontRegardless()
            panel.makeKey()
            return
        }
        present(at: NSEvent.mouseLocation, formality: formality, manual: true)
    }

    func present(at screenPoint: CGPoint, formality: Formality) {
        present(at: screenPoint, formality: formality, manual: false)
    }

    private func present(at screenPoint: CGPoint, formality: Formality, manual: Bool) {
        tearDown()

        model.isManual = manual
        resetTranslationPane()
        if manual { model.phase = .idle }
        model.clearUndo()
        model.clearToneNote()
        model.capturedSource = ""
        model.sourceText = ""
        model.direction = .unknown
        model.formality = formality
        model.action = .translate
        model.sizeDelta = .zero
        resizeStartDelta = nil
        contentIdealSize = nil
        // A resize animation the previous panel was still running leaves its destination behind, and the first
        // `applyContentSize` here compares against it — an identical frame would then skip positioning the new panel.
        frameTarget = nil
        isApplyingFrame = false

        let panel = FloatingPanel(contentRect: CGRect(origin: .zero, size: Self.defaultSize))
        panel.title = manual ? loc("Tłumacz", "Translator") : loc("Tłumaczenie", "Translation")
        if manual {
            panel.level = .normal
            panel.isFloatingPanel = false
        }
        let hostView = NSHostingView(rootView: PopupView(
            model: model,
            close: { [weak self] in self?.dismiss() },
            selectFormality: { [weak self] formality in self?.onSelectFormality?(formality) },
            selectAction: { [weak self] action in self?.onSelectAction?(action) },
            fetchAlternatives: { [weak self] word, translation in
                await self?.onFetchAlternatives?(word, translation) ?? []
            },
            loadFixReason: { [weak self] in self?.loadFixReason() },
            fetchToneNote: { [weak self] previous, current, from, to in
                await self?.onFetchToneNote?(previous, current, from, to) ?? ""
            },
            replace: { [weak self] text in self?.onReplace?(text) },
            retranslate: { [weak self] source in self?.onRetranslate?(source) },
            sourceChanged: { [weak self] in self?.onSourceChange?() },
            toggleSpeech: { [weak self] in
                guard let self else { return }
                self.onToggleSpeech?(self.model.text)
            },
            speechEnabled: { [weak self] in self?.speechEnabled() ?? true },
            undo: { [weak self] in
                self?.model.undo()
                self?.onUndo?()
            },
            resizeBy: { [weak self, weak panel] translation, ended in
                guard let self, let panel, self.panel === panel else { return }
                self.handleResizeDrag(translation: translation, ended: ended)
            },
            reportSize: { [weak self, weak panel] size in
                guard let self, let panel, self.panel === panel else { return }
                self.contentIdealSize = size
                self.scheduleApplyContentSize()
            },
            reportDropdownAnchor: { [weak self, weak panel] rect in
                guard let self, let panel, self.panel === panel else { return }
                self.updateDropdown(anchor: rect)
            }
        ))
        hostView.sizingOptions = []
        self.panel = panel
        panel.contentView = hostView

        hostView.layoutSubtreeIfNeeded()
        let size = contentIdealSize ?? Self.defaultSize

        let frame = screen(containing: screenPoint).visibleFrame
        let panelTopLeft = PanelPositioning.topLeft(
            forMouse: screenPoint,
            panelSize: size,
            screenFrame: frame
        )
        let margin = PopupView.shadowMargin
        anchorTopLeft = CGPoint(
            x: (panelTopLeft.x - margin).rounded(),
            y: (panelTopLeft.y + margin).rounded()
        )
        if manual {
            anchorTopLeft = CGPoint(x: (frame.midX - size.width / 2).rounded(),
                                    y: (frame.midY + size.height / 2).rounded())
        }
        anchorScreenFrame = frame
        contentIdealSize = size
        applyContentSize()
        panel.orderFrontRegardless()
        // Key on open, not only after the first click: the panel's controls and its editable source field are useless
        // without keyboard, and forcing `appearsActive` made an unfocused panel look focused. `orderFrontRegardless`
        // stays because a background agent's plain `orderFront` can be refused; `.nonactivatingPanel` is what keeps the
        // app itself from activating, so the frontmost app stays frontmost and keeps its selection.
        panel.makeKey()

        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: nil
        ) { [weak self, weak panel] _ in
            MainActor.assumeIsolated {
                guard let self, let panel, self.panel === panel,
                      !self.isApplyingFrame else { return }
                self.anchorTopLeft = CGPoint(
                    x: panel.frame.minX.rounded(),
                    y: panel.frame.maxY.rounded()
                )
                self.anchorScreenFrame = panel.screen?.visibleFrame ?? self.anchorScreenFrame
            }
        }

        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: panel, queue: .main
        ) { [weak self, weak panel] _ in
            MainActor.assumeIsolated {
                guard let self, let panel, self.panel === panel else { return }
                self.releaseResources()
                self.panel = nil
                self.onDismiss?()
            }
        }

        installMonitors()
    }

    func update(direction: TranslationDirection, sourceText: String, action: Action) {
        model.direction = direction
        model.sourceText = sourceText
        model.capturedSource = sourceText
        // The undo snapshot belongs to the result of one action; restoring it under another would put a translation
        // in the correction pane (or vice versa) and drop the wrong action's cache.
        if model.action != action { model.clearUndo() }
        model.action = action
        panel?.title = action == .translate
            ? "\(loc("Tłumaczenie", "Translation")) · \(direction.label)"
            : action.displayName
    }

    func append(token: String) {
        if model.phase == .capturing { model.phase = .streaming }
        model.text += token
    }

    func showError(_ message: String) {
        model.phase = .error
        model.errorMessage = message
    }

    func setSpeech(_ state: SpeechPlaybackState) {
        model.speech = state
    }

    func finish(truncated: Bool) {
        model.truncated = truncated
        model.phase = .done
    }

    func restartTranslation() {
        resetTranslationPane()
    }

    func resetToIdle() {
        resetTranslationPane()
        model.clearUndo()
        model.clearToneNote()
        model.direction = .unknown
        model.phase = .idle
    }

    private func resetTranslationPane() {
        model.altsRequestToken &+= 1
        model.explanationRequestToken &+= 1
        model.toneNoteRequestToken &+= 1
        model.closeDropdown()
        model.altsCache.removeAll()
        model.explanationCache.removeAll()
        model.fixReasonCache.removeAll()
        model.text = ""
        model.errorMessage = nil
        model.truncated = false
        model.diffHidden = false
        model.speech = .idle
        model.phase = .capturing
    }

    // MARK: Dropdown window

    private func updateDropdown(anchor: CGRect?) {
        guard let panel, let anchor else { return closeDropdownPanel() }
        dropdownAnchor = anchor
        let child = dropdownPanel ?? makeDropdownPanel(parent: panel)
        placeDropdown(child, parent: panel)
    }

    private func makeDropdownPanel(parent: FloatingPanel) -> FloatingPanel {
        let child = FloatingPanel(contentRect: CGRect(origin: .zero, size: CGSize(width: AlternativesDropdown.width, height: 1)))
        if model.isManual { child.level = .normal }
        let host = NSHostingView(rootView: dropdownRoot())
        host.sizingOptions = []
        child.contentView = host
        host.layoutSubtreeIfNeeded()
        // A child window rides along when the parent moves and closes with it, so nothing here has to watch didMove.
        parent.addChildWindow(child, ordered: .above)
        dropdownPanel = child
        return child
    }

    private func dropdownRoot() -> some View {
        AlternativesDropdown(
            model: model,
            onPick: { [weak self] chosen in
                guard let self, model.dropdownVisible else { return }
                let original = self.model.selectedWord
                self.model.snapshotForUndo()
                self.onPickAlternative?(original, chosen, self.model.text)
            },
            onExplain: { [weak self] in
                guard let self, let id = model.selectedWordID else { return }
                if self.model.selectedFixChange != nil {
                    self.model.showFixReason()
                    self.loadFixReason()
                } else {
                    self.explain(wordID: id)
                }
            },
            onBack: { [weak self] in self?.model.closeExplanation() }
        )
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] size in
            guard let self else { return }
            self.dropdownIdealSize = size
            if let child = self.dropdownPanel, let panel = self.panel { self.placeDropdown(child, parent: panel) }
        }
    }

    private func explain(wordID: Int) {
        let word = model.selectedWord
        let translation = model.text
        model.openExplanation()
        if let cached = model.explanationCache[wordID] {
            model.explanationText = cached
            model.explanationLoading = false
            return
        }
        let token = model.explanationRequestToken
        Task { @MainActor in
            let explanation = await self.onFetchExplanation?(word, translation) ?? ""
            guard self.model.explanationRequestToken == token,
                  self.model.dropdownVisible, self.model.showingExplanation else { return }
            self.model.explanationText = explanation
            self.model.explanationLoading = false
            if !explanation.isEmpty { self.model.explanationCache[wordID] = explanation }
        }
    }

    /// Fills the open reason view for `model.selectedFixChange`, from the cache when the same correction was asked before.
    private func loadFixReason() {
        guard let id = model.selectedWordID, let change = model.selectedFixChange else { return }
        if let cached = model.fixReasonCache[id] {
            model.explanationText = cached
            model.explanationLoading = false
            return
        }
        let token = model.explanationRequestToken
        let corrected = model.text
        Task { @MainActor in
            let reason = await self.onFetchFixReason?(change.before, change.after, corrected) ?? ""
            // Cached even when the user stepped back meanwhile — reopening must not spend a second (metered) call —
            // but only while the result it explains is still the one on screen.
            if !reason.isEmpty, self.model.text == corrected { self.model.fixReasonCache[id] = reason }
            guard self.model.explanationRequestToken == token,
                  self.model.dropdownVisible, self.model.fixReasonMode else { return }
            self.model.explanationText = reason
            self.model.explanationLoading = false
        }
    }

    /// The anchor arrives in SwiftUI's coordinate space — origin at the hosting view's top-left, y growing downward —
    /// so screen y is the panel's top edge minus it.
    private func placeDropdown(_ child: FloatingPanel, parent: FloatingPanel) {
        guard let anchor = dropdownAnchor else { return }
        let size = dropdownIdealSize ?? child.frame.size
        guard size.width > 0, size.height > 0 else { return }
        let desired = CGPoint(
            x: parent.frame.minX + anchor.minX,
            y: parent.frame.maxY - anchor.maxY - Self.dropdownGap
        )
        // The parent's screen, never the child's: a freshly made dropdown still sits at (0,0), so `child.screen` names
        // whichever display owns that corner and would clamp the popover onto it, away from the panel.
        let screenFrame = parent.screen?.visibleFrame ?? anchorScreenFrame
        let topLeft = PanelPositioning.clampedTopLeft(desired, panelSize: size, screenFrame: screenFrame)
        let target = CGRect(x: topLeft.x, y: topLeft.y - size.height, width: size.width, height: size.height)
        guard target != child.frame else { return }
        child.setFrame(target, display: true)
        child.invalidateShadow()
        child.orderFront(nil)
    }

    private func closeDropdownPanel() {
        guard let child = dropdownPanel else { return }
        panel?.removeChildWindow(child)
        child.orderOut(nil)
        child.close()
        dropdownPanel = nil
        dropdownIdealSize = nil
        dropdownAnchor = nil
    }

    private static let dropdownGap: CGFloat = 4

    private func scheduleApplyContentSize() {
        guard !sizeApplyScheduled else { return }
        sizeApplyScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.sizeApplyScheduled = false
            self.applyContentSize()
        }
    }

    private func applyContentSize() {
        guard let panel, var size = contentIdealSize else { return }
        guard size.width > 0, size.height > 0 else { return }
        size = CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
        let margin = PopupView.shadowMargin
        // anchorScreenFrame first: before `orderFrontRegardless` the panel's frame still sits at (0,0), where
        // `panel.screen` answers with the primary display and the clamp would drag the popup off the cursor's screen.
        // The didMove observer keeps anchorScreenFrame current once the user drags the panel elsewhere.
        let screenFrame = (anchorScreenFrame != .zero ? anchorScreenFrame : (panel.screen?.visibleFrame ?? .zero))
            .insetBy(dx: -margin, dy: -margin)
        guard screenFrame.width > 0 else { return }
        let topLeft = PanelPositioning.clampedTopLeft(
            anchorTopLeft, panelSize: size, screenFrame: screenFrame
        )
        let target = CGRect(
            x: topLeft.x, y: topLeft.y - size.height, width: size.width, height: size.height
        )
        // Compare against the in-flight destination, not the frame mid-animation, or every runloop turn restarts it.
        guard target != (frameTarget ?? panel.frame) else { return }
        // Not while the grip is being dragged (the window would lag the mouse), not before the panel is on screen,
        // and not under reduce motion.
        let animate = panel.isVisible && resizeStartDelta == nil
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard animate else {
            frameTarget = nil
            isApplyingFrame = true
            panel.setFrame(target, display: true)
            isApplyingFrame = false
            // AppKit caches a non-opaque window's shadow and won't recompute it when the frame changes; without this
            // the shadow keeps the silhouette it had before the dropdown grew the window.
            panel.invalidateShadow()
            return
        }
        // `isApplyingFrame` has to outlive the animation: the didMove observer fires per animation step and would
        // otherwise re-anchor the panel from a frame it is still travelling through. Same guard shape as the reader's
        // chat resize — only the newest animation clears the flag.
        frameAnimSeq += 1
        let seq = frameAnimSeq
        frameTarget = target
        isApplyingFrame = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(target, display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.frameAnimSeq == seq else { return }
                self.frameTarget = nil
                self.isApplyingFrame = false
                // Once, at the end — recomputing the shadow mask per animation step costs a full-window pass a frame.
                panel.invalidateShadow()
            }
        })
    }

    private func handleResizeDrag(translation: CGSize, ended: Bool) {
        let startDelta = resizeStartDelta ?? model.sizeDelta
        resizeStartDelta = ended ? nil : startDelta
        let newDelta = PanelResize.delta(startDelta: startDelta, translation: translation)
        if newDelta != model.sizeDelta { model.sizeDelta = newDelta }
    }

    func dismiss() {
        guard let panel else { return }
        releaseResources()
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
        onDismiss?()
    }

    private func tearDown() {
        guard let panel else { return }
        releaseResources()
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
    }

    private func releaseResources() {
        closeDropdownPanel()
        removeMonitors()
        for observer in [closeObserver, moveObserver].compactMap({ $0 }) {
            NotificationCenter.default.removeObserver(observer)
        }
        closeObserver = nil
        moveObserver = nil
        contentIdealSize = nil
    }

    private func installMonitors() {
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.dropdownVisible else { return }
                self.model.closeDropdown()
            }
        }
        // A global monitor never sees clicks landing in our own windows (Settings, the reader) — those need
        // a local sibling, filtered so a click inside the panel or the dropdown keeps the dropdown open.
        ownWindowClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            // The event is returned outside assumeIsolated: its result type must be Sendable, and NSEvent isn't.
            MainActor.assumeIsolated {
                guard let self, self.model.dropdownVisible,
                      event.window !== self.panel, event.window !== self.dropdownPanel else { return }
                self.model.closeDropdown()
            }
            return event
        }

        if model.isManual {
            installLocalEscMonitor()
            return
        }

        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: translationPopupEscTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )
        guard let tap else {
            installFallbackMonitor()
            return
        }
        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        tapRunLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    fileprivate func reenableTap() {
        if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
    }

    fileprivate func handleTapKeyDown(keyCode: UInt16, modifiersRawValue: UInt) -> Bool {
        if let keyWindow = NSApp.keyWindow, keyWindow !== panel, keyWindow !== dropdownPanel { return false }
        switch EscKeyHandling.action(
            keyCode: keyCode,
            modifiers: NSEvent.ModifierFlags(rawValue: modifiersRawValue),
            dropdownVisible: model.dropdownVisible,
            explanationVisible: model.showingExplanation,
            fixReasonMode: model.escClosesFixReason
        ) {
        case .passThrough:
            return false
        case .closeExplanation:
            model.closeExplanation()
            return true
        case .closeDropdown:
            model.closeDropdown()
            return true
        case .dismiss:
            DispatchQueue.main.async { [weak self] in self?.dismiss() }
            return true
        }
    }

    private func installFallbackMonitor() {
        escMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                _ = self.handleFallbackKeyDown(event)
            }
        }
        // The panel takes key on open and a global monitor never sees the app's own events, so without a local
        // sibling Esc would be dead exactly when the tap is unavailable (secure keyboard entry).
        installLocalEscMonitor()
    }

    private func installLocalEscMonitor() {
        escLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = MainActor.assumeIsolated { self?.handleFallbackKeyDown(event) ?? false }
            return handled ? nil : event
        }
    }

    /// Shared by both fallback monitors; true when the key was consumed.
    private func handleFallbackKeyDown(_ event: NSEvent) -> Bool {
        if model.isManual && panel?.isKeyWindow != true && dropdownPanel?.isKeyWindow != true { return false }
        if let keyWindow = NSApp.keyWindow, keyWindow !== panel, keyWindow !== dropdownPanel { return false }
        switch EscKeyHandling.action(
            keyCode: event.keyCode,
            modifiers: event.modifierFlags,
            dropdownVisible: model.dropdownVisible,
            explanationVisible: model.showingExplanation,
            fixReasonMode: model.escClosesFixReason
        ) {
        case .passThrough: return false
        case .closeExplanation: model.closeExplanation(); return true
        case .closeDropdown: model.closeDropdown(); return true
        case .dismiss: dismiss(); return true
        }
    }

    private func removeMonitors() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
            self.eventTap = nil
        }
        if let tapRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tapRunLoopSource, .commonModes)
            self.tapRunLoopSource = nil
        }
        for monitor in [escMonitor, escLocalMonitor, outsideClickMonitor, ownWindowClickMonitor].compactMap({ $0 }) {
            NSEvent.removeMonitor(monitor)
        }
        escMonitor = nil
        escLocalMonitor = nil
        outsideClickMonitor = nil
        ownWindowClickMonitor = nil
    }

    private func screen(containing point: CGPoint) -> NSScreen {
        // NSMouseInRect, not contains(_:): the cursor can rest exactly on a frame's max edge, which
        // `contains` excludes — the mouse-location variant treats the top edge as inside.
        for screen in NSScreen.screens where NSMouseInRect(point, screen.frame, false) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first ?? NSScreen()
    }
}

private func translationPopupEscTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let controller = Unmanaged<TranslationPopupController>.fromOpaque(refcon).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { controller.reenableTap() }
        return Unmanaged.passUnretained(event)
    }
    guard UInt16(event.getIntegerValueField(.keyboardEventKeycode)) == EscKeyHandling.escKeyCode,
          let nsEvent = NSEvent(cgEvent: event)
    else { return Unmanaged.passUnretained(event) }
    let keyCode = nsEvent.keyCode
    let modifiersRawValue = nsEvent.modifierFlags.rawValue
    let swallow = MainActor.assumeIsolated {
        controller.handleTapKeyDown(keyCode: keyCode, modifiersRawValue: modifiersRawValue)
    }
    return swallow ? nil : Unmanaged.passUnretained(event)
}
