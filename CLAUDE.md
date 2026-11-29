# CLAUDE.md – CraftyRemote

Native iOS-App (SwiftUI + CoreBluetooth), die einen Storz & Bickel **Crafty+** per Bluetooth Low Energy steuert. Persönliches Projekt, keine App-Store-Veröffentlichung. Arbeitstitel „CraftyRemote“, Name änderbar.

Der vollständige Plan inklusive Protokoll steht in `PLAN.md`. Lies ihn vor jeder größeren Änderung.

## Rahmenbedingungen (nicht verhandelbar)

- **Kein Mac vorhanden.** Entwicklung läuft unter Windows. Kompiliert wird ausschließlich über **GitHub Actions (macOS-Runner)**. Du kannst Swift lokal nicht bauen: Jede Änderung wird gepusht und der CI-Lauf geprüft (`gh run watch`, `gh run view --log-failed`).
- **Xcode-Projekt per XcodeGen** (`project.yml`). Niemals eine `.xcodeproj` von Hand schreiben oder einchecken.
- **Unsignierter Build.** CI baut mit `CODE_SIGNING_ALLOWED=NO` und packt eine `.ipa`. Signiert und installiert wird auf Windows mit **Sideloadly** und einer kostenlosen Apple-ID (7 Tage gültig, Auto-Refresh per WLAN).
- **100 % offline.** Keine Netzwerkzugriffe, keine Analytics, keine externen Pakete, die Netz brauchen. Nur Apple-Frameworks (SwiftUI, CoreBluetooth, Foundation). Keine Swift Packages ohne Rückfrage.
- **iOS 17+** als Deployment Target.

## Sicherheitsregeln für das Gerät

- Nur Characteristics schreiben, die in `PLAN.md` → Protokoll als „schreibbar“ dokumentiert sind.
- Alle Werte vor dem Schreiben begrenzen: Zieltemperatur 40–210 °C, Boost-Offset 1–99 °C (Ziel + Boost ≤ 210 °C), LED 0–100.
- Register (`0x93`, `0x1C3`) immer per **Read-Modify-Write** ändern, nur das betroffene Bit.
- Boost/Superboost lassen sich **nicht** per BLE aktivieren (nur Gerätetaste). Nur anzeigen, nie schreiben.
- Protokoll-Code ist inoffiziell (Reverse Engineering). Bei Unsicherheit: nicht schreiben, nachfragen.

## Architektur

```
CraftyRemote/
  App/            CraftyRemoteApp.swift, AppSettings (Theme, Presets)
  BLE/            CraftyProtocol.swift (UUIDs, Bits, Encode/Decode – rein, testbar)
                  CraftyBLEManager.swift (CBCentralManager, Verbindung, Notify)
                  CraftyDevice.swift (@Observable Zustand + Befehle)
                  MockCraftyDevice.swift (für Previews und UI-Tests ohne Gerät)
  UI/             HomeView, TemperatureDial, StatusBar, SettingsView, PresetsView, InfoView
  Resources/      Assets, Info.plist-Werte über project.yml
CraftyRemoteTests/  Unit-Tests für CraftyProtocol (Encode/Decode, Bits, Clamping)
.github/workflows/build.yml
project.yml
```

- `CraftyProtocol` kennt kein CoreBluetooth. Nur Bytes rein, Werte raus, und umgekehrt. Vollständig unit-getestet.
- `CraftyDevice` ist die einzige Quelle für UI-Zustand (`@Observable`, `@MainActor`).
- Characteristics **über alle Services hinweg per UUID suchen**, nicht fest an einen Service binden (Quellen widersprechen sich bei der Service-Zuordnung).

## Code-Stil

- Swift 5.9+, SwiftUI, `async/await` wo sinnvoll, kein Combine-Zwang.
- Code und Bezeichner auf Englisch, **UI-Texte auf Deutsch**.
- Kleine, fokussierte Commits mit klarer Nachricht. Nach jedem Push CI prüfen und Fehler sofort beheben.

## Arbeitsweise

- Meilensteine aus `PLAN.md` der Reihe nach umsetzen. Vor jedem Meilenstein kurz den Plan nennen und auf Freigabe warten.
- Vor größeren Entscheidungen (neue Abhängigkeit, Architekturänderung, Schreiben auf neue Characteristics) nachfragen.
- Nach jedem Meilenstein: CI grün, `.ipa` als Artefakt verfügbar, kurze Testanleitung fürs iPhone.
