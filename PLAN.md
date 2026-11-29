# PLAN.md – CraftyRemote

Stand: 29.11.2026

## 1. Ziel

Eine schlanke, moderne iPhone-App, die den Crafty+ vollständig per Bluetooth steuert, ohne Internet funktioniert und den Ersatz für die umständliche S&B-Web-App bildet.

**Erfolgskriterien**
- App startet und verbindet sich ohne WLAN und ohne Mobilfunk
- Zieltemperatur einstellen in unter 3 Sekunden nach dem Öffnen
- Alle per BLE verfügbaren Funktionen des Crafty+ bedienbar
- Hell/Dunkel/System umschaltbar

## 2. Toolchain (ohne Mac)

| Schritt | Werkzeug |
|---|---|
| Code schreiben | Claude Code auf Windows (ThinkPad) |
| Projektdatei | XcodeGen (`project.yml`), wird im CI erzeugt |
| Kompilieren + Tests | GitHub Actions, `macos-latest`-Runner |
| Ergebnis | unsignierte `CraftyRemote.ipa` als Workflow-Artefakt |
| Signieren + Installieren | Sideloadly auf Windows, kostenlose Apple-ID |
| Verlängern | Sideloadly Auto-Refresh per WLAN, spätestens alle 7 Tage |

**Repo:** Öffentliche Repos bekommen macOS-Runner kostenlos. Bei einem privaten Repo zählt die macOS-Laufzeit mehrfach gegen das Freikontingent. Entscheidung vor M0 treffen (siehe Abschnitt 9).

### 2.1 CI-Workflow (`.github/workflows/build.yml`) – Skizze

```yaml
name: build
on: [push, workflow_dispatch]
jobs:
  build:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - run: brew install xcodegen
      - run: xcodegen generate
      - name: Tests
        run: |
          xcodebuild test -project CraftyRemote.xcodeproj -scheme CraftyRemote \
            -destination 'platform=iOS Simulator,name=iPhone 15' \
            CODE_SIGNING_ALLOWED=NO
      - name: Build (unsigned)
        run: |
          xcodebuild -project CraftyRemote.xcodeproj -scheme CraftyRemote \
            -configuration Release -sdk iphoneos \
            -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
      - name: Package IPA
        run: |
          mkdir -p Payload
          cp -R build/Build/Products/Release-iphoneos/CraftyRemote.app Payload/
          zip -r CraftyRemote.ipa Payload
      - uses: actions/upload-artifact@v4
        with: { name: CraftyRemote-ipa, path: CraftyRemote.ipa }
```

Simulator-Name an die auf dem Runner verfügbaren Geräte anpassen (`xcrun simctl list`), falls der Lauf scheitert.

### 2.2 `project.yml` – Pflichtangaben

- `bundleIdPrefix`: eigene, eindeutige ID, z. B. `de.alex` → Bundle-ID `de.alex.craftyremote`
- `deploymentTarget: iOS 17.0`
- Info.plist: `NSBluetoothAlwaysUsageDescription` = „CraftyRemote verbindet sich per Bluetooth mit deinem Crafty+.“
- Keine Netzwerk-Entitlements, keine Hintergrundmodi (BLE nur im Vordergrund)
- Hochformat, iPhone only

### 2.3 Installation auf dem iPhone (einmalig einrichten)

1. iTunes und iCloud **in der Apple-Version** installieren (nicht aus dem Microsoft Store), sonst funktioniert Sideloadly nicht.
2. Sideloadly installieren, iPhone per USB verbinden, in iTunes WLAN-Sync aktivieren.
3. `.ipa` aus dem GitHub-Actions-Artefakt laden und in Sideloadly ziehen, Apple-ID eingeben, Auto-Refresh aktivieren.
4. iPhone: Einstellungen → Allgemein → VPN & Geräteverwaltung → Apple-ID vertrauen.
5. Ab iOS 16: Entwicklermodus aktivieren (Einstellungen → Datenschutz & Sicherheit → Entwicklermodus).

Updates: neue `.ipa` mit derselben Apple-ID und Bundle-ID installieren, App-Daten bleiben erhalten.

## 3. Funktionsumfang

### 3.1 Steuerung
- Gerät suchen und verbinden, letztes Gerät merken, automatisch neu verbinden
- Heizung an/aus
- Zieltemperatur 40–210 °C in 1-°C-Schritten, mit haptischem Feedback
- Boost-Offset 1–99 °C einstellen
- „Gerät finden“ (Vibration/LED, endet nach 30 s automatisch)

### 3.2 Live-Anzeige (per Notify)
- Ist-Temperatur, Zieltemperatur, Fortschritt zur Zieltemperatur
- „Bereit“-Status (Projektstatus Bit 8)
- Aktiver Modus: Normal / Boost / Superboost (nur Anzeige)
- Akku in %, Ladegerät verbunden, Akku voll, Ladefehler (Ladegerät/Kabel)
- Auto-Off-Countdown

### 3.3 Geräte-Einstellungen
- LED-Helligkeit 0–100 %
- Vibration bei Bereit an/aus
- Lade-LED an/aus
- Permanentes Bluetooth an/aus
- Auto-Off-Zeit

### 3.4 App-Funktionen (lokal gespeichert)
- Temperatur-Presets: frei benennbar, Reihenfolge änderbar, Tipp = sofort setzen
- Design: System / Hell / Dunkel
- Anzeige °C (Fahrenheit-Flag des Geräts auslesen und anzeigen)

### 3.5 Info & Diagnose
- Seriennummer, BLE-/Firmware-Version
- Betriebsstunden und -minuten
- Diagnose: Fehlerbits aus Projektstatus und Akku-Status als Klartext, Rohwerte zum Kopieren

## 4. Design

**Stil:** modern, minimalistisch, klar. Viel Weißraum, eine Akzentfarbe, SF-Symbols, SF Pro Rounded für Zahlen.

**Startbildschirm (Home)**
- Oben: Gerätename, Verbindungsstatus, Akku-Symbol mit %
- Mitte: großer kreisförmiger **Temperatur-Ring** (Drag zum Einstellen). Innen groß die Ist-Temperatur, darunter klein die Zieltemperatur. Der Ring füllt sich von Ist zu Ziel, Farbverlauf kühl → warm.
- Darunter: Plus/Minus-Tasten für Feinschritte
- Preset-Chips in einer horizontalen Reihe
- Unten: großer Heizen-Ein/Aus-Button. „Bereit“ wird durch Farbwechsel und kurze Haptik signalisiert.

**Weitere Screens:** Einstellungen (Liste mit Toggles/Slidern), Presets (bearbeitbare Liste), Info & Diagnose.

**Zustände:** Kein Gerät gefunden, Verbindung verloren (mit „Erneut verbinden“), Bluetooth aus, Berechtigung verweigert, jeweils mit klarer Handlungsanweisung.

## 5. Bluetooth-Protokoll Crafty/Crafty+

Inoffiziell, aus Open-Source-Projekten übernommen (Quellen in Abschnitt 10). Verifiziert vom Autor der Python-Bibliothek auf einem Crafty+ mit Firmware V04.26.

**UUID-Schema:** `000000XX-4c45-4b43-4942-265a524f5453`, nur `XX` ändert sich.
**Gerätename beim Scannen:** beginnt mit `CRAFTY`.
**Zahlenformat:** 16 Bit, Little Endian. Temperaturen in 1/10 °C (185,0 °C → `1850` → Bytes `3A 07`).

### 5.1 Services
| Service | UUID-Kürzel |
|---|---|
| Service 1 | `0x01` |
| Service 2 | `0x02` |
| Service 3 | `0x03` |

Die Zuordnung der Characteristics zu den Services ist zwischen den Quellen nicht einheitlich. **Characteristics daher über alle entdeckten Services per UUID suchen.**

### 5.2 Characteristics
| Kürzel | Name | Zugriff | Format / Hinweis |
|---|---|---|---|
| `0x11` | Ist-Temperatur | read, notify | uint16 /10 °C |
| `0x21` | Zieltemperatur | read, **write** | uint16 ×10, 40–210 °C. Nach jedem Schreiben den Boost-Offset (`0x31`) erneut schreiben, so macht es die offizielle App |
| `0x31` | Boost-Offset | read, **write** | uint16 ×10, 1–99 °C |
| `0x41` | Akku | read, notify | Byte 0 = Prozent |
| `0x51` | LED-Helligkeit | read, **write** | uint16, 0–100 |
| `0x52` | Statusregister | read, notify | 10 Bytes: 8 Byte Seriennummer (ASCII) + uint16 Status. Manche Firmware: nur 2 Byte Status |
| `0x61` | Auto-Off-Zeit | read, **write** | uint16 Sekunden. **Vorher** Sicherheitscode an `0x1B3` schreiben |
| `0x63` | Akku-Status 1 | read, notify | uint16, Bits siehe 5.3 |
| `0x71` | Auto-Off-Countdown | notify | uint16 Sekunden |
| `0x72` | BLE-Version | read | String |
| `0x73` | Akku-Status 2 | read, notify | uint16, Bits siehe 5.3 |
| `0x81` | Heizung an | **write** | `00 00` schreiben |
| `0x83` | Stromstatus | read | uint16, Bit 0 = Ladegerät verbunden |
| `0x91` | Heizung aus | **write** | `00 00` schreiben |
| `0x93` | Projektstatus 1 | read, notify | uint16, Bits siehe 5.3. **Nicht schreiben** |
| `0x1B3` | Sicherheitscode | **write** | uint16 `815` (fest in der offiziellen App) |
| `0x1C3` | Projektstatus 2 | read, notify, **write** | uint16, nur per Read-Modify-Write |
| `0x23` | Betriebsstunden | read | uint16 |
| `0x1E3` | Betriebsminuten | read | uint16 |

### 5.3 Bits
**Statusregister (`0x52`, uint16 nach der Seriennummer)**
| Bit | Maske | Bedeutung |
|---|---|---|
| 2 | `0x0004` | Vibration bei Bereit |
| 3 | `0x0008` | Fahrenheit-Modus |

Heizungszustand **nicht** aus `0x52` ableiten, sondern aus `0x93` Bit 4.

**Projektstatus 1 (`0x93`)**
| Bit | Maske | Bedeutung |
|---|---|---|
| 4 | `0x0010` | Gerät aktiv / Heizung an |
| 5 | `0x0020` | Boost aktiv (nur per Gerätetaste) |
| 6 | `0x0040` | Superboost aktiv (nur per Gerätetaste) |
| 8 | `0x0100` | Bereit (Zieltemperatur erreicht, folgt der Geräte-LED) |
| – | `0x2008` | Fehlerbits |

**Projektstatus 2 (`0x1C3`)**
| Bit | Maske | Bedeutung |
|---|---|---|
| 0 | `0x0001` | Vibration **aus** (invertiert) |
| 1 | `0x0002` | Lade-LED **aus** (invertiert) |
| 2 | `0x0004` | Ziel erreicht (pulst nur ~2 s, Fallback für alte Firmware) |
| 3 | `0x0008` | Gerät finden (setzt sich nach 30 s selbst zurück) |
| 12 | `0x1000` | Bluetooth-Auto-Abschaltung (invertiert: 0 = permanentes Bluetooth) |

**Ladezustand**
| Quelle | Maske | Bedeutung |
|---|---|---|
| `0x83` | `0x0001` | Ladegerät verbunden |
| `0x63` | `0x0050` | Akku voll (Bits 4 + 6) |
| `0x73` | `0x2000` | Ladegerät liefert Strom |
| `0x73` | `0x8000` | Fehler Ladegerät/Kabel |

### 5.4 Ablauf beim Verbinden
1. Scannen nach Name-Präfix `CRAFTY` (oder gespeicherter Peripheral-UUID)
2. Verbinden, alle Services und Characteristics entdecken
3. Notify aktivieren: `0x11`, `0x41`, `0x52`, `0x93`, `0x1C3`, `0x63`, `0x73`, `0x71`
4. Einmalig lesen: `0x21`, `0x31`, `0x51`, `0x61`, `0x83`, `0x72`, `0x23`, `0x1E3`
5. Bei Verbindungsabbruch: automatisch neu verbinden (Backoff 2 s, 5 s, 10 s)

## 6. Meilensteine

Jeder Meilenstein endet mit grünem CI, `.ipa`-Artefakt und einem Test auf dem iPhone.

| # | Inhalt | Ergebnis |
|---|---|---|
| **M0** | Repo, `project.yml`, leere SwiftUI-App, CI-Workflow, Sideloadly-Installation | Pipeline steht: Code → CI → `.ipa` → iPhone |
| **M1** | `CraftyProtocol` + Unit-Tests, `CraftyBLEManager`, Verbinden, Ist-/Zieltemperatur, Akku, Heizung an/aus (einfache UI) | Erste echte Steuerung |
| **M2** | Home-Design: Temperatur-Ring, Status, Haptik, Bereit-Anzeige, Fehlerzustände, Auto-Reconnect | Alltagstaugliche Hauptansicht |
| **M3** | Einstellungen: Boost-Offset, LED, Vibration, Lade-LED, permanentes Bluetooth, Auto-Off, Gerät finden | Voller Gerätefunktionsumfang |
| **M4** | Presets, Theme-Umschalter, Info & Diagnose, Feinschliff, App-Icon | Version 1.0 |

**M0 zuerst komplett durchziehen.** Erst wenn eine leere App auf dem iPhone startet, lohnt sich die Bluetooth-Arbeit.

## 7. Tests

- **Unit-Tests (CI):** Encode/Decode aller Formate, Bitmasken, Clamping, Read-Modify-Write-Logik, Parsen von `0x52` in beiden Längen
- **Mock-Gerät:** `MockCraftyDevice` simuliert Aufheizen, Akku und Bereit-Status für SwiftUI-Previews und UI-Tests
- **Gerätetest (manuell):** Checkliste pro Meilenstein, z. B. Ziel 180 °C setzen → Wert am Gerät und in der App prüfen, Heizung an/aus, WLAN und Mobilfunk aus → App neu starten → verbinden

## 8. Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| Protokoll inoffiziell, Firmware-Updates können es ändern | Nur dokumentierte Characteristics schreiben, Werte begrenzen, Rohwerte in Diagnose anzeigen |
| Service-Zuordnung unklar | UUID-Suche über alle Services |
| 7-Tage-Signatur läuft ab | Sideloadly Auto-Refresh, Erinnerung im Kalender |
| Kein lokaler Compiler, langsame Feedback-Schleife | Protokoll-Logik rein und unit-getestet, kleine Commits |
| CI-Minuten im privaten Repo | Öffentliches Repo oder Builds nur bei Bedarf (`workflow_dispatch`) |

## 9. Offene Entscheidungen

- [ ] Repo öffentlich oder privat?
- [ ] App-Name und Akzentfarbe
- [ ] Bundle-ID-Präfix
- [ ] Temperatur-Ring per Drag oder nur Plus/Minus? (Vorschlag: beides)

## 10. Quellen

- Python-Bibliothek `storzandbickel-ble` (MIT-Lizenz), Datei `src/storzandbickel_ble/protocol.py` und `crafty.py`: https://github.com/lorek123/snb-ble
- Volcano-Remote (GPLv3), `src/crafty.c`, nur als Abgleich, keinen Code übernehmen: https://github.com/xythobuz/Volcano-Remote
- Sideloadly FAQ: https://sideloadly.io/faq
