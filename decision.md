# Zapisy decyzji

Nieoczywiste decyzje dotyczące kodu, przeniesione z komentarzy. Wpisy są pogrupowane według plików.

### `Sources/App/GlossoApp.swift`

- **`GlossoApp (`.windowResizability(.contentMinSize)`)`** – Okno ustawień ma `.contentMinSize`, a nie `.contentSize`: może rosnąć tak, jak chce użytkownik, ale nie zmaleje poniżej formularza.
- **`MenuBarGlyph`** – Szablonowy obraz nie unosi drugiego koloru, więc kropkowany glif jest rysowany jako nieszablonowy z `labelColor` dla samego glifu. Ten kolor rozwiązuje się w momencie rysowania, dzięki czemu nadal podąża za jasnym i ciemnym paskiem menu.
- **`LanguageMenus (przełącznik „Czytanie na głos”)`** – Oba elementy są tutaj, a nie w Ustawieniach, bo formularz ma już wysokość, na którą pozwala `SettingsLayoutTests`.
- **`AppDelegate.fallbackNotificationID`** – Jeden baner na awarię, a nie jeden na wywołanie, bo pojedyncze przechwycenie prefetchuje wszystkie czasowniki.
- **`AppDelegate.postFallback`** – Współdzielone z zakresowym klientem czytnika, którego artykuł wykonuje jedno wywołanie na blok.
- **`AppDelegate.cloudLimiter`** – Limiter jest współdzielony, żeby linia limitu w Ustawieniach liczyła te same żądania, które księguje klient.
- **`AppDelegate.ollamaCloudLister`** – Własny endpoint `/api/tags` chmury odpowiada bez uwierzytelnienia, więc lista modeli nie wymaga klucza i pozostaje aktualna, gdy Ollama wycofuje modele.
- **`AppDelegate.loadedModelLister`** – Używa `resolvedBaseURL`, a nie `activeBaseURL`: odpytywanie statusu nigdy nie może uruchomić `ollama serve`.
- **`AppDelegate.applicationDidFinishLaunching (`ollamaCloud: OllamaClient`)`** – Ten sam klient, tylko skierowany na host Ollamy i podpisany; bez limitera, bo chmura mierzy czas GPU, a nie liczbę żądań.
- **`AppDelegate.applicationDidFinishLaunching (`onFallback`)`** – Własne wywołania czytnika idą przez `RoutingLLMClient.scoped`, który ma własny handler.
- **`AppDelegate.applicationDidFinishLaunching (`localReady`)`** – Instalacje tylko z chmurą nigdy nie pobierają silnika, więc termin nie ma czemu przekazać pracy. Wystarcza dowolny status inny niż `.needsDownload`, bo ścieżka lokalna dostarcza silnik na żądanie, a ten sam próg spełniają już fallbacki wywoływane błędem. Używane jest `status`, a nie `activeBaseURL`: to drugie provisionuje na miejscu, uruchamia `ollama serve` i czeka do ~2 min w niemożliwym do anulowania zadaniu, które przeżyłoby sam termin, który ma bramkować.
- **`AppDelegate.applicationDidFinishLaunching (`narrator`)`** – Jeden narrator na całą aplikację: cokolwiek zaczyna czytać, zatrzymuje to, co czytało wcześniej.
- **`AppDelegate.applicationDidFinishLaunching (`!enabled`)`** – Kontrolki za chwilę znikną, więc nic innego nie zatrzymałoby już trwającej sesji czytania.
- **`AppDelegate.checkForUpdates(announce:)`** – `announce` to ścieżka ręczna: menu zamyka się po kliknięciu, więc jedyną widoczną odpowiedzią jest modal. Tylko ta ścieżka podnosi flagę, bo podwójny alert to rzecz warta ochrony, a sprawdzenie przy starcie jest ciche; współdzielenie flagi z nim wyszarzyłoby pozycję menu na cały 60-sekundowy timeout URLSession za captive portalem, dokładnie wtedy, gdy użytkownik po nią sięga.
- **`AppDelegate.checkForUpdates (`announce`)`** – Nieudane sprawdzenie nie rusza `updateAvailable`: nie może wycofać wersji znalezionej przy starcie.
- **`AppDelegate.showUpdateAlert`** – AppKit mapuje Escape wyłącznie na przycisk o tytule „Cancel”, więc własny tytuł musi przejąć ten klawisz ręcznie.

### `Sources/Capture/SelectionSnapshot.swift`

- **`SelectionSnapshot`** – Typ jest ograniczony do głównego aktora i trzyma rzeczywisty element AX, a nie tylko PID aplikacji.
- **`ReplacementOutput`** – Strumień musi jawnie się zakończyć, zanim może nadpisać zaznaczenie użytkownika.

### `Sources/Hotkey/DoubleCopyDetector.swift`

- **`DoubleCopyDetector.registerCopy`** – Reset (`lastCopy = nil`) sprawia, że trzeci szybki Cmd+C nie tworzy drugiej pary z drugim naciśnięciem.

### `Sources/Notify/SystemUserNotifier.swift`

- **`SystemUserNotifier`** – Tymczasowe powiadomienie systemowe to jedyna informacja zwrotna bezgłowej ścieżki fix-grammar (issue #46); wysyłane przy braku zaznaczenia lub przełączeniu aplikacji, nigdy po sukcesie.

### `Sources/Popup/FixReasonLayout.swift`

- **`FixReasonLayout`** – Zostaje jedyny pomiar potrzebny rozwijanemu uzasadnieniu poprawki: jak wysoki może urosnąć jego panel przewijania. Reszta tego enuma była rezerwacją okna na dropdown i zniknęła, gdy dropdown stał się własnym oknem i sam ustala rozmiar.

### `Sources/Popup/FloatingPanel.swift`

- **`FloatingPanel.init`** – Używany jest własny cień AppKit, nie SwiftUI: ręcznie rysowany cień ma do rozmycia tylko przezroczysty margines okna, więc jest przycinany krawędzią okna i wygląda jak twarda linia. Cień okna renderuje się poza ramką i pasuje do każdego innego okna na ekranie. Jest jednak cache'owany, patrz `invalidateShadow()` w kontrolerze.

### `Sources/Popup/GrammarDiff.swift`

- **`GrammarDiff (zmiana złożona wyłącznie z białych znaków)`** – Zmiana samych białych znaków (model zamieniający „\n” na „ ”) nie jest poprawką: po wyrenderowaniu byłaby niewidocznym klikalnym fragmentem, a ich nagromadzenie przełącza `splitFixView` bez zmiany żadnego słowa.

### `Sources/Popup/PanelPositioning.swift`

- **`PanelPositioning.clampedTopLeft`** – `y` lewego górnego rogu to górna krawędź panelu; dolna krawędź leży o `height` niżej.

### `Sources/Popup/PopupModel.swift`

- **`PopupModel.selectedWord`** – Tekst klikniętego słowa (lub poprawki) – id z diffu nie indeksują `segments`, więc tekst podróżuje razem z zaznaczeniem.
- **`PopupModel.fixReasonHasBack`** – Uzasadnienie leży za wierszem nagłówka listy synonimów tylko wtedy, gdy poprawka dodała słowo do sprawdzenia.
- **`PopupModel.escClosesFixReason`** – Esc zamyka uzasadnienie otwarte bezpośrednio z poprawki; to otwarte z listy synonimów cofa się do niej.
- **`PopupModel.diffSameRuns`** – Wstępnie skomponowane przebiegi przepływu dla niezmienionych odcinków diffu, cache'owane tym samym kluczem co `diffParts`: komponowanie ich w ciele widoku tokenizowało cały tekst od nowa przy każdej ewaluacji wywołanej najechaniem.
- **`PopupModel.diffSameRuns (id słów)`** – Id słów są ujemne i unikalne w całym diffie: tokenizer startuje od 0 w każdym odcinku, a id zmian to nieujemne id części; kolizja pomieszałaby zaznaczenie, kotwice dropdownu i cache per id.
- **`PopupModel.toggleDiffHidden`** – Widok z ukrytym diffem kluczuje słowa id tokenów, które nakładają się na id zmian diffu.
- **`PopupModel.openFixReason`** – Poprawka bez słowa do sprawdzenia otwiera się od razu na uzasadnieniu.

### `Sources/Popup/PopupTheme.swift`

- **`PopupTheme`** – Zostało to, co zostało ze stylu popupu po przejściu na materiały i kolory systemowe: geometria, krój i ruch. Kolorów nie ma celowo: panel jest powierzchnią systemową, a pływające nad nim kontrolki to Liquid Glass.
- **`PopupTheme.padPaneTop`** – Ciaśniej niż reszta panelu: rząd kontrolek powyżej ma własny dolny padding, a pełny odstęp układał się w widoczną szczelinę nad etykietami sekcji.

### `Sources/Popup/PopupView.swift`

- **`PopupView.loadFixReason`** – Ładuje uzasadnienie dla `model.selectedFixChange`; wyzwala je także wiersz nagłówka dropdownu, więc logika mieszka w kontrolerze.
- **`PopupView.speechEnabled`** – Wywoływane w `body`, aby Observation śledziło stojący za tym store ustawień.
- **`PopupView.reportDropdownAnchor`** – Prostokąt klikniętego słowa we współrzędnych okna, albo nil, gdy dropdown nie powinien być widoczny.
- **`PopupView.scrollerInset`** – Suwak leży przy tylnej krawędzi `ScrollView`, więc to zawartość, a nie sam `ScrollView`, musi się odsunąć.
- **`PopupView.scrollerEdgeGap`** – Własny padding panelu zaparkowałby suwak 15 pt w głąb; sięga on za niego, by siedzieć tak blisko krawędzi.
- **`PopupView.body (`.environment(\.appearsActive, true)`)`** – Panel staje się key przy otwarciu, ale *aplikacja* nigdy się nie aktywuje, a aktywny wygląd podąża za aplikacją. Bez tego każda kontrolka rysuje się w wyglądzie nieaktywnego okna: szare etykiety i wybrany czasownik nieodróżnialny od reszty.
- **`PopupView.body (`.onChange(of: model.text)`)`** – Podmieniona zawartość tasuje id segmentów i nie dostarcza `onHover(false)` dla usuniętych widoków; bez resetu nieaktualne id rysuje fantomowe podświetlenie na niezwiązanym fragmencie.
- **`PopupView.body (`.background`)`** – Nieprzezroczysta powierzchnia okna niosąca szklane kontrolki, tak jak robi to okno Notes: materiał należy do rzeczy unoszących się nad stroną, nigdy za jej tekstem. Hairline zostaje mimo że okno rzuca już własny cień, bo nad białą aplikacją sam cień zostawia górną krawędź bez konturu.
- **`PopupView.glassSegments`** – Jedna szklana kapsuła z wypełnionym segmentem zaznaczającym wybór – kształt, który pasek narzędzi czytnika dostaje za darmo od `NSSegmentedControl`. Zbudowana tu ręcznie, bo bezramkowy panel nieaktywujący nie unosi paska narzędzi, a zwykły segmented control na nieprzezroczystej karcie renderuje się jako płaski szary tor bez głębi.
- **`PopupView.glassSegments (hairline)`** – Ta sama hairline co karta, z tego samego powodu: szkło na nieprzezroczystej białej powierzchni ma prawie własnej krawędzi, więc bez niej kapsuła rozpływa się w panelu.
- **`PopupView.segment`** – Znacznik jedzie na etykiecie, a nie na stylu przycisku: wewnątrz jednego szklanego kształtu styl per przycisk nie ma własnego wyglądu, który mógłby go nieść.
- **`PopupView.verbPicker`** – Kolejność przypadków jest nośna – napędza także prefetch w tle.
- **`PopupView.toggleToneNote (cache)`** – Już pobrane dla tej zmiany tonu – pokazane ponownie za darmo.
- **`PopupView.toggleToneNote (token)`** – Świeże przechwycenie lub inny cykl tonu mógł pójść dalej, gdy model pracował.
- **`PopupView.pill`** – Kierunek jest odczytem, nie kontrolką: mówi, w którą stronę model tłumaczył, i nic tu nie jest klikalne.
- **`PopupView.headerButtons`** – Osobne kółka z odstępem, jak elementy paska narzędzi czytnika: HIG wymaga dość miejsca wokół przycisku, by odróżnić go od sąsiadów, oraz obszaru trafienia, którego scalona kapsuła nie zapewnia.
- **`PopupView.headerButtons (ikonowy przycisk)`** – `Button(title:systemImage:)` z `.labelStyle(.iconOnly)` to udokumentowany kształt przycisku tylko z ikoną: tytuł nigdy się nie rysuje, ale nadal nazywa kontrolkę dla VoiceOver, więc osobne `.accessibilityLabel` jest zbędne.
- **`PopupView.paneHeader`** – Jednakowe wysokości nagłówków utrzymują wyrównanie etykiet źródła i wyniku, także z ręczną kapsułą zatwierdzenia.
- **`PopupView (przycisk w nagłówku panelu wyniku)`** – Przycisk jest w nagłówku panelu wyniku, a nie na pasku narzędzi: działa na wynik, a pasek jest na granicy budżetu szerokości.
- **`PopupView.gapView`** – Odstęp zawierający nową linię staje się łamaniem linii w układzie: zwinięcie go do „ ” sklejało akapity w jeden przepływ, więc to, co pokazywał panel, rozjeżdżało się z tym, co wklejało Copy.
- **`PopupView.wordView`** – Podświetlenie jest wysunięte na zewnątrz zamiast dopełniać tekst: poziomy padding poszerzał każde słowo i objawiał się podwójną spacją między słowami oraz szczeliną przed interpunkcją.
- **`PopupView.loadAlternatives`** – Alternatywy w tłumaczeniu, synonimy w poprawce – koordynator wybiera prompt według akcji.
- **`PopupView (gałąź `wordFlow` przy ukrytym diffie)`** – Przy ukrytym diffie to jedyna kopia wyniku, więc jej słowa otwierają synonimy.
- **`PopupView.grammarDiffFlow`** – Przebiegi przychodzą wstępnie skomponowane z modelu: przebudowa tutaj tokenizowała cały poprawiony tekst przy każdej ewaluacji ciała, czyli per ruch myszy podczas najechania.
- **`PopupView.changeChunk`** – Pogrubienie obok zieleni: sam kolor nigdy nie może być jedynym kanałem niosącym zmianę.
- **`PopupView.onTapFixChange`** – Poprawka, która dodała słowo, otwiera jego synonimy z uzasadnieniem wiersz wyżej; ta, która tylko usunęła tekst lub zmieniła interpunkcję, nie ma czego sprawdzać i otwiera się od razu na uzasadnieniu.
- **`PopupView (kotwica dropdownu)`** – Dropdown żyje teraz we własnym oknie potomnym, więc jedynym zadaniem tego widoku jest przekazanie kontrolerowi prostokąta klikniętego słowa we współrzędnych okna. Raportowane z warstwy tła, a nie z nakładki, aby nigdy nie przechwyciło kliknięcia przeznaczonego dla słowa pod spodem.
- **`SkeletonView`** – Paski zastępcze, gdy model pracuje. Systemowa redakcja placeholderów zastąpiła ręcznie pisany shimmer, którego addytywny biały przesuw poprawnie wyglądał tylko w jasnym trybie i nie podążał za zmienną szerokością panelu.
- **`SkeletonView.trailingInsets`** – Tylne marginesy w punktach, nie skala pozioma: skalowanie narysowanego paska ściska razem z nim promień rogów.

### `Sources/Popup/TranslationPopupController.swift`

- **`TranslationPopupController.dropdownPanel`** – Dropdown alternatyw żyje we własnym oknie potomnym: wewnątrz panelu przekraczał dolną krawędź karty, gdzie własny cień AppKit panelu zamieniał każde jego rozmycie w twardy pierścień.
- **`TranslationPopupController.present (`frameTarget = nil`)`** – Animacja zmiany rozmiaru, którą poprzedni panel jeszcze prowadził, zostawia po sobie cel, a pierwsze `applyContentSize` porównuje się z nim: identyczna ramka pominęłaby wtedy pozycjonowanie nowego panelu.
- **`TranslationPopupController.present (`panel.makeKey()`)`** – Key przy otwarciu, nie dopiero po pierwszym kliknięciu: kontrolki panelu i edytowalne pole źródła są bezużyteczne bez klawiatury, a wymuszanie `appearsActive` sprawiało, że nieaktywny panel wyglądał na aktywny. `orderFrontRegardless` zostaje, bo zwykłe `orderFront` agenta w tle może zostać odrzucone; `.nonactivatingPanel` pilnuje, by sama aplikacja się nie aktywowała, więc aplikacja na wierzchu zostaje na wierzchu i zachowuje zaznaczenie.
- **`TranslationPopupController.update`** – Migawka cofania należy do wyniku jednej akcji; przywrócenie jej pod inną akcją wstawiłoby tłumaczenie do panelu poprawki (lub odwrotnie) i skasowało cache niewłaściwej akcji.
- **`TranslationPopupController.makeDropdownPanel`** – Okno potomne podąża za rodzicem i zamyka się razem z nim, więc nic tu nie musi obserwować `didMove`.
- **`TranslationPopupController.loadFixReason`** – Wypełnia otwarty widok uzasadnienia dla `model.selectedFixChange`, z cache, gdy tę samą poprawkę pytano wcześniej.
- **`TranslationPopupController.loadFixReason (cache)`** – Cache'owane nawet gdy użytkownik w międzyczasie się cofnął – ponowne otwarcie nie może wydać drugiego (płatnego) wywołania – ale tylko dopóki wyjaśniany wynik nadal jest tym na ekranie.
- **`TranslationPopupController.placeDropdown`** – Kotwica przychodzi we współrzędnych SwiftUI – początek w lewym górnym rogu widoku hostującego, `y` rośnie w dół – więc `y` na ekranie to górna krawędź panelu minus kotwica.
- **`TranslationPopupController.placeDropdown (ekran)`** – Ekran rodzica, nigdy dziecka: świeżo utworzony dropdown nadal leży w (0,0), więc `child.screen` wskazuje wyświetlacz, do którego należy ten róg, i przyciąłby popover do niego, z dala od panelu.
- **`TranslationPopupController.applyContentSize (`screenFrame`)`** – Najpierw `anchorScreenFrame`: przed `orderFrontRegardless` ramka panelu nadal leży w (0,0), gdzie `panel.screen` odpowiada głównym wyświetlaczem, a clamp odciągnąłby popup z ekranu kursora. Obserwator `didMove` utrzymuje `anchorScreenFrame` aktualnym, gdy użytkownik przeciągnie panel gdzie indziej.
- **`TranslationPopupController.applyContentSize (porównanie)`** – Porównanie z celem animacji w toku, a nie z ramką w jej trakcie, bo inaczej każda tura runloopa restartuje animację.
- **`TranslationPopupController.applyContentSize (`animate`)`** – Bez animacji, gdy uchwyt jest przeciągany (okno spóźniałoby się za myszą), przed pojawieniem się panelu na ekranie i przy włączonym ograniczeniu ruchu.
- **`TranslationPopupController.applyContentSize (`invalidateShadow`)`** – AppKit cache'uje cień nieprzezroczystego okna i nie przelicza go po zmianie ramki; bez tego cień zachowuje sylwetkę sprzed powiększenia okna przez dropdown.
- **`TranslationPopupController.applyContentSize (`isApplyingFrame`)`** – `isApplyingFrame` musi przeżyć animację: obserwator `didMove` odpala co krok animacji i inaczej re-kotwiczyłby panel z ramki, przez którą ten jeszcze przechodzi. Ten sam kształt strażnika co w resize czatu czytnika – tylko najnowsza animacja czyści flagę.
- **`TranslationPopupController.applyContentSize (completion)`** – Jednorazowo na końcu: przeliczanie maski cienia co krok animacji kosztuje pełny przebieg okna na klatkę.
- **`TranslationPopupController.installMonitors (`ownWindowClickMonitor`)`** – Globalny monitor nigdy nie widzi kliknięć w nasze własne okna (Ustawienia, czytnik), więc potrzebny jest lokalny odpowiednik, filtrowany tak, by kliknięcie wewnątrz panelu lub dropdownu nie zamykało dropdownu.
- **`TranslationPopupController.installMonitors (`MainActor.assumeIsolated`)`** – Zdarzenie jest zwracane poza `assumeIsolated`: jego typ wyniku musi być `Sendable`, a `NSEvent` nim nie jest.
- **`TranslationPopupController.installFallbackMonitor`** – Panel staje się key przy otwarciu, a globalny monitor nigdy nie widzi zdarzeń własnej aplikacji, więc bez lokalnego odpowiednika Esc byłby martwy dokładnie wtedy, gdy tap jest niedostępny (secure keyboard entry).
- **`TranslationPopupController.handleFallbackKeyDown`** – Współdzielone przez oba monitory zapasowe; zwraca true, gdy klawisz został skonsumowany.
- **`TranslationPopupController.screen(containing:)`** – `NSMouseInRect`, a nie `contains(_:)`: kursor może spoczywać dokładnie na maksymalnej krawędzi ramki, którą `contains` wyklucza, a wariant dla położenia myszy traktuje górną krawędź jako wewnątrz.

### `Sources/Popup/WordFlow.swift`

- **`FlowItemKind.lineBreak`** – Odstęp z białych znaków niosący nową linię: układ łamie tu linię, a `blank` dodaje przerwę akapitu.
- **`WordFlow.computed`** – Podwidok jest spacją, więc jego wysokość to wysokość linii nawet gdy linia jest pusta.
- **`WordFlow.computed (zbyt szeroki token)`** – Pojedynczy token szerszy niż panel zostałby inaczej umieszczony w pełnej szerokości i przycięty; przemierzenie przy szerokości panelu pozwala tekstowi zawinąć się wewnątrz własnego fragmentu.
- **`AlternativesDropdown (`.glassEffect`)`** – Zwykłe Liquid Glass, wariant, który HIG wskazuje dla popoverów, bez własnego tła. Zakotwiczony do słowa przekracza dolną krawędź karty, więc górna część próbkuje biel karty, a dolna pulpit – tak samo zachowuje się prawdziwe menu macOS wychodzące poza okno, to nie wada do łatania wypełnieniem.
- **`AlternativesDropdown (`.overlay`)`** – Hairline zamiast `.shadow()`: cień okna już obrysowuje sumę karty i popovera, a własne rozmycie nałożone na niego rysowało twardy ciemny pierścień wokół części wiszącej poza kartą. Hairline oddziela popover nad kartą, gdzie cień okna nic nie sięga, bez nakładania. Pełny punkt, a nie połowa karty: obramowanie to jedyny kanał, który odrywa popover od białej karty bez rozmycia, a rozmycie pierścieniuje jego wystającą połowę o cień okna.
- **`AlternativesDropdown.listHeader`** – Słowa tłumaczenia objaśniają renderowanie, poprawki – swoje uzasadnienie; niezmienione słowo w poprawce nie ma żadnego z nich.

### `Sources/Reader/ArticleExtractor.swift`

- **`ArticleExtractor.extract (`mediaTypesRequiringUserActionForPlayback`)`** – macOS domyślnie pozwala `WKWebView` odtwarzać automatycznie z dźwiękiem; ten widok nigdy nie jest na ekranie.
- **`ArticleExtractor.extract (drugie podejście)`** – Strony zależne od JS mogą się hydratować późno – jedna dodatkowa szansa, potem rezygnacja.
- **`ArticleExtractor.runReadability`** – Wyjątek strony (brak `<body>` w feedzie XML, rzut z Readability) oznacza „jeszcze brak artykułu”, a nie nieudane ładowanie.

### `Sources/Reader/ReaderCache.swift`

- **`ReaderCache.Entry.title`** – Oryginalny tytuł – zasila `glossoSetArticle`, żeby działał przełącznik widoku oryginału.
- **`ReaderCache.Entry.translatedTitle`** – Zasila `glossoSetTitle` i tytuł okna.
- **`ReaderCache.Entry.engine`** – Etykieta stopki silnika, który faktycznie to przetłumaczył, aby odtworzenie dwa dni później nie przypisywało zasługi dostawcy wybranemu w międzyczasie. nil dla wpisów zapisanych, zanim etykieta istniała.
- **`ReaderCache.Entry.pinned`** – Tylko `SavedArticleStore`: przypięty wpis nigdy nie wygasa. Opcjonalne, aby istniejące pliki nadal się dekodowały.
- **`ReaderCache.load`** – nil przy braku trafienia lub błędzie dekodowania; wygasły wpis jest usuwany i raportowany jako brak trafienia.

### `Sources/Reader/ReaderController.swift`

- **`ReaderController.PanelContent`** – Co pokazuje wspólny panel boczny; nil oznacza zamknięty. Jeden stan dla obu przycisków paska narzędzi.
- **`ReaderController.chatShiftX`** – O ile otwarcie przesunęło `origin.x` w lewo (okno przy krawędzi ekranu) – cofane przy zamknięciu.
- **`ReaderController.dimmers`** – Jedno bezramkowe czarne okno na ekran, uporządkowane tuż pod czytnikiem, gdy tryb kinowy jest włączony.
- **`ReaderController.questionsRequested`** – Sugerowane pytania są generowane raz na artykuł, przy pierwszym otwarciu czatu.
- **`ReaderController.translating`** – Prawda tylko, gdy pipeline wydaje wywołania modelu, aby oczekiwanie popupu na limit nie malowało się nad bezczynnym czytnikiem.
- **`ReaderController.runSeq`** – Chroni flagę przed tym, by rozwijanie nadpisanego przebiegu wyczyściło ją spod aktywnego.
- **`ReaderController.localFallback`** – Ustawiane, gdy `RoutingLLMClient` przekazuje wywołania tego artykułu lokalnemu silnikowi, aby stopka przestała podawać chmurę.
- **`ReaderController.lastEntry`** – Kompletny wpis tego, co jest na ekranie – ustawiany tylko tam, gdzie wpis dowodnie istnieje, aby przycisk przypięcia nie działał na częściowo przetłumaczonym artykule. Sonda `cache.load` skłamałaby po 7-dniowym TTL.
- **`ReaderController.readIndex`** – -1, gdy następny jest tytuł, potem indeks następnego bloku w `glossoSpeakable()`.
- **`ReaderController.showSavedArticle`** – Otwiera wpis z zapisanej listy: ten sam reset co `show()`, ale panel zostaje otwarty (użytkownik z niego przegląda), a pipeline to czyste odtworzenie – zero pobrań, zero LLM.
- **`ReaderController.showSavedArticle (`activeContext`)`** – Odtworzenie nie wykonuje wywołań modelu; tylko `insertArticle` czyta zamrożony język.
- **`ReaderController.showSavedArticle (`loadTemplate`)`** – Wygasły lub usunięty od narysowania listy. Reset już wyrzucił sesję starej strony, więc pozostawienie jej martwiłoby każdą kontrolkę na stronie; świeża strona utrzymuje panel żywy.
- **`ReaderController.showLibrary`** – Wejście z menu do listy zapisanych: gdy nic nie jest na ekranie, odtwarza najnowszy wpis (przypięte najpierw), aby panel otwierał się obok artykułu, a nie pustej kartki; pusta biblioteka dostaje gołą szablonową stronę i jej notkę o pustce.
- **`ReaderController.resetForArticle`** – Wspólny reset nowego artykułu; obsługa panelu zostaje wywołującym, którzy różnią się w tej sprawie.
- **`ReaderController.run (odtworzenie)`** – Odtworzenie nie jest nowym tłumaczeniem – 7-dniowe okno zapisanego magazynu nie jest odświeżane.
- **`ReaderController.run (`headText`)`** – Odczytywane przed jakimkolwiek tłumaczeniem: `summarize` skrobał żywy DOM, co przy równoległym przebiegu bloków streszczałoby częściowo przetłumaczony artykuł.
- **`ReaderController.run (`translateHead`)`** – Tytuł i streszczenie malują się we własnych slotach, więc nie mają prawa wstrzymywać bloków – były większą częścią oczekiwania na pierwszy akapit na każdym silniku poza Flash Lite.
- **`ReaderController.loadTemplate`** – Przeładowanie wyczyściło panel strony. Przywracany tu, dla każdego wywołującego i przed malowaniem treści – inaczej artykuł skacze o szerokość panelu, a „Translate again” zostawia poszerzone okno bez panelu w środku.
- **`ReaderController.insertArticle`** – `engine` to zapisana etykieta tego, co przetłumaczyło zapisany tekst; nil prosi o silnik używany teraz.
- **`ReaderController.insertArticle (`labels`)`** – Zawsze ustawiane oba, nigdy tylko przy trafieniu: kontrolka przeżywa artykuł, więc nil z detekcji zostawiłby kody poprzedniego artykułu twierdzące o parze języków, której ten nie ma.
- **`ReaderController.applyCinema`** – Wyprowadza ściemnienie na nowo z ustawienia, okna i aktywacji aplikacji – jedna ścieżka dla wszystkich trzech, więc Cmd+Tab poza aplikację zdejmuje przyciemniacze, a powrót je przywraca, bez księgowania per zdarzenie.
- **`ReaderController.applyCinema (`ignoresMouseEvents`)`** – Click-through: kliknięcie w inną aplikację ją aktywuje, a ścieżka resign-active zdejmuje przyciemniacze.
- **`ReaderController.applyCinema (poziom okien)`** – Zwykły poziom, uporządkowany tuż pod czytnikiem: Ustawienia, onboarding i pływający popup same zostają nad przyciemniaczami, a aktywacja zachowuje kolejność wewnątrz poziomu aplikacji.
- **`ReaderController.pushSavedList`** – Granice dni kalendarzowych, a nie upłynione 24 h – wczoraj o 23:00 musi o 09:00 czytać się „wczoraj”.
- **`ReaderController.setEngine`** – Kto przetłumaczył *ten* tekst, trzymane w podtytule okna – odtworzenie z cache może przeżyć zmianę dostawcy.
- **`ReaderController.currentEngineLabel`** – Co obsługuje ten przebieg – lokalny silnik, gdy `RoutingLLMClient` przekazał mu artykuł.
- **`ReaderController.languageHypotheses`** – Jedna receptura rozpoznawania (zdjęcie tagów, próg 40 znaków, limit 6000 znaków, 3 hipotezy) – `languageLabels` i `isConfidently` czytają z niej, więc zmiana strojenia nie rozjedzie obu bramek.
- **`ReaderController.languageLabels`** – „zh-Hans” → „ZH”: ogon regionu/skryptu to szum na rozmiarze pigułki.
- **`ReaderController.translateHead`** – Działa równolegle z przebiegiem bloków, więc nigdy nie pisze linii statusu – licznik bloków jest jej właścicielem.
- **`ReaderController.translateHead (kolejność wywołań)`** – Oba wywołania są **celowo sekwencyjne**, a kolejność jest nośna na backendzie obsługującym jedno żądanie naraz (darmowy poziom Ollama Cloud). Krótkie wywołanie tytułu wychodzi pierwsze, więc gdy wolne streszczenie jest wysyłane, pierwsze żądanie bloku stoi już przed nim w kolejce. Jednoczesne wysłanie pozwoliłoby streszczeniu – 41,7 s na 91 tokenów, mierzone tam – wygrać jedyny slot i wstrzymać pierwszy akapit, czyli dokładnie to, czemu ta współbieżność ma zapobiegać.
- **`ReaderController.applyTitle`** – Okno i webview są współdzielone między przebiegami – nadpisany przebieg wznawiający tu po `await` namalowałby tytuł poprzedniego artykułu na stronie następnego.
- **`ReaderController.headText`** – Streszczenie czyta początek artykułu i jest cięte w JS, aby długi artykuł nie był przenoszony z procesu webowego tylko po to, by go obciąć.
- **`ReaderController.countsTowardAbort`** – Dwie kolejne porażki przerywają cały artykuł, co jest słuszne, gdy silnik leży, a błędne, gdy model tylko odmówił fragmentu: RECITATION na sąsiednich dosłownych akapitach zatrzymałoby artykuł, który tłumaczy się dobrze.
- **`ReaderController.batchSize`** – Per model, nie per dostawca – żywy przegląd po prawdziwym korpusie czytnika pokazał, że oba modele Gemini ograniczają przeciwne rzeczy, więc jedna liczba nie obsłuży obu. Wartości per model i ich powody żyją w katalogach. Lokalnie zostaje 1: zmierzony czas ścienny na blok jest płaski (2,95 s przy jednym bloku, 2,28 s przy dziesięciu, 2,87 s przy dwudziestu), a ten najlepszy punkt mieści się w paśmie szumu zmierzonym przez sam przegląd, więc batchowanie nic tu nie daje, a mnoży promień rażenia odrzuconej paczki.
- **`ReaderController.cloudWait`** – Limiter blokuje zamiast zawodzić, więc bez tego pasek statusu po prostu przestawałby się ruszać w środku artykułu.
- **`ReaderController.translate (`pending`)`** – Stosowane z góry, aby nigdy nie zajmowały miejsca w paczce i nigdy nie były wysyłane.
- **`ReaderController.translate (`consecutiveBatchFailures`)`** – Ustawienie mówi chmura, ale `RoutingLLMClient` może po cichu obsługiwać z Ollamy, która trzyma format znacznie gorzej.
- **`ReaderController.translate (limit porażek paczek)`** – Dwie paczki z rzędu, które zawodzą, oznaczają, że to, co odpowiada, nie utrzyma formatu; przestajemy płacić za próbę.
- **`ReaderController.translate (`translateBlocks`)`** – Paczka, która rzuca lub zawodzi w round tripie, jest odrzucana w całości i nie kosztuje porażki – jej bloki są ponawiane pojedynczo niżej.
- **`ReaderController.translate (`setStatus`)`** – Malowane per blok, aby komunikat o limicie namalowany, gdy paczka czekała, nie przeżył oczekiwania.
- **`ReaderController.translate (`html`)`** – Pusty wynik nadal musi odciemnić swój blok – ponownie zastosować oryginał.
- **`ReaderController.setChatPanel (`target`)`** – Nigdy poniżej bieżącej szerokości: okno szersze niż ekran inaczej zmalałoby przy otwarciu.
- **`ReaderController.setChatPanel (szerokość przy zamknięciu)`** – Z dolnym ograniczeniem: użytkownik mógł zwęzić okno, gdy panel był otwarty.
- **`ReaderController.setChatPanel (`chatShiftX`)`** – Cofnięcie lewego przesunięcia z otwarcia, przycięte do ekranu – inaczej każde otwarcie/zamknięcie przy prawej krawędzi przesuwałoby okno w lewo o szerokość panelu.
- **`ReaderController.chatContext`** – Cięcie w JS jak w `summarize()`, odczyt świeży na każde żądanie, aby czat zawsze widział aktualnie wyświetlany tekst.
- **`ReaderController.suggestQuestions`** – Nic nie wróciło – pozwól następnemu otwarciu spróbować ponownie, tak jak robiła to wcześniej flaga strony.
- **`ReaderController.toggleReadAloud`** – Tłumaczenie jest z konstrukcji w języku głównym.
- **`ReaderController.nextReadChunk`** – Tytuł, potem każdy blok po kolei. Blok jeszcze tłumaczony jest czekany, nie pomijany – czytanie oryginału w jego miejsce zmieniłoby język w połowie artykułu.
- **`ReaderController.showReadAloud (stan .preparing)`** – Sprawdzenie silnika i ładowanie modelu trwają sekundy; w międzyczasie przycisk stop może anulować.
- **`ReaderController.setStatus`** – Status i etykieta silnika dzielą podtytuł okna: dwa sloty w pasku, który strona musiałaby układać sama, i jedna linia, którą system już rysuje pod tytułem.
- **`ReaderController.setMode`** – Zapisz to nawet bez webview, z którym można rozmawiać, inaczej kontrolka i ta flaga się rozjadą, a następne kliknięcie nic nie zrobi.
- **`ReaderController.setPanelContent`** – Jedna maszyna stanów wspólnego panelu: nil→treść otwiera okno, treść→nil zamyka, treść→treść tylko zmienia to, co pokazuje strona – geometria się nie rusza.
- **`ReaderController.pushPanelState`** – Ponownie stosuje cały panel na stronie – także po tym, jak przeładowanie szablonu go wyczyściło.
- **`ReaderController.pushPanelState (`usable`)`** – Faktyczna szerokość przyznana przez przycięcie do ekranu – stały margines strony ściskał artykuł o pełną szerokość panelu, nawet gdy okno mogło urosnąć tylko o ułamek. Poniżej połowy nominalnej szerokości zmierzona wartość jest bezużyteczna („0px” jest prawdziwe w JS i zerowałoby panel całkowicie, np. w już zmaksymalizowanym oknie) – nic się nie wysyła, a domyślne 340 px strony nakłada się na artykuł.
- **`ReaderController.pushPanelState (tryb)`** – Tryb przed otwarciem – strażnik fokusu `glossoSetChat` czyta klasę ustawianą przez `glossoPanelMode`. Przy zamknięciu tryb nie jest wysyłany wcale: `glossoPanelMode('chat')` ustawiłby fokus na polu wejściowym ukrywanego panelu.
- **`ReaderController.existingOrNewWindow`** – Każde wejście `applyCinema`, które może się zmienić: aktywacja aplikacji, czytnik w Docku i zestaw ekranów (podłączenie lub odłączenie wyświetlacza przebudowuje przyciemniacze, zmiana rozmiaru Docka tylko je dopasowuje).
- **`ReaderController.windowWillClose`** – Inaczej następne `showLibrary` pomija odtworzenie, a pozycja odświeżenia ponownie tłumaczy zamknięty artykuł.
- **`ReaderController.userContentController`** – Pasek narzędzi jest właścicielem odświeżania, przełącznika widoku i panelu, więc w górę księgują tylko kliknięcia na stronie.

### `Sources/Reader/ReaderRepository.swift`

- **`ReaderRepository`** – Właściciel każdej operacji na systemie plików, jaką wykonuje czytnik. UI dostaje wartości, nigdy uchwyty plików.
- **`ReaderRepository.sweep`** – Porządki, więc best effort: nieudane usunięcie nie może zawieść artykułu, który je wywołał. Wpis zostaje w indeksie (i odfiltrowany z `list`) i jest ponawiany przy następnym sweepie.

### `Sources/Reader/ReaderTemplate.swift`

- **`ReaderTemplate.batchByteBudget`** – Trzymane poniżej `GeminiClient.outputTokenLimit`, aby `numPredict` paczki nigdy nie uderzył w clamp i nie ściął odpowiedzi – przy największej paczce, o którą prosi dowolny katalog (20), to min(4640, 8192), strukturalnie nieosiągalne. To także drugi dławik każdej paczki: przy zmierzonej średniej korpusu 192 bajtów na blok mieści ~20 bloków, więc przestaje wiązać dokładnie tam, gdzie leży największy rozmiar paczki, a po cichu zmniejsza paczki w artykułach powyżej średniej.
- **`ReaderTemplate.batches`** – Zachłanne pakowanie pod limitem liczby i bajtów. Zbyt duży blok dostaje własną paczkę zamiast być dzielony. Liczba rośnie 1, 2, 4, … do `maxCount` zamiast zaczynać od niej: pierwsze żądanie niesie jeden blok, więc coś maluje się, gdy duże paczki jeszcze się pakują. Zmierzone na Gemmie, przesuwa to pierwszy akapit z ~26 s na ~7 s. Rampa jest prefiksem geometrycznym, więc kosztuje stałą garść dodatkowych żądań raz na artykuł, a nie ich ułamek, a przy `maxCount` 1 degeneruje do dzisiejszego zachowania per blok.
- **`ReaderTemplate.markdown`** – Odpowiedzi czatu przychodzą z markdownowym wyróżnieniem niezależnie od prompta; renderowane jest kilka znaczników, których modele faktycznie używają.
- **`ReaderTemplate.markdown (escaping)`** – Najpierw escaping jest tym, co czyni to bezpiecznym: potem jedyne tagi w napisie to te, które sami dodajemy.
- **`ReaderTemplate.markdown (listy)`** – Przed regułami wyróżnień: znacznik listy inaczej szukałby zamykającej gwiazdki.
- **`ReaderTemplate.markdown (pogrubienie/kursywa)`** – Pogrubienie przed kursywą, inaczej `**x**` rozpada się na dwa puste wyróżnienia. Oba znaczniki muszą przylegać do tekstu, jak w CommonMark – inaczej „3 * 4 = 12 * 2” pochyliłoby środek zdania.

### `Sources/Reader/ReaderToolbar.swift`

- **`ReaderMode`** – Która strona dwujęzycznego wydania jest pokazywana. Stan należy do Swifta; strona stosuje tylko to, co jej powiedziano.
- **`ReaderToolbarProxy`** – `ReaderController` nie jest `NSObject`, więc target/action paska narzędzi idzie przez proxy – ten sam kształt co sąsiedni `ReaderScriptMessageProxy`.
- **`ReaderToolbarProxy.itemIdentifiers`** – Jedna wiodąca elastyczna spacja, potem grupy: zunifikowany pasek dzieli wiersz z tytułem i podtytułem, więc rozłożenie elementów na całą szerokość wypycha ostatni do menu przepełnienia. Sąsiednie elementy dzielą jedną szklaną kapsułę; `.space` między nimi dzieli pasek na osobne pigułki – widok, czytanie na głos, artykuł, panele.
- **`ReaderToolbarProxy.speechVisible`** – Fałsz, gdy mowa jest wyłączona w Ustawieniach. Ustawiane przed tym, zanim pasek poprosi o swoje domyślne elementy.
- **`ReaderToolbarProxy.setSpeechVisible`** – Usuwanie zaczyna się tam, gdzie grupa faktycznie siedzi, a nie tam, gdzie umieszcza ją układ domyślny.
- **`ReaderToolbarProxy.toolbar(_:itemForItemIdentifier:) (refresh)`** – Zapamiętywany jest tylko element, który faktycznie trafia do paska; kopia z palety przejęłaby mutacje przeznaczone dla żywego.
- **`ReaderToolbarProxy.toolbar(_:itemForItemIdentifier:) (speak)`** – Play, pauza i wznowienie; kontroler zmienia glif wraz ze zmianą stanu narratora.
- **`ReaderToolbarProxy.button`** – `isEnabled` należy do kontrolera. Pozostawione włączone, własna walidacja paska ponownie włącza każdy element, którego target odpowiada na jego akcję – a ten proxy odpowiada – i przycisk odświeżania wracałby w trakcie tłumaczenia.

### `Sources/Reader/ReaderWebSecurity.swift`

- **`ReaderWebSecurity.videoHosts`** – Jedna kopia listy dozwolonych: CSP szablonu i sanitizer są oba z niej generowane.
- **`ReaderNavigationDelegate.webView(_:decidePolicyFor:decisionHandler:)`** – Zgodność z `WKNavigationDelegate` jest dziedziczona; opcjonalny callback jest wystawiany WebKitowi jawnie przez `@objc`.

### `Sources/Reader/SavedArticleStore.swift`

- **`SavedArticleStore`** – Trwała historia artykułów: każde ukończone tłumaczenie ląduje tu na skonfigurowany czas (domyślnie 7 dni, panel oferuje 7/30/90); przypięty wpis zostaje do odpięcia. W odróżnieniu od `ReaderCache` klucz nie niesie wersji aplikacji ani języka, a pliki leżą w Application Support – zapisany artykuł musi przeżyć aktualizacje i nigdy nie być czyszczony przez system.
- **`SavedArticleStore.ttl`** – Retencja nieprzypiętych wpisów; czytnik przekazuje wybór użytkownika 7/30/90 dni.
- **`SavedArticleStore.load`** – nil przy braku trafienia lub błędzie dekodowania; wygasły nieprzypięty wpis jest usuwany i raportowany jako brak trafienia.
- **`SavedArticleStore.isLive`** – Jedna reguła retencji – `load` oraz lista i sweep w `ReaderRepository` muszą się co do niej zgadzać.
- **`SavedArticleStore.save`** – Wystawia świeże `savedAt` – okno retencji startuje w momencie tłumaczenia. nil w `pinned` zachowuje to, co ma zapisany wpis, więc ponowne tłumaczenie nie może po cichu odpiąć artykułu. Zwraca to, co zapisano.
- **`SavedArticleStore.setPinned`** – Przełącza flagę bez ruszania `savedAt` – przypięcie nie jest ponownym tłumaczeniem. Odpięcie wpisu, który już przekroczył TTL, restartuje go, inaczej kliknięcie po cichu zniszczyłoby artykuł.
- **`SavedArticleStore.write`** – Zapis atomowy, bo ucięty plik po cichu gubi przypięty wpis bez drogi odzyskania.

### `Sources/Replace/PasteboardSnapshot.swift`

- **`PasteboardSnapshot`** – Zapis/przywracanie całej schowka: round trip samym napisem niszczy obrazy, pliki i RTF, które użytkownik skopiował.
- **`PasteboardSnapshot.capture`** – Kopiuje każdy flavor każdego elementu – `NSPasteboardItem` nie da się ponownie zapisać po zmianie jego schowka.

### `Sources/Replace/SystemSelectionReplacer.swift`

- **`SystemSelectionReplacer.vKeyCode`** – Kod klawisza `kVK_ANSI_V`.
- **`SystemSelectionReplacer.cKeyCode`** – Kod klawisza `kVK_ANSI_C`.
- **`SystemSelectionReplacer.restoreDelay`** – Timer, nie wykrywanie wklejenia – wklejenie nie podbija `changeCount`, więc nie ma czego obserwować. 1 s toleruje aplikacje, które późno kolejkują syntetyczne Cmd+V.
- **`SystemSelectionReplacer.savedItems`** – Przeżywa nakładające się wywołania: drugie `replace` musi zachować schowek *użytkownika*, a nie tłumaczenie nr 1.
- **`SystemSelectionReplacer.replace`** – Ktoś inny jest już właścicielem schowka – przywrócenie nadpisałoby to, co użytkownik właśnie skopiował.

### `Sources/Update/UpdateChecker.swift`

- **`GitHubUpdateChecker.check`** – nil oznacza „aktualne”; rzut oznacza, że samo sprawdzenie zawiodło – ścieżka ręczna nie może raportować tych dwóch jednakowo.

### `Sources/Update/UpdateDownloader.swift`

- **`UpdateDownloader.download`** – Samo `return` byłoby nie do odróżnienia od sukcesu – użytkownik czekałby na pobranie, które nigdy nie nadeszło (stąd `reportFailure()`).

### `Sources/Core/Contracts.swift`

- **`TranslationError.contentBlocked`** – Model odmówił przetworzenia tego konkretnego tekstu z powodów polityki treści. W odróżnieniu od pozostałych błędów chmury ponowienie ani czekanie nie zmienią odpowiedzi.
- **`TranslationError.message` (`.cloudUnreachable`)** – Komunikaty mają neutralne brzmienie, bo te trzy błędy rzucają oba silniki chmurowe, więc żaden z nich nie może wymieniać Google.
- **`LLMClient.synonyms(for:in:model:)`** – Zwraca do 6 synonimów słowa `word` z tego samego języka, w jakim jest użyte w `text` (poprawiony tekst, nie tłumaczenie); nigdy samo `word`.
- **`LLMClient.swapSynonym`** – Zwraca `text` z `original` zastąpionym przez `chosen`, przy czym dopasowania wymagają tylko otaczające słowa (zgoda form).
- **`LLMClient.translateBlocks`** – Wiele bloków trafia do jednego żądania, a wyniki wracają kluczowane wysłanymi id; to odpowiedź czytnika na limit żądań na minutę.
- **`EngineStatus`** – `ready` oznacza, że Ollama użytkownika działa albo już ją uruchomiliśmy; `installable` – że istnieje lokalny plik binarny (zainstalowana Ollama.app lub wcześniejsze pobranie); `needsDownload` – że nie ma nic lokalnego i pomaga tylko `ensureEngine` (pull 177 MB).
- **`KeyChord.cmdCtrl`** – Command + Control, para modyfikatorów używana przez oba domyślne skróty akcji; wartość `0x100000
- **`SpeechPlaybackState.preparing`** – Obejmuje sprawdzenie silnika, pobranie modelu na żądanie i oczekiwanie na pierwszy bufor; wartość to postęp pobierania (0…1), `nil` gdy nic się nie pobiera.
- **`SpeechSynthesizing`** – Strona text-to-speech lokalnego modelu mowy; audio przychodzi jako surowy 16-bitowy mono PCM little-endian przy `SpeechAudio.sampleRate`.
- **`SpeechSynthesizing.prepare`** – Sprawdza wersję silnika, w razie potrzeby pobiera model (postęp 0…1, `nil` gdy nic się nie pobiera) i robi preload z `keep_alive`.
- **`SpeechPlaying.drain`** – Wraca, gdy wszystko, co zakolejkowano, zostało odtworzone, albo po `stop()`.

### `Sources/Engine/CloudModelCatalog.swift`

- **`CloudModelCatalog`** – Katalog modeli serwowanych przez Gemini API, każdy z własnymi limitami darmowego poziomu – Google nie podaje płatnego poziomu dla Gemmy.
- **`Entry.batch`** – Liczba bloków artykułu na żądanie czytnika. Ustawiana per model, nie per dostawca, bo dwa modele ograniczają przeciwne rzeczy – patrz `batch(for:)`.
- **`Entry.readerHumanizer`** – Poziom humanizera czytnika, zmierzony na Gemmie 26B: pełna dyrektywa dodaje ~1 040 tokenów promptu na żądanie, lekka ~720. Limit 16k TPM Gemmy mieści ~5 lekkich partii na minutę albo ~4 pełne; Flash Lite z 250k tego nie odczuwa.
- **`CloudModelCatalog.defaultID`** – Domyślna jest Gemma, nie Flash Lite: zmierzone na darmowym poziomie, flash-lite potrzebuje ~30 s na prompt z 43 tokenami i oddaje cały strumień naraz, a Gemma odpowiada w ~1 s i streamuje na bieżąco.
- **`CloudModelCatalog.gemmaBatch`** – Zmierzone na `gemma-4-31b-it`; wiersz 26B dziedziczy wartość bez testu, bo dzieli limity, ale nie rozmiar.
- **`CloudModelCatalog.models`** – Właściwość obliczana, żeby `displayName` rozwiązywało się w bieżącym języku interfejsu aplikacji.
- **`CloudModelCatalog.default`** – Wybór po id, nie po indeksie: wstawienie wiersza nie może po cichu przestawić domyślnego modelu.
- **`CloudModelCatalog.readerHumanizer(for:)`** – Wartości zmierzono na żywo na obu modelach na prawdziwym korpusie czytnika, po czym obcięto z zapasem. Żaden z modeli nie zepsuł round-tripu `<seg id>` w badanym zakresie (Gemma czysta do 40, Flash Lite do 80), więc to wybory pod opóźnienie i zasięg szkody, nie progi poprawności. Flash Lite dostaje 20, bo jego koszt jest prawie stały na wywołanie (11,9 s przy 5 blokach, 24,3 s przy 80), a jego rzadkim zasobem jest dzień z 500 żądań, z którego długi artykuł zjada 16% przy 5 blokach. Gemma dostaje 10, bo jej koszt rośnie niemal liniowo (16,6 s przy 5, 68,3 s przy 20), więc większa partia to głównie dłuższa przerwa przed pierwszym blokiem. Wartość zapasowa to `.full`, nie domyślny wpis: nieznane id to model lokalny albo Ollama Cloud, a oba biorą pełną dyrektywę.

### `Sources/Engine/EmbeddedModelCatalog.swift`

- **`EmbeddedModelCatalog.models`** – Właściwość obliczana, żeby `displayName` rozwiązywało się w bieżącym języku interfejsu aplikacji.

### `Sources/Engine/EngineManager.swift`

- **`EngineManager.resolved`** – Rozwiązany silnik jest trzymany razem z bazą, by dało się ponownie sprawdzić jego żywotność: użytkownik może zamknąć Ollama.app, a uruchomiony `serve` może paść, i bezkrytycznie serwowany zapamiętany URL psułby każde wywołanie do restartu aplikacji.
- **`EngineManager.startTask`** – Jedno wspólne trwające uruchomienie dla obu punktów wejścia: drugi równoległy `serve` zabiłby pierwszy przez `box`.
- **`EngineManager.resolvedBaseURL`** – Zwraca silnik, o którym już wiemy, bez jego provisioningu: odpytywanie nigdy nie może uruchomić `ollama serve`.
- **`EngineManager.ensureEngine`** – Operacja jest naprawdę idempotentna: żywy silnik – ponownie użyty *albo już uruchomiony* – nie może być uruchamiany drugi raz, a drugi równoległy wywołujący dołącza do pierwszego zamiast ścigać się z nim obok sprawdzenia osiągalności.
- **`EngineManager.ensureEngine`** – Start z tłumaczenia może trwać bez pobierania; pobieranie następuje dopiero, gdy nie znalazł on żadnego silnika.
- **`EngineManager.ensureEngine`** – `defer` twórcy zadania mógł jeszcze się nie wykonać, a `start` nie może ponownie dołączyć do zadania, które się nie powiodło.
- **`EngineManager.resolve(download:)`** – Niepusty `progress` zezwala na pobranie silnika; wywołanie tłumaczenia nigdy niczego nie pobiera.

### `Sources/Engine/OllamaCloudCatalog.swift`

- **`OllamaCloudCatalog`** – Własna chmura Ollamy, osiągana przez ten sam `/api/generate`, który serwuje silnik lokalny. Nie ma tu listy modeli: `/api/tags` na hoście odpowiada bez uwierzytelnienia, a Ollama wycofuje modele chmurowe według opublikowanego harmonogramu.
- **`OllamaCloudCatalog.defaultModel`** – Jedyny model chmurowy z rodziny, pod którą dostrojono prompty – BF16 tam, gdzie warstwa lokalna jest skwantyzowana.
- **`OllamaCloudCatalog.batch`** – Jedna liczba dla wszystkich modeli, zmierzona na Gemmie: host serwuje 19 modeli i przemiatanie każdego nie wchodzi w grę. Utrzymana na 5, bo przemiatanie obaliło powód podniesienia: Ollama Cloud rozlicza *czas* GPU, a zmierzony czas ścienny jest płaski, ~2 s na blok od partii 5 do 40, więc większa partia kupuje ~nic w mierzonej walucie. Tokeny promptu na blok spadają w tym zakresie o ~42%, ale najwyraźniej są małą częścią rachunku, inaczej czas ścienny poruszyłby się razem z nimi.

### `Sources/Engine/OllamaEngineDownloader.swift`

- **`OllamaEngineDownloader.install`** – Rozpakowanie przez `ditto`, nie `unzip`: zachowuje metadane objęte podpisem (`scripts/package.sh` polega na tej samej właściwości dla własnego zipa), więc nieszkodliwy artefakt ekstrakcji nie zostanie wzięty za manipulację.
- **`OllamaEngineDownloader.install`** – TLS chroni transfer, a ta kontrola chroni przed podmienionym archiwum: plik binarny zaraz zostanie wykonany, więc musi mieć nienaruszony podpis z zespołu Developer ID samej Ollamy (samo `--verify` przyjęłoby dowolny ponowny podpis ad hoc). Zespół 3MU9H2V9Y9 to „Infra Technologies, Inc” (Ollama).

### `Sources/Coordinator/AppState.swift`

- **`AppState.localModel`** – `nil` przy dostawcy chmurowym: wskaźnik istnieje tylko dla silnika lokalnego.
- **`LocalModelStatus.label`** – `keep_alive -1` pojawia się jako data odległa o dziesięciolecia.

### `Sources/Coordinator/AppCoordinator.swift`

- **`AppCoordinator.terminalBundleIDs`** – „Zaznaczenie” w terminalu to podświetlenie myszą, którego powłoka nie zastąpi – Cmd+V dopisuje przy prompcie – więc wyniku nigdy nie wolno tam wklejać z powrotem.
- **`AppCoordinator.popupSpeaking`** – Prawda, gdy współdzielony narrator czyta wynik tego popupu, dzięki czemu przełączenie lub zamknięcie nigdy nie zatrzymuje sesji czytnika.
- **`AppCoordinator.trailingChangeCounts`** – Pierścień wartości `changeCount` schowka próbkowanych co 2 s (najnowsza na końcu, 3 głębokości), więc najstarsza ma 4–6 s, gdy pierścień jest rozgrzany. Stoi za drugą szansą przechwytywania: gdy dostarczanie zdarzeń opóźnia się względem własnego kopiowania gestu (przypadek VS Code – zob. ponowienie w `captureAndTranslate`), każda baza próbkowana w callbacku jest już po kopiowaniu i tylko migawka sprzed całego gestu może dowieść, że schowek się zmienił. Jest internal (nie private), by testy mogły go zasiać bez uruchamiania timera.
- **`AppCoordinator.togglePopupSpeech`** – Język wykrywany jest na całym wyniku, co jest znacznie pewniejsze niż na pojedynczym kawałku.
- **`AppCoordinator.togglePopupSpeech`** – Błąd idzie przez powiadomienie, a nie `popup.showError`, bo to zastąpiłoby wynik, który użytkownik chciał usłyszeć.
- **`AppCoordinator.captureAndTranslate`** – Aplikacja kopiująca czyści i zapisuje schowek w dwóch krokach; odpytanie między nimi widzi podniesiony `changeCount` bez jeszcze żadnego stringa. Trzeba odpytywać dalej – dopiero timeout czyni „brak tekstu” prawdą.
- **`AppCoordinator.captureAndTranslate`** – Kopia dotarła i przez całe okno pozostała nietekstowa – to dowód, że zaznaczenie nie jest tekstem. Celowo bez konsultacji AX (zob. `emptyOrNonTextSelectionDoesNotConsultAX`).
- **`AppCoordinator.captureViaSyntheticCopy`** – Zapisywane są wszystkie warianty zawartości schowka, nie tylko string: przywrócenie samego tekstu zniszczyłoby skopiowany obraz lub listę plików.
- **`AppCoordinator.captureViaSyntheticCopy`** – Cmd+C może zasadnie nic nie zapisać: terminal z kopiowaniem przy zaznaczeniu (domyślnie w VS Code) skopiował tekst już w chwili zaznaczenia myszą, a ponowne kopiowanie identycznej treści jest no-opem, który nie podbija `changeCount`. Ścisła baza nie może wtedy nigdy wzrosnąć, choć zaznaczenie leży w schowku. Odzwierciedla to ponowienie po podwójnym Cmd+C (`captureAndTranslate`) i daje drugą szansę względem migawki sprzed całego gestu: przyjmuje własną kopię zaznaczenia, a nadal odrzuca schowek starszy niż pierścień.
- **`AppCoordinator.fetchAlternatives`** – `translation` to bieżący wynik: tłumaczenie, a dla `.fixGrammar` poprawiony tekst, którego słowa dostają synonimy w tym samym języku.
- **`AppCoordinator.stream`** – Anulowany poprzednik nie może malować: jego synchroniczny przedrostek (aktualizacja plus zbuforowane dopisanie/zakończenie) wylądowałby po `restartTranslation` następcy i zepsuł panel.
- **`AppCoordinator.schedulePrefetch`** – Prefetch tylko dla rezydentnego modelu lokalnego; wywołania chmurowe zużywają dzienny budżet.
- **`AppCoordinator.prefetchOne`** – `signature` przypina migawkę ustawień, pod którą działa prefetch: wynik wygenerowany po przełączeniu modelu lub języka w trakcie nie może trafić do cache pod starym stemplem.
- **`AppCoordinator.prefetchOne`** – Prefetch jest „best effort”, więc błąd jest celowo połykany.

### `Sources/LLM/EnglishGrammarRules.swift`

- **`EnglishGrammarRules`** – Zwięzłe karty dla ~12 rodzin angielskich błędów gramatycznych typowych dla Polaków (przedimki, przyimki, szyk, czasy…), wyprowadzone ręcznie – komercyjne poradniki w rodzaju Grammarly posłużyły tylko jako mapa kategorii, a sformułowania i przykłady są własne. Wstrzykiwane do promptu wyjaśnienia poprawki gramatycznej zamiast `PolishSpellingRules`, gdy poprawiony tekst jest angielski (kontynuacja #73). Karty są po polsku, bo to język wyjaśnień, z angielskimi przykładami; znacznik „(EN: kategoria)” nazywa kategorię karty na potrzeby audytu.
- **`EnglishGrammarRules`** – Baza to statyczna stała Swift, nie dołączony zasób: jest mała (kilka KB) i zamrożona, więc nie ma potrzeby wciągać `Bundle.module` ani I/O.

### `Sources/LLM/PolishSpellingRules.swift`

- **`PolishSpellingRules`** – Zwięzłe karty rodzin polskich błędów, które faktycznie napędzają poprawki gramatyczne: ~13 kart mylonej pisowni wyprowadzonych ręcznie z kodyfikacji RJP „Zasady pisowni i interpunkcji polskiej” (Warszawa 2024, Część I) oraz karty stylu (pleonazmy, kalki, szyk…) z powszechnych poradników – styl nie ma kodyfikacji RJP, więc te karty noszą znacznik „(styl: kategoria)” zamiast numeru sekcji. Wstrzykiwane do promptu wyjaśnienia poprawki (#73), by model cytował prawdziwą regułę zamiast wymyślać własną. Po polsku, bo to język wyjaśnień. Znacznik „(RJP X.Y)” na każdej karcie pisowni wskazuje sekcję źródłową, na potrzeby audytu.
- **`PolishSpellingRules`** – Baza to statyczna stała Swift, nie dołączony zasób: jest mała (kilka KB) i zamrożona, więc nie ma potrzeby wciągać `Bundle.module` ani I/O.

### `Sources/LLM/BlockBatchParser.swift`

- **`BlockBatchParser.parse`** – Skanuje zamiast kotwiczyć, więc proza, ogrodzenia kodu czy odbity wrapper wokół segmentów nic nie kosztują. Zwraca `nil`, o ile każde id nie wróci dokładnie raz, w wysłanej kolejności i z niepustą treścią.
- **`BlockBatchParser.parse`** – Liczy się kolejność, nie samo członkostwo: zmieniona kolejność odpowiedzi jest widocznym objawem gubienia przez model, który tekst należy do którego id.

### `Sources/LLM/GeminiClient.swift`

- **`GeminiClient.outputTokenLimit`** – `outputTokenLimit` z GET /v1beta/models; bajtowo wyliczony limit w `translateBlock` może go przekroczyć.
- **`GeminiClient.maxRetryDelay`** – Po tym czasie lokalny model odpowiada szybciej niż ponowienie.
- **`GeminiClient.generate`** – Najpierw klucz, bilet raz: niewysłane żądanie nie może zużywać limitu, a ponowione jest nadal jednym żądaniem.
- **`GeminiClient.generate`** – Odpowiedź 200 może nadal nieść błąd w treści; jego ujawnienie utrzymuje zawinięte 429/5xx na ścieżce fallbacku.
- **`GeminiClient.generate`** – Odmowa nigdy nie może wyglądać jak pusty sukces. Przychodzi w dwóch kształtach: per kandydat (SAFETY/RECITATION/PROHIBITED_CONTENT) oraz na poziomie promptu, gdzie odpowiedź niesie `promptFeedback` i w ogóle nie ma kandydatów.
- **`GeminiClient.generate`** – Brak powodu i brak czegokolwiek do pokazania to zepsuta odpowiedź, nie odmowa.
- **`GeminiClient.prewarm`** – No-op: nic rezydentnego do rozgrzania, a `start()` woła to przy każdym uruchomieniu, co spaliłoby żądanie.
- **`GeminiClient.retryDelay`** – Zwraca czas oczekiwania przed ponowieniem albo `nil`, by zamiast tego zmapować błąd; rzuca, gdy ponowienia lub `maxRetryDelay` się wyczerpią.
- **`GeminiClient.mapFailure`** – 401 obok 403: unieważniony klucz wychodzi jako UNAUTHENTICATED i też musi trafić do fallbacku nieprawidłowego klucza.
- **`GeminiClient.mapFailure`** – 5xx („model is overloaded”) jest rutyną na darmowym poziomie, a silnik lokalny może go obsłużyć.
- **`GeminiClient.refundingOnUnsent`** – Żądanie, które nigdy nie opuściło maszyny (lub anulowano je przed wysłaniem), musi oddać dniowi slot – ta sama reguła, którą limiter stosuje przy anulowaniu w trakcie własnego oczekiwania na okno minutowe.
- **`GeminiClient.makeRequest`** – Ścieżka jest konkatenowana, nie `URL(string:relativeTo:)`: dwukropek w „model:method” parsuje się jako schemat.
- **`GeminiClient.makeRequest`** – Klucz w nagłówku, nie w `?key=`: nie trafia do logów dostępu proxy i serwera.

### `Sources/LLM/GeminiModels.swift`

- **`GenerationConfig.thinkingConfig`** – Chmurowy odpowiednik `think:false` Ollamy i równie krytyczny: domyślne ustawienie kosztuje 10–26 s na zapytanie.
- **`GeminiResponse.PromptFeedback`** – Odmowa na poziomie promptu przychodzi tu zamiast jako kandydat: odpowiedź nie ma w ogóle `candidates`, więc samo `finishReason` jej nie zauważy.
- **`GeminiResponse.error`** – Koperta błędu dostarczona z HTTP 200 – kształt Gemini dla awarii w środku strumienia. Bez tego pola dekoduje się jako chunk złożony z samych nili, a prawdziwa przyczyna ginie jako `.malformedStream`.
- **`GeminiResponse.promptRefusal`** – Ustawione, gdy model odmówił samego promptu; taka odmowa przychodzi bez kandydatów, więc nie ma `finishReason` do rozpoznania.
- **`GeminiErrorEnvelope.Failure.translationError`** – Błąd warstwy routingu, który reprezentuje ta awaria w treści, tak by zawinięte w 200 429/5xx nadal uruchamiało fallback.
- **`GeminiErrorEnvelope.isInvalidKey`** – Google zgłasza zły klucz jako 400 INVALID_ARGUMENT z tym powodem, nie 403.
- **`GeminiErrorEnvelope.retryDelay`** – `retryDelay` pochodzi ze szczegółu RetryInfo, np. „5s” lub „1.5s”.
- **`GeminiResponse.parse(line:)`** – Jedna linia `alt=sse` daje chunk odpowiedzi; puste linie, komentarze i pola niebędące danymi dają `nil`.

### `Sources/LLM/GeminiRateLimiter.swift`

- **`DefaultsRef`** – `UserDefaults` jest thread-safe, ale nie `Sendable` – ta otoczka wprowadza go do aktora bez udawania, że to wartość.
- **`GeminiRateLimiter`** – Throttle po stronie klienta dla darmowego poziomu. Blokuje zamiast zawodzić, bo `ReaderController` przerywa artykuł po dwóch kolejnych błędach.
- **`GeminiRateLimiter.Ticket`** – Zarezerwowany slot; niesie swój model, by rozliczenie nie zasiliło okna innego modelu.
- **`GeminiRateLimiter.Key`** – Klucze mają sufiks z id modelu, bo darmowy poziom Google liczy każdy model osobno.
- **`GeminiRateLimiter.onWait`** – Czekanie jest inaczej niewidoczne: `acquire` blokuje, więc pasek stanu czytnika po prostu przestaje się ruszać.
- **`GeminiRateLimiter.acquire`** – Czeka na miejsce w limicie minutowym modelu, potem rezerwuje slot i zwraca bilet. Rzuca tylko przy dziennym limicie, bo czekanie go nie naprawi.
- **`GeminiRateLimiter.acquire`** – Prompt większy niż cały budżet minutowy nigdy się nie zmieści; przepuszczamy go przy pustym oknie i zostawiamy werdykt serwerowi.
- **`GeminiRateLimiter.acquire`** – Anulowanie w trakcie oczekiwania: żądanie nigdy nie wyszło, więc dzień odzyskuje swój slot.
- **`GeminiRateLimiter.refund`** – Zwalnia zarezerwowany slot, którego żądanie nigdy nie wyszło (błąd połączenia, anulowanie przed wysłaniem): okno minutowe porzuca rezerwację, a dzień odzyskuje slot.
- **`GeminiRateLimiter.settle`** – Zastępuje oszacowanie rzeczywistym `promptTokenCount` z Gemini, by minuta była mierzona względem tego, co faktycznie wydano.
- **`GeminiRateLimiter.refundDaily`** – Zabezpieczone dniem: oczekiwanie, które przeszło przez przełom doby w strefie Pacyfiku, nie może wydać slotu z nowego dnia.
- **`GeminiRateLimiter.currentDay`** – Dzienne limity Google resetują się o północy czasu pacyficznego, nie w strefie użytkownika.

### `Sources/LLM/ModelOutput.swift`

- **`ModelOutput`** – Zdejmuje to, w co model owija odpowiedź: ogrodzenie markdown i odbity wrapper promptu, w dowolnej kolejności zagnieżdżenia. Żyje w warstwie promptów, by odpowiedź każdego backendu była czyszczona raz w `PromptRunning`, a nie w każdym miejscu wywołania, gdzie zapomniane zdjęcie przywraca dosłowny wrapper `<block>`, który Flash Lite znanie odbija.
- **`ModelOutput.peelWrapper`** – Kotwiczone oba końce i wymagany ten sam tag po obu stronach, więc prawowity tag inline nigdy nie zostanie wzięty za wrapper.

### `Sources/LLM/OllamaClient.swift`

- **`OllamaClient.keyProvider`** – Niepusty oznacza instancję chmurową: podpisuje każde żądanie i zgłasza awarie jako błędy chmury akceptowane przez `RoutingLLMClient.fallsBack`, więc martwy klucz oddaje obsługę silnikowi lokalnemu zamiast pokazać surowe 401.
- **`OllamaClient.keepAliveProvider`** – Nadpisuje `config.keepAlive` per żądanie, więc wartość z Ustawień obowiązuje bez przebudowy klienta.
- **`OllamaClient.resolveKey`** – `nil` dla silnika lokalnego; instancja chmurowa bez klucza zawodzi przed jakąkolwiek pracą sieciową.
- **`OllamaClient.bodyError`** – Odpowiedź 200 z `{"error":…}` to kształt Ollamy dla awarii *w trakcie generowania*: nagłówki są wysyłane od razu po przyjęciu żądania, więc kłopoty z pojemnością i ładowaniem modelu przychodzą w treści. Samo żądanie było poprawne, więc w chmurze musi trafić na przypadek akceptowany przez `fallsBack`; żaden z nich nie niesie wiadomości, dlatego tekst jest tam odrzucany.
- **`OllamaClient.statusError`** – `message` to własne ciało `{"error":…}` serwera – jedyna rzecz nazywająca wycofany lub źle zapisany model, czyli awarię, na którą najbardziej narażony jest zahardkodowany domyślny model chmurowy. 4xx znaczy, że żądanie jest błędne, więc celowo **nie** ma fallbacku: przekazanie ukryłoby martwe id modelu na zawsze.
- **`OllamaClient.generate`** – Nie catch-all: w instancji chmurowej `.cloudUnreachable` uruchamia fallback, a anulowane wywołanie nie może.
- **`OllamaClient.generate`** – Najpierw decyduje status: ciało 401 z chmury też dekoduje się jako komunikat błędu, a `.ollamaError` nigdy nie robi fallbacku.
- **`OllamaClient.prewarm`** – W chmurze nie ma nic rezydentnego do rozgrzania, a to biegnie przy każdym uruchomieniu – tylko marnowałoby czas GPU.
- **`OllamaClient.prewarm`** – Best-effort: błędy rozgrzewania nie mogą wychodzić na powierzchnię.
- **`OllamaClient.makeRequest`** – Klucz w nagłówku, nie w parametrze zapytania – nie trafia do logów dostępu proxy i serwera.

### `Sources/LLM/OllamaSpeechClient.swift`

- **`OllamaSpeechClient`** – Strona mowy silnika lokalnego (`lfm3-audio`). Audio przechodzi tylko przez zgodne z OpenAI trasy Ollamy `/v1/audio/*` – natywne `/api/chat` i `/api/generate` nie mają pól audio. Natywne API nadal odpowiada na kontrole wersji, modelu i keep_alive, których `/v1` nie obsługuje.
- **`OllamaSpeechClient.bufferBytes`** – ~0,25 s 16-bitowego mono 24 kHz: odtwarzanie startuje od pierwszego bufora, a parzysty rozmiar zachowuje całe próbki.
- **`OllamaSpeechClient.onDownload`** – Wywoływane raz, gdy zaczyna się pull, żeby użytkownik wiedział, czemu pierwsze użycie trwa minuty.
- **`OllamaSpeechClient.prepare`** – Struct zamiast `[String: String]`: jedno dodatkowe pole nie-string odczytałoby się inaczej jako „silnik za stary”.
- **`OllamaSpeechClient.prepare`** – Starszy serwer odpowiada na `/v1/audio/*` surowym tekstowym 404, nie do odróżnienia od brakującego modelu.
- **`OllamaSpeechClient.prepare`** – `/v1/audio/*` nie przyjmuje `keep_alive`; pusty natywny generate ładuje model i ustawia, jak długo zostaje.
- **`OllamaSpeechClient.synthesize`** – Wiszący nieparzysty bajt to pół próbki.
- **`OllamaSpeechClient.serverError`** – Trasy `/v1` opakowują błędy w stylu OpenAI (`{"error":{"message":…}}`), natywne jako `{"error":"…"}`.
- **`OllamaSpeechClient.baseURL`** – Własny URL silnika to `…/api/generate`; trasy mowy wiszą od jego korzenia.

### `Sources/LLM/PromptBuilder.swift`

- **`PromptBuilder.Humanizer`** – `light` porzuca wzorce strukturalne (~320 z ~1 040 tokenów) i zachowuje reguły słownictwa i interpunkcji – dla czytnika na Gemmie Google, gdzie 16k TPM nie uniesie pełnej dyrektywy w każdej partii.
- **`PromptBuilder.humanizeDirective`** – Prompty bloków dopisują to po instrukcji i przed opakowanym wejściem, więc każde żądanie czytnika ma wspólny prefiks, a KV cache Ollamy pomija prefill.
- **`PromptBuilder.buildBatchTranslation`** – Wiele bloków na żądanie. `seg` to celowo nie tag HTML, który Readability może wyemitować, więc nigdy nie zagnieździ się w sobie.
- **`PromptBuilder.readerHumanizer`** – Pass-through, reguły tagów i encje HTML mają pierwszeństwo przed humanizerem: tekst innerHTML niesie `&amp;`/`&nbsp;`, a dosłowne czytanie zakazu średnika wycięłoby ich `;` i zepsuło blok.
- **`PromptBuilder.buildExplainFix`** – Krótki polski powód poprawki w diffie gramatycznym (issue #51, #69): nazywa konkretną regułę gramatyki, pisowni lub interpunkcji stojącą za zmianą `error` w `correction` i dlaczego forma poprawiona jest właściwa – faktyczną regułę, a nie samą kategorię („literówka”), by uczeń mógł ją zapamiętać. Zawsze po polsku (język ucznia), niezależnie od języka tekstu. Dowolna strona zmiany może być pusta (czyste wstawienie lub usunięcie). Najwyżej dwa zdania (reguła ortograficzna rzadko mieści się w jednym) – lista rozwijana zawija w pionie, więc dwie linie są w porządku.
- **`PromptBuilder.buildExplainFix`** – `original` nie jest już osadzane – podanie obu tekstów pozwalało modelowi zrekonstruować cały diff i opowiadać także każdą wcześniejszą poprawkę.
- **`PromptBuilder.buildExplainFix`** – `englishRules` zamienia uziemienie: karty gramatyki angielskiej (dla tekstu angielskiego pod angielskim drugim językiem – wywołujący to wykrywa) zamiast polskich kart RJP. Różnią się tylko przykłady i ramowanie reguł; szkielet (wyjaśnij tylko tę zmianę, dwa zdania, odpowiedź po polsku, zapasowa klauzula bez reguły, ochrona przed halucynacjami, zneutralizowany kontekst) jest wspólny. Wykrywanie języka stojące za `englishRules` może się mylić na krótkim lub mieszanym tekście, więc obie klauzule zapasowe są sformułowane względem języka własnej bazy („not English” / „not Polish”) – źle uziemiony prompt nadal musi pozwolić modelowi odrzucić karty, zamiast wciskać jedną w tekst, którego nie obejmują.
- **`PromptBuilder.buildExplainFix`** – `style` odzwierciedla przebieg poprawki, który dał diff: polskie karty stylu dołączają do bazy tylko przy poprawce gramatyka+styl. W trybie samej gramatyki żadna zmiana nie może wynikać ze stylu, więc dostarczanie kart stylu tylko zachęcałoby do cytowania jednej z nich, a baza wyłącznie RJP odzyskuje wyraźnie autorytatywne ramowanie.
- **`PromptBuilder.buildExplainFix`** – Oba zestawy kart są pisane po polsku dla polskich uczniów, więc przy angielskim języku podstawowym uziemienie jest całkiem pomijane: zwykłe wyjaśnienie nazywające regułę po angielsku, bez bloku `<rules>`.
- **`PromptBuilder.quoted`** – Dla fragmentów wstawianych w cytowaną prozę instrukcji („…the word "X"…”): cudzysłów w tym fragmencie zakończyłby cytat i wypchnąłby resztę fragmentu do samej instrukcji, poza ogrodzenie treści.

### `Sources/LLM/PromptRunning.swift`

- **`LLMClient.longFormTimeout`** – Wywołania czytnika generują całe artykuły blok po bloku; 60 s nie wystarcza.
- **`LLMClient.translateBlock`** – Metody czytnika zdejmują wrapper tu, raz: Flash Lite odbija własny wrapper promptu, a miejsce wywołania, które zapomni go zdjąć, renderuje dosłowne `<block>` i utrwala je w cache.

### `Sources/LLM/RoutingLLMClient.swift`

- **`StreamProgress`** – Kto jest właścicielem popupu, jest rozstrzygane raz, pod jedną blokadą, więc token i deadline nigdy nie wygrają obaj. `Mutex` jest nieskopiowalny, więc dwaj konkurenci docierają do niego przez referencję.
- **`RoutingLLMClient.localModel`** – Wywołujący przekazują aktywną (być może chmurową) nazwę modelu, której Ollama by nie rozpoznała.
- **`RoutingLLMClient.onFallback`** – `longForm` odróżnia własne wywołania czytnika (mają timeout) od interaktywnych zapytań, więc przekazanie z przechwycenia popupu nie może przemianować silnika artykułu, który chmura nadal tłumaczy.
- **`RoutingLLMClient.deadline`** – Model chmurowy milczący tak długo jest gorszy od lokalnego: gemini-3.5-flash-lite odpowiada na prompt z 43 tokenami w ~30 s i oddaje cały strumień naraz, więc nic nie zgłasza błędu, a popup po prostu stoi.
- **`RoutingLLMClient.localReady`** – Pytane tylko tuż przed odpaleniem deadline, bo rozwiązywanie silnika może go uruchomić. Chmura jest sprzedawana jako ścieżka bez pobierania, więc przekazanie na takich instalacjach zamieniłoby wolną odpowiedź w brak odpowiedzi.
- **`RoutingLLMClient.scoped`** – Operacja czytnika zachowuje tę samą decyzję routingu, współdzieląc transporty i ich limiter.
- **`RoutingLLMClient.fallsBack`** – Awarie, które silnik lokalny nadal może obsłużyć; wszystko inne to rzeczywisty problem z żądaniem.
- **`RoutingLLMClient.generate`** – Długie wywołania czytnika niosą własny timeout i zasadnie trwają minutami; deadline dostają tylko zapytania interaktywne.
- **`RoutingLLMClient.generate`** – Przegrana claimu oznacza, że popup ma już model lokalny; spóźniony token wylądowałby w środku jego odpowiedzi.
- **`RoutingLLMClient.generate`** – Deadline tylko na pierwszy token: strumień, który już mówi, może pauzować jak długo chce.
- **`RoutingLLMClient.generate`** – Gdy nie ma lokalnego silnika do przekazania, czekanie na wolną chmurę nadal jest lepsze niż pusty popup.
- **`RoutingLLMClient.generate`** – Timer po prostu przestaje mieć znaczenie, gdy strumień się odezwie; czekanie także na niego trzymałoby każdą skończoną odpowiedź chmury otwartą do deadline.
- **`RoutingLLMClient.generate`** – Restart w środku strumienia zduplikowałby to, co popup już pokazuje.
- **`RoutingLLMClient.withDeadline`** – Uruchamia `work` pod deadline, zgłaszając milczącą chmurę jako `.cloudUnreachable`, by przejęła ją ścieżka fallbacku wywołującego.
- **`RoutingLLMClient.withDeadline`** – `nil` oznacza, że deadline się wycofuje – bez lokalnego silnika do przekazania wolna chmura nadal jest jedyną odpowiedzią.

### `Sources/Settings/APIKeyStore.swift`

- **`APIKeyStore`** – Klucze API chmury w Keychain – jedyne sekrety aplikacji; UserDefaults trzymałby je w jawnym plist.
- **`APIKeyStore.save`** – Fałsz, gdy Keychain odrzucił zapis (zablokowany keychain, odmowa ACL); wywołujący musi to zakomunikować, bo inaczej pole dalej pokazuje klucz, którego po restarcie nie będzie.

### `Sources/Settings/KeyChordRecorder.swift`

- **`KeyChordRecorder.keyDown`** – Kod klawisza 53 to Esc, który anuluje nagrywanie.

### `Sources/Settings/LanguagePickers.swift`

- **`LanguagePickers`** – Para języka podstawowego i drugiego jest wspólna dla menu paska i formularza Ustawień – znacznik „Automatic”, reguła filtra odpowiednika i etykiety nie mogą być utrzymywane w dwóch ręcznie synchronizowanych kopiach.

### `Sources/Settings/ModelCatalogList.swift`

- **`ModelCatalogList.body`** – `HStack`, nie `LabeledContent`: `LabeledContent` przekazuje etykietę wiersza kontrolkom jako ich nazwę dostępności, więc każdy przycisk Pobierz i Usuń byłby odczytywany jako nazwa modelu zamiast akcji.

### `Sources/Settings/ModelDownload.swift`

- **`downloadModel`** – Sumowane po warstwach, kluczowane statusem każdej linii (niesie digest warstwy): `completed/total` pojedynczej warstwy to nie pull – mała warstwa kończąca się pierwsza pokazałaby pełny pasek dla całego bloba.

### `Sources/Settings/OllamaModelLister.swift`

- **`OllamaModelLister.parseDate`** – Ollama stempluje 5–6 cyfr ułamkowych, które `ISO8601DateFormatter` odrzuca – sekundy są wystarczającą precyzją.

### `Sources/Settings/OnboardingView.swift`

- **`OnboardingView.modelChoices`** – Aktywny wybór jest zawsze na liście, nawet przed pobraniem: wybór bez pasującego tagu zostawia picker pusty i nic na ekranie nie nazywa używanego modelu.
- **`OnboardingView.body`** – Warte pokazania dopiero gdy jest co wybierać; ścieżka pierwszego uruchomienia pobiera jeden model, który aktywuje się sam.
- **`OnboardingView.downloadSpeechModel`** – Oddzielone od `download`: model mowy nie może stać się aktywnym modelem tłumaczenia.
- **`OnboardingView.download`** – Ciche cofnięcie wiersza czytało się jak sukces; użytkownik poszedłby dalej bez zainstalowanego modelu.

### `Sources/Settings/SettingsStore.swift`

- **`SettingsStore.keepAliveChoices`** – Jak długo Ollama trzyma lokalny model w pamięci po żądaniu, w minutach; `-1` znaczy bez końca.
- **`SettingsStore.autoSecond`** – Wartość wartownika w UserDefaults dla automatycznego drugiego języka (w kodzie `nil`).
- **`SettingsStore.loadingKeys`** – Ustawiane, gdy `loadAPIKeys` zasiewa dwie właściwości, żeby ich `didSet` nie zapisywał z powrotem tego, co właśnie przeczytał.
- **`SettingsStore.provider`** – Silnik obsługujący prompty. Domyślny pozostaje lokalny – chmura jest opt-in, bo wysyła tekst do Google.
- **`SettingsStore.activeModel`** – Model, którego musi używać każde wywołanie LLM – trzej dostawcy nazywają modele inaczej.
- **`SettingsStore.apiKey`** – Nie opiera się na UserDefaults: źródłem prawdy jest Keychain, tak jak `launchAtLogin` odwołuje się do SMAppService. Puste do `loadAPIKeys()` – tam wyjaśniono, czemu odczyt nie może nastąpić w `init`.
- **`SettingsStore.reportKeySave`** – Po cichu porzucony klucz wyszedłby dopiero po restarcie jako `.missingAPIKey` bez wskazówki dlaczego. `SecureField` zapisuje przy każdym naciśnięciu klawisza, więc powiadomienie wysyła tylko przejście ok→błąd (ze stałym identyfikatorem), inaczej trwale awaryjny Keychain dawałby jedno powiadomienie na wpisany znak.
- **`SettingsStore.loadGoogleAPIKey`** – Wczytuje jeden klucz z Keychain, raz i tylko dla `SecureField`, który jest faktycznie na ekranie. Nic innego go nie potrzebuje: `GeminiClient` i `OllamaClient` chmury wołają `APIKeyStore.read` same przy każdym żądaniu, więc te dwie właściwości istnieją wyłącznie, by zasilać pola. Odczyt w `init` kosztował każde uruchomienie dwa odczyty Keychain, a na samopodpisanym buildzie, którego podpis zmienia się z każdym wydaniem, to dwa monity o hasło – nawet przy silniku lokalnym, który nie pokazuje żadnego z pól.
- **`SettingsStore.secondLanguage`** – `nil` znaczy Automatic: druga strona jest wykrywana per zaznaczenie/stronę.
- **`SettingsStore.fixChord`** – Bezokienkowy skrót „popraw gramatykę w miejscu” (issue #21), domyślnie Ctrl+Cmd+G.
- **`SettingsStore.translateInPlaceChord`** – Bezokienkowy skrót „tłumacz w miejscu” (issue #21), domyślnie Ctrl+Cmd+T.
- **`SettingsStore.speechEnabled`** – Wyłączone chowa wszystkie kontrolki mowy i zatrzymuje narratora.
- **`SettingsStore.onSpeechEnabledChange`** – Części AppKit (pasek narzędzi czytnika, narrator) nie mogą obserwować store tak jak widoki SwiftUI.
- **`SettingsStore.keepAliveMinutes`** – Tylko silnik lokalny: hosty chmurowe ignorują `keep_alive`.
- **`SettingsStore.keepAlive`** – Wartość `keep_alive`, jaką akceptuje Ollama – napis z czasem trwania albo `-1` dla „nigdy nie zwalniaj”.
- **`SettingsStore.readerCinemaMode`** – Przyciemnia każdy ekran poza oknem czytnika – domyślnie włączone, przełączane z paska czytnika, zapamiętywane.
- **`SettingsStore.init`** – Nie `bool(forKey:)`: brakujący klucz musi czytać się jako włączony, inaczej aktualizacja wyłączyłaby mowę.
- **`SettingsStore.init`** – Domyślnie włączone; `bool(forKey:)` nie odróżnia „nigdy nie ustawiono” od „wyłączono”, stąd odczyt przez `object`.

### `Sources/Settings/SettingsView.swift`

- **`SettingsView.installedModelChoices`** – Aktywny wybór jest zawsze na liście, nawet gdy nie jest jeszcze zainstalowany – inaczej picker robi się pusty i nic na ekranie nie nazywa używanego modelu.
- **`SettingsView.body`** – Każda chmura wraca do tego modelu przy wyczerpanym limicie lub martwym kluczu, więc musi dać się tu zainstalować.
- **`SettingsView.body`** – Zwinięte pod silnikiem chmurowym: to wtedy model zapasowy, a nie ten, który użytkownik wybiera na co dzień.
- **`SettingsView.body`** – `HStack`, nie `LabeledContent`: rejestrator to `NSView` o stałej wysokości, a `LabeledContent` opuszcza go poniżej linii bazowej etykiety zamiast wyśrodkować w wierszu.
- **`SettingsView.body`** – Licznik jest sensem wiersza – wartość zamrożona w chwili otwarcia okna jest gorsza niż żadna.
- **`SettingsView.cloudSection`** – Odczyt Keychain mieszka tu, nie w oknie: przy dostawcy lokalnym ta sekcja się nie renderuje, a pytanie o hasło logowania, by wypełnić niewidoczne pole, to dokładnie błąd, którego to unika.
- **`SettingsWindowConfigurator`** – Trzy rzeczy, których scena Settings sama nie powie: okno aplikacji `LSUIElement` musi podążać za aktywną Space; tytuł komponowany przez system („Glosso Settings”) pochodzi z nielokalizowanego bundle’a nawet w polskim systemie; a scena `Settings` wychodzi bez `.resizable` niezależnie od `windowResizability`, więc przycisk zoom pozostaje martwy, a formularza nie da się powiększyć – co dokładnie wyklucza „obsługę dowolnych rozmiarów okna”.
- **`SettingsWindowConfigurator.updateNSView`** – Każdy ponowny `body` ląduje tu, także tyknięcie limitu co 5 s – `ConfiguringView` nic nie robi, o ile treść się nie zmieniła.
- **`ConfiguringView.scheduleFit`** – Nigdy w trakcie przebiegu layoutu: zmiana rozmiaru okna z jego własnego layoutu to rekurencja, która przepełniła stos w popupie. Następny obrót runloopa jest też momentem, gdy nowa treść da się zmierzyć.
- **`ConfiguringView.fitWindowToContent`** – Okno, które nie jest jeszcze na ekranie, nie ma sufitu do przycięcia – ponów w następnym obrocie zamiast zapamiętywać wysokość zmierzoną względem bieżącego rozmiaru samego okna, co przypięłoby ją na stałe.
- **`ConfiguringView.fitWindowToContent`** – Własne przeciągnięcie użytkownika przeżywa każde ponowne renderowanie; tylko zmieniona wysokość treści je zastępuje.
- **`ConfiguringView.fitWindowToContent`** – Mierzone z samego okna: `frameRect(forContentRect:)` nie zgłasza tu paska tytułu i ucina ostatni wiersz.
- **`ConfiguringView.fitWindowToContent`** – Lewy górny róg przypięty, potem przycinany jak popup: rośnięcie w dół poza krawędź ekranu ukryłoby właśnie te wiersze, które to dopasowanie ma pokazać.
- **`SettingsWindowSizing.formContentHeight`** – Zgrupowany `Form` opiera się na scrollu, a scroll view pod konkretną propozycją zgłasza wysokość okna, nie treści – więc prawdziwa liczba pochodzi z widoku dokumentu, jedynego miejsca, gdzie AppKit ją trzyma.

### `Sources/Speech/Narrator.swift`

- **`Narrator`** – Czyta tekst kawałek po kawałku. Jedna instancja obsługuje całą aplikację, więc nowa sesja zawsze kończy poprzednią – popup i czytnik nigdy nie mówią jednocześnie.
- **`Narrator.lookahead`** – Generowanie biegnie ~4× szybciej niż odtwarzanie; powyżej tej ilości zakolejkowanego audio czeka się zamiast pobierać więcej tekstu, żeby wstrzymany artykuł nie syntezował się do końca w tle.
- **`Narrator.start`** – `next` wydaje tekst do przeczytania, jeden kawałek na wywołanie, a na końcu `nil`; może czekać (czytnik czeka na wciąż tłumaczony blok). `language` ustala głos na całą sesję: krótki kawałek („OK.”, cytowane imię) błędnie wykryty osobno przełączałby akcent w środku tekstu. `nil` wykrywa per kawałek.
- **`Narrator.start`** – Silne przechwycenie jest w porządku: domknięcie żyje tylko tak długo, jak to wywołanie `prepare`.

### `Sources/Speech/PCMStreamPlayer.swift`

- **`PCMStreamPlayer`** – Odtwarza strumień PCM modelu mowy w miarę napływu. `AVAudioPlayer` potrzebowałby całego pliku (sekundy ciszy przy długiej odpowiedzi), a nagłówek WAV strumienia niesie zastępcze rozmiary, którym nie można ufać.
- **`PCMStreamPlayer.generation`** – Podbijane przez `stop()`, by zakończenia buforów, które odrzucił, nie liczyły się na poczet następnej sesji.
- **`PCMStreamPlayer.enqueue`** – `@Sendable` trzyma domknięcie poza głównym aktorem: AVFoundation woła je na własnym wątku renderowania. Odtwarzacz żyje tyle co aplikacja, więc silne przechwycenie nic nie kosztuje.
- **`PCMStreamPlayer.pause`** – Każde wywołanie węzła jest strzeżone przez `attached`: `AVAudioPlayerNode` zgłasza wyjątek użyty poza silnikiem, a narrator woła `stop()` zanim cokolwiek zakolejkowano.

### `Sources/Speech/SpeechAudio.swift`

- **`SpeechAudio.sampleRate`** – `/v1/audio/speech` z `response_format: pcm` streamuje 16-bitowe little-endian mono z tą częstotliwością.
- **`SpeechAudio.minimumEngineVersion`** – Najstarszy silnik, na którym zweryfikowano wszystkie endpointy mowy; samo `/v1/audio/speech` pochodzi z 0.40.8.
- **`SpeechAudio.isSpeechModel`** – Ollama wymienia model jako `lfm3-audio:<tag>`. Nie umie tłumaczyć tekstu, więc pickery modeli tłumaczenia go ukrywają.
- **`SpeechAudio.maxChunkLength`** – Wystarczająco krótki, by pierwszy kawałek zaczął grać szybko, a następny generował się w trakcie odtwarzania.
- **`SpeechAudio.voiceLanguages`** – Głosy modelu mają postać `<gender>-<language>`; nazwy NaturalLanguage mapują się na jego listę języków.
- **`SpeechAudio.voice`** – Język, dla którego model nie ma głosu (rosyjski), spada do samej płci, którą serwer akceptuje.
- **`SpeechAudio.spellingOutNumbers`** – Model czyta cyfry z angielskim akcentem w każdym innym języku („1989” wróciło jako „W następstwie tego roku”), więc liczby trafiają do niego jako słowa. `%` dostaje słowo tylko po polsku, bo w tym języku to zmierzono.
- **`SpeechAudio.chunks`** – Całe zdania pakowane do `maxChunkLength`; zbyt długie zdanie dzieli się na spacjach. URL-e są wycinane, bo czytane na głos to szum.
- **`SpeechAudio.isSupported`** – Porównanie numeryczne kropka po kropce; przyrostek pre-release (`-rc1`) jest ignorowany.

### `TestsIntegration/GeminiLiveTests.swift`

- **`GeminiLiveTests`** – Uderza w prawdziwe Gemini API; po cichu pomija testy bez skonfigurowanego klucza, żeby zestaw pozostał zielony bez chmury.
- **`translatesABatchOfBlocksAgainstLiveGemini`** – Format partii działa tylko, jeśli model go respektuje; nic innego tego nie dowodzi.
- **`catalogModelsAreServedByTheAPI`** – Katalog hardkoduje id modeli; ten test wyłapuje zmianę ich nazw przez Google.
- **`catalogModelsAreServedByTheAPI`** – Z kluczem w ręku wszystko poza 200 to prawdziwa awaria – wcześniejszy return ukryłby zepsuty listing.
- **`catalogModelsAreServedByTheAPI`** – `maxOutputTokens` jest przycinane do tej stałej; powyżej własnego sufitu modelu API odrzuca każde wywołanie z limitem.

### `TestsIntegration/OllamaCloudLiveTests.swift`

- **`OllamaCloudLiveTests`** – Uderza w prawdziwe Ollama Cloud; po cichu pomija testy bez skonfigurowanego klucza, żeby zestaw pozostał zielony bez niego.
- **`translatesAgainstLiveOllamaCloud`** – Cała integracja opiera się na tym, że chmura mówi NDJSON silnika lokalnego; nic innego tego nie dowodzi.
- **`theCloudAcceptsTheLockedGenerationOptions`** – `think:false` jest nieudokumentowane na hoście chmurowym, a gemma4:31b ogłasza myślenie. Gdyby zostało odrzucone wprost, to wywołanie by zawiodło, a nie tylko trwało dłużej.
- **`theDefaultModelIsStillServed`** – Domyślne id modelu jest zahardkodowane, a Ollama wycofuje modele chmurowe według opublikowanego harmonogramu.
- **`theDefaultModelIsStillServed`** – Ten endpoint nie wymaga klucza, więc porażka tutaj jest prawdziwa, nie pominięciem z braku poświadczeń.

### `scripts/package.sh`

- **sekcja podpisywania** – Podpis ze stałą, samopodpisaną tożsamością „Local Self-Signed” (zob. `project.yml`), bez notaryzacji; pierwsze uruchomienie na innym Macu wymaga jednorazowego „Otwórz mimo to” (Open Anyway).
- **sekcja pakowania** – `ditto` (nie `zip`) zachowuje podpis kodu i resource forki.
- **sekcja CI** – CI potrzebuje tylko podpisanego `.zip`; lokalna instalacja i uruchomienie poniżej są nieprzyjazne dla środowisk bez głowy (`open` zawodzi z LSOpenURLs -10825, a `/Applications` nie jest zapisywalne na runnerze).

### `scripts/run.sh`

- **sekcja uruchamiania** – Poprzednia instancja jest zastępowana, żeby pasek menu pokazywał świeży build.

### `scripts/test.sh`

- **nagłówek skryptu** – Domyślnie offline; usługi na żywo wymagają jawnego dostawcy i poświadczeń ze środowiska.

### `docs/index.html`

- **sekcja `Showcase` (panel Popraw)** – Wierne odtworzenie panelu Glosso w trybie Popraw, bo macOS blokuje zrzuty natywnych okien.
- **sekcja `Reader`** – Wierne odtworzenie okna czytnika, bo macOS blokuje zrzuty natywnych okien.

### `docs/en/index.html`

- **`Showcase` section (Fix panel)** – Wierne odtworzenie panelu Glosso w trybie Fix, bo macOS blokuje zrzuty natywnych okien.
- **`Reader` section** – Wierne odtworzenie okna czytnika, bo macOS blokuje zrzuty natywnych okien.

### `docs/styles.css`

- **nagłówek arkusza** – Strona w stylu „drench” w odcieniu indygo z koralowym akcentem. Display: Bricolage Grotesque; UI i treść: font systemowy (świadomie, dla wierności macOS).
- **`--font-read`** – Krój treści czytnika – ten sam stos, którym składa się prawdziwe okno.
- **`--track` (zmienne chromu okna)** – Chrom odtworzonych okien: tor segmentowanego przełącznika i obrys szklanych kółek.
- **kotwice nawigacji** – Cele kotwic omijają przyklejoną nawigację zamiast chować się pod nią.
- **keycaps na białych powierzchniach** – Keycaps na białych powierzchniach (pasek capa, karty przewodnika) mają tint, by czytały się jako klawisz.
- **`.gseg`** – Segmentowany przełącznik macOS: jeden tor, aktywny segment wypełniony. Celowo neutralny – w aplikacji wybór nie jest barwiony akcentem.
- **okrągłe przyciski-akcje** – W aplikacji to szkło, tutaj biel z włoskowatym obrysem.
- **ekran showcase** – Bez kropek traffic-light: panel Glosso jest bezramkowy i nigdy ich nie ma; ekran to sam gradient.
- **nagłówki sekcji** – Jedno traktowanie nagłówka dla każdego pasma poniżej hero: tytuł i lede wyrównane do lewej, wspólny dolny rytm. Sekcje różnią się treścią, nigdy sposobem, w jaki się zapowiadają.
- **kolumna siatki czytnika** – Kolumna siatki nie może rosnąć do min-content okna – inaczej pasek tytułu rozpycha stronę na telefonie.
- **zunifikowany pasek narzędzi czytnika** – Tytuł i podtytuł dzielą wiersz z kontrolkami, tak jak w oknie czytnika.
- **tytuł paska czytnika** – `overflow` i `min-width` są potrzebne: bez nich nieprzełamywalny tytuł wypycha całe okno poza szerokość telefonu.
- **podtytuł paska czytnika** – Podtytuł niesie postęp i silnik – jedyne miejsce, gdzie okno mówi, kto tłumaczy.
- **treść czytnika** – Treść czytnika składa się szeryfem („Dwugłos”), a nie fontem UI – tak jak prawdziwe okno. Reguła Systemowego UI dotyczy chromu okna, nie tekstu artykułu.
- **nota od tłumacza** – Dwie włoskowate linie, bez pudełka – cytat, nie karta.
- **czat w czytniku** – Czat świadomie porzuca typografię książki: to rozmowa, więc font UI i dymki jak w Wiadomościach.
- **`[data-reveal]` (animacja wejścia)** – Treść jest domyślnie widoczna, a odsłanianie tylko ją wzbogaca. `@starting-style` dostarcza klatkę wejścia, więc nie ma stanu ukrycia zależnego od JS ani scrolla – crawlery, prerendery i zrzuty sprzed timera zawsze malują prawdziwą treść. Każda sekcja dostaje własną oś, żeby odsłonięcie przy ładowaniu nie było jednym jednolitym fade’em.
- **`@media (prefers-reduced-motion)` (`.hero__chord .kbd-2`)** – Opóźnienie plus `backwards-fill` inaczej trzymałoby klawisz akordu uniesiony przed zatrzaśnięciem.

### `Tests/AlternativesParserTests.swift`

- **`dropsDuplicatesCaseInsensitively`** – Echo klikniętego słowa jest szumem na liście *alternatyw* dla niego, więc parser go odrzuca.

### `Tests/AppCoordinatorSpeechTests.swift`

- **`switchingSpeechOffStopsReading`** – Test okablowuje `settings.onSpeechEnabledChange` tak samo jak `AppDelegate`.
- **`switchingSpeechOffStopsReading`** – `Narrator.start` samo zatrzymuje odtwarzacz, więc dopiero zatrzymanie po tym punkcie (`stopsBefore`) dowodzi, że to przełączenie ustawienia je spowodowało.

### `Tests/AppCoordinatorTests.swift`

- **`trailingSnapshotAcceptsACopyThatPrecededTheCallbacks`** – `landedChangeCount = 5` to kopia z gestu, która wylądowała już w chwili callbacku; `trailingChangeCounts = [4]` to migawka sprzed gestu.
- **`trailingSnapshotRefusesAnUntouchedClipboard`** – `landedChangeCount = 5` to nieaktualna zawartość skopiowana na długo przed gestem, a `trailingChangeCounts = [5]` oznacza, że migawka już widziała tę kopię.
- **`liveAXSelectionBeatsAStaleCopyInsideTheSnapshotWindow`** – `landedChangeCount = 5` to niepowiązana kopia, która wylądowała przed gestem, a `trailingChangeCounts = [4]` oznacza, że migawka poprzedza tę kopię.
- **`aSecondDoubleCopyTearsDownTheInFlightStream`** – Pierwsze przechwycenie jest zawieszone w środku strumienia; drugie tylko odpytuje (`readyAfterAttempts = nil`), żeby nie strumieniowało i nie mąciło listy tokenów; wznowienie pierwszego po anulowaniu nie może dopisać „late”.
- **`startWiresPopupDismissToCancelTheCapture`** – Okablowanie `onDismiss` powinno anulować przechwytywanie, więc anulowane przechwycenie nigdy nie dopisuje „late”.
- **`captureRequiresChangeCountStrictlyAboveBaseline`** – Wywołanie z `baseline: 7` przy `landedChangeCount = 7` sprawdza równość: licznik musi być ściśle większy od bazowego, nie równy.
- **`failedSyntheticCopyGivesBackTheUsersClipboard`** – Kopia aplikacji docelowej ląduje w schowku, ale za późno lub w nieczytelnej postaci dla odpytywania.
- **`fixGrammarReadsASelectionTheTerminalCopiedOnSelection`** – Terminale nie udostępniają `AXSelectedText` (`axReader.text = nil`); zaznaczenie zostało skopiowane w chwili zaznaczenia myszą, więc bazowy licznik akordu jest już po kopii (`landedChangeCount` i `currentChangeCount` równe 5), a migawka `trailingChangeCounts = [4]` pochodzi sprzed zaznaczenia.
- **`fixGrammarRefusesAClipboardOlderThanTheSnapshot`** – Terminale nie udostępniają `AXSelectedText`; schowek jest nieaktualny, skopiowany na długo przed akordem (`landedChangeCount = 5`), a migawka `trailingChangeCounts = [5]` już widziała tę kopię.
- **`fixGrammarFallbackInTerminalCopiesToClipboard`** – Brak wklejenia (`replacedText == nil`), bo w terminalu wklejenie dopisałoby tekst zamiast go zastąpić.
- **`fixGrammarEmptyAXReadThroughoutStillCopiesWithoutVerifiedTarget`** – Odczyt AX zwraca pusty ciąg (`""`, nie `nil`) zarówno przed, jak i po.
- **`fixGrammarCopiesToClipboardWhenSelectionCollapsed`** – Odczyt AX daje tekst przy przechwytywaniu, a przy wklejaniu zaznaczenie jest już zwinięte (`texts = ["teh cat", ""]`); brak wklejenia (`replacedText == nil`), bo wstawiłoby tekst w miejscu kursora.
- **`undoAfterASynonymSwapDropsTheFixGrammarCache`** – Liczniki `runCount` w kolejnych krokach: tłumaczenie daje 1, naprawa gramatyki 2; podmiana synonimu (`handlePickAlternative`) nadpisuje wpis `.fixGrammar`, a `handleUndo` musi go usunąć; powrót do `.translate` pochodzi z cache (bez uruchomienia), natomiast `.fixGrammar` po usunięciu z cache musi się uruchomić ponownie, dając 3.
- **`fetchFixReasonThreadsChangeOriginalAndSecondLanguage`** – Ugruntowanie stylu wyjaśnienia (`fixStyle`) zawsze odzwierciedla bramkę kierunku.
- **`axFallbackBailsWhenFrontmostAppChanged`** – Schowek nigdy nie dostaje kopii (`readyAfterAttempts = nil`), więc test wchodzi w obszar fallbacku AX.
- **`doesNotPrefetchOnTheCloudProvider`** – Test czeka na każdy przypadkowo zaplanowany prefetch, zanim zaasertuje, że żaden nie został zaplanowany; chmura liczy każde żądanie, także spekulatywne korekty.
- **`changingToneInvalidatesTheActionCache`** – Liczniki `runCount`: tłumaczenie trafia do cache (1), chybienie dla `.fixGrammar` uruchamia żądanie (2), powrót do `.translate` pochodzi z cache z pierwszego planu (bez uruchomienia), `handleFormalityChange(.formal)` czyści cache i ponownie uruchamia tłumaczenie (3), a kolejne `.fixGrammar` musi się uruchomić ponownie, bo cache został wyczyszczony (4).
- **`undoDropsTheRewordedTranslateCacheSoARoundTripRecomputes`** – Tłumaczenie trafia do cache (`runCount` 1), `handlePickAlternative` (reword) nadpisuje wpis `.translate`, a `handleUndo` musi go usunąć; po jego usunięciu powrót do `.translate` musi uruchomić się ponownie (2).

### `Tests/BlockBatchParserTests.swift`

- **`ignoresProseFencesAndAnEchoedWrapperAroundTheSegments`** – Parser skanuje tekst zamiast kotwiczyć się na jego początku, dzięki czemu przyzwyczajenia modelu dotyczące opakowywania odpowiedzi można ignorować.
- **`rejectsAMissingSegment`** – Przypadek uszkodzenia: dwa bloki scalone w jedną odpowiedź zostawiłyby po cichu jeden blok nieprzetłumaczony.
- **`rejectsReorderedSegments`** – Zmiana kolejności jest widocznym objawem tego, że model gubi, który tekst należy do którego id.

### `Tests/CloudModelCatalogTests.swift`

- **`defaultIsTheAccurateGemmaEntry`** – Test wyłapuje sytuację, w której wyszukiwanie po nazwie wpada na `models[0]` po zmianie nazwy.
- **`everyEntryAsksForAtLeastOneBlockPerRequest`** – Pakowacz zwiększa liczbę bloków do tej wartości i obcina ją przez `min()`, więc zero lub wartość ujemna po cichu zwinęłyby każdą paczkę do jednego bloku; czytnik nadal by działał, tylko wolniej, niż wynika z pomiarów, a nic nie zgłosiłoby regresji.
- **`unknownModelResolvesToTheDefaultBatch`** – Z tego samego powodu co przy wyszukiwaniu limitów: id pochodzi z ustawień, a katalog zmienia się pod nim.
- **`modelIDsAreUnique`** – Id jest kluczem zarówno przy wyszukiwaniu limitów, jak i w koszykach limitów na model w limitarze.
- **`readerHumanizerIsLightOnlyForGoogleGemma`** – Id z Ollama Cloud i lokalne nigdy nie pasują do katalogu i nie mogą dziedziczyć poziomu wpisu domyślnego.

### `Tests/EmbeddedModelCatalogTests.swift`

- **`recommendsBySpeedAccuracyTierForRAM`** – Mac z 36 GB ma trafiać na 26B (empirycznie skalibrowany optymalny punkt), a nie na 31B.

### `Tests/EngineManagerTests.swift`

- **`resolvedBaseURLNeverProvisions`** – Brak zainstalowanego handlera: każde żądanie by się nie powiodło, a uruchomienie procesu wymagałoby binarki; nic z tego nie ma miejsca.
- **`concurrentEnsureAndTranslationShareOneStart`** – Opóźnienie jest na tyle długie, że drugie wywołanie przychodzi, gdy pierwszy start jest jeszcze w toku.
- **`concurrentEnsureAndTranslationShareOneStart`** – Dwa starty sprawdzałyby dostępność osobno (a bez osiągalnej Ollamy każdy uruchomiłby własne `serve`, które zabija drugie).

### `Tests/GeminiClientTests.swift`

- **`truncatedGenerationIsAnError`** – Parytet z `done_reason == "length"` w Ollamie: pół-przetłumaczony blok nie może być zastosowany tak, jakby był kompletny.
- **`promptLevelRefusalIsNotABlankSuccess`** – Odrzucony prompt wraca z `promptFeedback` i bez żadnych kandydatów, więc `finishReason` jest nil, a tekst to `""`; zwrócenie go wyświetliłoby puste tłumaczenie bez błędu.
- **`emptyResponseWithoutAReasonIsMalformedNotBlocked`** – Nic nie wskazuje na odmowę modelu, więc to uszkodzona odpowiedź; czytnik słusznie zalicza ją do licznika przerwania, w przeciwieństwie do odmowy.
- **`badKeyIsReportedAsInvalidNotAsAGenericHTTPError`** – Google odpowiada na zły klucz kodem 400 INVALID_ARGUMENT, a nie 403, więc sam status nic by użytkownikowi nie powiedział.
- **`overloadedServerLooksLikeAnUnreachableCloud`** – 503 „model is overloaded” jest rutynowy w darmowej warstwie; tylko błędy, które `RoutingLLMClient` uznaje za nadające się do fallbacku, zostawiają lokalny silnik jako wyjście awaryjne.
- **`blockedGenerationIsAnErrorNotAnEmptyTranslation`** – Kandydat SAFETY nie ma części, a zwrócenie jego pustego tekstu wyświetliłoby puste okno.
- **`aRefusedRequestSpendsNoQuota`** – Klucz jest sprawdzany lokalnie, więc dzienny licznik nie może się ruszyć dla wywołania, którego Google nigdy nie widział.
- **`aLongRetryDelayFallsBackInsteadOfStalling`** – Czekanie na 40 s od Google jest gorsze niż natychmiastowa odpowiedź lokalnego modelu.
- **`requestPinsTemperatureAndDisablesThinking`** – Oba ustawienia są kluczowe: włączone myślenie kosztuje 10–26 s na zapytanie, a niezerowa temperatura czyni wynik niepowtarzalnym.

### `Tests/GeminiRateLimiterTests.swift`

- **`FakeClock`** – Zegar sterowany ręcznie przez test, żeby czekanie na okno 60 s nie kosztowało czasu rzeczywistego.
- **`Waits`** – Zbiera wywołania zwrotne oczekiwania limitera, które odpalają poza własnym aktorem testu.
- **`requestsBeyondRPMWaitForTheWindowToRoll`** – Trzecie żądanie nie ma już wolnego miejsca, więc musi odczekać resztę minuty.
- **`promptLargerThanTheWholeBudgetStillGoesThrough`** – Nic nigdy nie zrobiłoby dla niego miejsca, a wieczne blokowanie zabiłoby czat czytnika przy długich artykułach.
- **`settleReplacesTheEstimateWithTheReportedCount`** – Po zaksięgowaniu rzeczywistego kosztu następny prompt 900 tokenów mieści się w tej samej minucie.
- **`dailyCounterSurvivesARestartAndResetsOnANewDay`** – Nowa instancja na tych samych `defaults` symuluje restart: zużycie dnia musi przetrwać proces.
- **`perModelDailyCountersDoNotShareABucket`** – Flash Lite ma 500 dziennie, a Gemma 14 400; wspólny koszyk pozwoliłby pojemnemu modelowi zamknąć ciasny.
- **`switchingModelsMidMinuteDoesNotStallOnTheOtherModelsWindow`** – Wspólne okno kazałoby czekać resztę minuty, której ten model nie zużył.
- **`aCancelledWaitGivesTheDailyCountBack`** – Drugie żądanie nie ma w tej minucie miejsca, więc czeka, a zamknięte okno anuluje oczekiwanie; obciążenie go zużyłoby żądanie, którego Google nigdy nie zobaczył, co przy modelu 500/dzień to realne pieniądze.
- **`aWaitReportsItsLengthSoTheUICanExplainIt`** – Blokowanie jest z założenia ciche, więc czytnik może powiedzieć „czekam” tylko wtedy, gdy limiter mu o tym powie.
- **`tokenEstimateOvershootsRatherThanUndershoots`** – Zaniżenie zużywa budżet, który limiter uważa za wolny, co prowadzi do błędów 429.

### `Tests/GlobalHotkeyMonitorTests.swift`

- **`defaultChordsResolveToTheirActions`** – Porównanie bez rozróżniania wielkości liter, bo `charactersIgnoringModifiers` może zwrócić wielką literę.
- **`nonMatchingPressesResolveToNil`** – Własny akord dostarczony przez `chordProvider` jest honorowany na bieżąco, bez restartu.

### `Tests/NarratorTests.swift`

- **`aNewSessionEndsThePreviousOne`** – `StreamGate` nigdy się nie otwiera, więc pierwsza sesja zostaje w środku fragmentu.

### `Tests/OllamaClientTests.swift`

- **`OllamaCloudClientTests`** – Ten sam klient skierowany na hosta chmury Ollamy; liczy się to, że jego błędy lądują w przypadkach akceptowanych przez `RoutingLLMClient.fallsBack`, bo inaczej martwy klucz zostawiłby użytkownika bez wyjścia zamiast oddać go lokalnemu silnikowi.
- **`aRejectedKeyIsReportedAsInvalidNotAsAnOllamaError`** – Chmura odpowiada 401 z `{"error":"Unauthorized"}`, co zdekodowałoby się do `.ollamaError`, a ten nigdy nie wchodzi w fallback.
- **`anUnknownModelKeepsTheServersOwnMessage`** – Domyślne id modelu chmurowego jest zakodowane na stałe, a Ollama wycofuje modele chmurowe według harmonogramu; „HTTP 404” ukryłoby jedyne zdanie, które mówi dlaczego.
- **`anAcceptedRequestThatFailsMidGenerationHandsOver`** – 200 z następującym `{"error":…}` to kształt Ollamy dla awarii pojemności lub ładowania modelu; żądanie było poprawne, więc lokalny silnik musi dostać swoją kolej, a `.ollamaError` by go zablokował.
- **`prewarmSendsNothing`** – Nie ma nic rezydentnego do rozgrzania, a to działa przy każdym uruchomieniu, więc tylko zużywałoby GPU.

### `Tests/OllamaModelListerTests.swift`

- **`theCloudListerAsksOllamasOwnHost`** – Katalog chmury nie jest zakodowany na stałe: to, co ollama.com serwuje danego dnia, a ten endpoint nie wymaga klucza.

### `Tests/OllamaSpeechClientTests.swift`

- **`prepareSkipsThePullWhenTheModelIsThere`** – Dodatkowe pole nie-tekstowe w odpowiedzi nie może być odczytane jako stary silnik.

### `Tests/PanelPositioningTests.swift`

- **`panelRect(topLeft:size:)`** – Punkt „top-left" ma y równe górnej krawędzi panelu, więc początek układu współrzędnych (lewy dolny róg) leży o wysokość panelu niżej.

### `Tests/PopupLayoutTests.swift`

- **`PopupLayoutTests` (opis zestawu)** – Rozmiar okna panelu to to, co zmierzy SwiftUI. Układ, który nigdy się nie stabilizuje, podawałby `applyContentSize` nową ramkę w każdym obiegu runloopa i nic innego w zestawie by tego nie wykryło.
- **`dropdownIdealSizeIsStable`** – Własne okno rozwijanej listy dobiera rozmiar z tego pomiaru, osobno dla każdego stanu zawartości. Stan mierzący się do zera otworzyłby niewidoczne okno.
- **`popupIdealSizeIsStable`** – Jedyny pasek narzędzi musi mieścić się w istniejących dwóch panelach, nawet gdy widoczne są kopiowanie, zamiana i cofnięcie.

### `Tests/PopupModelTests.swift`

- **`showFixReasonThenCloseExplanationReturnsToSynonyms`** – Po zamknięciu wyjaśnienia lista synonimów wraca z pamięci podręcznej, bez ponownego pobierania.
- **`secondSnapshotOverridesFirst`** – Jednopoziomowe cofnięcie przywraca punkt wyjścia ostatniego przeformułowania (B), a nie A.

### `Tests/PromptBuilderTests.swift`

- **`styleAddsDirectiveOnlyWhenOn`** – Klauzula bazowa nie może już wymagać zachowania stylu, który ma właśnie poprawiać.
- **`blockTranslationPromptForbidsEchoingTheWrapper`** – Zakaz w prompcie to tylko uprzejmość, a nie poprawka: gwarancję daje `ModelOutput.unwrap`.
- **`batchTranslationPromptNeutralizesTheSegDelimiter`** – Strona zawierająca dosłowne `</seg>` nie może móc skleić dwóch bloków w jeden.
- **`blockTranslationPromptCarriesTheFullHumanizerBeforeTheBlock`** – Dyrektywa jest częścią wspólnego prefiksu, a blok zostaje ostatni, żeby cache KV Ollamy mógł ponownie użyć prefill.
- **`lightHumanizerDropsTheStructuralPatternsOnly`** – Reguła rejestru musi stać pod własnym nagłówkiem, a nie jako punkt listy zakazanego słownictwa.

### `Tests/PullProgressParserTests.swift`

- **`detectsTerminalSuccess`** – Warstwy bez liczników bajtów domyślnie mają 0, nie nil, bo UI wtedy po prostu nie pokazuje paska.

### `Tests/ReaderAbortPolicyTests.swift`

- **`aRefusedPassageDoesNotCountTowardTheAbort`** – Silnik działa, odmówiono tylko tego fragmentu. Liczenie takiej odmowy pozwoliłoby dwóm sąsiednim odmowom zatrzymać artykuł, którego pozostałe bloki da się przetłumaczyć.
- **`engineFailuresStillCountTowardTheAbort`** – Te błędy oznaczają, że silnik w ogóle nie może obsługiwać zapytań, więc przerabianie pozostałych bloków dałoby setki razy ten sam błąd.
- **`onlyTheLocalEngineSendsOneBlockPerRequest`** – Pomiar: czas ścienny na blok lokalnie jest płaski, więc grupowanie nic nie daje, a zwiększa ilość pracy wyrzucanej wraz z odrzuconą partią.
- **`theTwoGeminiModelsDoNotShareABatchSize`** – Modele ograniczają przeciwne rzeczy: koszt Flash Lite jest prawie stały na wywołanie, a jego rzadkim zasobem jest dzienny limit 500 zapytań, natomiast koszt Gemmy rośnie z rozmiarem partii. Jedna liczba albo wyczerpałaby dzienny budżet Flash Lite, albo opóźniła pierwsze wyświetlenie u Gemmy.
- **`anUnknownCloudModelFallsBackToTheDefaultsBatch`** – Id modelu pochodzi z ustawień, a katalog może się pod nim zmienić. Zero lub awaria po cichu wyłączyłyby grupowanie w czytniku.
- **`everyBatchSizeStaysUnderTheMeasuredCleanCeiling`** – Pułapy sprawdzone na żywo na prawdziwym korpusie czytnika: Gemma działa czysto do 40, Flash Lite do 80. Pierwszy błąd przy 100 wynikał z limitu wyjścia 8192, a nie z utraty formatu przez model.

### `Tests/ReaderCacheTests.swift`

- **`saveThenLoadRoundTripsEveryField`** – Zapisany jest silnik, który wytworzył tekst, a nie ten wybrany dopiero przy odtwarzaniu po kilku dniach.
- **`loadsAnEntryWithoutAnEngineLabel`** – Wpisy zapisane, zanim pojawiła się etykieta, muszą się nadal wczytywać. Odtworzenie wraca wtedy do bieżącego silnika.

### `Tests/ReaderEngineLabelTests.swift`

- **`labelCarriesProviderAndModelID`** – Stopka odpowiada na pytanie „kto to tłumaczy?", więc etykieta musi zawierać id modelu użyte w żądaniu. Przyjazne nazwy z katalogu to poziomy szybkości („Zrównoważony") i nie identyfikują modelu.

### `Tests/ReaderTemplateTests.swift`

- **`unwrapPeelsAnEchoedBlockWrapper`** – Flash Lite odpowiada na `buildBlockTranslation` własną otoczką promptu wokół tekstu.
- **`unwrapLeavesUnmatchedOrInnerTagsAlone`** – Zdejmowanie tych znaczników zjadłoby prawdziwy znacznik artykułu.
- **`markdownRendersTheReportedAnswer`** – Dosłowny napis ze zgłoszenia błędu: tytuły gier pisane kursywą mimo prośby w prompcie o zwykłą prozę.
- **`markdownEscapesBeforeItAddsAnyTag`** – Cały argument bezpieczeństwa: nic, co napisze model, nie może trafić na stronę jako znaczniki.
- **`markdownLeavesWhatIsNotMarkdownAlone`** – Dwie niezwiązane gwiazdki w jednej linii: znacznik musi przylegać do tekstu, żeby liczył się jako wyróżnienie. Wyróżnienie nigdy nie łączy się przez złamanie wiersza, więc dwie listopodobne linie nie mogą stać się jednym kursywowym fragmentem.
- **`batchesRampUpToTheCountCapAndStayThere`** – Pierwsze żądanie to jeden blok, żeby akapit pojawił się bez czekania na pełną partię. Narastanie jest geometrycznym prefiksem, więc dodatkowe żądania to koszt jednorazowy, a nie udział.
- **`batchesCloseEarlyOnTheByteBudget`** – Bloki przekraczające budżet zamykają partię, nawet gdy narastanie minęło już ich liczbę: pierwsze cztery to 1+2 narastania, a potem dwa bloki po 2500 bajtów nie mogą dzielić partii.
- **`batchesNeverSplitAnOversizedBlock`** – Podział przecięłby znaczniki bloku na pół, więc taki blok idzie sam i zachowuje własne `numPredict`.
- **`batchesOfOneAreEveryBlockSeparately`** – To ustawienie lokalnego dostawcy. Narastanie zaczyna od 1 i podwaja się tylko do `maxCount`, więc przy limicie 1 musi zdegenerować się do dzisiejszego zachowania blok po bloku, a nie wspinać się ponad nie.
- **`theRampCostsAFixedNumberOfExtraRequestsNotAShareOfTheArticle`** – Cały argument za narastaniem w każdym silniku: narzut to geometryczny prefiks, więc dłuższy artykuł go rozcieńcza zamiast płacić więcej. Jeśli kiedyś rośnie z długością, narastanie jest błędne.
- **`scriptExposesTheReadAloudView`** – Czytanie na głos pyta stronę o bloki pod tą nazwą, więc jej zmiana wyciszyłaby funkcję. Czyta artykuł, a nie podpisy zdjęć zarejestrowane obok jako bloki. Wyrażenie jest escapowane raz dla Swifta: strona ma dostać klasę białych znaków, a nie literalne „s".

### `Tests/ReaderToolbarTests.swift`

- **`modeMapsToSegmentIndex`** – Wartość poza zakresem może pochodzić tylko od kontrolki, która zyskała segment. Pokazanie tłumaczenia jest wtedy bezpiecznym odczytem.
- **`speechGroupFollowsTheSetting`** – Pasek musi być w oknie, inaczej nie zbuduje swoich elementów.

### `Tests/ReaderWebSecurityTests.swift`

- **Test podramki w izolowanym świecie** – Podramka testowa celowo dostaje dostęp do izolowanego świata. Produkcyjnie bootstrapowana jest tylko główna ramka.

### `Tests/RoutingLLMClientTests.swift`

- **`StubBackend.delay`** – Cisza przed wyprodukowaniem czegokolwiek odtwarza, jak stąd wygląda wolny model chmurowy.
- **`ollamaCloudProviderUsesItsOwnBackendNotGoogles`** – Dwa backendy chmurowe dzielą jeden router, a wybór złego po cichu wysłałby tekst do drugiego dostawcy.
- **`aRejectedOllamaCloudKeyFallsBackToTheLocalModelName`** – Wywołujący przekazują `gemma4:31b`, którego silnik lokalny nigdy nie pobrał, więc router musi podstawić model lokalny.
- **`exhaustedQuotaFallsBackToTheLocalModelName`** – Wywołujący przekazuje id modelu chmurowego, a Ollama zawiodłaby z „model not found", gdyby router go nie podmienił.
- **`onlyLongFormCallsReportThemselvesAsSuch`** – Czytnik przemalowuje stopkę na „local" przy awaryjnym przełączeniu, więc ma słyszeć tylko o własnych wywołaniach: przekazanie przez podgląd słowa nic nie mówi o silniku wciąż tłumaczącym otwarty artykuł.
- **`aBadRequestIsNotMaskedByTheFallback`** – Awaryjnie przełączają się tylko awarie dostępności chmury. Zniekształcona odpowiedź znaczy, że samo żądanie jest błędne.
- **`streamThatAlreadyEmittedTokensDoesNotRestartLocally`** – Restart w tym miejscu odtworzyłby tłumaczenie w oknie, które już pokazuje jego pierwszą połowę.
- **`aFinishedCloudStreamDoesNotWaitOutTheDeadline`** – Zegar nie jest przesuwany: test zawisłby, gdyby zakończony strumień czekał na termin.

### `Tests/SavedArticleStoreTests.swift`

- **`makeRepository`** – Listowanie i sprzątanie są w repozytorium, a sam magazyn tylko czyta i zapisuje pojedyncze wpisy.
- **`backdate`** – Magazyn stempluje `savedAt` przy zapisie, więc testy wygasania przepisują datę zapisanego pliku bezpośrednio. Sprzątanie wstępnie filtruje po mtime, więc postarzony wpis musi też wyglądać na postarzony na dysku.
- **`saveStampsAFreshSavedAt`** – Okno retencji liczy się od chwili tłumaczenia, a nieaktualna data w pamięci nie może go skrócić.
- **`unpinningAnExpiredEntryRestartsItsRetentionWindow`** – Odpięcie nie może po cichu zniszczyć artykułu, który TTL już przeżył, więc restartuje okno.
- **`saveWithoutPinKeepsTheStoredPin`** – Ponowne tłumaczenie zapisuje wpis niemówiący nic o przypięciu, więc zapisana flaga musi wygrać.
- **`aSecondInstanceOverTheSameDirectoryLoadsTheEntry`** – Klucz celowo nie zawiera wersji aplikacji ani języka, dzięki czemu zapisany artykuł przeżywa aktualizacje.
- **`sweepAppliesAShortenedRetentionAtOnce`** – Skrócenie okresu usuwa wpisy natychmiast, a nie przy następnym tłumaczeniu.

### `Tests/SettingsLayoutTests.swift`

- **`SettingsLayoutTests`** – Okno liczy swój rozmiar z `formContentHeight`, więc sonda przestająca znajdować widok przewijania albo sekcja wypychająca formularz poza ekran po cichu przywróciłaby przewijanie, które to rozwiązanie zastąpiło.
- **`ceiling`** – Widoczna wysokość 13-calowego MacBooka to ok. 930 pt, a poniżej 800 zostaje miejsce na pasek tytułu i margines.
- **`formFitsOnOneScreen`** – Czytniki kluczy są puste, bo `SecureField` w sekcjach chmury czytają Keychain przy pojawieniu się, co na przepodpisanym buildzie wyświetla dialog hasła logowania i zatrzymuje przebieg. Zmierzony układ jest taki sam. Widok musi być w oknie, inaczej SwiftUI nie ułoży zawartości przewijania, a widok dokumentu zmierzy się do zera.

### `Tests/SettingsStoreTests.swift`

- **`speechEnabledDefaultsOnPersistsAndReportsChanges`** – Domknięcie `@MainActor` jest `Sendable`, więc nie może przechwycić mutowalnej zmiennej lokalnej.
- **`automaticSecondRoundTrips`** – nil oznacza Automatyczny i jest zapisywany jako wartownik „auto".
- **`freshInstallStaysOnTheLocalEngine`** – Chmura wysyła zaznaczenie poza maszynę, więc musi być opt-in.
- **`aFreshInstallDoesNotPersistTheCloudModel`** – Brak zapisu sprawia, że zmieniony domyślny model z katalogu trafia do wszystkich, którzy nigdy nie wybrali własnego.
- **`activeModelFollowsTheSelectedProvider`** – Silniki nazywają modele różnie, a każde wywołanie LLM czyta `activeModel`, więc zła strona oznacza „model not found".
- **`apiKeyIsWrittenToTheKeychainNotToDefaults`** – Sekret w plist ustawień leżałby jawnym tekstem i trafiał do kopii zapasowych.
- **`theKeychainIsUntouchedUntilTheFieldShowingTheKeyAppears`** – Na buildzie z samopodpisanym certyfikatem podpis zmienia się z każdym wydaniem, więc każdy odczyt Keychain to prośba o hasło. Tylko dwa `SecureField` potrzebują tych odczytów, bo klienty czytają Keychain same, przy każdym żądaniu. Jedno pole na ekranie ma kosztować jedną prośbę, nie dwie, bo sekcja drugiego dostawcy nie jest renderowana. Zasianie nie może wyglądać jak edycja, inaczej pokazanie pola zapisałoby klucz z powrotem.
- **`activeModelFollowsTheOllamaCloudProvider`** – Trzy silniki mają trzy schematy nazw: `gemma4:31b` nic nie znaczy dla Gemini, a `gemma-4-31b-it` nic nie znaczy dla Ollamy.
- **`aFreshInstallDoesNotPersistTheOllamaCloudModel`** – Ten sam powód co przy katalogu Gemini: Ollama wycofuje modele chmurowe, a niezapisany klucz pozwala nowemu domyślnemu trafić do wszystkich, którzy nigdy nie wybrali własnego.
- **`theTwoCloudKeysDoNotOverwriteEachOther`** – Jedna usługa Keychain, dwa konta: wspólny slot sprawiłby, że wybranie dostawcy kasuje klucz drugiego.

### `Tests/SpeechAudioTests.swift`

- **`chunksRespectTheLimit`** – Z wielkiej litery, bo tokenizer zdań nie dzieli na „. s", więc początki z małej litery czytałyby się jako jedno zdanie.
- **`floatSamplesScaleToUnitRange`** – Bajty `0x00, 0x80, 0xff, 0x7f, 0x00, 0x00` to Int16.min, Int16.max i 0.

### `Tests/TokenizerTests.swift`

- **`keepsPolishDiacriticsWithinWords`** – Polskie znaki diakrytyczne są literami, więc zostają wewnątrz słowa jako jeden token.
- **`splitsHyphenatedCompounds`** – Łącznik jest separatorem, więc złożenie z łącznikiem to dwa klikalne słowa.
- **`closingPunctuationHugsPreviousWord`** – Żadna przerwa nie może nieść przecinka: to właśnie osierocenie, któremu zapobiegamy.

### `Tests/UpdateCheckerTests.swift`

- **`failsOnReleaseWithoutZipAsset`** – Wydanie, którego `.zip` jeszcze nie istnieje, to niejednoznaczne sprawdzenie, a nie „masz aktualną wersję". nil jest zarezerwowane dla tego drugiego, bo alert ręcznego sprawdzenia czyta oba przypadki inaczej.
- **`throwsOnHTTPError`** – Alert nie może twierdzić „masz aktualną wersję", gdy GitHub był po prostu nieosiągalny.

### `Tests/Support/CoordinatorFakes.swift`

- **`State` (pole `batches`, `translateBlocks`)** – Jeden wpis na partię, żeby test mógł sprawdzić, jak spakowano bloki.
- **`FakePasteboardReader.readyAfterAttempts`** – Tyle razy rzuca `.nothingSelected`, zanim kopia „wyląduje". nil oznacza, że nigdy nie ląduje.
- **`FakeSelectionReplacer.onCopy`** – Odgrywa rolę aplikacji docelowej przy syntetycznym Cmd+C, np. zapisując do schowka.
- **`FakeSpeechSynthesizer`** – Model mowy. Każde `synthesize` zwraca jeden bufor 0,1 s po otwarciu `gate`.

### `Tests/Support/ManualTestClock.swift`

- **`ManualTestClock`** – Zegar przesuwa się tylko na polecenie testu, a prawdziwy czas jest zarezerwowany dla watchdoga zawieszeń zestawu.

### `Tests/Support/MockURLProtocol.swift`

- **`HTTPFixture`** – Jedna rejestracja na test, więc żądania nie mogą przejąć odpowiedzi innego testu.
