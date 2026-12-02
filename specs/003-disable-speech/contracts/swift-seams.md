# Kontrakty: szwy Swift

Protokoły w `Sources/Core/Contracts.swift` zostają bez zmian.

## `SettingsStore`

```swift
/// Off hides every speech control and stops the narrator.
var speechEnabled: Bool   // UserDefaults "speech.enabled", a missing key reads as true

/// Called after `speechEnabled` actually changes; AppKit parts can't observe the store the way SwiftUI does.
@ObservationIgnored var onSpeechEnabledChange: ((Bool) -> Void)?
```

## `PopupView` i `TranslationPopupController`

```swift
// PopupView
var speechEnabled: () -> Bool = { true }   // read in `body`, so Observation tracks the store behind it

// TranslationPopupController
var speechEnabled: @MainActor () -> Bool = { true }   // AppDelegate sets it to { settings.speechEnabled }
```

Głośnik w nagłówku wyniku pojawia się tylko wtedy, gdy `canCopy && speechEnabled()`.

## `AppCoordinator`

`togglePopupSpeech(_:)` nic nie robi, gdy `settings.speechEnabled == false`.

## `ReaderToolbarProxy`

```swift
/// Set before the toolbar asks for its defaults.
var speechVisible = true

static func itemIdentifiers(speech: Bool) -> [NSToolbarItem.Identifier]   // without the read-aloud group when false

/// Inserts or removes the read-aloud group (two buttons and the space after them) in an open window.
func setSpeechVisible(_ visible: Bool, in toolbar: NSToolbar)
```

## `ReaderController`

```swift
/// Re-reads `settings.speechEnabled` and shows or hides the toolbar's read-aloud group.
func speechEnabledChanged()
```

`toggleReadAloud()` nic nie robi, gdy `settings.speechEnabled == false`.

## `AppDelegate`

```swift
settings.onSpeechEnabledChange = { enabled in
    if !enabled { narrator.stop() }
    articleReader.speechEnabledChanged()
}
```
