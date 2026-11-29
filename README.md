# CraftyRemote

Schlanke iPhone-App, die einen Storz & Bickel **Crafty+** per Bluetooth Low Energy steuert. 100 % offline, keine Analytics, nur Apple-Frameworks. Persönliches Projekt, nicht im App Store, nicht mit Storz & Bickel verbunden. Das Bluetooth-Protokoll ist inoffiziell (Reverse Engineering), Nutzung auf eigenes Risiko.

**Funktionen:** Temperatur-Ring mit Drag und Plus/Minus, Heizung an/aus, Bereit-Anzeige mit Haptik, Akku- und Ladestatus, Boost-Offset, LED-Helligkeit, Vibration, Lade-LED, permanentes Bluetooth, Auto-Off-Zeit, „Gerät finden“, Temperatur-Presets, Hell/Dunkel/System, Info & Diagnose.

Voraussetzung: iPhone mit iOS 17 oder neuer.

---

## 1. `.ipa` herunterladen

1. https://github.com/B2Keks/crafty-remote/actions öffnen (bei GitHub angemeldet sein, sonst sind Artefakte nicht ladbar).
2. Den obersten Lauf mit grünem Haken (✓ **build**) anklicken.
3. Unten unter **Artifacts** auf **CraftyRemote-ipa** klicken. Es lädt eine ZIP-Datei.
4. ZIP entpacken. Darin liegt `CraftyRemote.ipa`.

Artefakte werden von GitHub nach 90 Tagen gelöscht. Für einen frischen Build: **Actions → build → Run workflow**.

## 2. Einmalige Einrichtung unter Windows

1. **iTunes und iCloud in der Apple-Version installieren**, nicht aus dem Microsoft Store. Die Store-Versionen funktionieren mit Sideloadly nicht.
   - iTunes: https://www.apple.com/itunes/download/win64 
   - iCloud: über die Apple-Supportseite „iCloud für Windows“ (Nicht-Store-Installer)
2. **Sideloadly** von https://sideloadly.io installieren.
3. iPhone per **USB-Kabel** verbinden, entsperren, auf „Diesem Computer vertrauen“ tippen.
4. **iTunes** öffnen → iPhone-Symbol → **Übersicht** → Haken bei **„Mit diesem iPhone über WLAN synchronisieren“** → **Anwenden**. Das braucht der Auto-Refresh später.

## 3. App installieren mit Sideloadly

1. Sideloadly öffnen. Oben links muss dein iPhone ausgewählt sein.
2. `CraftyRemote.ipa` in das Sideloadly-Fenster ziehen (oder auf das IPA-Symbol klicken).
3. Bei **Apple ID** deine Apple-ID eintragen. Eine kostenlose reicht. Empfehlung: eine separate Apple-ID nur dafür.
4. **Start** klicken und das Apple-ID-Passwort eingeben (und ggf. den 2FA-Code).
5. Warten, bis unten **„Done.“** steht.

### Auf dem iPhone freigeben

6. **Einstellungen → Allgemein → VPN & Geräteverwaltung** → deine Apple-ID unter „Entwickler-App“ → **Vertrauen**.
7. **Entwicklermodus** aktivieren (ab iOS 16): **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** → an. Das iPhone startet neu, danach „Aktivieren“ bestätigen.
   Den Menüpunkt gibt es erst, nachdem eine App per Sideloadly installiert wurde.
8. CraftyRemote öffnen und den **Bluetooth-Zugriff erlauben**.

## 4. Auto-Refresh einrichten (7-Tage-Signatur)

Mit einer kostenlosen Apple-ID läuft die Signatur nach **7 Tagen** ab, dann startet die App nicht mehr. Sideloadly kann sie automatisch erneuern:

1. In Sideloadly vor dem Klick auf **Start** links die **Advanced Options** aufklappen.
2. **„Enable automatic refresh“** (Auto-Refresh) aktivieren. Ist die App schon installiert, installiere sie einfach noch einmal mit dieser Option.
3. Sideloadly muss im Hintergrund laufen (Symbol im Infobereich der Taskleiste). Am besten **„Start Sideloadly on Windows startup“** aktivieren.
4. PC und iPhone im **selben WLAN**, iTunes-WLAN-Sync aktiv (siehe Abschnitt 2). Sideloadly erneuert dann automatisch, bevor die 7 Tage ablaufen.
5. Zur Sicherheit: Kalender-Erinnerung alle 6 Tage. Wenn der Refresh mal hängt: iPhone per USB anstecken, in Sideloadly mit Rechtsklick auf die App **„Refresh“** wählen.

## 5. Updates

Neue `.ipa` laden und genauso installieren, **mit derselben Apple-ID**. Die Bundle-ID (`de.alex.craftyremote`) bleibt gleich, deine Presets und Einstellungen bleiben erhalten.

## 6. Bedienung in Kürze

- **Ring ziehen** oder **+/–** (gedrückt halten = schnell) stellt die Zieltemperatur ein. Ein Tipp auf ein **Preset** setzt sie sofort.
- Großer Knopf unten: **Heizen** an/aus. Grün = Bereit.
- Zahnrad oben rechts: **Einstellungen** (Gerät, Presets, Design, Info & Diagnose, anderes Gerät suchen).
- Boost/Superboost lassen sich nur über die Taste am Crafty+ aktivieren. Die App zeigt den Modus nur an.

---

## Entwicklung

- Kein Mac nötig: Gebaut wird in **GitHub Actions** (`.github/workflows/build.yml`). Die Xcode-Projektdatei wird dort per **XcodeGen** aus `project.yml` erzeugt und nicht eingecheckt.
- Plan und Protokoll: [`PLAN.md`](PLAN.md). Stand, Entscheidungen und Einschränkungen: [`PROGRESS.md`](PROGRESS.md).
- Unit-Tests: `CraftyRemoteTests/` (Encode/Decode, Bitmasken, Clamping, Read-Modify-Write, Presets).
- Simulator/UI-Test ohne Gerät: App mit Launch-Argument `-mock` starten.
