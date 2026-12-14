# FocusDrive

Fokus-Timer als Autofahrt: Start und Ziel wählen, die echte Fahrzeit der Straßenroute ist die Fokuszeit. Während du arbeitest, fährt ein Auto die Route auf der Karte ab.

- Swift, SwiftUI, MapKit, SwiftData, Swift Charts, ab iOS 17
- Komplett lokal, kein Account, kein Backend
- Routen nur über `MKDirections` (Auto), nie Luftlinie

## Aufs iPhone

Ohne Mac, mit kostenloser Apple-ID: siehe [ANLEITUNG-IPHONE.md](ANLEITUNG-IPHONE.md). Die CI baut dafür unsignierte IPAs (Artefakt `FocusDrive-ipa`), die Sideloadly auf dem PC signiert.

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
| `FocusDriveWidgets` | Widget-Extension mit der Live Activity |
| `Shared` | Code, den App und Widget gemeinsam nutzen |
| `FocusDriveTests` | Unit-Tests |
| `FocusDriveUITests` | UI-Tests mit Screenshots |
| `Tools/make_icon.ps1` | Erzeugt das App-Icon (PowerShell, System.Drawing) |

## Live Activity

Während einer Fahrt zeigen Sperrbildschirm und Dynamic Island Strecke, Restzeit, Fortschritt und Ankunftszeit.

- Kein Push und keine App Group: Countdown und Fortschrittsbalken sind Timer-Views, die das System selbst weiterzeichnet.
- Restzeit und Fortschritt hängen nur von Start- und Ankunftszeit ab, deshalb stimmen sie auch, wenn die App schläft.
- Endet die Fahrt, während die App eingefroren ist, sorgt ein Ablaufdatum (`staleDate`) dafür, dass das Widget das Ergebnis anzeigt: bei der Ankunft „Angekommen“, nach einem App-Wechsel zum Abbruchzeitpunkt „Abgebrochen“.
- Beim nächsten Öffnen der App wird die Activity sauber beendet.
- Hast du die App verlassen, zeigt die Live Activity eine Warnung mit Countdown bis zum Abbruch.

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
