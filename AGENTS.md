# AGENTS.md

## What this is

Glosso is a macOS 26+ menu-bar agent (`LSUIElement`, no Dock icon, Swift 6 strict concurrency). On **double Cmd+C** it translates or grammar-fixes the selection with an LLM and streams the result into a floating panel near the cursor; a copied bare URL opens a translated reader window instead. `README.md` covers only install and build; `docs/DISTRIBUTION.md` owns signing and release details; `fix.md` (Polish) lists known shortcuts and the proper fix for each.

Two load-bearing LLM decisions (`Tests/SanityTests.swift` pins `think: false`, temperature, model, and `keepAlive`): `think: false` is mandatory (Gemma otherwise spends 10–26 s on reasoning tokens for the same translation), and the app uses Ollama's native `/api/generate`, not the OpenAI-compatible `/v1` layer, which doesn't expose `keep_alive`. Exception: speech (`OllamaSpeechClient`, model `lfm3-audio`) must use `/v1/audio/*`, because the native API has no audio fields.

## Commands

XcodeGen generates the Xcode project, and Git ignores it. Edit `project.yml`, never `Glosso.xcodeproj`. Every script regenerates the project first, so new source files are picked up automatically.

```bash
scripts/gen.sh                   # only regenerate Glosso.xcodeproj (xcodegen generate)
scripts/build.sh                 # Debug build → .build/dd/Build/Products/Debug/Glosso.app
scripts/run.sh                   # build, kill the previous Debug instance, launch
scripts/test.sh                  # offline tests → unique .build/TestResults-*.xcresult
scripts/test.sh --adhoc          # same, ad hoc signing (no "Local Self-Signed" cert needed)
scripts/test.sh --live local     # live suites: local (Ollama on :11434 with gemma4:26b-mlx), google (GEMINI_API_KEY), ollama-cloud (OLLAMA_API_KEY)
scripts/package.sh               # Release zip → .build/release/Glosso.zip; outside CI also quits the running Glosso and replaces /Applications/Glosso.app
```

Run a single suite or test:

```bash
xcodegen generate && xcodebuild test -project Glosso.xcodeproj -scheme Glosso \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/dd \
  -only-testing:GlossoTests/AppCoordinatorTests   # one test: …/AppCoordinatorTests/<testName>()
```

Pass/fail counts: `xcrun xcresulttool get test-results summary --path <result.xcresult>`.

To iterate on a `PromptBuilder` prompt without rebuilding, post it straight to Ollama with the app's fixed options (assumes Ollama already runs on 11434; otherwise `EngineManager` spawns its own `ollama serve` on a random free port): `curl -s localhost:11434/api/generate -d '{"model":"gemma4:26b-mlx","prompt":"…","stream":false,"think":false,"options":{"temperature":0}}' | jq -r .response`.

Environment notes:
- `xcodebuild`, `gh`, and network calls fail inside the Claude Code sandbox (`Operation not permitted`, or TLS `OSStatus -26276`). Run them with `dangerouslyDisableSandbox: true`.
- Editor diagnostics such as "Cannot find type X" or "No such module 'Testing'" before a build are SourceKit noise. Trust an actual `scripts/build.sh` or `scripts/test.sh` run.
- A Keychain password prompt during `scripts/run.sh` comes from `codesign` reading the signing key, not from the app.
- `GLOSSO_FORCE_DARK=1` forces dark appearance for checking dark-mode UI by hand.

## Workflow conventions

- The user verifies native Glosso UI manually. Don't drive the app with Computer Use, capture its windows, or synthesize UI gestures. Rely on offline tests and tell the user what to check by hand (`docs/test-sentences.txt` has graded sentences for that). You can check the `docs/` landing page in a browser.
- Put larger changes on a feature branch, not directly on `main`.
- Larger features go through Spec Kit (`/speckit-specify` → `plan` → `tasks` → `implement`): artifacts in `specs/NNN-name/`, branch named `NNN-name`.
- User-facing changes bump `MARKETING_VERSION` in `project.yml` (must stay a quoted `"X.Y.Z"`; CI parses it): minor for features, patch for fixes. Merging a new version into `main` *is* the release: `.github/workflows/release.yml` builds, signs, and publishes it, then a bot commit to `main` updates the download links in `docs/index.html` and `docs/en/index.html`, so pull before branching again.
- `.github/workflows/claude-code-review.yml` reviews a non-draft PR only when it touches `Sources/`, `Tests/`, `TestsIntegration/`, `Vendor/`, `scripts/`, `.github/workflows/`, or `project.yml`, so a docs-only PR without a review is expected. A new push cancels a running review; the next one covers everything since the last successful review. `claude.yml` responds to `@claude` mentions. No workflow builds or tests a PR, so run `scripts/test.sh` before merging.
- Commit messages use `feat:`, `fix:`, `test:`, `refactor:`, `docs:`, and `chore:` prefixes.
- `scripts/package.sh`: signs with the fixed self-signed identity "Local Self-Signed" (see `project.yml`) and does not notarize, so the first launch on another Mac needs a one-time "Open Anyway". It packs with `ditto`, not `zip`, which preserves the code signature and resource forks. CI needs only the signed `.zip`; the local install and launch below that step are hostile to headless environments (`open` fails with LSOpenURLs -10825, and `/Applications` is not writable on the runner).
- Keep the signing identity (`Local Self-Signed`, manual style, no team). macOS pins the Accessibility (TCC) grant to it, so changing it forces every user to re-grant. Hardened runtime is off in Debug and `ENABLE_DEBUG_DYLIB` is `NO`, because library validation otherwise rejects the self-signed test bundle.

## Architecture

**`Sources/Core/Contracts.swift` is the seam.** Modules talk to each other only through the protocols and value types defined there (`LLMClient`, `GenerationBackend`, `HotkeyMonitor`, `PasteboardReading`, `AXSelectionReading`, `TranslationPopupPresenting`, `SelectionReplacing`, `EngineProviding`, `ReaderPresenting`, and others). Tests substitute fakes at exactly these boundaries.

**Composition.** `AppDelegate` (`Sources/App/GlossoApp.swift`) builds the real instances and returns early under XCTest (`XCTestConfigurationFilePath`), so tests never trigger app side effects. It creates two `AppCoordinator` instances that share one `RoutingLLMClient`: one driven by the global hotkey monitor, and one behind the Translator… window.

**Capture flow** (`Sources/Coordinator/AppCoordinator.swift`):
1. `GlobalHotkeyMonitor` passively watches keyDown for the typed character "c" + Command (layout-independent), so the only permission needed is Accessibility. It samples the pasteboard `changeCount` at the *first* press as the baseline. The same monitor resolves the two configurable in-place chords.
2. `captureAndTranslate` polls the pasteboard until `changeCount` rises above the baseline, because the second Cmd+C only triggers the copy. On timeout it falls back to `AXSelectionReader`, but only if the frontmost app's PID still matches the one at the press. As a last resort it retries against `trailingChangeCounts`, pasteboard snapshots taken every 2 s. This covers apps like VS Code, where key events arrive after the copy, so the baseline already reflects it. That retry always streams to the popup and never opens the reader, because its baseline can be seconds old.
3. `route()` sends a bare article URL to the reader (`URLDetector`) and everything else to the popup.
4. In-place chords (`fixGrammarInPlace`) read the selection through AX (falling back to a synthesized Cmd+C), run silently, and paste back through `SystemSelectionReplacer`: a synthesized Cmd+V with clipboard save and restore. Pasting is deliberately not AX-based, because AX replacement reports false success in web and Electron apps. In a terminal, or when the AX selection snapshot no longer matches, the result goes to the clipboard instead.
5. Results are cached per `Action`. A background prefetch of the other action runs **only for the local provider**, because cloud calls spend a metered daily quota.

**LLM layer** (`Sources/LLM/`):
- The prompt layer exists once, in `PromptRunning.swift`: `extension LLMClient where Self: GenerationBackend` implements every `LLMClient` method on top of three transport primitives (`generate`, `streamGeneration`, `prewarm`). A new engine implements only those three.
- `OllamaClient` serves two providers. Without a `keyProvider` it is the local engine. With a `keyProvider` and `OllamaCloudCatalog.baseURL` it is Ollama Cloud: it signs requests and maps failures to the cloud error cases. `GeminiClient` serves Google AI behind the client-side `GeminiRateLimiter`, which blocks rather than fails.
- `RoutingLLMClient` picks the backend per call from `SettingsStore.provider`. It falls back to local (with `modelName`, not the passed model) on the errors listed in `RoutingLLMClient.fallsBack` and when a cloud stream stays silent past a deadline (6 s). The deadline applies only to interactive calls (no `timeout`) and stands down when no local engine is installed; reader runs reach it through `scoped(to:)`. Cloud errors must map to those cases, or the fallback silently stops working.
- Call sites pass `SettingsStore.activeModel`, never `modelName`, because the three engines name models differently.
- `DirectionDetector` (`NLLanguageRecognizer`, constrained to the configured pair) chooses the translation direction in code, with a 0.8 confidence floor. Below the floor it returns `.unknown`, and the prompt falls back to letting the model decide.
- `PolishSpellingRules` and `EnglishGrammarRules` ground the explanations for grammar fixes.

**Reader** (`Sources/Reader/`): `ArticleExtractor` loads the page in a hidden `WKWebView` and runs the vendored Readability.js. `ReaderController` translates in blocks (batched for the cloud), adds a summary and a side chat. Security boundaries live in `ReaderWebSecurity`:
- Page scripts run in an isolated `WKContentWorld`, and markup is sanitized with DOMPurify plus `ReaderSanitizer.js`.
- Script messages are accepted only from the main frame with the matching session ID and an exact key set.
- Iframes are limited to an allowlist of video hosts.

Storage goes through the `ReaderRepository` actor: `ReaderCache` (Caches directory, 1-week TTL, key includes the app version) and `SavedArticleStore` (Application Support, user-chosen retention, pinned entries kept). `ReaderRunContext` freezes provider, model, and language at the start of a run, so a Settings change mid-run can't mix outputs.

**Supporting modules**:
- `Popup/` holds the floating `NSPanel` (`TranslationPopupController`, `FloatingPanel`) and the Translator… window.
- `Engine/` finds or downloads the Ollama binary and pulls models.
- `Settings/` contains `SettingsStore`, which is `@Observable` and UserDefaults-backed. API keys are stored in the Keychain through `APIKeyStore`, one account per provider. The module also holds onboarding.
- `Speech/` reads text aloud: one shared `Narrator` (so the popup and the reader never overlap) streams PCM from `OllamaSpeechClient` into `PCMStreamPlayer`. `SettingsStore.speechEnabled` (a missing key reads as on) hides every speech control and stops the narrator; AppKit parts can't observe the store, so they get the change through `onSpeechEnabledChange`.
- `Update/` checks GitHub `releases/latest`; `Notify/` posts user notifications.

**Bundled JS**: any `.js` file must be listed in `project.yml` with `buildPhase: resources`, because XcodeGen otherwise tries to compile it. A `.js` under `Sources/` must also go in the `Sources` entry's `excludes` (see `ReaderSanitizer.js`). `Vendor/` holds Readability.js and DOMPurify.

**Localization**: UI strings go through `loc("polski", "English")` (`Sources/Core/L10n.swift`). The UI language follows macOS and is fixed per process. It is independent of `PrimaryLanguage`, the user's translation axis.

### App shell and updates

- `AppDelegate.loadedModelLister` (`Sources/App/GlossoApp.swift`) uses `resolvedBaseURL`, not `activeBaseURL`, because status polling must never start `ollama serve`.
- `AppDelegate.applicationDidFinishLaunching` (`localReady`): cloud-only installs never download the engine, so the deadline has nothing to hand work to. Any status other than `.needsDownload` suffices, because the local path provisions the engine on demand and error-triggered fallbacks already use the same threshold. It uses `status`, not `activeBaseURL`, because the latter provisions in place, starts `ollama serve`, and waits up to ~2 min in an uncancellable task that would outlive the very deadline it is meant to gate.
- `MenuBarGlyph`: a template image cannot carry a second color, so the dotted glyph is drawn as a non-template image with `labelColor` for the glyph only. That color resolves at draw time, so it still follows the light or dark menu bar.
- `AppDelegate.applicationDidFinishLaunching` (`ollamaCloud: OllamaClient`) is the same client pointed at the Ollama host and signed, without a limiter, because the cloud meters GPU time, not request count.
- `AppDelegate.applicationDidFinishLaunching` (`!enabled`): the controls are about to disappear, so nothing else would stop a reading session already in progress.
- `AppDelegate.checkForUpdates(announce:)`: `announce` is the manual path. The menu closes on click, so a modal is the only visible answer. Only this path raises the in-progress flag, because a double alert is worth guarding against while the startup check is silent. Sharing the flag with it would gray out the menu item for the whole 60 s `URLSession` timeout behind a captive portal, exactly when the user reaches for it.
- `AppDelegate.checkForUpdates` (`announce`): a failed check must not touch `updateAvailable`, so it cannot retract a version found at startup.
- `AppDelegate.showUpdateAlert`: AppKit maps Escape only to a button titled "Cancel", so a custom title must handle that key manually.
- `GitHubUpdateChecker.check` (`Sources/Update/UpdateChecker.swift`): `nil` means "up to date" and a throw means the check itself failed. The manual path must not report the two alike.
- `UpdateDownloader.download` (`Sources/Update/UpdateDownloader.swift`): a bare `return` would be indistinguishable from success, leaving the user waiting for a download that never came (hence `reportFailure()`).

### Capture, clipboard, and replacement details

- `ReplacementOutput` (`Sources/Capture/SelectionSnapshot.swift`): the stream must end explicitly before it can overwrite the user's selection.
- `SelectionSnapshot`: the type is main-actor-bound and holds the actual AX element, not only the app's PID.
- `PasteboardSnapshot` (`Sources/Replace/PasteboardSnapshot.swift`) saves and restores the whole pasteboard, because a string-only round trip destroys images, files, and RTF the user copied. `capture` copies every flavor of every item, because an `NSPasteboardItem` cannot be written again after its pasteboard changes.
- `SystemSelectionReplacer.savedItems`: survives overlapping calls, so a second `replace` preserves the *user's* clipboard, not translation #1.
- `SystemSelectionReplacer.replace`: when someone else already owns the pasteboard, restoring would overwrite what the user just copied.
- `AppCoordinator.terminalBundleIDs`: a terminal "selection" is a mouse highlight the shell does not replace (Cmd+V appends at the prompt), so the result must never be pasted back there.
- `AppCoordinator.captureAndTranslate`: a copying app clears and writes the pasteboard in two steps, so a poll in between sees a raised `changeCount` with no string yet. Keep polling: only the timeout makes "no text" true.
- `AppCoordinator.captureAndTranslate`: a copy that arrived and stayed non-text for the whole window proves the selection is not text. It deliberately does not consult AX (see `emptyOrNonTextSelectionDoesNotConsultAX`).
- `AppCoordinator.captureViaSyntheticCopy`: save every pasteboard variant, not only the string, because restoring text alone would destroy a copied image or file list.
- `AppCoordinator.captureViaSyntheticCopy`: Cmd+C can legitimately write nothing. A terminal with copy-on-select (the VS Code default) copied the text at mouse-selection time, and copying identical content is a no-op that does not bump `changeCount`, so a strict baseline can never rise although the selection sits on the clipboard. This mirrors the retry after the double Cmd+C in `captureAndTranslate` and gives a second chance against the snapshot from before the whole gesture: it accepts its own copy of the selection but still rejects a pasteboard older than the ring.
- `DoubleCopyDetector.registerCopy` (`Sources/Hotkey/DoubleCopyDetector.swift`): the reset (`lastCopy = nil`) keeps a third quick Cmd+C from forming a second pair with the second press.

### Coordinator details

- `AppCoordinator.popupSpeaking` is true while the shared narrator reads this popup's result, so switching or closing never stops a reader session.
- `AppCoordinator.trailingChangeCounts` is a ring of pasteboard `changeCount` values sampled every 2 s (newest last, depth 3), so the oldest is 4-6 s old once warm. It backs the second capture chance: when event delivery lags the gesture's own copy (the VS Code case, see the retry in `captureAndTranslate`), every baseline sampled in the callback is already post-copy, and only a snapshot from before the whole gesture can prove the pasteboard changed. It is internal (not private) so tests can seed it without running the timer.
- `AppCoordinator.togglePopupSpeech`: errors go through a notification, not `popup.showError`, because that would replace the result the user wanted to hear.
- `AppCoordinator.stream`: a canceled predecessor must not paint. Its synchronous prefix (the update plus the buffered append/finish) would land after the successor's `restartTranslation` and corrupt the panel.
- `AppCoordinator.schedulePrefetch` prefetches only for a resident local model (cloud calls spend the daily budget).
- `AppCoordinator.prefetchOne`: `signature` pins the settings snapshot the prefetch ran under, so a result generated after a mid-flight model or language switch cannot enter the cache under the old stamp.

### Popup details

- `TranslationPopupController.present` (`panel.makeKey()`, `Sources/Popup/TranslationPopupController.swift`): the panel becomes key on open, not after the first click, because the panel controls and the editable source field are useless without the keyboard. Forcing `appearsActive` made an inactive panel look active. `orderFrontRegardless` stays because plain `orderFront` from a background agent can be rejected. `.nonactivatingPanel` keeps the app itself from activating, so the frontmost app stays frontmost and keeps its selection.
- `PopupView.body` (`.environment(\.appearsActive, true)`, `Sources/Popup/PopupView.swift`): the panel becomes key on open but the *app* never activates, and active appearance follows the app. Without this every control draws as in an inactive window: gray labels and a selected verb indistinguishable from the rest.
- `FloatingPanel.init` (`Sources/Popup/FloatingPanel.swift`) uses AppKit's own window shadow, not SwiftUI's: a hand-drawn shadow only has the window's transparent margin to blur into, so it is clipped by the window edge and looks like a hard line. The window shadow renders outside the frame and matches every other window on screen. It is cached, though; see `invalidateShadow()` in the controller.
- `GrammarDiff` (`Sources/Popup/GrammarDiff.swift`): a change made only of whitespace (a model swapping "\n" for " ") is not a fix. Rendered, it would be an invisible clickable fragment, and a pile of them toggles `splitFixView` without changing a word.
- `PopupModel.selectedWord`: the text of the clicked word (or fix) travels with the selection, because diff IDs do not index `segments`.
- `PopupModel.diffSameRuns`: pre-composed flow runs for unchanged diff spans, cached under the same key as `diffParts`. Composing them in the view body re-tokenized the whole text on every hover-triggered evaluation.
- `PopupModel.diffSameRuns` (word IDs): IDs are negative and unique across the whole diff. The tokenizer starts at 0 in each span and change IDs are the non-negative part IDs, so a collision would mix up the selection, the dropdown anchors, and the per-ID cache.
- `PopupModel.toggleDiffHidden`: a view with the diff hidden keys words by token IDs, which overlap the diff's change IDs.
- `PopupView.speechEnabled` is read in `body` so Observation tracks the settings store behind it.
- `PopupView.body` (`.onChange(of: model.text)`): replaced content reshuffles segment IDs and does not deliver `onHover(false)` to removed views. Without the reset a stale ID draws a phantom highlight on an unrelated fragment.
- `PopupView.verbPicker`: case order is load-bearing, because it also drives the background prefetch.
- `PopupView.toggleToneNote` (token): a fresh capture or another tone cycle might have moved on while the model was working.
- `PopupView.gapView`: a gap containing a newline becomes a line break in the layout. Collapsing it to " " glued paragraphs into one flow, so the panel diverged from what Copy pasted.
- `PopupView.changeChunk`: bold next to green, because color alone must never be the only channel carrying a change.
- `PopupView` (dropdown anchor): the dropdown lives in its own child window, so the view's only job is to hand the controller the clicked word's rect in window coordinates. It is reported from the background layer, not an overlay, so it never intercepts a click meant for the word underneath.
- `TranslationPopupController.dropdownPanel`: the alternatives dropdown is a child window because inside the panel it crossed the card's bottom edge, where the panel's own AppKit shadow turned every blur into a hard ring.
- `TranslationPopupController.present` (`frameTarget = nil`): a resize animation the previous panel was still running leaves a target behind, and the first `applyContentSize` compares against it. An identical frame would then skip positioning the new panel.
- `TranslationPopupController.update`: the undo snapshot belongs to the result of one action. Restoring it under another action would put the translation into the fix panel (or the fix into the translation panel) and wipe the wrong action's cache.
- `TranslationPopupController.loadFixReason` (cache): cached even if the user went back in the meantime, because reopening must not issue a second (paid) call, but only while the explained result is still the one on screen.
- `TranslationPopupController.placeDropdown`: the anchor arrives in SwiftUI coordinates (origin top-left of the hosting view, `y` growing down), so the screen `y` is the panel's top edge minus the anchor.
- `TranslationPopupController.placeDropdown` (screen): use the parent's screen, never the child's. A freshly created dropdown still sits at (0,0), so `child.screen` points at the display owning that corner and would clamp the popover to it, away from the panel.
- `TranslationPopupController.applyContentSize` (`screenFrame`): `anchorScreenFrame` goes first. Before `orderFrontRegardless` the panel frame still sits at (0,0), where `panel.screen` answers with the main display and the clamp would pull the popup off the cursor's screen. A `didMove` observer keeps `anchorScreenFrame` current when the user drags the panel elsewhere.
- `TranslationPopupController.applyContentSize` (comparison): compare with the target of the animation in progress, not the mid-animation frame, or every runloop turn restarts the animation.
- `TranslationPopupController.applyContentSize` (`invalidateShadow`): AppKit caches an opaque window's shadow and does not recompute it after a frame change. Without this the shadow keeps the silhouette from before the dropdown enlarged the window.
- `TranslationPopupController.applyContentSize` (`isApplyingFrame`) must outlive the animation: the `didMove` observer fires on every animation step and would otherwise re-anchor the panel from a frame it is still passing through. It is the same guard shape as in the reader chat resize; only the newest animation clears the flag.
- `TranslationPopupController.applyContentSize` (completion): run once at the end, because recomputing the shadow mask on every animation step costs a full window pass per frame.
- `TranslationPopupController.installMonitors` (`ownWindowClickMonitor`): the global monitor never sees clicks in the app's own windows (Settings, reader), so a local counterpart is needed, filtered so a click inside the panel or dropdown does not close the dropdown.
- `TranslationPopupController.installMonitors` (`MainActor.assumeIsolated`): the event is returned outside `assumeIsolated`, because its result type must be `Sendable` and `NSEvent` is not.
- `TranslationPopupController.installFallbackMonitor`: the panel becomes key on open and the global monitor never sees the app's own events, so without a local one Esc would be dead exactly when the tap is unavailable (secure keyboard entry).
- `TranslationPopupController.screen(containing:)` uses `NSMouseInRect`, not `contains(_:)`: the cursor can rest exactly on the frame's max edge, which `contains` excludes, while the mouse-location variant treats the top edge as inside.
- `WordFlow.computed` (`Sources/Popup/WordFlow.swift`, oversized token): a single token wider than the panel would otherwise be placed at full width and clipped. Measuring at panel width lets the text wrap inside its own fragment.

### Reader details

- `ReaderTemplate.markdown` (`Sources/Reader/ReaderTemplate.swift`): escaping runs first, and that is what makes it safe, because afterwards the only tags in the string are the ones the template adds. Lists are handled before the emphasis rules, or the emphasis rule would treat the list marker as an opening asterisk. Bold goes before italic, or `**x**` falls apart into two empty emphases. Both markers must touch the text, as in CommonMark, or "3 * 4 = 12 * 2" would italicize the middle of the sentence.
- `SavedArticleStore.save` (`Sources/Reader/SavedArticleStore.swift`) issues a fresh `savedAt`, so the retention window starts at translation time. A `nil` `pinned` keeps what the stored entry has, so re-translating cannot silently unpin an article. It returns what was stored.
- `SavedArticleStore.setPinned` flips the flag without touching `savedAt`, because pinning is not a re-translation. Unpinning an entry already past its TTL restarts it, or the click would silently destroy the article.
- `SavedArticleStore.write` is atomic, because a truncated file silently loses a pinned entry with no way to recover it.
- `ReaderCache.Entry.pinned` (`Sources/Reader/ReaderCache.swift`) is for `SavedArticleStore` only: a pinned entry never expires. It is optional so existing files still decode.
- `ReaderRepository.sweep` (`Sources/Reader/ReaderRepository.swift`) is housekeeping, so best effort: a failed deletion must not fail the article that triggered it. The entry stays in the index (filtered out of `list`) and is retried on the next sweep.
- `ReaderController.run` (`headText`, `Sources/Reader/ReaderController.swift`) is read before any translation: `summarize` scraped the live DOM, which with parallel block runs would summarize a partly translated article.
- `ReaderController.translateHead`: the two calls are **deliberately sequential**, and the order is load-bearing on a backend that serves one request at a time (the Ollama Cloud free tier). The short title call goes first, so when the slow summary is sent the first block request is already queued ahead of it. Sending both at once would let the summary (41.7 s for 91 tokens, measured there) win the only slot and hold up the first paragraph, which is exactly what this concurrency exists to prevent.
- `ReaderController.run` (`translateHead`): the title and summary paint into their own slots, so they must not hold up blocks. They were the larger part of the wait for the first paragraph on every engine except Flash Lite.
- `ReaderController.applyTitle`: the window and webview are shared between runs, so an overwritten run resuming here after an `await` would paint the previous article's title onto the next one's page.
- `ReaderController.runSeq` keeps the unwinding of an overwritten run from clearing the flag from under the active one.
- `ReaderController.lastEntry` is the complete entry for what is on screen, set only where the entry demonstrably exists, so the pin button cannot act on a partly translated article. A `cache.load` probe would lie after the 7-day TTL.
- `ReaderController.showSavedArticle` (`loadTemplate`): the article expired or was deleted since the list was drawn. The reset already dropped the old page's session, so leaving it would deaden every control on the page, and a fresh page keeps the panel alive.
- `ReaderController.loadTemplate`: a reload wiped the page panel. It is restored here, for every caller and before the content paints, or the article jumps by the panel width and "Translate again" leaves a widened window without a panel in it.
- `ReaderController.insertArticle` (`labels`): always set both, never only on a hit. The control outlives the article, so a `nil` from detection would leave the previous article's codes claiming a language pair this one does not have.
- `ReaderController.applyCinema` (`ignoresMouseEvents`): click-through, because clicking another app activates it and the resign-active path removes the dimmers.
- `ReaderController.applyCinema` (window level): normal level, ordered just below the reader. Settings, onboarding, and the floating popup stay above the dimmers by themselves, and activation preserves order within the app's level.
- `ReaderController.pushSavedList` uses calendar-day boundaries, not elapsed 24 h: yesterday at 23:00 must read as "yesterday" at 09:00.
- `ReaderController.languageHypotheses` is the single recognition recipe (tag stripping, 40-char threshold, 6000-char cap, 3 hypotheses). `languageLabels` and `isConfidently` read from it, so a tuning change cannot make the two gates diverge.
- `ReaderController.countsTowardAbort`: two consecutive failures abort the whole article. That is right when the engine is down and wrong when the model merely refused a fragment: RECITATION on adjacent verbatim paragraphs would halt an article that translates fine.
- `ReaderController.batchSize` is per model, not per provider: a live sweep over the real reader corpus showed the two Gemini models limit opposite things, so one number cannot serve both. The per-model values and their reasons live in the catalogs. Locally it stays 1: measured wall time per block is flat (2.95 s at one block, 2.28 s at ten, 2.87 s at twenty), the best point sits inside the noise band the sweep itself measured, so batching buys nothing here while multiplying the blast radius of a rejected batch.
- `ReaderController.translate` (`consecutiveBatchFailures`): the setting says cloud, but `RoutingLLMClient` might silently serve from Ollama, which holds the format much worse.
- `ReaderController.translate` (`translateBlocks`): a batch that throws or fails the round trip is rejected whole and costs no failure, and its blocks are retried one by one below.
- `ReaderController.translate` (`html`): an empty result must still un-dim its block, so re-apply the original.
- `ReaderController.setChatPanel` (`chatShiftX`): undoes the left shift from opening, clamped to the screen. Otherwise every open/close near the right edge would walk the window left by the panel width.
- `ReaderController.nextReadChunk`: the title, then each block in order. A block still being translated is awaited, not skipped, because reading the original in its place would switch language mid-article.
- `ReaderController.setMode`: store it even without a webview to talk to, or the control and the flag diverge and the next click does nothing.
- `ReaderController.pushPanelState` (`usable`): the actual width granted by clamping to the screen. A fixed page margin squeezed the article by the full panel width even when the window could only grow by a fraction. Below half the nominal width the measured value is useless ("0px" is true in JS and would zero the panel entirely, for example, in an already maximized window), so nothing is sent and the page's default 340 px overlaps the article.
- `ReaderController.pushPanelState` (mode): send the mode before opening, because the `glossoSetChat` focus guard reads the class set by `glossoPanelMode`. On close the mode is not sent at all, because `glossoPanelMode('chat')` would focus the input of the panel being hidden.
- `ReaderController.windowWillClose`: otherwise the next `showLibrary` skips the restore and the refresh item re-translates the closed article.
- `ArticleExtractor.extract` (`mediaTypesRequiringUserActionForPlayback`, `Sources/Reader/ArticleExtractor.swift`): macOS lets a `WKWebView` autoplay with sound by default, and this view is never on screen.
- `ArticleExtractor.runReadability`: a page exception (no `<body>` in an XML feed, a throw from Readability) means "no article yet", not a failed load.
- `ReaderTemplate.batchByteBudget` stays below `GeminiClient.outputTokenLimit`, so a batch's `numPredict` never hits the clamp and truncates the answer. At the largest batch any catalog asks for (20) that is min(4640, 8192), structurally unreachable. It is also each batch's second throttle: at the measured corpus average of 192 bytes per block it fits ~20 blocks, so it stops binding exactly where the largest batch size sits, while silently shrinking batches in articles above the average.
- `ReaderTemplate.batches`: greedy packing under a count and byte limit. An oversized block gets its own batch instead of being split. The count ramps 1, 2, 4, … up to `maxCount` instead of starting there: the first request carries one block, so something paints while the big batches are still packing. Measured on Gemma, this moves the first paragraph from ~26 s to ~7 s. The ramp is a geometric prefix, so it costs a constant handful of extra requests once per article, not a fraction of them, and with `maxCount` 1 it degenerates to today's per-block behavior.
- `ReaderToolbarProxy.toolbar(_:itemForItemIdentifier:)` (refresh, `Sources/Reader/ReaderToolbar.swift`): remember only the item that actually lands in the bar. The palette copy would take over mutations meant for the live one.
- `ReaderToolbarProxy.button`: `isEnabled` belongs to the controller. Left enabled, the toolbar's own validation re-enables every item whose target responds to its action (this proxy does), and the refresh button would come back mid-translation.
- `ReaderWebSecurity.videoHosts` (`Sources/Reader/ReaderWebSecurity.swift`) is the single copy of the allowlist: the template's CSP and the sanitizer are both generated from it.

### LLM layer details

- `SettingsStore.provider` (`Sources/Settings/SettingsStore.swift`) selects the engine that handles prompts. The default stays local: the cloud is opt-in because it sends text to Google.
- `ModelOutput` (`Sources/LLM/ModelOutput.swift`) strips what the model wraps around an answer: markdown fences and an echoed prompt wrapper, in any nesting order. It lives in the prompt layer so every backend's answer is cleaned once in `PromptRunning`, not at each call site, where a forgotten strip brings back a literal `<block>` wrapper that Flash Lite is known to echo. `ModelOutput.peelWrapper` anchors both ends and requires the same tag on both sides, so a legitimate inline tag is never taken for a wrapper.
- `RoutingLLMClient` (`Sources/LLM/RoutingLLMClient.swift`): `StreamProgress` decides who owns the popup once, under one lock, so a token and the deadline can never both win. `Mutex` is noncopyable, so the two racers reach it by reference.
- `RoutingLLMClient.localModel`: callers pass the active (possibly cloud) model name, which Ollama would not recognize.
- `RoutingLLMClient.deadline`: a cloud model that silent is worse than a local one. gemini-3.5-flash-lite answers a 43-token prompt in ~30 s and returns the whole stream at once, so nothing reports an error and the popup stands still.
- `RoutingLLMClient.localReady` is asked only right before the deadline fires, because resolving the engine can start it. The cloud is sold as the no-download path, so handing over on such installs would turn a slow answer into no answer.
- `RoutingLLMClient.generate`: losing the claim means the popup already has the local model, and a late token would land in the middle of its answer. A restart mid-stream would duplicate what the popup already shows. Long reader calls carry their own timeout and legitimately run for minutes, so only interactive queries get a deadline. The deadline covers only the first token, because a stream that has already emitted tokens can pause as long as needed. Once the stream emits a token, the timer no longer applies; waiting on it too would hold every finished cloud answer open until the deadline.
- `RoutingLLMClient.onFallback`: `longForm` tells the reader's own calls (they have a timeout) from interactive queries, so a handover from a popup capture cannot rename the engine of an article the cloud is still translating.
- `RoutingLLMClient.fallsBack` lists the failures the local engine can still serve; anything else is a real problem with the request.
- `BlockBatchParser.parse` (`Sources/LLM/BlockBatchParser.swift`) scans instead of anchoring, so prose, code fences, or an echoed wrapper around the segments cost nothing. It returns `nil` unless every ID comes back exactly once, in the order sent, with non-empty content.
- `PromptBuilder.humanizeDirective` (`Sources/LLM/PromptBuilder.swift`): block prompts append it after the instruction and before the wrapped input, so every reader request shares a prefix and Ollama's KV cache skips the prefill.
- `PromptBuilder.buildBatchTranslation`: many blocks per request. `seg` is deliberately not an HTML tag Readability might emit, so it never nests in itself.
- `PromptBuilder.readerHumanizer`: pass-through, tag rules, and HTML entities take precedence over the humanizer. innerHTML text carries `&amp;`/`&nbsp;`, and a literal reading of the semicolon ban would cut their `;` and break the block.
- `PromptBuilder.buildExplainFix`: `original` is no longer embedded. Giving both texts let the model reconstruct the whole diff and narrate every earlier fix too.
- `PromptBuilder.quoted` is for fragments inserted into the instruction's quoted prose ("...the word "X"..."): a quote character inside the fragment would end the quote and push the rest of the fragment into the instruction itself, outside the content fence.
- `LLMClient.longFormTimeout` (`Sources/LLM/PromptRunning.swift`): reader calls generate whole articles block by block, and 60 s is not enough.

### Gemini client details

- `GeminiClient.makeRequest` (`Sources/LLM/GeminiClient.swift`) sends the key in a header, not `?key=`, so it stays out of proxy and server access logs. The path is concatenated, not built with `URL(string:relativeTo:)`, because the colon in "model:method" parses as a scheme.
- `GeminiClient.generate`: a 200 response can still carry an error in its body, and surfacing it keeps a wrapped 429/5xx on the fallback path. A refusal must never look like an empty success. It comes in two shapes: per candidate (SAFETY/RECITATION/PROHIBITED_CONTENT) and at prompt level, where the response carries `promptFeedback` and no candidates at all. No reason and nothing to show is a broken response, not a refusal. The key is checked first and the ticket taken once: an unsent request must not consume quota, and a retried one is still one request.
- `GeminiClient.mapFailure`: 401 alongside 403, because a revoked key comes back as UNAUTHENTICATED and must also reach the invalid-key fallback. 5xx ("model is overloaded") is routine on the free tier, and the local engine can serve it.
- `GeminiClient.outputTokenLimit` is the `outputTokenLimit` from GET /v1beta/models; the byte-derived limit in `translateBlock` can exceed it.
- `GeminiClient.maxRetryDelay`: beyond it the local model answers faster than a retry.
- `GeminiClient.refundingOnUnsent`: a request that never left the machine (or was canceled before sending) must give its slot back to the day, the same rule the limiter applies on cancellation during its own minute-window wait.
- `GenerationConfig.thinkingConfig` (`Sources/LLM/GeminiModels.swift`) is the cloud counterpart of Ollama's `think:false` and just as critical: the default costs 10-26 s per request.
- `GeminiResponse.PromptFeedback`: a prompt-level refusal arrives here instead of as a candidate. The response has no `candidates` at all, so `finishReason` alone would miss it.
- `GeminiResponse.error`: an error envelope delivered with HTTP 200, Gemini's shape for a mid-stream failure. Without the field it decodes as a chunk of all nils and the real cause is lost as `.malformedStream`. `GeminiErrorEnvelope.Failure.translationError` is the routing-layer error this in-body failure maps to, so a 429/5xx wrapped in a 200 still triggers the fallback.
- `GeminiErrorEnvelope.isInvalidKey`: Google reports a bad key as 400 INVALID_ARGUMENT with that reason, not 403.
- `GeminiRateLimiter` (`Sources/LLM/GeminiRateLimiter.swift`) is a client-side throttle for the free tier. It blocks instead of failing, because `ReaderController` aborts an article after two consecutive failures. A prompt larger than the whole per-minute budget can never fit, so `acquire` lets it through on an empty window and leaves the verdict to the server.
- `GeminiRateLimiter.currentDay`: Google's daily limits reset at midnight Pacific time, not in the user's zone.
- `GeminiRateLimiter.Key` values carry a model ID suffix, because Google's free tier counts each model separately.
- `GeminiRateLimiter.acquire` waits for room in the model's minute limit, then reserves a slot and returns a ticket. It throws only on the daily limit, because waiting cannot fix that. Cancellation during the wait refunds the day's slot, because the request never went out.
- `GeminiRateLimiter.refundDaily` is guarded by the day: a wait that crossed the Pacific day boundary must not spend a slot of the new day.

### Ollama client details

- `OllamaClient.makeRequest` (`Sources/LLM/OllamaClient.swift`) sends the key in a header, not a query parameter, so it stays out of proxy and server access logs.
- `OllamaClient.keyProvider`: non-empty means a cloud instance. It signs every request and reports failures as cloud errors accepted by `RoutingLLMClient.fallsBack`, so a dead key hands over to the local engine instead of showing a raw 401.
- `OllamaClient.bodyError`: a 200 with `{"error":...}` is Ollama's shape for a failure *during* generation. Headers go out as soon as the request is accepted, so capacity and model-loading trouble arrive in the body. The request itself was valid, so in the cloud it must land on a case `fallsBack` accepts. None of those carries a message, so the text is dropped there.
- `OllamaClient.generate`: status decides first, because a cloud 401 body also decodes as an error message, and `.ollamaError` never falls back. It is not a catch-all: on a cloud instance `.cloudUnreachable` triggers the fallback while a canceled call must not.
- `OllamaClient.statusError`: `message` is the server's own `{"error":...}` body, the only thing that names a retired or misspelled model, the failure the hardcoded default cloud model is most exposed to. A 4xx means the request is wrong, so there is deliberately **no** fallback: handing over would hide a dead model ID forever.
- `OllamaSpeechClient` (`Sources/LLM/OllamaSpeechClient.swift`) is the speech side of the local engine. Audio goes only through Ollama's OpenAI-compatible `/v1/audio/*` routes; the native API still answers the version, model, and `keep_alive` checks that `/v1` does not.
- `OllamaSpeechClient.prepare`: decode into a struct, not `[String: String]`, because one extra non-string field would otherwise read as "engine too old". An older server answers `/v1/audio/*` with a bare text 404, indistinguishable from a missing model. `/v1/audio/*` ignores `keep_alive`, so an empty native generate loads the model and sets how long it stays.
- `OllamaCloudCatalog` (`Sources/Engine/OllamaCloudCatalog.swift`) is Ollama's own cloud, reached through the same `/api/generate` the local engine serves. It has no model list: `/api/tags` on the host answers without authentication, and Ollama retires cloud models on a published schedule. `OllamaCloudCatalog.batch` is one number for all models, measured on Gemma, because the host serves 19 models and sweeping each is out of the question. It stays at 5 because the sweep disproved the reason for raising it: Ollama Cloud bills GPU *time*, and measured wall time is flat (~2 s per block from batch 5 to 40), so a larger batch buys ~nothing in the measured currency. Prompt tokens per block fall ~42% over that range but are evidently a small part of the bill, or wall time would have moved with them.
- `CloudModelCatalog` (`Sources/Engine/CloudModelCatalog.swift`): `defaultID` is Gemma, not Flash Lite. On the free tier flash-lite needs ~30 s for a 43-token prompt and returns the whole stream at once, while Gemma answers in ~1 s and streams live. `default` picks by ID, not index, so inserting a row cannot silently change the default model.
- `Entry.readerHumanizer` is the reader's humanizer level, measured on Gemma 26B: the full directive adds ~1,040 prompt tokens per request, the light one ~720. Gemma's 16k TPM limit fits ~5 light batches per minute or ~4 full ones, while Flash Lite with 250k does not notice.
- `CloudModelCatalog.readerHumanizer(for:)`: values were measured live on both models over the real reader corpus, then trimmed with margin. Neither model broke the `<seg id>` round trip in the range tested (Gemma clean to 40, Flash Lite to 80), so these are latency and blast-radius choices, not correctness thresholds. Flash Lite gets 20 because its cost is nearly constant per call (11.9 s at 5 blocks, 24.3 s at 80) and its scarce resource is the day's 500 requests, of which a long article eats 16% at 5 blocks. Gemma gets 10 because its cost grows almost linearly (16.6 s at 5, 68.3 s at 20), so a larger batch mostly means a longer wait before the first block. The fallback is `.full`, not the default entry: an unknown ID is a local or Ollama Cloud model, and both take the full directive.

### Engine and secrets

- `OllamaEngineDownloader.install` (`Sources/Engine/OllamaEngineDownloader.swift`): TLS protects the transfer, and this check protects against a swapped archive. The binary is about to be executed, so it must carry an intact signature from Ollama's own Developer ID team (plain `--verify` would accept any ad hoc re-signature). Team 3MU9H2V9Y9 is "Infra Technologies, Inc" (Ollama). It unpacks with `ditto`, not `unzip`, which preserves signature-covered metadata (`scripts/package.sh` relies on the same property for its own zip), so a harmless extraction artifact is not mistaken for tampering.
- `APIKeyStore` (`Sources/Settings/APIKeyStore.swift`): cloud API keys live in the Keychain as the app's only secrets; UserDefaults would hold them in a plain plist. `save` returns false when the Keychain rejected the write (locked keychain, ACL denial), and the caller must report it, or the field keeps showing a key that disappears after a restart.
- `SettingsStore.loadGoogleAPIKey` (`Sources/Settings/SettingsStore.swift`) loads one Keychain key, once, only for a `SecureField` actually on screen. Nothing else needs it: the cloud `GeminiClient` and `OllamaClient` call `APIKeyStore.read` themselves on every request, so these two properties exist only to feed the fields. Reading in `init` cost every launch two Keychain reads, and on a self-signed build whose signature changes with each release that is two password prompts, even with the local engine that shows neither field.
- `SettingsStore.reportKeySave`: a silently dropped key would surface only after a restart as `.missingAPIKey` with no hint why. A `SecureField` saves on every keystroke, so the notification fires only on the ok-to-failure transition (with a fixed identifier), or a permanently broken Keychain would post one per typed character.
- `SettingsStore.onSpeechEnabledChange`: AppKit parts (the reader toolbar, the narrator) cannot observe the store the way SwiftUI views do.
- `SettingsStore.keepAliveMinutes` applies to the local engine only: cloud hosts ignore `keep_alive`.
- `SettingsStore.init` must not use `bool(forKey:)` for `speechEnabled`: a missing key has to read as on, or an update would switch speech off.
- `EngineManager.resolved` (`Sources/Engine/EngineManager.swift`) keeps the resolved engine together with its base so liveness can be re-checked: the user might quit Ollama.app or a started `serve` process might stop, and blindly serving a remembered URL would break every call until the app restarts.
- `EngineManager.startTask` is one shared in-flight start for both entry points: a second parallel `serve` would kill the first through `box`.
- `EngineManager.resolvedBaseURL` returns the already-resolved engine without provisioning it, so polling can never start `ollama serve`.
- `EngineManager.ensureEngine` is truly idempotent: a live engine, reused *or already started*, must not be started a second time, and a second parallel caller joins the first instead of racing it next to the reachability check. The task creator's `defer` might not have run yet, and `start` must not rejoin a task that failed.
- `EngineManager.resolve(download:)`: a non-nil `progress` allows downloading the engine; a translation call never downloads anything.

### Settings UI details

- `ConfiguringView.scheduleFit` (`Sources/Settings/SettingsView.swift`) never runs during a layout pass: resizing a window from its own layout is a recursion that overflowed the stack in the popup. The next runloop turn is also when new content can be measured.
- `ConfiguringView.fitWindowToContent`: a window not yet on screen has no ceiling to clamp to, so retry on the next turn instead of remembering a height measured against the window's own current size, which would pin it for good. Measure from the window itself: `frameRect(forContentRect:)` does not account for the title bar here and clips the last row.
- `SettingsWindowSizing.formContentHeight`: a grouped `Form` leans on scrolling, and a scroll view under a concrete proposal reports the window's height, not the content's. The real number comes from the document view, the only place AppKit keeps it.
- `SettingsWindowConfigurator` handles three things the Settings scene does not: an `LSUIElement` app's window must follow the active Space; the system-composed title ("Glosso Settings") comes from an unlocalized bundle even on a Polish system; and the `Settings` scene ships without `.resizable` regardless of `windowResizability`, so the zoom button stays dead and the form cannot be enlarged, which rules out "supports any window size".
- `SettingsView.installedModelChoices` and `OnboardingView.modelChoices` (`Sources/Settings/OnboardingView.swift`): the active choice is always in the list, even before it is installed or downloaded. A choice without a matching tag leaves the picker empty and nothing on screen names the model in use.
- `OnboardingView.downloadSpeechModel` is separate from `download`: the speech model must never become the active translation model.
- `OnboardingView.download`: a silent row rollback read as success, and the user would move on with no model installed.
- `ModelCatalogList.body` (`Sources/Settings/ModelCatalogList.swift`) uses an `HStack`, not `LabeledContent`: `LabeledContent` hands the row label to the controls as their accessibility name, so every Download and Delete button would be read as the model name instead of the action.
- `downloadModel` (`Sources/Settings/ModelDownload.swift`): progress is summed over layers, keyed by each line's status (which carries the layer digest). A single layer's `completed/total` is not the pull, and a small layer finishing first would show a full bar for the whole blob.
- `OllamaModelLister.parseDate` (`Sources/Settings/OllamaModelLister.swift`): Ollama stamps 5-6 fractional digits, which `ISO8601DateFormatter` rejects. Seconds are precise enough.

### Speech details

- `PCMStreamPlayer` (`Sources/Speech/PCMStreamPlayer.swift`) plays the speech model's PCM stream as it arrives. `AVAudioPlayer` would need the whole file (seconds of silence on a long answer), and the stream's WAV header carries placeholder sizes that cannot be trusted.
- `PCMStreamPlayer.pause`: every node call is guarded by `attached`, because `AVAudioPlayerNode` throws an exception when used outside the engine, and the narrator calls `stop()` before anything is queued.
- `PCMStreamPlayer.generation` is bumped by `stop()` so completions of buffers it discarded do not count toward the next session.
- `PCMStreamPlayer.enqueue`: `@Sendable` keeps the closure off the main actor, because AVFoundation calls it on its own render thread. The player lives as long as the app, so a strong capture costs nothing.
- `Narrator.lookahead` (`Sources/Speech/Narrator.swift`): generation runs about 4 times faster than playback. Above this much queued audio it waits instead of fetching more text, so a paused article does not synthesize to the end in the background.
- `Narrator.start`: `next` hands out text to read, one chunk per call and `nil` at the end, and might wait (the reader waits for a block still being translated). `language` fixes the voice for the whole session, because a short chunk ("OK.", a quoted name) misdetected on its own would switch accent mid-text. `nil` detects per chunk.
- `SpeechAudio.sampleRate` (`Sources/Speech/SpeechAudio.swift`): `/v1/audio/speech` with `response_format: pcm` streams 16-bit little-endian mono at this rate.
- `SpeechAudio.minimumEngineVersion` is the oldest engine on which all speech endpoints were verified; `/v1/audio/speech` alone dates from 0.40.8.
- `SpeechAudio.isSpeechModel`: Ollama lists the model as `lfm3-audio:<tag>`. It cannot translate text, so the translation model pickers hide it.
- `SpeechAudio.spellingOutNumbers`: the model reads digits with an English accent in every other language ("1989" came back as "W następstwie tego roku"), so numbers go to it as words. `%` gets a word only in Polish, because that is the language where it was measured.

## Tests

- Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`), not XCTest. Files need `@testable import Glosso`. Name suites `<Feature>Tests`.
- `Tests/` is offline and deterministic. Use the fakes in `Tests/Support/`: `CoordinatorFakes` for the protocol seams, `MockURLProtocol` to stub `URLSession` for the HTTP clients, `ManualTestClock` for time, and `TestResources` (`TestDefaults`, `TestDirectory`, `TestPasteboard`) for self-cleaning UserDefaults, temp directories, and pasteboards. Default tests never touch the network or the Keychain.
- Tests that assert on `loc()` output must pin the language with `L10n.$override.withValue(.polish) { … }`, because the default follows the machine's language.
- `TestsIntegration/` is a separate `GlossoLiveTests` target and `GlossoLive` scheme. It runs only through `scripts/test.sh --live …`, and missing keys or services fail the run.
- `Tests/AppCoordinatorSpeechTests.swift` (`switchingSpeechOffStopsReading`): `Narrator.start` stops the player itself, so only a stop after that point (`stopsBefore`) proves the setting switch caused it.
- `Tests/AppCoordinatorTests.swift` (`aSecondDoubleCopyTearsDownTheInFlightStream`): the first capture is suspended mid-stream and the second only polls (`readyAfterAttempts = nil`), so it neither streams nor muddies the token list. After cancellation the first one resuming must not append "late".
- `Tests/AppCoordinatorTests.swift` (`doesNotPrefetchOnTheCloudProvider`) waits for every prefetch that might have been scheduled before asserting none was, because the cloud counts every request, speculative fixes included.
- `Tests/ReaderTemplateTests.swift` (`scriptExposesTheReadAloudView`): read-aloud asks the page for blocks under that name, so renaming it would silence the feature. It reads the article, not the photo captions registered beside it as blocks. The expression is escaped once for Swift: the page must receive the whitespace class, not a literal "s".
- `Tests/ReaderToolbarTests.swift` (`speechGroupFollowsTheSetting`): the toolbar must be in a window, or it does not build its items.
- `Tests/ReaderWebSecurityTests.swift` (isolated-world subframe test): the test subframe deliberately gets access to the isolated world. In production only the main frame is bootstrapped.
- `Tests/SavedArticleStoreTests.swift` (`backdate`): the store stamps `savedAt` on write, so expiry tests rewrite the stored file's date directly. Cleanup pre-filters by mtime, so an aged entry must also look aged on disk.
- `Tests/SettingsLayoutTests.swift` (`formFitsOnOneScreen`): the key readers are empty, because the `SecureField` views in the cloud sections read the Keychain on appearance, which on a re-signed build shows a login-password dialog and stalls the run. The measured layout is the same. The view must be in a window, or SwiftUI does not lay out the scroll content and the document view measures zero.
- `Tests/SpeechAudioTests.swift` (`chunksRespectTheLimit`): capitalized, because the sentence tokenizer does not split on ". s", so lowercase starts would read as one sentence.
- `TestsIntegration/GeminiLiveTests.swift` (`catalogModelsAreServedByTheAPI`): `maxOutputTokens` is clamped to this constant, because above a model's own ceiling the API rejects every call that sets the limit.
- `TestsIntegration/OllamaCloudLiveTests.swift` (`theCloudAcceptsTheLockedGenerationOptions`): `think:false` is undocumented on the cloud host and gemma4:31b advertises thinking. If it were rejected outright, this call would fail, not merely run longer.
