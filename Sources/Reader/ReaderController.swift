import AppKit
import NaturalLanguage
import QuartzCore
import WebKit

@MainActor
final class ReaderController: ReaderPresenting {
    private let llm: any LLMClient
    private let settings: SettingsStore
    private let extractor: any ArticleExtracting
    private let repository: ReaderRepository
    private var activeContext: ReaderRunContext?
    private var savedListTask: Task<Void, Never>?

    /// What the shared side panel is showing; nil means closed. One state for both toolbar buttons.
    enum PanelContent { case chat, saved }

    private var window: NSWindow?
    fileprivate var webView: WKWebView?
    fileprivate var documentSession: String?
    private let navigator = ReaderNavigationDelegate()
    private var translationTask: Task<Void, Never>?
    private var suggestTask: Task<Void, Never>?
    private var askTask: Task<Void, Never>?
    private var chatHistory: [(question: String, answer: String)] = []
    private var panelContent: PanelContent?
    private var chatPanelOpen = false
    private var chatWidthDelta: CGFloat = 0
    // How far the open shifted origin.x left (window flush with the screen edge) — undone on close.
    private var chatShiftX: CGFloat = 0
    // Destination of the in-flight chat resize animation, nil when settled.
    private var chatFrameTarget: NSRect?
    private var chatAnimSeq = 0
    private static let chatPanelWidth: CGFloat = 340
    private var toolbarProxy: ReaderToolbarProxy?
    // One borderless black window per screen, ordered just under the reader while cinema mode is on.
    private var dimmers: [NSWindow] = []
    private var appObservers: [NSObjectProtocol] = []
    // ponytail: one alpha for every screen; a slider only if someone asks for a lighter or darker room.
    private static let cinemaAlpha: CGFloat = 0.55
    private var mode: ReaderMode = .translated
    private var closeObserver: NSObjectProtocol?
    private var currentURL: URL?
    private var statusText = ""
    private var engineLabelText = ""
    // Suggested questions are generated once per article, on first chat open.
    private var questionsRequested = false
    // True only while the pipeline is issuing model calls, so a popup's rate-limit wait can't paint over an idle reader.
    private var translating = false {
        didSet { toolbarProxy?.refreshItem?.isEnabled = !translating }
    }
    // Guards the flag against a superseded run's unwind clearing it out from under the live one.
    private var runSeq = 0
    // Set when RoutingLLMClient hands this article's calls to the local engine, so the footer stops claiming the cloud.
    private var localFallback = false
    // The complete entry of what's on screen — set only where one provably exists, so the pin button
    // can't act on a half-translated article. A `cache.load` probe here would lie past the 7-day TTL.
    private var lastEntry: ReaderCache.Entry?

    private let narrator: Narrator?
    private var readAloudState: SpeechPlaybackState = .idle
    /// -1 while the title is next, then the index of the next block in `glossoSpeakable()`.
    private var readIndex = -1
    private var readQueue: [String] = []
    private var showingSpeechDownload = false

    init(llm: any LLMClient, settings: SettingsStore, repository: ReaderRepository = ReaderRepository(),
         extractor: any ArticleExtracting = ArticleExtractor(), narrator: Narrator? = nil) {
        self.llm = llm
        self.settings = settings
        self.repository = repository
        self.extractor = extractor
        self.narrator = narrator
    }

    func makeRun(activate: Bool = true) -> ReaderRun {
        let context = ReaderRunContext(settings: settings)
        if activate { activeContext = context }
        let session = documentSession
        let client: any LLMClient
        if let routing = llm as? RoutingLLMClient {
            client = routing.scoped(to: context) { [weak self] error, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if activate {
                        guard self.activeContext?.id == context.id, self.translating else { return }
                        self.localFallback = true
                        self.setEngine(context.engineLabel(localFallback: true))
                    } else if self.documentSession != session { return }
                    AppDelegate.postFallback(error)
                }
            }
        } else { client = llm }
        return ReaderRun(context: context, client: client)
    }

    func show(_ url: URL) {
        resetForArticle(url)
        let run = makeRun()
        setPanelContent(nil)
        let webView = ensureWindow(titled: url.host() ?? loc("Artykuł", "Article"))
        translationTask = Task { @MainActor [weak self] in
            await self?.run(url: url, in: webView, run: run)
        }
    }

    /// Opens an entry from the saved list: the same reset as `show()`, but the panel stays open (the user
    /// is browsing from it) and the pipeline is a pure replay — zero fetch, zero LLM.
    func showSavedArticle(_ url: URL) {
        resetForArticle(url)
        // A replay makes no model calls; only `insertArticle` reads the frozen language.
        activeContext = ReaderRunContext(settings: settings)
        let webView = ensureWindow(titled: url.host() ?? loc("Artykuł", "Article"))
        translationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                await self.repository.setRetention(days: self.settings.readerRetentionDays)
                let entry = await self.repository.loadSaved(url)
                try Task.checkCancellation()
                guard let entry else {
                    // Expired or deleted since the list was drawn. The reset already dropped the old page's session,
                    // so leaving it up would leave every in-page control dead; a fresh page keeps the panel live.
                    try await self.loadTemplate(in: webView, baseURL: nil)
                    self.setStatus(loc("Ten artykuł wygasł lub został usunięty.", "This article has expired or was removed."))
                    return
                }
                self.lastEntry = entry
                self.window?.title = entry.translatedTitle.isEmpty ? entry.title : entry.translatedTitle
                self.refreshPinItem()
                try await self.loadTemplate(in: webView, baseURL: url)
                try await self.replay(entry, in: webView)
            } catch is CancellationError {
            } catch let error as ReaderError {
                if !Task.isCancelled { self.setStatus(error.message) }
            } catch {
                if !Task.isCancelled { self.setStatus(ReaderError.fetchFailed.message) }
            }
        }
    }

    /// Menu entry into the saved list: with nothing on screen it replays the newest entry (pinned first) so the
    /// panel opens beside an article, not a blank sheet; an empty library gets the bare template and its empty note.
    func showLibrary() {
        if window != nil {
            _ = ensureWindow(titled: window?.title ?? "")
            setPanelContent(.saved)
            return
        }
        let webView = ensureWindow(titled: loc("Biblioteka", "Library"))
        translationTask?.cancel()
        translationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                await self.repository.setRetention(days: self.settings.readerRetentionDays)
                let entries = await self.repository.list()
                try Task.checkCancellation()
                if let newest = entries.first {
                    self.showSavedArticle(newest.url)
                    self.setPanelContent(.saved)
                    return
                }
                try await self.loadTemplate(in: webView, baseURL: nil)
                if !Task.isCancelled { self.setPanelContent(.saved) }
            } catch { if !Task.isCancelled { self.reportStorageError() } }
        }
    }

    /// The shared new-article reset; panel handling stays with the callers, which disagree about it.
    private func resetForArticle(_ url: URL) {
        stopReadAloud()
        documentSession = nil
        activeContext = nil
        runSeq += 1
        translating = false
        savedListTask?.cancel()
        currentURL = url
        translationTask?.cancel()
        suggestTask?.cancel()
        askTask?.cancel()
        chatHistory = []
        localFallback = false
        questionsRequested = false
        statusText = ""
        mode = .translated
        toolbarProxy?.modeControl?.selectedSegment = ReaderMode.translated.rawValue
        lastEntry = nil
        refreshPinItem()
    }

    func refreshCurrentArticle() {
        guard let url = currentURL else { return }
        resetForArticle(url)
        let run = makeRun()
        let webView = ensureWindow(titled: url.host() ?? "")
        translationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.repository.removeCached(url, primary: run.context.primary)
            guard !Task.isCancelled else { return }
            await self.run(url: url, in: webView, run: run)
        }
    }

    func run(url: URL, in webView: WKWebView, run: ReaderRun) async {
        do {
            try await loadTemplate(in: webView, baseURL: url)
            await repository.setRetention(days: settings.readerRetentionDays)
            let cached = await repository.cached(url, primary: run.context.primary)
            try Task.checkCancellation()
            if let entry = cached {
                try await replay(entry, in: webView)
                // A replay is not a new translation — the saved store's 7-day window is not refreshed.
                if !Task.isCancelled {
                    lastEntry = entry
                    refreshPinItem()
                }
                return
            }
            let seq = runSeq
            translating = true
            defer { if runSeq == seq { translating = false } }
            setStatus(loc("Wczytuję artykuł…", "Loading article…"))
            let article = try await extractor.extract(from: url)
            if Task.isCancelled { return }
            window?.title = article.title
            let blocks = try await insertArticle(article, engine: nil, in: webView)
            // Read before anything translates: `summarize` used to scrape the live DOM, which under a
            // concurrent block pass would summarise a half-translated article.
            let head = await headText(in: webView)
            if Task.isCancelled { return }
            // Title and summary paint into their own slots, so they have no business holding up the blocks —
            // they were the larger part of the wait to first paragraph on every engine but Flash Lite.
            async let heading = translateHead(article.title, summarizing: head, in: webView, run: run)
            let translated = try await translate(blocks: blocks, in: webView, run: run)
            let (translatedTitle, summary) = await heading
            if let translations = translated, !Task.isCancelled {
                let entry = ReaderCache.Entry(
                    url: url, savedAt: .now, title: article.title,
                    translatedTitle: translatedTitle, byline: article.byline ?? "",
                    content: article.content, summary: summary, translations: translations,
                    engine: currentEngineLabel)
                do {
                    let stored = try await repository.save(entry, primary: run.context.primary)
                    try Task.checkCancellation()
                    lastEntry = stored
                } catch {
                    if !Task.isCancelled { reportStorageError() }
                    return
                }
                refreshPinItem()
                if panelContent == .saved { pushSavedList(in: webView) }
            }
        } catch is CancellationError {
        } catch let error as ReaderError {
            if !Task.isCancelled { setStatus(error.message) }
        } catch {
            if !Task.isCancelled { setStatus(ReaderError.fetchFailed.message) }
        }
    }

    private func loadTemplate(in webView: WKWebView, baseURL: URL?) async throws {
        try Task.checkCancellation()
        let session = UUID().uuidString
        documentSession = session
        webView.navigationDelegate = navigator
        navigator.loadingTemplate = true
        defer { if documentSession == session { navigator.loadingTemplate = false } }
        try await navigator.awaitNavigation(in: webView, timeout: .seconds(5)) {
            webView.loadHTMLString(ReaderTemplate.html, baseURL: nil)
        }
        try Task.checkCancellation()
        guard documentSession == session else { throw CancellationError() }
        _ = try await webView.evaluateReaderString(ReaderWebSecurity.bootstrap(session: session, sourceURL: baseURL))
        try Task.checkCancellation()
        // The reload wiped the page's panel. Restored here, for every caller, and before any content paints —
        // or the article jumps by a panel width, and "Translate again" leaves a widened window with no panel in it.
        pushPanelState(in: webView)
    }

    private func replay(_ entry: ReaderCache.Entry, in webView: WKWebView) async throws {
        let article = ArticleExtractor.ExtractedArticle(
            title: entry.title, byline: entry.byline, content: entry.content)
        _ = try await insertArticle(article, engine: entry.engine, in: webView)
        if Task.isCancelled { return }
        await applyTitle(entry.translatedTitle, in: webView)
        if !entry.summary.isEmpty {
            _ = try? await webView.evaluateReaderString(ReaderTemplate.call("glossoSetSummary", entry.summary))
        }
        for (id, html) in entry.translations.sorted(by: { $0.key < $1.key }) {
            if Task.isCancelled { return }
            _ = try? await webView.evaluateReaderString(ReaderTemplate.call("glossoApply", String(id), html))
        }
        setStatus("")
    }

    /// `engine` is the cached label of whatever translated the stored text; nil asks for the engine in use now.
    private func insertArticle(
        _ article: ArticleExtractor.ExtractedArticle, engine: String?, in webView: WKWebView
    ) async throws -> [ReaderTemplate.Block] {
        let call = ReaderTemplate.call("glossoSetArticle", article.title, article.byline ?? "", article.content)
        guard let json = try await webView.evaluateReaderString(call),
              let blocks = try? JSONDecoder().decode([ReaderTemplate.Block].self, from: Data(json.utf8))
        else { throw ReaderError.extractionFailed }
        // Always set both, never only on a hit: the control outlives the article, so a nil detection would otherwise
        // leave the previous article's codes claiming a language pair this one doesn't have.
        let labels = Self.languageLabels(primary: activeContext?.primary ?? settings.primaryLanguage, content: article.content)
            ?? (loc("Tłumaczenie", "Translation"), loc("Oryginał", "Original"))
        toolbarProxy?.modeControl?.setLabel(labels.translated, forSegment: ReaderMode.translated.rawValue)
        toolbarProxy?.modeControl?.setLabel(labels.original, forSegment: ReaderMode.original.rawValue)
        setEngine(engine ?? currentEngineLabel)
        return blocks
    }

    private func showChatItemOpen(_ open: Bool) {
        let label = open
            ? loc("Zamknij pytania do artykułu", "Close the article chat")
            : loc("Zapytaj artykuł", "Ask the article")
        toolbarProxy?.set(toolbarProxy?.chatItem,
                          symbol: open ? "bubble.left.and.text.bubble.right.fill" : "bubble.left.and.text.bubble.right",
                          label: label)
    }

    private func showBrowseItemOpen(_ open: Bool) {
        let label = open
            ? loc("Zamknij listę artykułów", "Close the article list")
            : loc("Przeglądaj", "Browse")
        toolbarProxy?.set(toolbarProxy?.browseItem, symbol: open ? "tray.fill" : "tray", label: label)
    }

    func toggleCinemaMode() {
        settings.readerCinemaMode.toggle()
        applyCinema()
    }

    /// Re-derives the dimming from the setting, the window and the app's activation — the one path for all three,
    /// so a Cmd+Tab away drops the dimmers and a return brings them back without any per-event bookkeeping.
    private func applyCinema() {
        showCinemaItemOn(settings.readerCinemaMode)
        guard settings.readerCinemaMode, NSApp.isActive, let window, !window.isMiniaturized else {
            dimmers.forEach { $0.orderOut(nil) }
            return
        }
        if dimmers.count != NSScreen.screens.count {
            dimmers.forEach { $0.orderOut(nil) }
            dimmers = NSScreen.screens.map { screen in
                let dimmer = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
                dimmer.backgroundColor = .black.withAlphaComponent(Self.cinemaAlpha)
                dimmer.isOpaque = false
                dimmer.hasShadow = false
                dimmer.isReleasedWhenClosed = false
                // Click-through: a click on another app activates it, and the resign-active path drops the dimmers.
                dimmer.ignoresMouseEvents = true
                dimmer.collectionBehavior = [.fullScreenAuxiliary, .stationary, .ignoresCycle]
                return dimmer
            }
        }
        // Normal level, ordered just under the reader: Settings, onboarding and the floating popup all stay
        // above the dimmers on their own, and activation keeps an app's intra-level order.
        let fade = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for (dimmer, screen) in zip(dimmers, NSScreen.screens) {
            dimmer.setFrame(screen.frame, display: false)
            guard !dimmer.isVisible else { continue }
            dimmer.alphaValue = fade ? 0 : 1
            dimmer.order(.below, relativeTo: window.windowNumber)
            if fade { dimmer.animator().alphaValue = 1 }
        }
    }

    private func showCinemaItemOn(_ on: Bool) {
        toolbarProxy?.set(toolbarProxy?.cinemaItem, symbol: on ? "moon.fill" : "moon",
                          label: on ? loc("Wyłącz tryb kinowy", "Leave cinema mode") : loc("Tryb kinowy", "Cinema mode"))
    }

    func togglePinCurrentArticle() {
        guard let lastEntry, let currentURL else { return }
        setPinned(lastEntry.pinned != true, for: currentURL)
    }

    fileprivate func setRetention(days: Int) {
        guard SettingsStore.retentionChoices.contains(days), days != settings.readerRetentionDays else { return }
        settings.readerRetentionDays = days
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.repository.setRetention(days: days)
            if let webView = self.webView { self.pushSavedList(in: webView) }
        }
    }

    fileprivate func setPinned(_ on: Bool, for url: URL) {
        let fallback = currentURL == url ? lastEntry : nil
        let session = documentSession
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let stored = try await self.repository.setPinned(on, for: url, fallback: fallback)
                guard self.documentSession == session else { return }
                if self.currentURL == url { self.lastEntry = stored }
                self.refreshPinItem()
                if let webView = self.webView { self.pushSavedList(in: webView) }
            } catch { if self.documentSession == session { self.reportStorageError() } }
        }
    }

    private func reportStorageError() {
        setStatus(loc("Nie udało się zapisać zmian w bibliotece.", "Could not save changes to the article library."))
    }

    private func refreshPinItem() {
        let pinned = lastEntry?.pinned == true
        let label = pinned ? loc("Odepnij artykuł", "Unpin article") : loc("Przypnij artykuł", "Pin article")
        toolbarProxy?.set(toolbarProxy?.pinItem, symbol: pinned ? "pin.fill" : "pin", label: label)
        toolbarProxy?.pinItem?.isEnabled = lastEntry != nil
    }

    private struct SavedRow: Encodable {
        let url, title, original, age: String
        let pinned: Bool
    }

    nonisolated static func ageLabel(daysAgo: Int) -> String {
        switch daysAgo {
        case ..<1: loc("dzisiaj", "today")
        case 1: loc("wczoraj", "yesterday")
        default: loc("\(daysAgo) dni temu", "\(daysAgo) days ago")
        }
    }

    private func pushSavedList(in webView: WKWebView) {
        savedListTask?.cancel()
        let session = documentSession
        savedListTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let entries = await self.repository.list()
            guard !Task.isCancelled, self.documentSession == session else { return }
            let rows = entries.map { entry in
                // Calendar-day boundaries, not elapsed 24h spans — yesterday 23:00 must read "wczoraj" at 09:00.
                let cal = Calendar.current
                let days = cal.dateComponents([.day],
                                              from: cal.startOfDay(for: entry.savedAt),
                                              to: cal.startOfDay(for: .now)).day ?? 0
                return SavedRow(url: entry.url.absoluteString,
                                title: entry.translatedTitle.isEmpty ? entry.title : entry.translatedTitle,
                                original: entry.title,
                                age: Self.ageLabel(daysAgo: days),
                                pinned: entry.pinned == true)
            }
            let json = (try? JSONEncoder().encode(rows)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
            webView.evaluateReaderJavaScript(ReaderTemplate.call("glossoSetSaved", json), completionHandler: nil)
        }
    }

    /// Who translated *this* text, kept in the window's subtitle — a cached replay can outlive a provider switch.
    private func setEngine(_ label: String) {
        engineLabelText = label
        refreshSubtitle()
    }

    /// What is serving this run — the local engine once `RoutingLLMClient` has handed the article over.
    private var currentEngineLabel: String {
        activeContext?.engineLabel(localFallback: localFallback) ??
            Self.engineLabel(provider: settings.provider, model: settings.activeModel)
    }

    nonisolated static func engineLabel(provider: LLMProvider, model: String) -> String {
        "\(provider.displayName) · \(model)"
    }

    /// The one recognition recipe (tag strip, 40-char floor, 6000-char cap, 3 hypotheses) — `languageLabels`
    /// and `isConfidently` both read from it, so a tuning change can't leave the two gates disagreeing.
    nonisolated private static func languageHypotheses(in html: String) -> [NLLanguage: Double]? {
        let text = html
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 40 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(6000)))
        return recognizer.languageHypotheses(withMaximum: 3)
    }

    nonisolated static func languageLabels(
        primary: PrimaryLanguage, content: String
    ) -> (translated: String, original: String)? {
        guard let (source, confidence) = Self.languageHypotheses(in: content)?
                .max(by: { $0.value < $1.value }),
              confidence >= 0.8, source != primary.nl else { return nil }
        // "zh-Hans" → "ZH": the region/script tail is noise at pill size.
        let code = { (language: NLLanguage) -> String in
            language.rawValue.split(separator: "-").first.map(String.init)?.uppercased()
                ?? language.rawValue.uppercased()
        }
        return (code(primary.nl), code(source))
    }

    /// Runs alongside the block pass, so it never writes the status line — the block counter owns it.
    ///
    /// The two calls stay **sequential on purpose**, and the order is load-bearing on a backend that serves one request
    /// at a time (Ollama Cloud's free tier). The short title call goes out first, so by the time the slow summary is
    /// issued the first block request is already queued ahead of it. Issuing both at once would let the summary — 41.7s
    /// for 91 tokens, measured there — win the single slot and hold up the first paragraph, which is the whole thing
    /// this concurrency exists to prevent.
    private func translateHead(_ title: String, summarizing text: String, in webView: WKWebView, run: ReaderRun) async -> (title: String, summary: String) {
        let translated = await translateTitle(title, in: webView, run: run)
        if Task.isCancelled { return (translated, "") }
        return (translated, await summarize(text, in: webView, run: run))
    }

    private func translateTitle(_ title: String, in webView: WKWebView, run: ReaderRun) async -> String {
        var final = title
        let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasTitle, !Self.isConfidently(in: run.context.primary, title) {
            let translated = (try? await run.client.translateBlock(
                html: title, into: run.context.primary, model: run.context.model)) ?? ""
            if Task.isCancelled { return final }
            if !translated.isEmpty { final = translated }
        }
        await applyTitle(final, in: webView)
        return final
    }

    private func applyTitle(_ title: String, in webView: WKWebView) async {
        // The window and webview are shared across runs — a superseded run resuming here after its await
        // would paint the previous article's title onto the next one's page.
        guard !Task.isCancelled else { return }
        _ = try? await webView.evaluateReaderString(ReaderTemplate.call("glossoSetTitle", title))
        guard !Task.isCancelled else { return }
        window?.title = title
    }

    // ponytail: 6000-char cap — the summary reads the article's head; raise
    // it if long-article summaries come out thin. Sliced in JS so a long
    // article isn't bridged out of the web process just to be truncated.
    private func headText(in webView: WKWebView) async -> String {
        (try? await webView.evaluateReaderString(
            "document.getElementById('glosso-content').textContent.slice(0, 6000)")) ?? ""
    }

    private func summarize(_ text: String, in webView: WKWebView, run: ReaderRun) async -> String {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        guard let cleaned = try? await run.client.readerSummary(of: text, into: run.context.primary, model: run.context.model) else { return "" }
        if Task.isCancelled { return "" }
        if !cleaned.isEmpty {
            _ = try? await webView.evaluateReaderString(ReaderTemplate.call("glossoSetSummary", cleaned))
        }
        return cleaned
    }

    /// Two consecutive failures abort the whole article, which is right when the
    /// engine is down and wrong when the model merely refused a passage: RECITATION
    /// on adjacent verbatim paragraphs would stop an article that translates fine.
    nonisolated static func countsTowardAbort(_ error: Error) -> Bool {
        if case TranslationError.contentBlocked = error { return false }
        return true
    }

    /// Per model, not per provider — a live sweep over the real reader corpus showed the two Gemini models are bound by
    /// opposite things, so one number cannot serve both. The per-model values and their reasons live in the catalogs.
    /// Local stays at 1: measured per-block wall clock is flat (2.95s at one block, 2.28s at ten, 2.87s at twenty), and
    /// that best point sits inside a noise band the sweep itself measured, so batching buys nothing here while
    /// multiplying the blast radius of a discarded batch.
    nonisolated static func batchSize(provider: LLMProvider, model: String) -> Int {
        switch provider {
        case .local: 1
        case .cloud: CloudModelCatalog.batch(for: model)
        case .ollamaCloud: OllamaCloudCatalog.batch
        }
    }

    /// The limiter blocks rather than failing, so without this the status bar would simply stop moving mid-article.
    func cloudWait(_ seconds: TimeInterval) {
        guard translating else { return }
        setStatus(loc("Czekam na limit Google AI… (\(Int(seconds.rounded(.up))) s)",
                      "Waiting for the Google AI rate limit… (\(Int(seconds.rounded(.up))) s)"))
    }

    private func translate(blocks: [ReaderTemplate.Block], in webView: WKWebView, run: ReaderRun) async throws -> [Int: String]? {
        var applied: [Int: String] = [:]
        let translatable = blocks.filter(\.translate)
        if Self.isConfidently(in: run.context.primary,
                              String(translatable.map(\.html).joined(separator: " ").prefix(6000))) {
            for block in translatable {
                if Task.isCancelled { return nil }
                _ = try? await webView.evaluateReaderString(
                    ReaderTemplate.call("glossoApply", String(block.id), block.html))
                applied[block.id] = block.html
            }
            setStatus("")
            return applied
        }
        // Applied up front so they never take up room in a batch, and never get sent.
        var pending: [ReaderTemplate.Block] = []
        for block in translatable {
            if Task.isCancelled { return nil }
            if Self.isConfidently(in: run.context.primary, block.html) {
                _ = try? await webView.evaluateReaderString(
                    ReaderTemplate.call("glossoApply", String(block.id), block.html))
                applied[block.id] = block.html
            } else {
                pending.append(block)
            }
        }
        var failed = 0
        var consecutiveFailures = 0
        // The setting says cloud, but RoutingLLMClient may be quietly serving from Ollama, which holds the format far worse.
        var consecutiveBatchFailures = 0
        var done = translatable.count - pending.count
        let batchSize = Self.batchSize(provider: run.context.provider, model: run.context.model)
        for batch in ReaderTemplate.batches(pending, maxCount: batchSize) {
            if Task.isCancelled { return nil }
            setStatus(loc("Tłumaczę… (\(done + 1)/\(translatable.count))",
                          "Translating… (\(done + 1)/\(translatable.count))"))
            var batched: [Int: String] = [:]
            // Two batches in a row failing means whatever is answering can't hold the format; stop paying for the attempt.
            if batch.count > 1, consecutiveBatchFailures < 2 {
                // A batch that throws or fails the round trip is discarded whole and costs no failure — its blocks retry one by one below.
                batched = (try? await run.client.translateBlocks(batch.map { (id: $0.id, html: $0.html) },
                                                          into: run.context.primary,
                                                          model: run.context.model)) ?? [:]
                if Task.isCancelled { return nil }
                consecutiveBatchFailures = batched.isEmpty ? consecutiveBatchFailures + 1 : 0
            }
            for block in batch {
                if Task.isCancelled { return nil }
                // Repainted per block, so a rate-limit message painted while this batch was waiting cannot outlive the wait.
                setStatus(loc("Tłumaczę… (\(done + 1)/\(translatable.count))",
                              "Translating… (\(done + 1)/\(translatable.count))"))
                let translated: String
                if let fromBatch = batched[block.id] {
                    translated = fromBatch
                } else {
                    do {
                        translated = try await run.client.translateBlock(
                            html: block.html, into: run.context.primary, model: run.context.model)
                    } catch is CancellationError {
                        return nil
                    } catch TranslationError.cancelled {
                        return nil
                    } catch {
                        if Task.isCancelled { return nil }
                        failed += 1
                        done += 1
                        consecutiveFailures = Self.countsTowardAbort(error) ? consecutiveFailures + 1 : 0
                        if consecutiveFailures >= 2 {
                            _ = try? await webView.evaluateReaderString("glossoAbort()")
                            let detail = (error as? TranslationError).map { " " + $0.userMessage } ?? ""
                            setStatus(loc("Tłumaczenie przerwane — reszta w oryginale.",
                                          "Translation stopped — the rest stays in the original language.") + detail)
                            return nil
                        }
                        _ = try? await webView.evaluateReaderString(ReaderTemplate.call(
                            "glossoApply", String(block.id), block.html))
                        continue
                    }
                }
                consecutiveFailures = 0
                if Task.isCancelled { return nil }
                // An empty result must still un-dim its block — re-apply the original.
                let html = translated.isEmpty ? block.html : translated
                _ = try? await webView.evaluateReaderString(ReaderTemplate.call(
                    "glossoApply", String(block.id), html))
                applied[block.id] = html
                done += 1
            }
        }
        if Task.isCancelled { return nil }
        if failed > 0 {
            setStatus(loc("Przetłumaczono z pominięciem \(failed) bloków (zostały w oryginale).",
                          "Translated with \(failed) blocks skipped (kept in the original language)."))
            return nil
        }
        setStatus("")
        return applied
    }

    private static func isConfidently(in primary: PrimaryLanguage, _ html: String) -> Bool {
        (Self.languageHypotheses(in: html)?[primary.nl] ?? 0) >= 0.8
    }

    private func setChatPanel(open: Bool, animated: Bool = true) {
        guard open != chatPanelOpen, let window else { return }
        chatPanelOpen = open
        var frame = chatFrameTarget ?? window.frame
        if open {
            let visible = window.screen?.visibleFrame
            // Never below the current width: a window wider than the screen would otherwise shrink on open.
            let target = max(frame.width, min(frame.width + Self.chatPanelWidth, visible?.width ?? .greatestFiniteMagnitude))
            chatWidthDelta = target - frame.width
            frame.size.width = target
            let before = frame.origin.x
            if let visible, frame.maxX > visible.maxX {
                frame.origin.x = max(visible.minX, visible.maxX - frame.width)
            }
            chatShiftX = before - frame.origin.x
        } else {
            // Floored: the user may have narrowed the window while the panel was open.
            frame.size.width = max(frame.width - chatWidthDelta, Self.chatPanelWidth)
            chatWidthDelta = 0
            // Undo the open's left shift, clamped to the screen — otherwise every open/close at the right
            // edge walks the window left by a panel width.
            frame.origin.x += chatShiftX
            chatShiftX = 0
            if let visible = window.screen?.visibleFrame {
                frame.origin.x = min(frame.origin.x, visible.maxX - frame.width)
                frame.origin.x = max(frame.origin.x, visible.minX)
            }
        }
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let target = frame
            chatAnimSeq += 1
            let seq = chatAnimSeq
            chatFrameTarget = target
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                window.animator().setFrame(target, display: true)
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    if self?.chatAnimSeq == seq { self?.chatFrameTarget = nil }
                }
            })
        } else {
            chatFrameTarget = nil
            window.setFrame(frame, display: true)
        }
    }

    // ponytail: 12000-char cap, double the summary's — answers reach deeper into
    // the article; raise it if questions about article tails come back "not in
    // the article". Sliced in JS like summarize(), read fresh per request so the
    // chat always sees the currently displayed text.
    private func chatContext(in webView: WKWebView) async -> String {
        (try? await webView.evaluateReaderString(
            "document.getElementById('glosso-content').textContent.slice(0, 12000)")) ?? ""
    }

    private func suggestQuestions() {
        guard let webView else { return }
        suggestTask?.cancel()
        suggestTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let request = self.makeRun(activate: false)
            let context = await self.chatContext(in: webView)
            var questions: [String] = []
            if !context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                questions = (try? await request.client.articleQuestions(
                    about: context, into: request.context.primary, model: request.context.model)) ?? []
            }
            if Task.isCancelled { return }
            // Nothing came back — let the next open try again, the way the page's own flag used to.
            if questions.isEmpty { self.questionsRequested = false }
            let json = (try? JSONEncoder().encode(questions))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
            _ = try? await webView.evaluateReaderString(ReaderTemplate.call("glossoSetQuestions", json))
        }
    }

    fileprivate func answer(question: String) {
        guard let webView else { return }
        askTask?.cancel()
        askTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let request = self.makeRun(activate: false)
            let context = await self.chatContext(in: webView)
            do {
                // ponytail: last 4 turns cap the prompt; raise if follow-ups lose thread
                let answer = try await request.client.askArticle(
                    question: question, history: Array(self.chatHistory.suffix(4)), article: context,
                    into: request.context.primary, model: request.context.model)
                if Task.isCancelled { return }
                self.chatHistory.append((question, answer))
                _ = try? await webView.evaluateReaderString(
                    ReaderTemplate.call("glossoAnswer", ReaderTemplate.markdown(answer), ""))
            } catch {
                if Task.isCancelled { return }
                let message = (error as? TranslationError)?.userMessage
                    ?? loc("Nie udało się uzyskać odpowiedzi.", "Could not get an answer.")
                _ = try? await webView.evaluateReaderString(ReaderTemplate.call("glossoAnswer", "", message))
            }
        }
    }

    // MARK: Read aloud

    func toggleReadAloud() {
        guard let narrator, settings.speechEnabled else { return }
        switch readAloudState {
        case .idle:
            readIndex = -1
            readQueue = []
            narrator.start(
                // The translation is in the primary language by construction.
                language: (activeContext?.primary ?? settings.primaryLanguage).nl,
                next: { [weak self] in await self?.nextReadChunk() },
                onState: { [weak self] state in self?.showReadAloud(state) },
                onError: { [weak self] message in self?.setStatus(message) })
        case .preparing:
            narrator.stop()
        case .playing:
            narrator.pause()
        case .paused:
            narrator.resume()
        }
    }

    func stopReadAloud() {
        if readAloudState != .idle { narrator?.stop() }
    }

    /// Shows or hides the toolbar's read-aloud group in an open window after the setting changes.
    func speechEnabledChanged() {
        guard let toolbar = window?.toolbar else { return }
        toolbarProxy?.setSpeechVisible(settings.speechEnabled, in: toolbar)
    }

    private struct Speakable: Decodable {
        struct Block: Decodable {
            let text: String?
            let pending: Bool?
        }
        let title: String?
        let count: Int
        let block: Block
    }

    /// The title, then each block in order. A block still being translated is waited for, not skipped — reading
    /// the original in its place would switch language mid-article.
    private func nextReadChunk() async -> String? {
        while !Task.isCancelled {
            if !readQueue.isEmpty { return readQueue.removeFirst() }
            guard let webView,
                  let json = try? await webView.evaluateReaderString("glossoSpeakable(\(max(readIndex, 0)))"),
                  let page = try? JSONDecoder().decode(Speakable.self, from: Data(json.utf8)) else { return nil }
            if readIndex < 0 {
                if page.title == nil, translating {
                    try? await Task.sleep(for: .milliseconds(500))
                    continue
                }
                readIndex = 0
                readQueue = SpeechAudio.chunks(page.title ?? "")
                continue
            }
            guard readIndex < page.count else { return nil }
            let block = page.block
            if block.pending == true, translating {
                try? await Task.sleep(for: .milliseconds(500))
                continue
            }
            readIndex += 1
            readQueue = SpeechAudio.chunks(block.text ?? "")
        }
        return nil
    }

    private func showReadAloud(_ state: SpeechPlaybackState) {
        readAloudState = state
        let symbol: String
        let label: String
        switch state {
        case .idle:
            symbol = "play.fill"
            label = loc("Czytaj na głos", "Read aloud")
        case .preparing:
            // The engine check and model load take seconds; the stop button cancels meanwhile.
            symbol = "play.fill"
            label = loc("Przygotowuję mowę…", "Preparing speech…")
        case .playing:
            symbol = "pause.fill"
            label = loc("Wstrzymaj czytanie", "Pause reading")
        case .paused:
            symbol = "play.fill"
            label = loc("Wznów czytanie", "Resume reading")
        }
        toolbarProxy?.set(toolbarProxy?.speakItem, symbol: symbol, label: label)
        if case .preparing = state {
            toolbarProxy?.speakItem?.isEnabled = false
        } else {
            toolbarProxy?.speakItem?.isEnabled = true
        }
        toolbarProxy?.speakStopItem?.isEnabled = state != .idle
        if case .preparing(let progress?) = state {
            showingSpeechDownload = true
            setStatus(loc("Pobieram model mowy (około 2 GB)… \(Int(progress * 100))%",
                          "Downloading the speech model (about 2 GB)… \(Int(progress * 100))%"))
        } else if showingSpeechDownload {
            showingSpeechDownload = false
            setStatus("")
        }
    }

    /// The status and the engine label share the window's subtitle: two slots in a bar the page had to lay out itself,
    /// and one line the system already draws under the title.
    private func setStatus(_ message: String) {
        statusText = message
        refreshSubtitle()
    }

    private func refreshSubtitle() {
        window?.subtitle = [statusText, engineLabelText]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    func setMode(_ newMode: ReaderMode) {
        guard mode != newMode else { return }
        // Record it even with no webview to talk to, or the control and this flag disagree and the next click no-ops.
        mode = newMode
        webView?.evaluateReaderJavaScript(ReaderTemplate.call("glossoSetMode", newMode.jsValue), completionHandler: nil)
    }

    func toggleChatPanel() {
        setPanelContent(panelContent == .chat ? nil : .chat)
    }

    func toggleBrowsePanel() {
        setPanelContent(panelContent == .saved ? nil : .saved)
    }

    /// The one state machine for the shared panel: nil→content opens the window, content→nil closes it,
    /// content→content only swaps what the page shows — the geometry never moves.
    private func setPanelContent(_ content: PanelContent?) {
        guard content != panelContent else { return }
        panelContent = content
        guard let webView else { return }
        setChatPanel(open: content != nil)
        pushPanelState(in: webView)
    }

    /// Re-applies the whole panel to the page — also after a template reload wiped it.
    private func pushPanelState(in webView: WKWebView) {
        let open = panelContent != nil
        // The real width granted by the screen clamp — a fixed page margin squeezed the article by the full
        // panel width even when the window could only grow a fraction of it. Below half the nominal width the
        // measured value is unusable ("0px" is truthy in JS and would zero the panel out entirely, e.g. on an
        // already-maximized window) — send nothing and let the page's 340px default overlay the article instead.
        let usable = chatWidthDelta >= Self.chatPanelWidth * 0.5
        let width = open && usable ? "\(Int(chatWidthDelta))px" : ""
        // Mode before open — glossoSetChat's focus guard reads the class glossoPanelMode sets. On close the
        // mode is not sent at all: glossoPanelMode('chat') would focus the input of the panel being hidden.
        if open {
            webView.evaluateReaderJavaScript(
                ReaderTemplate.call("glossoPanelMode", panelContent == .saved ? "saved" : "chat"), completionHandler: nil)
        }
        webView.evaluateReaderJavaScript(ReaderTemplate.call("glossoSetChat", open ? "1" : "", width), completionHandler: nil)
        showChatItemOpen(panelContent == .chat)
        showBrowseItemOpen(panelContent == .saved)
        switch panelContent {
        case .saved:
            webView.evaluateReaderJavaScript(
                ReaderTemplate.call("glossoSetRetention", String(settings.readerRetentionDays)),
                completionHandler: nil)
            pushSavedList(in: webView)
        case .chat:
            if !questionsRequested {
                questionsRequested = true
                webView.evaluateReaderJavaScript(ReaderTemplate.call("glossoSuggesting"), completionHandler: nil)
                suggestQuestions()
            }
        case nil:
            break
        }
    }

    private func ensureWindow(titled title: String) -> WKWebView {
        let (window, webView) = existingOrNewWindow()
        window.title = title
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        applyCinema()
        return webView
    }

    private func existingOrNewWindow() -> (NSWindow, WKWebView) {
        if let window, let webView { return (window, webView) }
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(ReaderScriptMessageProxy(controller: self), contentWorld: ReaderWebSecurity.world, name: "glosso")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 900),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentView = webView
        window.isReleasedWhenClosed = false
        let proxy = ReaderToolbarProxy(controller: self)
        proxy.speechVisible = settings.speechEnabled
        let toolbar = NSToolbar(identifier: "GlossoReader")
        toolbar.delegate = proxy
        toolbar.allowsUserCustomization = false
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.subtitle = ""
        toolbarProxy = proxy
        window.center()
        window.setFrameAutosaveName("GlossoReader")
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.windowWillClose() }
        }
        let center = NotificationCenter.default
        // Every input of `applyCinema` that can change under it: app activation, the reader in the Dock, and the
        // screen set (a display plugged or unplugged rebuilds the dimmers; a Dock resize only refits them).
        let appWide = [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
                       NSApplication.didChangeScreenParametersNotification].map { ($0, nil as NSWindow?) }
        let perWindow = [NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification]
            .map { ($0, window as NSWindow?) }
        appObservers = (appWide + perWindow).map { name, object in
            center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.applyCinema() }
            }
        }
        self.window = window
        self.webView = webView
        return (window, webView)
    }

    private func windowWillClose() {
        stopReadAloud()
        documentSession = nil
        activeContext = nil
        savedListTask?.cancel()
        translationTask?.cancel()
        toolbarProxy = nil
        suggestTask?.cancel()
        askTask?.cancel()
        chatHistory = []
        panelContent = nil
        setChatPanel(open: false, animated: false)
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = nil
        appObservers.forEach { NotificationCenter.default.removeObserver($0) }
        appObservers = []
        dimmers.forEach { $0.orderOut(nil) }
        dimmers = []
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "glosso", contentWorld: ReaderWebSecurity.world)
        window = nil
        webView = nil
        // Or the next `showLibrary` skips the replay and the refresh item re-translates a closed article.
        lastEntry = nil
        currentURL = nil
    }
}

@MainActor
private final class ReaderScriptMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var controller: ReaderController?

    init(controller: ReaderController) {
        self.controller = controller
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // The toolbar owns refresh, the view switch and the panel, so only in-page clicks post up.
        guard let controller, let dict = message.body as? [String: String],
              ReaderWebSecurity.accepts(dict, session: controller.documentSession,
                                        isMainFrame: message.frameInfo.isMainFrame,
                                        sameWebView: message.webView === controller.webView) else { return }
        switch dict["action"] {
        case "ask":
            guard let question = dict["question"], !question.isEmpty else { return }
            controller.answer(question: question)
        case "open":
            guard let raw = dict["url"], let url = URL(string: raw) else { return }
            controller.showSavedArticle(url)
        case "pin":
            guard let raw = dict["url"], let url = URL(string: raw) else { return }
            controller.setPinned(dict["on"] == "1", for: url)
        case "retention":
            guard let days = dict["days"].flatMap(Int.init) else { return }
            controller.setRetention(days: days)
        default:
            break
        }
    }
}
