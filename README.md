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
