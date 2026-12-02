---
description: "Task list: wyłączanie modułu mowy"
---

# Tasks: Wyłączanie modułu mowy

**Input**: `specs/003-disable-speech/` (plan.md, spec.md, research.md, data-model.md, contracts/swift-seams.md, quickstart.md)

**Tests**: `CLAUDE.md` projektu wymaga offline'owych testów Swift Testing dla nowej logiki, więc historie mają zadania testowe.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: zadanie można wykonać równolegle (inny plik, brak zależności).
- **[Story]**: historia z spec.md (US1, US2, US3).

## Phase 1: Setup

- [X] T001 Podnieś `MARKETING_VERSION` z `"0.29.0"` na `"0.30.0"` w `project.yml` (wartość zostaje w cudzysłowie, minor, bo to nowa funkcja).

---

## Phase 2: Foundational (ustawienie, blokuje wszystkie historie)

- [X] T002 Dodaj w `Sources/Settings/SettingsStore.swift` klucz `Key.speechEnabled = "speech.enabled"`, pole `speechEnabled: Bool` zgodne z `data-model.md` („Ustawienie modułu mowy”, `SettingsStore.speechEnabled`: brak klucza oznacza `true`, zapis w `didSet`) oraz `@ObservationIgnored var onSpeechEnabledChange: ((Bool) -> Void)?`, wywoływane w `didSet` tylko wtedy, gdy wartość się zmieniła (kontrakt w `contracts/swift-seams.md`).
- [X] T003 [P] Dodaj test w `Tests/SettingsStoreTests.swift`: `speechEnabled` jest domyślnie `true`, wartość `false` przeżywa utworzenie nowego `SettingsStore` na tych samych `defaults`, `onSpeechEnabledChange` dostaje nową wartość raz, a przypisanie tej samej wartości go nie wywołuje (FR-002, FR-003).

**Checkpoint**: ustawienie istnieje i zapisuje się.

---

## Phase 3: User Story 1 – wyłączenie mowy ukrywa jej kontrolki (P1) 🎯 MVP

**Goal**: przełącznik w menu paska; przy wyłączonym module nie ma głośnika w panelu i w oknie Tłumacz…, przycisków czytania w czytniku, wyboru głosu w menu paska ani sekcji mowy w konfiguracji wstępnej, a czytanie się nie zaczyna.

**Independent Test**: kroki 1–6, 9 i 10 z `quickstart.md` oraz testy w `AppCoordinatorSpeechTests`, `ReaderToolbarTests` i `SettingsLayoutTests`.

### Tests for User Story 1

- [X] T004 [P] [US1] Dodaj test w `Tests/AppCoordinatorSpeechTests.swift`: przy `settings.speechEnabled = false` wywołanie `popup.onToggleSpeech?("…")` nie wywołuje syntezatora (`synth.texts` puste) i nie zmienia `popup.speechStates` (FR-011). `makeCoordinator` dostaje parametr `speechEnabled: Bool = true`.
- [X] T005 [P] [US1] Dodaj test w `Tests/ReaderToolbarTests.swift`: `ReaderToolbarProxy.itemIdentifiers(speech: false)` nie zawiera `.glossoSpeak` ani `.glossoSpeakStop`, ma o 3 elementy mniej niż `itemIdentifiers(speech: true)` i nie zawiera dwóch `.space` pod rząd; `itemIdentifiers(speech: true)` równa się `itemIdentifiers`; proxy ze `speechVisible = false` zwraca krótszą listę z `toolbarDefaultItemIdentifiers` (FR-005, FR-008).

### Implementation for User Story 1

- [X] T006 [US1] W `Sources/App/GlossoApp.swift` dodaj w `LanguageMenus`, nad wyborem głosu, `Toggle(loc("Czytanie na głos", "Read aloud"), isOn: $store.speechEnabled)` (FR-001). Pierwotnie w `SettingsView.swift`; przeniesione po porażce `SettingsLayoutTests` (research R2).
- [X] T007 [P] [US1] W `Sources/App/GlossoApp.swift` w `LanguageMenus` pokazuj `Picker` „Głos czytania” tylko przy `store.speechEnabled` (FR-006).
- [X] T008 [P] [US1] W `Sources/Settings/OnboardingView.swift` w `usageStep` pokazuj sekcję „Funkcje mowy (opcjonalnie)” tylko przy `store.speechEnabled` (FR-007).
- [X] T009 [US1] W `Sources/Popup/PopupView.swift` dodaj `var speechEnabled: () -> Bool = { true }` i pokazuj `speechButton` w `translationPane` tylko przy `canCopy && speechEnabled()` (FR-004, FR-008).
- [X] T010 [US1] W `Sources/Popup/TranslationPopupController.swift` dodaj `var speechEnabled: @MainActor () -> Bool = { true }` i przekaż je do `PopupView(speechEnabled:)`. W `Sources/App/GlossoApp.swift` ustaw je na `{ [settings] in settings.speechEnabled }` dla obu kontrolerów (panel i okno Tłumacz…). Zależy od T009.
- [X] T011 [US1] W `Sources/Coordinator/AppCoordinator.swift` `togglePopupSpeech(_:)` wraca od razu, gdy `settings.speechEnabled == false` (FR-011).
- [X] T012 [US1] W `Sources/Reader/ReaderToolbar.swift` dodaj `static func itemIdentifiers(speech: Bool)` (bez grupy `.glossoSpeak`, `.glossoSpeakStop` i odstępu `.space` za nimi, gdy `false`), pole `var speechVisible = true` oraz użyj ich w `toolbarDefaultItemIdentifiers` (research R6).
- [X] T013 [US1] W `Sources/Reader/ReaderController.swift` ustaw `proxy.speechVisible = settings.speechEnabled` przed `window.toolbar = toolbar` w `existingOrNewWindow()`, a `toggleReadAloud()` niech wraca od razu, gdy `settings.speechEnabled == false` (FR-005, FR-011). Zależy od T012.

**Checkpoint**: po wyłączeniu i otwarciu okien na nowo nie ma żadnej kontrolki mowy.

---

## Phase 4: User Story 2 – ponowne włączenie przywraca mowę (P2)

**Goal**: przełącznik działa od razu w otwartym czytniku, bez restartu; głos jest zachowany.

**Independent Test**: krok 7 z `quickstart.md` oraz test w `ReaderToolbarTests`.

### Tests for User Story 2

- [X] T014 [P] [US2] Dodaj test w `Tests/ReaderToolbarTests.swift`: na `NSToolbar` z delegatem `ReaderToolbarProxy`, podpiętym do `NSWindow` (żeby pasek utworzył swoje elementy), `setSpeechVisible(false, in:)` usuwa grupę mowy (identyfikatory `toolbar.items` równe `itemIdentifiers(speech: false)`), a `setSpeechVisible(true, in:)` przywraca pełną kolejność `itemIdentifiers`; ponowne wywołanie z tą samą wartością nic nie zmienia. Dodaj w `Tests/SettingsStoreTests.swift` asercję, że zmiana `speechEnabled` nie zmienia `speechVoice` (FR-012).

### Implementation for User Story 2

- [X] T015 [US2] W `Sources/Reader/ReaderToolbar.swift` dodaj `func setSpeechVisible(_ visible: Bool, in toolbar: NSToolbar)`: ustawia `speechVisible`, a gdy stan paska się różni, usuwa (`removeItem(at:)`) albo wstawia (`insertItem(withItemIdentifier:at:)`) trzy elementy grupy mowy na pozycji z `itemIdentifiers` (FR-009).
- [X] T016 [US2] W `Sources/Reader/ReaderController.swift` dodaj `func speechEnabledChanged()`, które woła `toolbarProxy?.setSpeechVisible(settings.speechEnabled, in:)` na pasku otwartego okna. W `Sources/App/GlossoApp.swift` podepnij `settings.onSpeechEnabledChange` tak, żeby wołało `articleReader.speechEnabledChanged()` (kontrakt `AppDelegate` w `contracts/swift-seams.md`). Zależy od T015.

**Checkpoint**: przełączanie w obie strony działa w otwartych oknach.

---

## Phase 5: User Story 3 – wyłączenie w trakcie czytania przerywa odtwarzanie (P3)

**Goal**: wyłączenie modułu natychmiast zatrzymuje dźwięk i przygotowywanie mowy.

**Independent Test**: krok 8 z `quickstart.md` oraz test w `AppCoordinatorSpeechTests`.

### Tests for User Story 3

- [X] T017 [P] [US3] Dodaj test w `Tests/AppCoordinatorSpeechTests.swift`: w trakcie czytania (`synth.gate = StreamGate()`) zatrzymanie wspólnego narratora, czyli to, co robi `onSpeechEnabledChange(false)`, kończy sesję: `popup.speechStates.last == .idle`, `player.stopCount >= 1`, a następne `popup.onToggleSpeech` przy `speechEnabled == false` nie zaczyna nowej (FR-010). Test podpina `settings.onSpeechEnabledChange = { if !$0 { narrator.stop() } }` tak samo jak `AppDelegate`.

### Implementation for User Story 3

- [X] T018 [US3] W `Sources/App/GlossoApp.swift` w `settings.onSpeechEnabledChange` wołaj `narrator.stop()`, gdy nowa wartość to `false`, przed `articleReader.speechEnabledChanged()` (FR-010, research R4). Zależy od T016.

**Checkpoint**: wszystkie historie działają.

---

## Phase 6: Polish

- [X] T019 Uruchom `scripts/test.sh` na macOS; pełny przebieg potwierdza też brak regresji w tłumaczeniu, poprawianiu i czytniku (FR-013). Przebieg 2026-12-02: jedyna porażka to `SettingsLayoutTests.formFitsOnOneScreen`, naprawiona przeniesieniem przełącznika do menu paska. Drugi przebieg tego samego dnia: bez porażek.
- [ ] T020 Przejdź ręcznie scenariusze z `specs/003-disable-speech/quickstart.md` (SC-001–SC-006).

---

## Dependencies & Execution Order

- Phase 1 i Phase 2 przed wszystkim. T003 zależy od T002.
- US1 (T004–T013) zależy tylko od Phase 2. T010 po T009, T013 po T012.
- US2 (T014–T016) zależy od T012 (ta sama lista elementów paska).
- US3 (T017–T018) zależy od T016 (to samo wywołanie zwrotne w `AppDelegate`).
- T007, T010, T016 i T018 zmieniają `Sources/App/GlossoApp.swift`, więc idą po kolei.

## Parallel Example: User Story 1

```text
T004 (Tests/AppCoordinatorSpeechTests.swift) ‖ T005 (Tests/ReaderToolbarTests.swift)
T007 (GlossoApp.swift) ‖ T008 (OnboardingView.swift)
```

## Implementation Strategy

MVP to Phase 1–3: przełącznik ukrywa kontrolki w nowo otwieranych oknach i blokuje start czytania. US2 dodaje działanie w otwartym czytniku, US3 zatrzymanie dźwięku.
