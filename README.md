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
| `Tools/make_countries.js` | Erzeugt `countries.bin` (Ländergrenzen) aus Natural Earth |

## Live Activity

Während einer Fahrt zeigen Sperrbildschirm und Dynamic Island Strecke, Restzeit, Fortschritt und Ankunftszeit.

- Kein Push und keine App Group: Countdown und Fortschrittsbalken sind Timer-Views, die das System selbst weiterzeichnet.
- Restzeit und Fortschritt hängen nur von Start- und Ankunftszeit ab, deshalb stimmen sie auch, wenn die App schläft.
- Zur Ankunftszeit läuft der Inhalt ab (`staleDate`), dann zeigt das Widget „Angekommen“, auch wenn die App nicht läuft.
- Beim nächsten Öffnen der App wird die Activity beendet.
- iOS beendet Live Activities nach 8 Stunden. Längere Fahrten laufen trotzdem weiter, und die Ankunfts-Mitteilung kommt.

## App verlassen

Eine Fahrt endet nur durch Ankunft oder Abbruch von Hand. Sperren, App-Wechsel und Schließen der App ändern nichts: Es zählen allein Start- und Ankunftszeit. Die Ankunfts-Mitteilung wird schon beim Losfahren bei iOS geplant.

## Flüssige Fahrt

`DriveMap` berechnet Auto und Kamera bei jedem Bild (bis zu 60-mal pro Sekunde) aus der Uhrzeit. `DriveMapTests` prüft, dass die Schritte von Bild zu Bild gleich groß sind.

## Trivia

`CountryAtlas` ordnet die gespeicherten Routen offline den Ländern zu. Stücke unter 2 km zählen nicht als Besuch (außer in Kleinstaaten), weil die vereinfachten Grenzen an Flüssen um einige Hundert Meter abweichen können. Es zählen nur Fahrten, die angekommen sind.

Die Grenzen stammen von [Natural Earth](https://www.naturalearthdata.com) (gemeinfrei, deutsche Sichtweise `ne_10m_admin_0_countries_deu`). Neu erzeugen: `node Tools/make_countries.js <geojson> FocusDrive/Resources/countries.bin 400`.
