import SwiftUI

struct SettingsView: View {
    @Bindable var store: SettingsStore
    let lister: any ModelListing
    let cloudLister: any ModelListing
    let engine: any EngineProviding
    let modelManager: any ModelManaging
    let limiter: GeminiRateLimiter

    @State private var models: [String] = []
    @State private var ollamaCloudModels: [String] = []
    @State private var loadGeneration = 0
    @State private var pulling: [String: Double] = [:]
    @State private var quota: (used: Int, limit: Int)?
    @State private var catalogExpanded = true

    static func keepAliveLabel(_ minutes: Int) -> String {
        switch minutes {
        case ..<0: loc("Zawsze", "Always")
        case ..<60: loc("\(minutes) min", "\(minutes) min")
        default: loc("\(minutes / 60) godz.", minutes == 60 ? "1 hour" : "\(minutes / 60) hours")
        }
    }

    private var installedModelChoices: [String] {
        var ids = Set(models.filter { !SpeechAudio.isSpeechModel($0) })
        ids.insert(store.modelName)
        return ids.sorted()
    }

    private var otherOllamaCloudModels: [String] {
        var ids = Set(ollamaCloudModels)
        ids.insert(store.ollamaCloudModel)
        return ids.subtracting([OllamaCloudCatalog.defaultModel]).sorted()
    }

    var body: some View {
        Form {
            Section(loc("Silnik", "Engine")) {
                Picker(loc("Silnik tłumaczenia", "Translation engine"), selection: $store.provider) {
                    ForEach(LLMProvider.allCases, id: \.self) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)

                if store.provider == .cloud { cloudSection }
                if store.provider == .ollamaCloud { ollamaCloudSection }
            }

            Section(store.provider == .local ? loc("Model", "Model") : loc("Model zapasowy", "Fallback model")) {
                Picker(loc("Aktywny model", "Active model"), selection: $store.modelName) {
                    ForEach(installedModelChoices, id: \.self) { id in
                        Text(displayName(forInstalled: id)).tag(id)
                    }
                }
                Picker(loc("Trzymaj model w pamięci", "Keep model loaded"), selection: $store.keepAliveMinutes) {
                    ForEach(SettingsStore.keepAliveChoices, id: \.self) { minutes in
                        Text(Self.keepAliveLabel(minutes)).tag(minutes)
                    }
                }
                DisclosureGroup(loc("Modele do pobrania", "Models to download"), isExpanded: $catalogExpanded) {
                    ModelCatalogList(
                        installed: models,
                        activeID: store.modelName,
                        pulling: pulling,
                        allowsDelete: true,
                        download: startPull,
                        delete: deleteModel
                    )
                }
            }

            Section(loc("Ogólne", "General")) {
                LanguagePickers(store: store)
                Toggle(loc("Uruchamiaj przy logowaniu", "Launch at login"), isOn: $store.launchAtLogin)
            }

            Section(loc("Skróty", "Shortcuts")) {
                chordRow(loc("Popraw w miejscu", "Fix in place"),
                         chord: $store.fixChord, other: store.translateInPlaceChord)
                chordRow(loc("Tłumacz w miejscu", "Translate in place"),
                         chord: $store.translateInPlaceChord, other: store.fixChord)
            }
        }
        .formStyle(.grouped)
        .background(SettingsWindowConfigurator())
        .onChange(of: store.provider, initial: true) { catalogExpanded = store.provider == .local }
        .task {
            store.refreshLaunchAtLogin()
            await loadModels()
        }
        .task(id: store.provider) {
            guard store.provider == .ollamaCloud, ollamaCloudModels.isEmpty else { return }
            ollamaCloudModels = (try? await cloudLister.availableModels()) ?? []
        }
        .task {
            while !Task.isCancelled {
                quota = await limiter.quotaUsage(model: store.cloudModel)
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    @ViewBuilder private var cloudSection: some View {
        SecureField(loc("Klucz API", "API key"), text: $store.apiKey)
            .task { store.loadGoogleAPIKey() }
        Link(loc("Pobierz darmowy klucz w Google AI Studio",
                 "Get a free key in Google AI Studio"),
             destination: URL(string: "https://aistudio.google.com/apikey")!)
        Picker(loc("Model", "Model"), selection: $store.cloudModel) {
            ForEach(CloudModelCatalog.models, id: \.id) { entry in
                Label(entry.displayName, systemImage: entry.icon).tag(entry.id)
            }
        }
        LabeledContent(loc("Zapytania dzisiaj", "Requests today")) {
            Text(quota.map { "\($0.used) / \($0.limit)" } ?? "—")
                .foregroundStyle(.secondary)
        }
        privacyNote(loc("W tym trybie zaznaczony tekst jest wysyłany do Google.",
                        "In this mode the selected text is sent to Google."))
    }

    @ViewBuilder private var ollamaCloudSection: some View {
        SecureField(loc("Klucz API", "API key"), text: $store.ollamaAPIKey)
            .task { store.loadOllamaAPIKey() }
        Link(loc("Utwórz klucz na ollama.com", "Create a key on ollama.com"),
             destination: URL(string: "https://ollama.com/settings/keys")!)
        Picker(loc("Model", "Model"), selection: $store.ollamaCloudModel) {
            Text("Gemma — \(OllamaCloudCatalog.defaultModel)").tag(OllamaCloudCatalog.defaultModel)
            ForEach(otherOllamaCloudModels, id: \.self) { name in
                Text(name).tag(name)
            }
        }
        privacyNote(loc("W tym trybie zaznaczony tekst jest wysyłany do Ollamy.",
                        "In this mode the selected text is sent to Ollama."))
    }

    private func chordRow(_ label: String, chord: Binding<KeyChord>, other: KeyChord) -> some View {
        HStack {
            Text(label)
            Spacer(minLength: 12)
            KeyChordRecorder(chord: chord, otherChord: other)
                .frame(width: 96, height: 24)
                .accessibilityLabel(loc("Skrót: \(label)", "Shortcut: \(label)"))
        }
    }

    private func privacyNote(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .symbolRenderingMode(.multicolor)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func displayName(forInstalled id: String) -> String {
        guard let entry = EmbeddedModelCatalog.models.first(where: { $0.id == id }) else { return id }
        return "\(entry.displayName) — \(id)"
    }

    private func loadModels() async {
        loadGeneration += 1
        let generation = loadGeneration
        do {
            let fetched = try await lister.availableModels()
            guard generation == loadGeneration else { return }
            models = fetched
        } catch {
            guard generation == loadGeneration else { return }
            models = []
        }
    }

    private func startPull(_ model: String) {
        pulling[model] = 0
        Task {
            do {
                try await downloadModel(model, engine: engine, modelManager: modelManager) { value in
                    pulling[model] = value
                }
                await loadModels()
                store.modelName = model
            } catch {
                SystemUserNotifier.post(loc("Nie udało się pobrać modelu \(model). Sprawdź połączenie i spróbuj ponownie.",
                                            "Couldn't download the model \(model). Check your connection and try again."))
            }
            pulling[model] = nil
        }
    }

    private func deleteModel(_ model: String) {
        Task {
            try? await modelManager.delete(model)
            await loadModels()
        }
    }
}

private struct SettingsWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> ConfiguringView { ConfiguringView() }
    func updateNSView(_ nsView: ConfiguringView, context: Context) { nsView.scheduleFit() }

    final class ConfiguringView: NSView {
        private var lastContentHeight: CGFloat?
        private var fitScheduled = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.collectionBehavior.insert(.moveToActiveSpace)
            window.title = loc("Ustawienia Glosso", "Glosso Settings")
            window.styleMask.insert(.resizable)
            scheduleFit()
        }

        func scheduleFit() {
            guard !fitScheduled else { return }
            fitScheduled = true
            DispatchQueue.main.async { [weak self] in
                self?.fitScheduled = false
                self?.fitWindowToContent()
            }
        }

        private func fitWindowToContent() {
            guard let window, !window.inLiveResize, let root = window.contentView else { return }
            guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
            let content = SettingsWindowSizing.formContentHeight(in: root) ?? SettingsWindowSizing.fallbackHeight
            guard abs((lastContentHeight ?? -1) - content) > 1 else { return }
            lastContentHeight = content
            let chrome = window.frame.height - window.contentLayoutRect.height
            var frame = window.frame
            frame.size.height = min(content + chrome, visible.height)
            let topLeft = PanelPositioning.clampedTopLeft(
                CGPoint(x: frame.minX, y: window.frame.maxY),
                panelSize: frame.size,
                screenFrame: visible
            )
            frame.origin = CGPoint(x: topLeft.x, y: topLeft.y - frame.height)
            guard frame != window.frame else { return }
            window.setFrame(frame, display: true)
        }
    }
}

@MainActor
enum SettingsWindowSizing {
    static let fallbackHeight: CGFloat = 760

    static func formContentHeight(in root: NSView) -> CGFloat? {
        guard let document = firstScrollView(in: root)?.documentView else { return nil }
        document.layoutSubtreeIfNeeded()
        return document.frame.height
    }

    private static func firstScrollView(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        for subview in view.subviews {
            if let found = firstScrollView(in: subview) { return found }
        }
        return nil
    }
}
