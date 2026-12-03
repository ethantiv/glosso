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
    private var chatShiftX: CGFloat = 0
    private var chatFrameTarget: NSRect?
    private var chatAnimSeq = 0
    private static let chatPanelWidth: CGFloat = 340
    private var toolbarProxy: ReaderToolbarProxy?
    private var dimmers: [NSWindow] = []
    private var appObservers: [NSObjectProtocol] = []
    private static let cinemaAlpha: CGFloat = 0.55
    private var mode: ReaderMode = .translated
    private var closeObserver: NSObjectProtocol?
    private var currentURL: URL?
    private var statusText = ""
    private var engineLabelText = ""
    private var questionsRequested = false
    private var translating = false {
        didSet { toolbarProxy?.refreshItem?.isEnabled = !translating }
    }
    private var runSeq = 0
    private var localFallback = false
    private var lastEntry: ReaderCache.Entry?

    private let narrator: Narrator?
    private var readAloudState: SpeechPlaybackState = .idle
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

    func showSavedArticle(_ url: URL) {
        resetForArticle(url)
        activeContext = ReaderRunContext(settings: settings)
        let webView = ensureWindow(titled: url.host() ?? loc("Artykuł", "Article"))
        translationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                await self.repository.setRetention(days: self.settings.readerRetentionDays)
                let entry = await self.repository.loadSaved(url)
                try Task.checkCancellation()
                guard let entry else {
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
            let head = await headText(in: webView)
            if Task.isCancelled { return }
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

    private func insertArticle(
        _ article: ArticleExtractor.ExtractedArticle, engine: String?, in webView: WKWebView
    ) async throws -> [ReaderTemplate.Block] {
        let call = ReaderTemplate.call("glossoSetArticle", article.title, article.byline ?? "", article.content)
        guard let json = try await webView.evaluateReaderString(call),
              let blocks = try? JSONDecoder().decode([ReaderTemplate.Block].self, from: Data(json.utf8))
        else { throw ReaderError.extractionFailed }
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
                dimmer.ignoresMouseEvents = true
                dimmer.collectionBehavior = [.fullScreenAuxiliary, .stationary, .ignoresCycle]
                return dimmer
            }
        }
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

    private func setEngine(_ label: String) {
        engineLabelText = label
        refreshSubtitle()
    }

    private var currentEngineLabel: String {
        activeContext?.engineLabel(localFallback: localFallback) ??
            Self.engineLabel(provider: settings.provider, model: settings.activeModel)
    }

    nonisolated static func engineLabel(provider: LLMProvider, model: String) -> String {
        "\(provider.displayName) · \(model)"
    }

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
        let code = { (language: NLLanguage) -> String in
            language.rawValue.split(separator: "-").first.map(String.init)?.uppercased()
                ?? language.rawValue.uppercased()
        }
        return (code(primary.nl), code(source))
    }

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
        guard !Task.isCancelled else { return }
        _ = try? await webView.evaluateReaderString(ReaderTemplate.call("glossoSetTitle", title))
        guard !Task.isCancelled else { return }
        window?.title = title
    }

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

    nonisolated static func countsTowardAbort(_ error: Error) -> Bool {
        if case TranslationError.contentBlocked = error { return false }
        return true
    }

    nonisolated static func batchSize(provider: LLMProvider, model: String) -> Int {
        switch provider {
        case .local: 1
        case .cloud: CloudModelCatalog.batch(for: model)
        case .ollamaCloud: OllamaCloudCatalog.batch
        }
    }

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
        var consecutiveBatchFailures = 0
        var done = translatable.count - pending.count
        let batchSize = Self.batchSize(provider: run.context.provider, model: run.context.model)
        for batch in ReaderTemplate.batches(pending, maxCount: batchSize) {
            if Task.isCancelled { return nil }
            setStatus(loc("Tłumaczę… (\(done + 1)/\(translatable.count))",
                          "Translating… (\(done + 1)/\(translatable.count))"))
            var batched: [Int: String] = [:]
            if batch.count > 1, consecutiveBatchFailures < 2 {
                batched = (try? await run.client.translateBlocks(batch.map { (id: $0.id, html: $0.html) },
                                                          into: run.context.primary,
                                                          model: run.context.model)) ?? [:]
                if Task.isCancelled { return nil }
                consecutiveBatchFailures = batched.isEmpty ? consecutiveBatchFailures + 1 : 0
            }
            for block in batch {
                if Task.isCancelled { return nil }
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
            let target = max(frame.width, min(frame.width + Self.chatPanelWidth, visible?.width ?? .greatestFiniteMagnitude))
            chatWidthDelta = target - frame.width
            frame.size.width = target
            let before = frame.origin.x
            if let visible, frame.maxX > visible.maxX {
                frame.origin.x = max(visible.minX, visible.maxX - frame.width)
            }
            chatShiftX = before - frame.origin.x
        } else {
            frame.size.width = max(frame.width - chatWidthDelta, Self.chatPanelWidth)
            chatWidthDelta = 0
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
        mode = newMode
        webView?.evaluateReaderJavaScript(ReaderTemplate.call("glossoSetMode", newMode.jsValue), completionHandler: nil)
    }

    func toggleChatPanel() {
        setPanelContent(panelContent == .chat ? nil : .chat)
    }

    func toggleBrowsePanel() {
        setPanelContent(panelContent == .saved ? nil : .saved)
    }

    private func setPanelContent(_ content: PanelContent?) {
        guard content != panelContent else { return }
        panelContent = content
        guard let webView else { return }
        setChatPanel(open: content != nil)
        pushPanelState(in: webView)
    }

    private func pushPanelState(in webView: WKWebView) {
        let open = panelContent != nil
        let usable = chatWidthDelta >= Self.chatPanelWidth * 0.5
        let width = open && usable ? "\(Int(chatWidthDelta))px" : ""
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
