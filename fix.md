# Błędy do naprawienia

Niedokończone rozwiązania, które wcześniej usprawiedliwiał komentarz w kodzie. Komentarze usunięto; każdy wpis opisuje właściwą naprawę.

## High

### `Sources/Coordinator/AppCoordinator.swift`

- [ ] **`AppCoordinator.captureViaSyntheticCopy`** – Całą ochroną jest okno pierścienia ~4–6 s: kopia przy zaznaczeniu starsza od niego zawodzi, a niezwiązana kopia w jego obrębie zostanie przyjęta, bo na schowku nic ich nie odróżnia; proper fix: realny odczyt zaznaczenia przez AX. Oryginalny komentarz: „ponytail: the ring's ~4-6s window is the whole guard — a copy-on-selection older than it fails, an unrelated copy inside it is accepted. Nothing on the pasteboard can tell the two apart; only a real selection read (AX) could.”.

### `Sources/Speech/SpeechAudio.swift`

- [ ] **`SpeechAudio.spellingOutNumbers`** – Tylko mianownik liczebnika głównego („w tysiąc dziewięćset osiemdziesiąt dziewięć roku”, „1,25 zł” bez „złotych”), bez deklinacji; proper fix: przejść w polskim na natywny syntezator, jeśli to będzie raziło. Oryginalny komentarz: „shortcut: cardinal nominative only ("w tysiąc dziewięćset osiemdziesiąt dziewięć roku", "1,25 zł" without "złotych"), no declension — switch Polish to a native synthesizer if that grates.”.

## Medium

### `Sources/Reader/ArticleExtractor.swift`

- [ ] **`ArticleExtractor.extract`** – Stałe 500 ms oczekiwania na renderowanie po stronie klienta; właściwe rozwiązanie to sonda gotowości, jeśli popularne strony nadal wychodzą za krótkie. Oryginalny komentarz: „ponytail: fixed 500ms settle for client-side rendering; a readiness probe replaces it if popular pages still come up short.”.

### `Sources/Replace/SystemSelectionReplacer.swift`

- [ ] **`SystemSelectionReplacer.restoreDelay`** – Stałe opóźnienie zamiast wykrywania wklejenia; należy je podnieść, jeśli wolny cel Electron nadal wkleja stare dane. Oryginalny komentarz: „ponytail: a timer, not paste detection — pasting doesn't bump changeCount, so there is nothing to observe. 1s tolerates apps that dequeue the synthetic Cmd+V late; raise it if a slow Electron target still pastes stale.”.

### `Sources/Coordinator/AppCoordinator.swift`

- [ ] **`AppCoordinator.terminalBundleIDs`** – Zintegrowany terminal VS Code dzieli `com.microsoft.VSCode` z edytorem, więc po bundle id są nie do odróżnienia; proper fix: dodać sondę roli AX, gdy to zacznie przeszkadzać. Oryginalny komentarz: „ponytail: VS Code's *integrated* terminal shares com.microsoft.VSCode with the editor — indistinguishable by bundle id; add an AX-role probe if it bites.”.

### `Sources/LLM/BlockBatchParser.swift`

- [ ] **`BlockBatchParser.parse`** – Round-trip sprawdza tylko kolejność id, więc zamiana treści między dwoma segmentami w tej samej kolejności nadal przechodzi; proper fix: kontrola stosunku długości per segment, gdy to się ujawni. Oryginalny komentarz: „ponytail: the round trip only checks the id order — a same-order content swap between two segments still passes. Add a per-segment length-ratio check if that ever shows up.”.

### `Sources/LLM/GeminiRateLimiter.swift`

- [ ] **`GeminiRateLimiter.estimateTokens`** – Zmierzono 2,39–3,90 bajta na token na 86 żywych promptach czytnika (mediana 2,88), więc dzielnik 4 niedoszacowuje rezerwację o ~28% przy medianie i ~40% w najgorszym razie – odwrotnie niż bezpiecznie; trzyma się tylko dlatego, że zabezpiecza to 429 od Google, a czytnik nigdy nie zbliża się do okna. Proper fix: zmniejszyć dzielnik, jeśli ścieżka popupu zacznie łapać 429. Oryginalny komentarz: „ponytail: measured 2.39–3.90 bytes per token over 86 live reader prompts (median 2.88), so /4 under-reserves by ~28% at the median and ~40% at the worst — the opposite of safe. It holds only because Google's own 429 backstops it and the reader never approaches the window. Tighten the divisor if the popup path ever starts tripping 429s.”.
