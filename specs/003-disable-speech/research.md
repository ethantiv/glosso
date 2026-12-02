# Research: Wyłączanie modułu mowy

## R1. Gdzie trzymać stan

- **Decision**: `SettingsStore.speechEnabled: Bool`, klucz UserDefaults `speech.enabled`. Brak klucza oznacza `true` (`defaults.object(forKey:) as? Bool ?? true`).
- **Rationale**: tak działają pozostałe ustawienia. `defaults.bool(forKey:)` zwraca `false` dla brakującego klucza, co wyłączyłoby mowę po aktualizacji (FR-002).
- **Alternatives considered**: `defaults.register(defaults:)`. Odrzucone, bo żadne inne ustawienie tego nie używa, a testy tworzą `SettingsStore` na pustych `TestDefaults`.

## R2. Miejsce przełącznika

- **Decision**: `Toggle` w menu paska (`LanguageMenus` w `GlossoApp.swift`), nad wyborem głosu.
- **Rationale**: pierwsza wersja miała przełącznik w sekcji „Ogólne” okna Ustawień. `SettingsLayoutTests.formFitsOnOneScreen` nie przeszedł (2026-12-02): formularz był już na granicy 800 pt. Wybór głosu trafił do menu paska z tego samego powodu, więc przełącznik stoi teraz obok niego.
- **Alternatives considered**: podniesienie limitu w teście. Odrzucone, bo limit wynika z wysokości 13-calowego ekranu.

## R3. Jak zmiana dociera do widoków

- **Decision**: widoki SwiftUI (`SettingsView`, `LanguageMenus`, `OnboardingView`, `PopupView`) czytają `speechEnabled` w `body`, więc Observation odświeża je samo. `PopupView` nie zna `SettingsStore`, dlatego dostaje domknięcie `speechEnabled: () -> Bool` wywoływane w `body`. Odczyt pola `@Observable` wewnątrz domknięcia też jest śledzony.
- **Decision**: część AppKit dostaje zmianę przez `SettingsStore.onSpeechEnabledChange: ((Bool) -> Void)?`, wywoływane w `didSet` tylko przy faktycznej zmianie wartości. `AppDelegate` podpina w nim `narrator.stop()` (przy wyłączeniu) i `articleReader.speechEnabledChanged()`.
- **Rationale**: jedno miejsce, synchronicznie, testowalne bez `AppDelegate`. Kod nie używa nigdzie `withObservationTracking`, więc nie wprowadzam drugiego mechanizmu.
- **Alternatives considered**: `withObservationTracking` w pętli w `AppDelegate` (asynchroniczne, nietestowalne, bo `AppDelegate` kończy się wcześnie pod testami); `NotificationCenter` (więcej kodu na to samo).

## R4. Zatrzymanie trwającego czytania

- **Decision**: `narrator.stop()` z wywołania zwrotnego. Właściciel sesji (panel albo czytnik) dostaje wtedy `.idle` przez `onState`, tak jak przy zwykłym zatrzymaniu, i sam sprząta swój stan (`popupSpeaking`, podświetlenie akapitu).
- **Rationale**: `Narrator.stop()` już to robi („its owner hears `.idle` once more”). Zero nowego kodu w `Narrator`.

## R5. Blokada startu

- **Decision**: `guard settings.speechEnabled` w `AppCoordinator.togglePopupSpeech` i `ReaderController.toggleReadAloud`.
- **Rationale**: to jedyne dwa wywołania `narrator.start`. Blokada w samym `Narrator.start` zostawiłaby `popupSpeaking == true` bez sesji. Model mowy pobiera i ładuje wyłącznie `Narrator.run` (`synthesizer.prepare`), więc ta blokada spełnia FR-011 i SC-005.

## R6. Pasek narzędzi czytnika

- **Decision**: `ReaderToolbarProxy.speechVisible` decyduje, czy `toolbarDefaultItemIdentifiers` zawiera grupę mowy (`.glossoSpeak`, `.glossoSpeakStop` i odstęp `.space` za nimi). Przy zmianie w otwartym oknie `setSpeechVisible(_:in:)` usuwa albo wstawia te trzy elementy (`removeItem(at:)`, `insertItem(withItemIdentifier:at:)`).
- **Rationale**: usunięcie razem z odstępem nie zostawia pustego miejsca (FR-008). Wstawione na nowo elementy powstają w stanie spoczynku (odtwarzanie włączone, zatrzymanie wyszarzone), a narrator jest wtedy zatrzymany, więc stan się zgadza.
- **Alternatives considered**: `NSToolbarItem.isHidden`. Odrzucone, bo odstęp `.space` zostałby widoczny i dwa odstępy zlałyby się w większą przerwę.

## R7. Pobrany model mowy

- **Decision**: bez zmian. Model zostaje na dysku, a `SettingsView` dalej filtruje go z listy modeli tłumaczenia (`SpeechAudio.isSpeechModel`).
