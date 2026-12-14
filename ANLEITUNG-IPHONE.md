# FocusDrive auf dein iPhone bringen

Ohne Mac und mit kostenloser Apple-ID: GitHub baut die App, **Sideloadly** signiert sie auf deinem Windows-PC mit deiner Apple-ID und installiert sie per USB-Kabel.

## Was du brauchst

- Windows-PC, iPhone mit iOS 17 oder neuer, USB-Kabel
- Deine Apple-ID (kostenlos reicht)
- **Sideloadly** von [sideloadly.io](https://sideloadly.io)
- **iTunes** und **iCloud** für Windows, am besten die Versionen direkt von Apples Website, nicht aus dem Microsoft Store. Sideloadly braucht deren Treiber, um das iPhone zu erkennen.

## 1. App-Datei (IPA) holen

Es gibt zwei Varianten. Beide haben dieselbe Bundle-ID, die eine ersetzt also die andere, und deine Fahrten bleiben erhalten.

| Datei | Wofür |
| --- | --- |
| `FocusDrive.ipa` | Für den Alltag (Release-Build) |
| `FocusDrive-Debug-Zeitraffer.ipa` | Zum Testen: In den Einstellungen gibt es zusätzlich „Zeitraffer 60×“. |

So lädst du sie herunter:

1. Öffne auf GitHub dein Repository **FocusDrive** und dort den Reiter **Actions**.
2. Klicke auf den obersten grünen Lauf von **CI**.
3. Lade unten unter **Artifacts** die Datei **FocusDrive-ipa** herunter.
4. Entpacke die ZIP-Datei. Darin liegen die beiden IPA-Dateien.

Die Dateien bleiben 30 Tage abrufbar. Jeder neue Push baut sie neu.

## 2. Mit Sideloadly installieren

1. Schließe das iPhone per Kabel an. Tippe auf dem iPhone auf **Vertrauen** und gib deinen Code ein.
2. Starte Sideloadly. Oben bei **iDevice** sollte dein iPhone erscheinen.
3. Ziehe die IPA-Datei auf das IPA-Feld links in Sideloadly.
4. Trage bei **Apple account** deine Apple-ID ein und klicke auf **Start**.
5. Gib dein Apple-ID-Passwort ein und, falls verlangt, den Bestätigungscode von deinem iPhone.
6. Warte, bis unten **Done** steht.

Sideloadly legt dabei zwei App-IDs bei Apple an: eine für die App und eine für die Live Activity (Widget-Extension). Das ist normal.

> **Hinweis zur Apple-ID:** Sideloadly ist ein Programm eines Drittanbieters. Deine Anmeldedaten gehen laut Hersteller nur an Apple. Wenn dir das nicht geheuer ist, kannst du für das Sideloading auch eine zweite, kostenlose Apple-ID anlegen und benutzen.

## 3. Auf dem iPhone freischalten (nur beim ersten Mal)

1. **Entwicklermodus einschalten:** Einstellungen → Datenschutz & Sicherheit → ganz unten **Entwicklermodus** → einschalten. Das iPhone startet neu. Bestätige danach mit **Einschalten** und deinem Code.
   Der Eintrag erscheint erst, nachdem Sideloadly die App installiert hat.
2. **Entwickler vertrauen:** Einstellungen → Allgemein → **VPN und Geräteverwaltung** → unter „Entwickler-App“ deine Apple-ID → **Vertrauen**.
3. Öffne FocusDrive.
   - Bei der ersten Fahrt fragt iOS, ob du Mitteilungen erlauben willst: **Erlauben**. Sonst kommen keine Warnungen beim App-Wechsel und keine Ankunfts-Mitteilung.
   - Auf dem Sperrbildschirm fragt iOS einmal, ob es Live Activities von FocusDrive zeigen darf: **Erlauben**.

## 4. Nach 7 Tagen erneuern

Mit einer kostenlosen Apple-ID läuft die Signatur nach **7 Tagen** ab. Danach startet die App nicht mehr, deine Daten bleiben aber erhalten.

- **Erneuern:** Installiere dieselbe IPA einfach noch einmal mit Sideloadly und derselben Apple-ID. Die App wird ersetzt, deine Fahrten bleiben.
- **App nicht löschen:** Löschst du sie vom iPhone, sind Standort, Fahrten und Statistik weg.
- **Automatisch:** Sideloadly kann die App auch selbst auffrischen. Dafür muss Sideloadly auf dem PC laufen und das iPhone im selben WLAN sein. Die Option findest du in Sideloadly unter **Advanced Options**.

Grenzen der kostenlosen Apple-ID:
- Höchstens 3 selbst installierte Apps gleichzeitig.
- Höchstens 10 neue App-IDs pro Woche. FocusDrive belegt davon 2, beim Erneuern kommen keine neuen dazu.

## Wenn etwas nicht klappt

| Meldung oder Problem | Lösung |
| --- | --- |
| iPhone erscheint nicht in Sideloadly | iTunes und iCloud von Apples Website installieren (nicht Microsoft Store), Kabel neu einstecken, auf dem iPhone „Vertrauen“ tippen. |
| „Bundle identifier is not available“ | Die ID `de.focusdrive.app` ist schon vergeben. In Sideloadly unter **Advanced Options** eine eigene Bundle-ID setzen, z. B. `de.deinname.focusdrive`, und dann immer diese benutzen. |
| „Maximum number of apps“ / „App ID limit“ | Grenze der kostenlosen Apple-ID erreicht. Eine andere selbst installierte App löschen oder eine Woche warten. |
| App öffnet sich nicht, Meldung „Nicht vertrauenswürdiger Entwickler“ | Schritt 3.2: Entwickler vertrauen. |
| App öffnet sich nicht, Meldung „Entwicklermodus erforderlich“ | Schritt 3.1: Entwicklermodus einschalten. |
| App startete bisher, jetzt nicht mehr | Die 7 Tage sind um, siehe Schritt 4. |

## Prüfliste für dein iPhone

Diese Dinge lassen sich im Simulator nicht testen. Für Test 5 nimmst du am besten die **Debug-IPA mit Zeitraffer**, für die übrigen Tests reicht die normale App.

1. **Erste Fahrt planen.**
   - Start und Ziel wählen. Die Vorschau zeigt eine echte Straßenroute, Kilometer und Dauer.
   - Losfahren und Mitteilungen erlauben.
2. **Sperren ist erlaubt.**
   - Während der Fahrt das iPhone sperren und 1–2 Minuten warten.
   - Erwartet: keine Warnung. Auf dem Sperrbildschirm läuft die Live Activity mit Countdown.
   - Nach dem Entsperren läuft die Fahrt weiter.
3. **App-Wechsel warnt.**
   - Während der Fahrt in eine andere App wechseln.
   - Erwartet: Nach etwa 1 Sekunde kommt die Mitteilung „Zurück zur Fahrt!“, und die Dynamic Island wird rot mit einem Countdown.
   - Innerhalb von 30 Sekunden zurückkehren: Die Fahrt läuft weiter.
4. **App-Wechsel bricht ab.**
   - Wie Test 3, aber länger als 30 Sekunden wegbleiben.
   - Erwartet: Mitteilung „Fahrt abgebrochen“. Beim Öffnen zeigt die App „Fahrt abgebrochen“, und du bleibst am Startort.
5. **Ankunft bei gesperrtem iPhone** (Debug-IPA, Zahnrad → „Zeitraffer 60×“ an).
   - Eine kurze Route wählen, z. B. 20–30 Minuten Fahrzeit, das sind dann 20–30 Sekunden.
   - Losfahren und sofort sperren.
   - Erwartet: Zur Ankunftszeit kommt die Mitteilung „Angekommen in …“, und die Live Activity zeigt „Angekommen in …“.
   - Beim Öffnen erscheint die Bilanz, und das Ziel ist dein neuer Standort.
6. **Neustart der App.**
   - Während einer Fahrt die App über die App-Übersicht beenden und innerhalb von 30 Sekunden wieder öffnen.
   - Erwartet: Die Fahrt läuft weiter, die Position stimmt.
   - Wartest du länger als 30 Sekunden, gilt sie als abgebrochen.
7. **Karte und Statistik.** Nach ein paar Fahrten sind alle Routen auf der Karte zu sehen, und die Zahlen in der Statistik stimmen.

Zur Zuverlässigkeit von Test 2 und 3:
- **Mit Gerätecode** bestätigt iOS das Sperren etwa 10 Sekunden später sicher.
- **Ohne Gerätecode** entscheidet nur eine Zeit-Heuristik.
- **Grenzfälle** sind z. B. „erst sperren, dann vom Sperrbildschirm direkt in die Kamera“. Sie sind in der README unter „Sperren oder App-Wechsel“ beschrieben.
