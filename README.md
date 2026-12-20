# Glosso

Glosso działa na pasku menu w macOS 26 lub nowszym. Aby przetłumaczyć lub poprawić tekst, zaznacz go i dwukrotnie naciśnij **Cmd+C**.

## Instalacja

1. Pobierz `Glosso.zip` ze [strony najnowszego wydania Glosso](https://github.com/ethantiv/glosso/releases/latest).
2. Rozpakuj archiwum i przeciągnij **Glosso.app** do folderu **Aplikacje**.
3. Otwórz Glosso. Aplikacja nie ma notaryzacji Apple. Jeśli macOS blokuje pierwsze uruchomienie, kliknij **Gotowe**. Wybierz **Ustawienia systemowe > Prywatność i ochrona**, a następnie **Otwórz mimo to**.
4. W kreatorze wybierz **Silnik tłumaczenia**. Jeśli wybierzesz usługę w chmurze, Glosso wysyła zaznaczony tekst do jej dostawcy.

   - **Lokalnie** — wybierz model (od 6,8 do 20 GB). Glosso korzysta z zainstalowanej Ollamy lub pobiera ją na Maca.
   - **Google AI** — wklej klucz API z [Google AI Studio](https://aistudio.google.com/apikey) i wybierz model.
   - **Ollama Cloud** — wklej klucz API z [ustawień konta Ollama](https://ollama.com/settings/keys).

5. Wybierz język główny i drugi język.
6. Gdy Glosso poprosi o dostęp, przyznaj aplikacji uprawnienie **Dostępność**.

Aby później zmienić silnik lub włączyć skróty do poprawiania tekstu bezpośrednio w aplikacji źródłowej, otwórz **Ustawienia** Glosso na pasku menu.

Do odsłuchu wyniku i czytania artykułów na głos potrzebujesz lokalnej Ollamy w wersji 0.40.12 lub nowszej. Model mowy (około 2 GB) możesz pobrać w kreatorze lub przy pierwszym użyciu.

## Budowanie ze źródeł

Na Macu z układem Apple zainstaluj Xcode i [XcodeGen](https://github.com/yonaskolb/XcodeGen). Do podpisywania aplikacji przygotuj [certyfikat `Local Self-Signed`](docs/DISTRIBUTION.md). Bez certyfikatu możesz uruchomić testy poleceniem `scripts/test.sh --adhoc`.

W katalogu repozytorium uruchom wybrany skrypt. **Jeśli zmienna `CI` jest pusta lub nieustawiona, `scripts/package.sh` zamyka Glosso, zastępuje `/Applications/Glosso.app` i uruchamia nową kopię.** Aby tylko utworzyć archiwum, użyj `CI=1 scripts/package.sh`.

```bash
scripts/run.sh      # zbuduj i uruchom
scripts/test.sh     # uruchom testy
scripts/package.sh  # zbuduj podpisany .zip
```

Skrypty generują projekt Xcode z `project.yml`. Zmiany konfiguracji wprowadzaj w tym pliku. Przy kolejnym uruchomieniu skrypty nadpisują ręczne zmiany w `*.xcodeproj`.

## Licencja

[MIT](LICENSE)
