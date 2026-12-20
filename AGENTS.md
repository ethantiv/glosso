# Repository Guidelines

## Struktura projektu

Glosso (macOS 26+, Swift 6) tłumaczy lub poprawia zaznaczenie po podwójnym Cmd+C. Adres otwiera czytnik. Dwa skróty zmieniają tekst w miejscu.

Protokoły są w `Sources/Core/Contracts.swift`, składanie zależności w `Sources/App/GlossoApp.swift`.

**Natywny interfejs sprawdza ręcznie użytkownik.** Nie steruj Glosso przez Computer Use, nie przechwytuj jego okien i nie symuluj gestów podczas weryfikacji. Uruchom testy offline i wskaż, co sprawdzić ręcznie. Przykłady są w [docs/test-sentences.txt](docs/test-sentences.txt). Stronę w `docs/` można sprawdzać w przeglądarce.

## Uruchamianie i testy

Na Macu arm64 z Xcode i XcodeGen uruchamiaj skrypty z katalogu projektu. Edytuj `project.yml`, który generuje `Glosso.xcodeproj`. Diagnostykę SourceKit potwierdź kompilacją.

| Polecenie | Działanie |
|---|---|
| `scripts/gen.sh` | Generuje sam projekt. |
| `scripts/build.sh` | Buduje `.build/dd/Build/Products/Debug/Glosso.app`. |
| `scripts/run.sh` | Przebudowuje i restartuje Debug. Ciemny motyw wymusza `GLOSSO_FORCE_DARK=1`. |
| `scripts/test.sh` | Uruchamia testy offline i zapisuje osobny pakiet `.build/TestResults-*.xcresult`. |
| `scripts/test.sh --adhoc` | Pozwala testować bez certyfikatu `Local Self-Signed`. |
| `CI=1 scripts/package.sh` | Buduje podpisane archiwum Release `.build/release/Glosso.zip` bez instalacji. |
| `scripts/package.sh` | Przy pustym lub nieustawionym `CI` dodatkowo zamyka Glosso, zastępuje `/Applications/Glosso.app` i ją uruchamia. |

Zestawy Swift Testing w `Tests/` nazywaj `*Tests`. Używaj atrap z `Tests/Support/` bez sieci i pęku kluczy. Testy `TestsIntegration/` uruchamiaj osobno. Wywołania chmurowe zużywają limit.

## Konwencje i ochrona danych

W Swift stosuj cztery spacje. Teksty interfejsu zapisuj przez `loc("polski", "English")`. Klucze przechowuj wyłącznie w pęku kluczy przez `APIKeyStore`. Zachowaj weryfikację podpisu Ollamy, izolację czytnika i oczyszczanie HTML.

Przed wklejeniem sprawdź zakończenie strumienia i aktualne zaznaczenie. Nie nadpisuj nowszej zawartości schowka. Zachowaj podpis `Local Self-Signed` ze względu na zgody macOS. Szczegóły opisuje [dystrybucja](docs/DISTRIBUTION.md).

## Commity i pull requesty

- Większe zmiany prowadź na osobnej gałęzi. Dla większych funkcji użyj Spec Kit w kolejności `/speckit-specify` → `plan` → `tasks` → `implement`, gałęzi `NNN-name` i katalogu `specs/NNN-name/`.
- Stosuj prefiksy commitów `feat:`, `fix:`, `test:`, `refactor:`, `docs:`, `chore:`. Przed scaleniem uruchom `scripts/test.sh`. CI nie buduje ani nie testuje PR. Automatyczny przegląd Claude obejmuje gotowe PR ze zmianami ścieżek wymienionych w `.github/workflows/claude-code-review.yml`.
- Zmiana widoczna dla użytkownika wymaga podniesienia `MARKETING_VERSION` w `project.yml` (minor dla funkcji, patch dla poprawki). Zachowaj format `"X.Y.Z"` z cudzysłowami. Po scaleniu nowej wersji do `main` plik `.github/workflows/release.yml` steruje publikacją. Bot aktualizuje linki w `docs/index.html` i `docs/en/index.html`. Przed kolejną gałęzią pobierz te zmiany.
- W PR opisz wynik testów offline i scenariusze do ręcznego sprawdzenia.
