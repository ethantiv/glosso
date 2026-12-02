# Implementation Plan: Wyłączanie modułu mowy

**Branch**: `003-disable-speech` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/003-disable-speech/spec.md`

## Summary

Menu paska dostaje przełącznik „Czytanie na głos”. Po jego wyłączeniu znikają wszystkie kontrolki mowy (głośnik w panelu i w oknie Tłumacz…, przyciski odtwarzania i zatrzymania w czytniku, wybór głosu w menu paska, sekcja modelu mowy w konfiguracji wstępnej), a trwające czytanie milknie.

Podejście: jedno pole `SettingsStore.speechEnabled` (domyślnie `true`). Widoki SwiftUI czytają je bezpośrednio, więc reagują same. Część AppKit (pasek narzędzi czytnika, wspólny `Narrator`) dostaje zmianę przez jedno wywołanie zwrotne `SettingsStore.onSpeechEnabledChange`, podpinane w `AppDelegate`. Szczegóły są w [research.md](research.md).

## Technical Context

**Language/Version**: Swift 6, ścisła współbieżność

**Primary Dependencies**: SwiftUI i AppKit (macOS 26+), Observation

**Storage**: UserDefaults, klucz `speech.enabled` (brak klucza oznacza `true`)

**Testing**: Swift Testing (`scripts/test.sh`), offline, z atrapami z `Tests/Support/`

**Target Platform**: macOS 26+, Apple Silicon

**Project Type**: aplikacja desktopowa w pasku menu (`LSUIElement`)

**Performance Goals**: czytanie milknie w ciągu 1 s od wyłączenia (SC-004); `Narrator.stop()` działa synchronicznie

**Constraints**: formularz Ustawień musi się zmieścić w limicie wysokości z `SettingsLayoutTests` (800 pt); przy wyłączonym module żadnego żądania syntezy ani pobierania modelu mowy (SC-005)

**Scale/Scope**: 1 pole ustawień, zmiany w 8 plikach źródłowych, testy w 4 plikach

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` to niewypełniony szablon, więc nie definiuje bramek. Zamiast niego obowiązują zasady z `CLAUDE.md`:

| Zasada | Status |
|---|---|
| Moduły rozmawiają przez `Contracts.swift` (protokoły bez zmian) | ✅ |
| Teksty UI idą przez `loc()` | ✅ |
| Testy offline (Swift Testing, atrapy na szwach) | ✅ |
| Zmiana widoczna dla użytkownika podnosi `MARKETING_VERSION` (minor: 0.29.0 → 0.30.0) | ✅ (zadanie w tasks) |
| Formularz Ustawień mieści się na jednym ekranie (`SettingsLayoutTests`) | ✅ przełącznik jest w menu paska, formularz bez zmian (research R2) |

Po fazie 1 status się nie zmienił.

## Project Structure

### Documentation (this feature)

```text
specs/003-disable-speech/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── swift-seams.md
└── tasks.md             # /speckit-tasks
```

### Source Code (repository root)

```text
Sources/
├── Settings/SettingsStore.swift        # + speechEnabled, + onSpeechEnabledChange
├── Settings/OnboardingView.swift       # sekcja mowy tylko przy włączonym module
├── App/GlossoApp.swift                 # przełącznik w menu paska; wybór głosu tylko przy włączonym module; podpięcie wywołania zwrotnego
├── Popup/PopupView.swift               # głośnik tylko przy włączonym module
├── Popup/TranslationPopupController.swift  # przekazuje `speechEnabled` do widoku
├── Coordinator/AppCoordinator.swift    # togglePopupSpeech nie startuje przy wyłączonym module
├── Reader/ReaderToolbar.swift          # lista elementów bez grupy mowy; wstawianie i usuwanie grupy
└── Reader/ReaderController.swift       # toggleReadAloud nie startuje; speechEnabledChanged()

Tests/
├── SettingsStoreTests.swift            # domyślna wartość, zapis, wywołanie zwrotne
├── AppCoordinatorSpeechTests.swift     # wyłączony moduł nie zaczyna czytania
├── ReaderToolbarTests.swift            # lista elementów bez grupy mowy
└── SettingsLayoutTests.swift           # bez zmian; musi nadal przechodzić

project.yml                             # MARKETING_VERSION "0.30.0"
```

**Structure Decision**: istniejący układ modułów. Żadnych nowych plików źródłowych ani typów.

## Complexity Tracking

Brak naruszeń.
