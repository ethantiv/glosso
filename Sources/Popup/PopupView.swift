import AppKit
import SwiftUI

struct PopupView: View {
    @Bindable var model: PopupModel
    let close: () -> Void
    let selectFormality: (Formality) -> Void
    let selectAction: (Action) -> Void
    let fetchAlternatives: (_ word: String, _ translation: String) async -> [String]
    /// Loads the reason for `model.selectedFixChange`; the dropdown's header row triggers it too, so it lives in the controller.
    let loadFixReason: () -> Void
    let fetchToneNote: (_ previous: String, _ current: String, _ from: Formality, _ to: Formality) async -> String
    let replace: (String) -> Void
    let retranslate: (_ source: String) -> Void
    var sourceChanged: () -> Void = {}
    var toggleSpeech: () -> Void = {}
    /// Called in `body`, so Observation tracks the settings store behind it.
    var speechEnabled: () -> Bool = { true }
    let undo: () -> Void
    let resizeBy: (_ translation: CGSize, _ ended: Bool) -> Void
    let reportSize: (CGSize) -> Void
    /// The clicked word's rect in window coordinates, or nil when no dropdown should be showing.
    let reportDropdownAnchor: (CGRect?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var sourceFocused: Bool
    @State private var copied = false
    @State private var appeared = false
    @State private var hoverWordID: Int?
    @State private var hoverGrip = false

    private static let sourceWidth: CGFloat = 268
    private static let translationWidth: CGFloat = 300
    private static let maxPaneHeight: CGFloat = 400
    // The scroller sits at the ScrollView's trailing edge, so the content — not the ScrollView — has to step aside.
    private static let scrollerInset: CGFloat = 14
    // The pane's own padding would park the scroller 15pt inboard; it reaches past it to sit this close to the edge.
    private static let scrollerEdgeGap: CGFloat = 6
    private static let scrollerOverhang: CGFloat = scrollerEdgeGap - PopupTheme.padPane

    static let shadowMargin: CGFloat = 14

    private var paneWidthDelta: CGFloat { (model.sizeDelta.width / 2).rounded(.down) }
    private var paneMaxHeight: CGFloat { Self.maxPaneHeight + model.sizeDelta.height }

    private var resultLabel: String {
        switch model.action {
        case .translate: loc("Tłumaczenie", "Translation")
        case .fixGrammar: loc("Poprawka", "Correction")
        }
    }

    private var canCopy: Bool { model.phase == .done && !model.text.isEmpty }
    private var canReplace: Bool { canCopy && !model.truncated && !model.isManual }
    private var canUndo: Bool {
        model.canUndo && (model.phase == .done || model.phase == .error)
    }
    private var canRetranslate: Bool {
        model.canSubmit
    }
    private var showLiveDot: Bool { model.phase == .capturing || model.phase == .streaming }

    var body: some View {
        panelBox
            .overlay(alignment: .bottomTrailing) { resizeGrip }
            .backgroundPreferenceValue(WordAnchorKey.self) { anchors in
                anchorReporter(anchors: anchors)
            }
            .padding(Self.shadowMargin)
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { size in
                reportSize(size)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // The panel takes key on open, but the *app* never activates, and the active appearance follows the app.
            // Without this every control here draws in the window-inactive appearance: gray labels and a selected verb
            // indistinguishable from the rest.
            .environment(\.appearsActive, true)
            .scaleEffect(appeared ? 1 : 0.965)
            .opacity(appeared ? 1 : 0)
            // Replaced content reshuffles segment ids and delivers no onHover(false) for removed views —
            // without the reset a stale id paints a phantom highlight on an unrelated chunk.
            .onChange(of: model.text) { hoverWordID = nil }
            .onAppear {
                if model.isManual { sourceFocused = true }
                if reduceMotion {
                    appeared = true
                } else {
                    withAnimation(.snappy(duration: 0.2)) { appeared = true }
                }
            }
    }

    private var panelBox: some View {
        VStack(spacing: 0) {
            header
            if model.toneNoteVisible { toneNoteRow.transition(.opacity) }
            HStack(alignment: .top, spacing: 0) {
                sourcePane
                Divider()
                translationPane
            }
            if model.phase == .done && model.truncated {
                truncatedFooter.transition(.opacity)
            }
        }
        // An opaque window surface carrying glass controls, the way a Notes window does it — the material belongs to the
        // things floating over the page, never behind its text. The hairline stays even though the window now casts its
        // own shadow: over a white app the shadow alone leaves the top edge without a contour.
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: PopupTheme.rWindow))
        .overlay(
            RoundedRectangle(cornerRadius: PopupTheme.rWindow)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
        )
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents()
    }

    // MARK: Resize grip

    private var resizeGrip: some View {
        ResizeGripArea(resizeBy: resizeBy)
            .frame(width: 22, height: 22)
            .overlay(
                Path { path in
                    path.move(to: CGPoint(x: 11, y: 3))
                    path.addLine(to: CGPoint(x: 3, y: 11))
                    path.move(to: CGPoint(x: 11, y: 7))
                    path.addLine(to: CGPoint(x: 7, y: 11))
                }
                .stroke(
                    hoverGrip ? HierarchicalShapeStyle.secondary : .tertiary,
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                )
                .frame(width: 14, height: 14)
                .allowsHitTesting(false)
            )
            .onHover { hoverGrip = $0 }
            .accessibilityLabel(loc("Zmień rozmiar okna", "Resize window"))
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 4) {
            verbPicker
            if model.action == .translate {
                tonePicker
                    .padding(.leading, 4)
                languagePair
                    .padding(.leading, 4)
            }
            Spacer(minLength: 0)
            headerButtons
        }
        .padding(.horizontal, PopupTheme.padWindow)
        .padding(.vertical, PopupTheme.padWindow)
    }

    /// One glass capsule with a filled segment marking the choice — the shape the reader's toolbar gets for free from
    /// `NSSegmentedControl`. Rebuilt here because a borderless non-activating panel can't carry a toolbar, and a plain
    /// segmented control on an opaque card renders as a flat gray track with no depth at all.
    private func glassSegments<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 2) { content() }
            .padding(3)
            .glassEffect(.regular, in: .capsule)
            // Same hairline the card draws, for the same reason: glass over an opaque white surface has almost no edge
            // of its own, so without it the capsule dissolves into the panel.
            .overlay(Capsule().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
    }

    private func segment(_ label: some View, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label
                .font(PopupTheme.fontControl)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                // The marker rides on the label, not on the button style: inside one glass shape a per-button style
                // has no appearance of its own to carry it.
                .background { if selected { Capsule().fill(.selection) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The case order is load-bearing — it drives the background prefetch too.
    private var verbPicker: some View {
        glassSegments {
            ForEach(Action.allCases, id: \.self) { action in
                segment(Label(action.displayName, systemImage: action.systemImage),
                        selected: action == model.action) { verbSelection.wrappedValue = action }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(loc("Co zrobić z tekstem", "What to do with the text"))
    }

    private var verbSelection: Binding<Action> {
        Binding {
            model.action
        } set: { action in
            guard model.action != action else { return }
            model.action = action
            model.clearUndo()
            model.clearToneNote()
            selectAction(action)
        }
    }

    @ViewBuilder
    private var languagePair: some View {
        switch model.direction {
        case .fromPrimary(let primary, let second):
            HStack(spacing: 7) {
                pill(primary.code, accent: false)
                directionArrow(reversed: false)
                pill(second.code, accent: true)
            }
        case .toPrimary(let primary, let second):
            HStack(spacing: 7) {
                pill(primary.code, accent: true)
                directionArrow(reversed: true)
                pill(second.code, accent: false)
            }
        case .unknown:
            EmptyView()
        }
    }

    private var tonePicker: some View {
        Menu {
            Picker(loc("Ton wypowiedzi", "Tone"), selection: toneSelection) {
                ForEach(Formality.allCases, id: \.self) { formality in
                    Text(formality.displayName).tag(formality)
                }
            }
            .pickerStyle(.inline)
            if model.phase == .done && model.toneChange != nil {
                Divider()
                toneNoteButton
            }
        } label: {
            Text(model.formality.displayName)
                .font(PopupTheme.fontControl)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
        .overlay(Capsule().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
        .help(loc("Ton wypowiedzi", "Tone"))
        .accessibilityLabel(loc("Ton wypowiedzi", "Tone"))
        .accessibilityValue(model.formality.displayName)
    }

    private var toneSelection: Binding<Formality> {
        Binding {
            model.formality
        } set: { next in
            guard model.formality != next else { return }
            model.noteToneChange(from: model.formality, to: next)
            model.formality = next
            model.clearUndo()
            selectFormality(next)
        }
    }

    private var toneNoteButton: some View {
        Button(loc("Co się zmieniło?", "What changed?"), systemImage: "arrow.left.arrow.right", action: toggleToneNote)
            .help(loc("Pokaż, co zmieniła zmiana tonu wypowiedzi.", "Show what the tone change did."))
            .accessibilityAddTraits(model.toneNoteVisible ? .isSelected : [])
    }

    private var toneNoteRow: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "info.circle")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
            if model.toneNoteLoading {
                ProgressView().controlSize(.small)
                Text(loc("Analizuję zmianę tonu…", "Analyzing the tone change…"))
                    .font(PopupTheme.fontControl)
                    .foregroundStyle(.secondary)
            } else {
                Text(model.toneNoteText.isEmpty ? loc("Nie udało się pobrać wyjaśnienia.", "Couldn't fetch the explanation.") : model.toneNoteText)
                    .font(PopupTheme.fontControl)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .frame(width: Self.sourceWidth + Self.translationWidth + 2 * paneWidthDelta, alignment: .leading)
        .padding(.bottom, PopupTheme.padWindow)
    }

    private func toggleToneNote() {
        guard let change = model.toneChange else { return }
        if model.toneNoteVisible {
            model.toneNoteVisible = false
            return
        }
        model.toneNoteVisible = true
        // Already fetched for this tone change — show it again for free.
        guard model.toneNoteText.isEmpty else { return }
        guard change.previous != model.text else {
            model.toneNoteText = loc("Tłumaczenie nie zmieniło się po zmianie tonu.", "The translation didn't change with the tone.")
            return
        }
        model.toneNoteLoading = true
        model.toneNoteRequestToken &+= 1
        let token = model.toneNoteRequestToken
        let current = model.text
        Task { @MainActor in
            let note = await fetchToneNote(change.previous, current, change.from, change.to)
            // A fresh capture or another tone cycle may have moved on while the model ran.
            guard model.toneNoteRequestToken == token, model.toneNoteVisible else { return }
            model.toneNoteText = note
            model.toneNoteLoading = false
        }
    }

    /// The direction is a readout, not a control — it says which way the model translated, and nothing here is clickable.
    private func pill(_ code: String, accent: Bool) -> some View {
        Text(code)
            .font(PopupTheme.fontControl)
            .tracking(0.2)
            .foregroundStyle(accent ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
    }

    private func directionArrow(reversed: Bool) -> some View {
        Image(systemName: "arrow.right")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .scaleEffect(x: reversed ? -1 : 1, anchor: .center)
    }

    /// Separate circles with room between them, the way the reader's toolbar items sit — HIG asks for enough space
    /// around a button to tell it apart from its neighbours, and for a hit region a merged capsule can't offer.
    private var headerButtons: some View {
        // `Button(title:systemImage:)` + `.labelStyle(.iconOnly)` is the documented shape for an icon-only button: the
        // title never draws but still names the control for VoiceOver, so no separate `.accessibilityLabel` is needed.
        HStack(spacing: 8) {
            if canReplace {
                Button(loc("Zastąp zaznaczenie tłumaczeniem", "Replace the selection with the translation"),
                       systemImage: "text.insert") { replace(model.text) }
                    .help(loc("Zastąp zaznaczenie tłumaczeniem", "Replace the selection with the translation"))
            }
            if canCopy {
                Button(loc("Kopiuj tłumaczenie", "Copy the translation"),
                       systemImage: copied ? "checkmark" : "doc.on.doc", action: copy)
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(copied ? AnyShapeStyle(Color.green) : AnyShapeStyle(.primary))
                    .help(loc("Kopiuj tłumaczenie", "Copy the translation"))
            }
            if canUndo {
                Button(loc("Przywróć poprzednie tłumaczenie", "Restore the previous translation"),
                       systemImage: "arrow.uturn.backward", action: undo)
                    .help(loc("Przywróć poprzednie tłumaczenie", "Restore the previous translation"))
            }
            Button(loc("Zamknij", "Close"), systemImage: "xmark", action: close)
                .help(loc("Zamknij", "Close"))
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
    }

    private func copy() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(model.text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            copied = false
        }
    }

    // MARK: Source pane

    private var sourcePane: some View {
        VStack(alignment: .leading, spacing: 8) {
            paneHeader(loc("Oryginał", "Original")) { retranslateButton }
            if model.isManual || !model.sourceText.isEmpty {
                ScrollView {
                    TextField(loc("Wpisz lub wklej tekst…", "Type or paste text…"), text: sourceBinding, axis: .vertical)
                        .focused($sourceFocused)
                        .lineLimit(model.isManual ? 8... : 1...)
                        .accessibilityLabel(loc("Oryginał", "Original"))
                        .textFieldStyle(.plain)
                        .font(PopupTheme.fontLead)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, Self.scrollerInset)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onKeyPress(.return, phases: .down) { press in
                            guard press.modifiers.contains(.command), canRetranslate else {
                                return .ignored
                            }
                            runRetranslate()
                            return .handled
                        }
                }
                .frame(minHeight: model.isManual ? 180 : nil, maxHeight: paneMaxHeight)
                .scrollBounceBehavior(.basedOnSize)
                .scrollEdgeEffectStyle(.soft, for: .all)
                .padding(.trailing, Self.scrollerOverhang)
            } else if model.phase == .capturing {
                SkeletonView()
            }
        }
        .padding(.horizontal, PopupTheme.padPane)
        .padding(.bottom, PopupTheme.padPane)
        .padding(.top, PopupTheme.padPaneTop)
        .frame(width: Self.sourceWidth + paneWidthDelta, alignment: .leading)
    }

    /// Matching header heights keep the source and result labels aligned, including the manual submit capsule.
    private func paneHeader(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 6) {
            label(title)
            Spacer(minLength: 0)
        }
        .frame(minHeight: model.isManual ? 28 : nil)
        .overlay(alignment: .trailing) { trailing() }
    }

    private var sourceBinding: Binding<String> {
        Binding { model.sourceText } set: { text in
            model.sourceText = text
            if model.isManual { sourceChanged() }
        }
    }

    @ViewBuilder
    private var retranslateButton: some View {
        if model.isManual {
            Button(action: runRetranslate) {
                Label(model.action.displayName, systemImage: "arrow.right")
                    .font(PopupTheme.fontControl)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
            }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .disabled(!canRetranslate)
                .help(loc("Uruchom (⌘↩)", "Run (⌘↩)"))
        } else {
            Button(loc("Uruchom ponownie na poprawionym tekście", "Run again on the edited text"),
                   systemImage: "arrow.trianglehead.clockwise", action: runRetranslate)
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
                .disabled(!canRetranslate)
                .opacity(canRetranslate ? 1 : 0)
                .help(loc("Uruchom ponownie na poprawionym tekście (⌘↩)", "Run again on the edited text (⌘↩)"))
        }
    }

    private func runRetranslate() {
        guard canRetranslate else { return }
        model.closeDropdown()
        model.clearUndo()
        model.clearToneNote()
        retranslate(model.sourceText)
    }

    // MARK: Translation pane

    private var translationPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            paneHeader(resultLabel) {
                if showLiveDot {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(loc("Trwa tłumaczenie", "Translating"))
                } else if canCopy, speechEnabled() {
                    speechButton
                }
            }
            content
        }
        .padding(.horizontal, PopupTheme.padPane)
        .padding(.bottom, PopupTheme.padPane)
        .padding(.top, PopupTheme.padPaneTop)
        .frame(width: Self.translationWidth + paneWidthDelta, alignment: .leading)
    }

    /// In the result pane's header rather than the toolbar: it acts on the result, and the toolbar is at its width budget.
    @ViewBuilder
    private var speechButton: some View {
        switch model.speech {
        case .preparing(let progress):
            Group {
                if let progress {
                    ProgressView(value: progress).progressViewStyle(.circular)
                } else {
                    ProgressView()
                }
            }
            .controlSize(.small)
            .contentShape(Rectangle())
            .onTapGesture(perform: toggleSpeech)
            .help(loc("Przygotowuję mowę… Kliknij, aby przerwać.", "Preparing speech… Click to cancel."))
            .accessibilityLabel(loc("Przygotowuję mowę", "Preparing speech"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, toggleSpeech)
        case .idle:
            speechToggle(loc("Czytaj na głos", "Read aloud"), systemImage: "speaker.wave.2")
        case .playing, .paused:
            speechToggle(loc("Zatrzymaj czytanie", "Stop reading"), systemImage: "stop.fill")
        }
    }

    private func speechToggle(_ title: String, systemImage: String) -> some View {
        Button(title, systemImage: systemImage, action: toggleSpeech)
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.small)
            .help(title)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            Text(loc("Wynik pojawi się tutaj.", "Your result will appear here."))
                .font(PopupTheme.fontLead)
                .foregroundStyle(.secondary)
        case .capturing, .streaming:
            SkeletonView()
        case .error:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                Text(model.errorMessage ?? "Translation failed")
                    .font(PopupTheme.fontLead)
                    .foregroundStyle(.primary)
            }
        case .done:
            ScrollView {
                Group {
                    if model.action == .translate {
                        wordFlow
                    } else {
                        if model.splitFixView { fixSplitContent } else { grammarDiffFlow }
                    }
                }
                .padding(.trailing, Self.scrollerInset)
            }
            .frame(maxHeight: paneMaxHeight)
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .padding(.trailing, Self.scrollerOverhang)
        }
    }

    private var wordFlow: some View {
        FlowLayout(lineSpacing: 5) {
            ForEach(FlowComposer.runs(model.segments)) { run in
                switch run {
                case .chunk(_, let leading, let word, let trailing):
                    wordChunk(leading: leading, word: word, trailing: trailing)
                case .gap(_, let text, let isWhitespace):
                    gapView(text, isWhitespace: isWhitespace)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func wordChunk(leading: String, word: TextSegment, trailing: String) -> some View {
        HStack(spacing: 0) {
            if !leading.isEmpty { punctuation(leading) }
            wordView(word)
            if !trailing.isEmpty { punctuation(trailing) }
        }
        .layoutValue(key: FlowItemKindKey.self, value: .word)
    }

    /// A newline-bearing gap becomes a layout line break — collapsing it to " " glued paragraphs into one flow,
    /// so what the pane showed disagreed with what Copy pasted.
    private func gapView(_ text: String, isWhitespace: Bool) -> some View {
        let breaks = isWhitespace ? text.count(where: \.isNewline) : 0
        return Text(isWhitespace ? " " : text)
            .font(PopupTheme.fontLead)
            .foregroundStyle(.primary)
            .layoutValue(key: FlowItemKindKey.self,
                         value: breaks > 0 ? .lineBreak(blank: breaks > 1) : (isWhitespace ? .space : .other))
    }

    private func punctuation(_ text: String) -> some View {
        Text(text)
            .font(PopupTheme.fontLead)
            .foregroundStyle(.primary)
    }

    private func wordView(_ segment: TextSegment) -> some View {
        let selected = model.dropdownVisible && model.selectedWordID == segment.id
        // The highlight is inset outward instead of padding the text: horizontal padding here widened every word and
        // showed up as a double space between words and a gap before punctuation.
        return Text(segment.text)
            .font(PopupTheme.fontLead)
            .foregroundStyle(.primary)
            .background {
                RoundedRectangle(cornerRadius: 4)
                    .fill(selected ? AnyShapeStyle(.selection)
                          : (hoverWordID == segment.id ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
                    .padding(.horizontal, -2)
            }
            .contentShape(Rectangle())
            .layoutValue(key: FlowItemKindKey.self, value: .word)
            .anchorPreference(key: WordAnchorKey.self, value: .bounds) { [segment.id: $0] }
            .onHover { hovering in
                if hovering { hoverWordID = segment.id }
                else if hoverWordID == segment.id { hoverWordID = nil }
            }
            .onTapGesture { onTapWord(segment) }
    }

    private func onTapWord(_ segment: TextSegment) {
        model.openDropdown(for: segment.id, word: segment.text)
        loadAlternatives(id: segment.id, word: segment.text)
    }

    /// Alternatives in a translation, synonyms in a correction — the coordinator picks the prompt by action.
    private func loadAlternatives(id: Int, word: String) {
        if let cached = model.altsCache[id] {
            model.alternatives = cached
            model.altsLoading = false
            return
        }
        let token = model.altsRequestToken
        let text = model.text
        Task { @MainActor in
            let alternatives = await fetchAlternatives(word, text)
            guard model.altsRequestToken == token, model.dropdownVisible else { return }
            model.alternatives = alternatives
            model.altsLoading = false
            if !alternatives.isEmpty { model.altsCache[id] = alternatives }
        }
    }

    private var fixSplitContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                label(loc("Zmiany (\(model.diffChangeCount))", "Changes (\(model.diffChangeCount))"))
                Spacer(minLength: 0)
                diffEyeButton
            }
            if !model.diffHidden {
                grammarDiffFlow
                Divider()
                label(loc("Poprawiona wersja", "Corrected version"))
                plainResultText
            } else {
                // With the diff hidden this is the only copy of the result, so its words open synonyms.
                wordFlow
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var plainResultText: some View {
        Text(model.text)
            .font(PopupTheme.fontLead)
            .foregroundStyle(.primary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var diffEyeButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.15)) {
                model.toggleDiffHidden()
            }
        } label: {
            Image(systemName: model.diffHidden ? "eye.slash" : "eye")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.diffHidden ? loc("Pokaż zmiany", "Show changes") : loc("Ukryj zmiany", "Hide changes"))
        .accessibilityLabel(model.diffHidden ? loc("Pokaż zmiany", "Show changes") : loc("Ukryj zmiany", "Hide changes"))
    }

    private var grammarDiffFlow: some View {
        FlowLayout(lineSpacing: 5) {
            ForEach(model.diffParts) { part in
                switch part {
                case .same(let id, _):
                    // Runs come pre-composed from the model: rebuilding them here re-tokenized the whole
                    // corrected text on every body re-eval, i.e. per mouse move while hovering.
                    ForEach(model.diffSameRuns[id] ?? []) { run in
                        switch run {
                        case .chunk(_, let leading, let word, let trailing):
                            wordChunk(leading: leading, word: word, trailing: trailing)
                        case .gap(_, let gapText, let isWhitespace):
                            gapView(gapText, isWhitespace: isWhitespace)
                        }
                    }
                case .change(let id, let removed, let added):
                    changeChunk(id: id, removed: removed, added: added)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func changeChunk(id: Int, removed: String, added: String) -> some View {
        let selected = model.dropdownVisible && model.selectedWordID == id
        let hasBoth = !removed.isEmpty && !added.isEmpty
        return HStack(spacing: hasBoth ? 3 : 0) {
            if !removed.isEmpty {
                Text(removed)
                    .strikethrough(true, color: .red)
                    .foregroundStyle(.red)
            }
            if !added.isEmpty {
                // Bold as well as green: colour alone must never be the only channel carrying the change.
                Text(added)
                    .fontWeight(.semibold)
                    .foregroundStyle(.green)
            }
        }
        .font(PopupTheme.fontLead)
        .background {
            RoundedRectangle(cornerRadius: 4)
                .fill(selected ? AnyShapeStyle(.selection)
                      : (hoverWordID == id ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
                .padding(.horizontal, -2)
        }
        .contentShape(Rectangle())
        .layoutValue(key: FlowItemKindKey.self, value: .word)
        .anchorPreference(key: WordAnchorKey.self, value: .bounds) { [id: $0] }
        .onHover { hovering in
            if hovering { hoverWordID = id }
            else if hoverWordID == id { hoverWordID = nil }
        }
        .onTapGesture { onTapFixChange(id: id, before: removed, after: added) }
    }

    /// A correction that added a word opens its synonyms, with the reason one row up; one that only removed text or
    /// changed punctuation has nothing to look up and opens straight onto the reason.
    private func onTapFixChange(id: Int, before: String, after: String) {
        guard !model.diffHidden else { return }
        guard PopupModel.hasWord(after) else {
            model.openFixReason(id: id, before: before, after: after)
            loadFixReason()
            return
        }
        let word = after.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        model.openDropdown(for: id, word: word, fixChange: (before, after))
        loadAlternatives(id: id, word: word)
    }

    /// The dropdown lives in its own child window now, so this view's only job is to hand the controller the clicked
    /// word's rect in the window's coordinate space. Reported from a background layer, not an overlay, so it can never
    /// intercept a click meant for the word underneath.
    @ViewBuilder
    private func anchorReporter(anchors: [Int: Anchor<CGRect>]) -> some View {
        GeometryReader { proxy in
            let rect: CGRect? = {
                guard model.dropdownVisible, let id = model.selectedWordID, let anchor = anchors[id] else { return nil }
                let local = proxy[anchor]
                let origin = proxy.frame(in: .global).origin
                return local.offsetBy(dx: origin.x, dy: origin.y)
            }()
            Color.clear
                .onChange(of: rect, initial: true) { _, new in reportDropdownAnchor(new) }
        }
    }

    // MARK: Footer

    private var truncatedFooter: some View {
        HStack(spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(loc("Tłumaczenie obcięte (limit modelu). Skróć zaznaczenie.", "Translation truncated (model limit). Shorten the selection."))
        }
        .symbolRenderingMode(.multicolor)
        .font(PopupTheme.fontControl)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PopupTheme.padPane)
        .padding(.vertical, 8)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(PopupTheme.fontLabel)
            .tracking(1.0)
            .textCase(.uppercase)
            .foregroundStyle(.secondary)
    }
}

/// Placeholder bars while the model works. The system's own placeholder redaction replaced a hand-rolled shimmer whose
/// additive white sweep only read correctly in light mode and never followed the panel's resizable width.
private struct SkeletonView: View {
    /// Trailing insets in points, not a horizontal scale: scaling the drawn bar squashes its corner radius with it.
    private let trailingInsets: [CGFloat] = [0, 40, 16, 96]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(trailingInsets.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: PopupTheme.rControl)
                    .fill(.quaternary)
                    .frame(height: 11)
                    .padding(.trailing, trailingInsets[index])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(loc("Trwa tłumaczenie", "Translating"))
    }
}
