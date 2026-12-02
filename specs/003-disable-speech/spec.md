# Feature Specification: Wyłączanie modułu mowy

**Feature Branch**: `003-disable-speech`

**Created**: 2026-12-02

**Status**: Draft

**Input**: User description: "dodaj opcję wyłączenia modułu mowy w opcjach, po wyłączeniu tej opcji w ustawieniach powinny też ukryć się kontrolki związane z tym modułem (play/głośnik itp)"

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Wyłączenie mowy ukrywa jej kontrolki (Priority: P1)

Użytkownik nie korzysta z czytania na głos i nie chce widzieć związanych z nim przycisków. W menu paska wyłącza przełącznik „Czytanie na głos”. Od tej chwili znikają wszystkie kontrolki mowy: przycisk głośnika w panelu po podwójnym Cmd+C i w oknie Tłumacz…, przyciski odtwarzania i zatrzymania na pasku narzędzi czytnika artykułów oraz wybór głosu czytania w menu paska. Pozostałe funkcje działają bez zmian.

**Why this priority**: To cała funkcja, o którą prosi użytkownik. Bez niej przełącznik niczego nie zmienia.

**Independent Test**: Wyłączyć przełącznik w menu paska, potem otworzyć panel po podwójnym Cmd+C, okno Tłumacz…, czytnik artykułu i menu paska. W żadnym z tych miejsc nie ma kontrolki mowy, a tłumaczenie i poprawianie działają jak wcześniej.

**Acceptance Scenarios**:

1. **Given** moduł mowy włączony, **When** użytkownik otwiera menu paska, **Then** widzi pozycję „Czytanie na głos” zaznaczoną.
2. **Given** moduł mowy wyłączony, **When** użytkownik otwiera panel z wynikiem tłumaczenia albo poprawki, **Then** panel nie pokazuje przycisku głośnika, a pozostałe przyciski zachowują układ bez pustego miejsca.
3. **Given** moduł mowy wyłączony, **When** użytkownik otwiera okno Tłumacz… i dostaje wynik, **Then** okno nie pokazuje przycisku głośnika.
4. **Given** moduł mowy wyłączony, **When** użytkownik otwiera artykuł w czytniku, **Then** pasek narzędzi nie pokazuje przycisków odtwarzania ani zatrzymania czytania.
5. **Given** moduł mowy wyłączony, **When** użytkownik otwiera menu paska, **Then** menu nie pokazuje wyboru głosu czytania.
6. **Given** moduł mowy wyłączony, **When** użytkownik zamyka i ponownie uruchamia Glosso, **Then** moduł nadal jest wyłączony, a kontrolki mowy pozostają ukryte.

---

### User Story 2 - Ponowne włączenie przywraca mowę (Priority: P2)

Użytkownik zmienia zdanie i włącza przełącznik z powrotem. Kontrolki mowy wracają we wszystkich miejscach, a czytanie działa tak jak przed wyłączeniem, z tym samym głosem.

**Why this priority**: Wyłączenie musi być odwracalne, ale większość użytkowników ustawi przełącznik raz.

**Independent Test**: Wyłączyć moduł, włączyć go ponownie i sprawdzić, że głośnik w panelu, przyciski w czytniku i wybór głosu w menu wróciły, a „Czytaj na głos” odtwarza tekst wybranym wcześniej głosem.

**Acceptance Scenarios**:

1. **Given** moduł mowy wyłączony, **When** użytkownik włącza przełącznik, **Then** kontrolki mowy pojawiają się w panelu, oknie Tłumacz…, czytniku i menu paska bez ponownego uruchamiania Glosso.
2. **Given** użytkownik wybrał głos przed wyłączeniem modułu, **When** włącza moduł ponownie, **Then** wybrany głos jest zachowany.

---

### User Story 3 - Wyłączenie w trakcie czytania przerywa odtwarzanie (Priority: P3)

Glosso czyta na głos wynik w panelu albo artykuł w czytniku, a użytkownik w tym czasie wyłącza moduł mowy. Czytanie milknie od razu, bo po ukryciu kontrolek nie byłoby jak go zatrzymać.

**Why this priority**: Rzadki przypadek, ale bez niego dźwięk grałby bez żadnego sposobu na zatrzymanie.

**Independent Test**: Uruchomić czytanie artykułu, wyłączyć przełącznik w menu paska i sprawdzić, że dźwięk cichnie, a kontrolki znikają z otwartego okna.

**Acceptance Scenarios**:

1. **Given** Glosso czyta na głos, **When** użytkownik wyłącza moduł mowy, **Then** odtwarzanie i przygotowywanie kolejnych fragmentów zatrzymują się w ciągu 1 sekundy.
2. **Given** otwarty panel albo czytnik z widocznymi kontrolkami mowy, **When** użytkownik wyłącza moduł mowy, **Then** kontrolki znikają z już otwartych okien.

---

### Edge Cases

- Użytkownik aktualizuje Glosso z wersji bez przełącznika: moduł mowy jest włączony, więc nic się dla niego nie zmienia.
- Model mowy jest już pobrany, a użytkownik wyłącza moduł: model zostaje na dysku i jest gotowy po ponownym włączeniu. Glosso go nie usuwa.
- Model mowy nie jest pobrany, a moduł jest wyłączony: Glosso nie pobiera modelu i nie pokazuje powiadomienia o pobieraniu.
- Trwa pobieranie modelu mowy, a użytkownik wyłącza moduł: Glosso nie zaczyna czytania po zakończeniu pobierania.
- Konfiguracja wstępna otwarta przy wyłączonym module: sekcja „Funkcje mowy (opcjonalnie)” z pobieraniem modelu mowy jest ukryta.
- Czytnik zaznacza czytany akapit: po wyłączeniu modułu w trakcie czytania zaznaczenie znika razem z dźwiękiem.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Menu paska MUSI zawierać przełącznik włączający i wyłączający moduł mowy, z etykietą po polsku i po angielsku zgodnie z językiem interfejsu.
- **FR-002**: Moduł mowy MUSI być domyślnie włączony, także po aktualizacji z wersji bez przełącznika.
- **FR-003**: Stan przełącznika MUSI być zachowany między uruchomieniami aplikacji.
- **FR-004**: Przy wyłączonym module panel wyniku i okno Tłumacz… NIE MOGĄ pokazywać przycisku czytania na głos w żadnym jego stanie (czytaj, przygotowuję, zatrzymaj).
- **FR-005**: Przy wyłączonym module pasek narzędzi czytnika NIE MOŻE pokazywać przycisków odtwarzania, pauzy ani zatrzymania czytania.
- **FR-006**: Przy wyłączonym module menu paska NIE MOŻE pokazywać wyboru głosu czytania.
- **FR-007**: Przy wyłączonym module konfiguracja wstępna NIE MOŻE pokazywać sekcji pobierania modelu mowy.
- **FR-008**: Ukryte kontrolki NIE MOGĄ zostawiać pustego miejsca ani być dostępne z klawiatury lub przez technologie asystujące (VoiceOver).
- **FR-009**: Zmiana przełącznika MUSI działać od razu, także w już otwartych oknach, bez ponownego uruchamiania aplikacji.
- **FR-010**: Wyłączenie modułu w trakcie czytania MUSI natychmiast zatrzymać odtwarzanie i przygotowywanie mowy.
- **FR-011**: Przy wyłączonym module Glosso NIE MOŻE rozpoczynać czytania na głos, rozpoczynać pobierania modelu mowy ani ładować go do pamięci. Pobieranie rozpoczęte przed wyłączeniem może się dokończyć, ale nie prowadzi do czytania.
- **FR-012**: Wyłączenie modułu NIE MOŻE usuwać pobranego modelu mowy ani zmieniać wybranego głosu.
- **FR-013**: Wyłączenie modułu NIE MOŻE zmieniać działania tłumaczenia, poprawiania, czytnika artykułów ani pozostałych ustawień.

### Key Entities

- **Ustawienie modułu mowy**: wartość włączone/wyłączone przypisana do użytkownika na danym komputerze, domyślnie włączone. Decyduje o widoczności wszystkich kontrolek mowy i o tym, czy Glosso w ogóle może czytać na głos.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Użytkownik wyłącza moduł mowy w menu paska jednym kliknięciem, w czasie poniżej 15 sekund od otwarcia menu.
- **SC-002**: Po wyłączeniu modułu liczba widocznych kontrolek mowy w panelu, oknie Tłumacz…, czytniku, menu paska i konfiguracji wstępnej wynosi 0.
- **SC-003**: Po ponownym włączeniu wszystkie kontrolki mowy wracają w tych samych miejscach, a czytanie na głos uruchamia się tak samo jak przed wyłączeniem.
- **SC-004**: Trwające czytanie cichnie w ciągu 1 sekundy od wyłączenia modułu.
- **SC-005**: Przy wyłączonym module Glosso nie wysyła żadnego nowego żądania syntezy mowy ani pobrania modelu mowy.
- **SC-006**: Użytkownicy, którzy nie zmienili ustawienia, nie widzą żadnej różnicy w działaniu aplikacji po aktualizacji.

## Assumptions

- Przełącznik jest w menu paska, obok wyboru głosu czytania, a nie w oknie Ustawień. Formularz Ustawień jest na granicy wysokości jednego ekranu (limit 800 pt w `SettingsLayoutTests`) i dodatkowy wiersz go przekraczał, co potwierdził test 2026-12-02. Z tego samego powodu w menu jest już wybór głosu.
- Kontrolki mowy to: przycisk głośnika w panelu i w oknie Tłumacz…, przyciski odtwarzania i zatrzymania w czytniku, wybór głosu czytania w menu paska oraz sekcja modelu mowy w konfiguracji wstępnej. Jeśli w aplikacji istnieje inna kontrolka mowy, obowiązuje ją ta sama zasada.
- Kontrolki są ukrywane, a nie wyszarzane, zgodnie z opisem („powinny się ukryć”).
- Glosso nie usuwa pobranego modelu mowy (około 2 GB) po wyłączeniu modułu. Zwolnienie miejsca na dysku jest poza zakresem.
- Przełącznik jest jeden dla całej aplikacji. Osobne wyłączanie mowy dla panelu i dla czytnika jest poza zakresem.
- Zmiana jest widoczna dla użytkownika, więc podnosi numer wersji (minor).
