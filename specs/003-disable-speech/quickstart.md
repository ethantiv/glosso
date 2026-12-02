# Quickstart: sprawdzenie wyłączania modułu mowy

## Wymagania

- macOS 26+ z Xcode i XcodeGen
- Lokalny Ollama z modelem tłumaczenia; model mowy `lfm3-audio` do scenariuszy z dźwiękiem

## Testy automatyczne

```bash
scripts/test.sh
```

Oczekiwany wynik: wszystkie testy przechodzą, w tym `SettingsLayoutTests` (formularz Ustawień bez zmian), `SettingsStoreTests`, `AppCoordinatorSpeechTests` i `ReaderToolbarTests`.

## Sprawdzenie ręczne

Uruchom aplikację: `scripts/run.sh`.

1. **Stan domyślny**: otwórz menu paska. Pozycja „Czytanie na głos” jest zaznaczona, a pod nią jest „Głos czytania”.
2. **Panel**: zaznacz tekst, naciśnij dwa razy Cmd+C. W nagłówku wyniku jest głośnik. Wyłącz przełącznik: głośnik znika z otwartego panelu, a pozostałe przyciski nie zmieniają położenia.
3. **Okno Tłumacz…**: otwórz je z menu paska i przetłumacz zdanie. Głośnika nie ma.
4. **Czytnik**: skopiuj dwukrotnie adres artykułu. Pasek narzędzi nie ma przycisków odtwarzania i zatrzymania ani podwójnej przerwy w ich miejscu.
5. **Menu paska**: nie ma pozycji „Głos czytania”.
6. **Ponowne uruchomienie**: zamknij i uruchom Glosso. Kontrolki nadal są ukryte.
7. **Włączenie**: włącz przełącznik przy otwartym czytniku i panelu. Kontrolki wracają bez restartu, a wybrany wcześniej głos jest zachowany.
8. **Wyłączenie w trakcie czytania**: uruchom czytanie artykułu, wyłącz przełącznik. Dźwięk cichnie w ciągu sekundy, podświetlenie akapitu znika, przyciski znikają z paska.
9. **Konfiguracja wstępna**: przy wyłączonym module otwórz konfigurację wstępną. Krok z instrukcją nie ma sekcji „Funkcje mowy (opcjonalnie)”.
10. **VoiceOver**: przy wyłączonym module przejdź po panelu i pasku czytnika. Żadna kontrolka mowy nie jest ogłaszana.

Kontrakty: [contracts/swift-seams.md](contracts/swift-seams.md). Model danych: [data-model.md](data-model.md).
