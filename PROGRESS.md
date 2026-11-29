# PROGRESS – CraftyRemote

Repo: https://github.com/B2Keks/crafty-remote (öffentlich)

## Meilensteine

| # | Stand | Hinweis |
|---|---|---|
| M0 | ✅ fertig | Repo, `project.yml`, leere App, CI, `.ipa`-Artefakt |
| M1 | ✅ fertig | `CraftyProtocol` + 21 Unit-Tests, BLE-Manager, Ist-/Zieltemperatur, Akku, Heizung an/aus |
| M2 | ✅ fertig | Temperatur-Ring (Drag + Plus/Minus), Statusleiste, Haptik, Bereit-Anzeige, Fehlerzustände, Auto-Reconnect |
| M3 | ✅ fertig | Boost-Offset, LED, Vibration, Lade-LED, permanentes Bluetooth, Auto-Off, Gerät finden |
| M4 | offen | |

## Entscheidungen

- Repo öffentlich (`crafty-remote`), damit macOS-Runner kostenlos sind.
- App-Name „CraftyRemote“, Akzentfarbe warmes Orange (`#F97316`).
- Bundle-ID `de.alex.craftyremote`, iOS 17+, nur iPhone, nur Hochformat.
- Temperatur-Ring: Drag **und** Plus/Minus.
- CI wählt den iPhone-Simulator automatisch (`xcrun simctl list -j`), statt einen Gerätenamen fest vorzugeben.
- Info.plist wird über `GENERATE_INFOPLIST_FILE` + `INFOPLIST_KEY_*` in `project.yml` erzeugt.

## Bekannte Einschränkungen

- Protokoll inoffiziell (Reverse Engineering, Quelle: `lorek123/snb-ble`).
