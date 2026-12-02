# Data Model: Wyłączanie modułu mowy

## Ustawienie modułu mowy

| Pole | Typ | Domyślnie | Trwałość |
|---|---|---|---|
| `SettingsStore.speechEnabled` | `Bool` | `true` | UserDefaults, klucz `speech.enabled` |

Reguły:

- Brak klucza w UserDefaults oznacza `true` (FR-002).
- Zapis następuje przy każdej zmianie (FR-003).
- Zmiana wartości wywołuje `onSpeechEnabledChange` dokładnie raz. Przypisanie tej samej wartości go nie wywołuje.
- Pole nie wpływa na `speechVoice` ani na pobrany model mowy (FR-012).

## Przejścia stanu

| Z | Do | Skutek |
|---|---|---|
| włączone | wyłączone | `Narrator.stop()`; kontrolki mowy znikają z otwartych okien; kolejne próby startu są ignorowane |
| wyłączone | włączone | kontrolki mowy wracają w stanie spoczynku; głos bez zmian |
