# PROGRESS – CraftyRemote

Repo: https://github.com/B2Keks/crafty-remote (öffentlich)
Stand: 29.11.2026 – **Version 1.0.0, M0 bis M4 abgeschlossen, CI grün.**

## Meilensteine

| # | Stand | Inhalt |
|---|---|---|
| M0 | ✅ fertig | Repo, `project.yml`, leere App, CI, `.ipa`-Artefakt |
| M1 | ✅ fertig | `CraftyProtocol` + Unit-Tests, BLE-Manager, Ist-/Zieltemperatur, Akku, Heizung an/aus |
| M2 | ✅ fertig | Temperatur-Ring (Drag + Plus/Minus), Statusleiste, Haptik, Bereit-Anzeige, Fehlerzustände, Auto-Reconnect, letztes Gerät merken |
| M3 | ✅ fertig | Boost-Offset, LED, Vibration, Lade-LED, permanentes Bluetooth, Auto-Off, Gerät finden |
| M4 | ✅ fertig | Presets, Theme-Umschalter, Info & Diagnose (Rohwerte kopierbar), App-Icon, Version 1.0.0 |

Alle Meilensteine liefen beim ersten Push grün durch. 24 Unit-Tests (Protokoll + AppSettings).

## Entscheidungen

- Repo öffentlich (`crafty-remote`), damit macOS-Runner kostenlos sind.
- App-Name „CraftyRemote“, Akzentfarbe warmes Orange (`#F97316`).
- Bundle-ID `de.alex.craftyremote`, iOS 17+, nur iPhone, nur Hochformat, keine Hintergrundmodi.
- Temperatur-Ring: Drag **und** Plus/Minus (mit Tastenwiederholung beim Gedrückthalten).
- Info.plist über `GENERATE_INFOPLIST_FILE` + `INFOPLIST_KEY_*` in `project.yml`.
- CI wählt den iPhone-Simulator automatisch (`xcrun simctl list -j`), statt einen Gerätenamen fest vorzugeben.
- **Transport-Abstraktion** `CraftyTransport`: `CraftyBLEManager` (echt) und `MockCraftyDevice` (Simulation) sprechen dasselbe Byte-Protokoll. Start mit Launch-Argument `-mock` nutzt den Mock.
- **Jeder Schreibvorgang** entsteht in `CraftyCommand.writes` (rein, unit-getestet, begrenzt). Der Transport lehnt zusätzlich alles ab, was nicht `isWritable` ist (doppelte Absicherung).
- Schreibvorgänge laufen seriell in einer Warteschlange. Mehrschritt-Befehle (Ziel → Boost, Sicherheitscode → Auto-Off) können sich nicht überlappen.
- Zieltemperatur: Anzeige sofort, Schreiben entprellt (300 ms bei Plus/Minus, sofort beim Loslassen des Rings / Preset-Tipp). Nach dem Ziel wird der Boost-Offset neu geschrieben (wie die offizielle App), bei Bedarf so reduziert, dass Ziel + Boost ≤ 210 °C.
- `0x1C3` (Vibration, Lade-LED, permanentes Bluetooth, Gerät finden): immer frisch lesen → nur ein Bit ändern → schreiben. **Schlägt das Lesen fehl, wird nichts geschrieben** (strenger als die Python-Bibliothek, die dann mit 0 weitermacht).
- LED, Auto-Off und Boost werden nach dem Schreiben zur Bestätigung zurückgelesen.
- Write-Typ: mit Antwort, wenn die Characteristic das anbietet, sonst ohne.
- Verbindung: gespeicherte Peripheral-UUID direkt verbinden, sonst nach Namenspräfix `CRAFTY` scannen. Nach 15 s ohne Erfolg Hinweis „Kein Gerät gefunden“, die Suche läuft weiter. Reconnect-Backoff 2 s → 5 s → 10 s.
- Presets und Theme lokal in `UserDefaults`. Preset-Temperaturen werden beim Speichern auf 40–210 °C begrenzt.

## Bekannte Einschränkungen

- Protokoll inoffiziell (Reverse Engineering, Quelle: `lorek123/snb-ble`). **Bisher nicht auf einem echten Crafty+ getestet**, nur Unit-Tests und Build im CI.
- **Auto-Off-Zeit:** Gültiger Bereich ist nirgends dokumentiert. Die App begrenzt konservativ auf 30–600 s und schreibt nie 0 (= Auto-Off deaktiviert).
- **Zieltemperatur 210 °C:** Kein gültiger Boost-Offset möglich (Ziel + Boost ≤ 210). Der Boost wird dann nicht neu geschrieben, der alte Geräte-Wert bleibt stehen.
- Boost/Superboost nur Anzeige (nur per Gerätetaste aktivierbar).
- `0x83` (Ladegerät verbunden), Betriebsstunden, BLE-Version und Ziel/Boost/LED/Auto-Off werden nur beim Verbinden gelesen, nicht live aktualisiert.
- Fehlerbits (`0x2008`, `0x8000`) werden als Bit-Nummer angezeigt, ihre genaue Bedeutung ist unbekannt.
- Die App zeigt immer °C. Das Fahrenheit-Flag des Geräts wird nur in „Info & Diagnose“ angezeigt.
- Ist ein Gerät gespeichert, wird nur dieses verbunden. Für ein anderes Gerät: Einstellungen → „Anderes Gerät suchen“.
- Kostenlose Apple-ID: Signatur 7 Tage gültig, max. 3 sideloaded Apps gleichzeitig.
