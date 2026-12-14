# FocusDrive

Fokus-Timer als Autofahrt: Start und Ziel wählen, die echte Fahrzeit der Straßenroute ist die Fokuszeit. Während du arbeitest, fährt ein Auto die Route auf der Karte ab.

- Swift, SwiftUI, MapKit, SwiftData, Swift Charts, ab iOS 17
- Komplett lokal, kein Account, kein Backend
- Routen nur über `MKDirections` (Auto), nie Luftlinie

## Projekt erzeugen

Das Xcode-Projekt wird mit [XcodeGen](https://github.com/yonaskolb/XcodeGen) aus `project.yml` erzeugt und ist nicht eingecheckt.

```sh
brew install xcodegen
xcodegen generate
open FocusDrive.xcodeproj
```

## CI

`.github/workflows/ci.yml` baut die App auf einem macOS-Runner, führt Unit- und UI-Tests im Simulator aus und lädt Log und Screenshots als Artefakt `ergebnisse` hoch.

## Aufbau

| Ordner | Inhalt |
| --- | --- |
| `FocusDrive/Core` | Reine Logik ohne MapKit: Standort-Regel, Routenkodierung, Formate |
| `FocusDrive/Models` | SwiftData-Modelle |
| `FocusDrive/Services` | Routing, Ortssuche, MapKit-Hilfen |
| `FocusDrive/Features` | Bildschirme |
| `FocusDriveTests` | Unit-Tests |
| `FocusDriveUITests` | UI-Tests mit Screenshots |

## Sperren oder App-Wechsel

iOS meldet beides gleich (inaktiv → Hintergrund). FocusDrive unterscheidet so:

1. **Datenschutz-Signal:** Mit Gerätecode meldet iOS etwa 10 s nach dem Sperren `protectedDataWillBecomeUnavailable`. Die App hält sich dafür per Background-Task wach. Das gilt als Sperren.
2. **Zeit-Heuristik:** Beim Sperren folgen „inaktiv“ und „Hintergrund“ fast sofort aufeinander (< 0,25 s), beim Wischen in eine andere App nicht.
3. Sieht es nach App-Wechsel aus, kommt sofort eine Warnung. Sieht es nach Sperren aus, wartet die Warnung 12 s auf die Bestätigung.
4. 30 s nach dem Verlassen ohne Sperr-Nachweis gilt die Fahrt als abgebrochen. Entschieden wird aus Zeitstempeln, sobald die App wieder läuft. Kommt die Ankunft vorher, zählt die Ankunft.

Grenzen:

- Ohne Gerätecode gibt es kein Datenschutz-Signal, nur die Heuristik.
- Erst sperren, dann vom Sperrbildschirm direkt in eine andere App (Kamera, fremde Mitteilung): nicht erkennbar.
- App wechseln und innerhalb weniger Sekunden sperren: kann als Sperren durchgehen.
- Kontrollzentrum, Mitteilungszentrale, Anruf-Banner zählen nicht als Verlassen. Ein angenommener Anruf kann als App-Wechsel zählen.
- Beenden über die App-Übersicht zählt als App-Wechsel; stürzt die App ab, läuft die Fahrt weiter.
