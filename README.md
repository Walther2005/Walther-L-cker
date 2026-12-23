# Pixelwisch

Screenshots auf dem Mac aufnehmen und mit der Maus über alles wischen, was niemand sehen soll.

## Was die App kann

- **Screenshot per Tastenkürzel `⌃⌥⌘P`**, und zwar systemweit. Alternativ über das Raster-Symbol in der Menüleiste oder per Klick aufs Dock-Symbol. Bereich, Fenster, ganzer Bildschirm oder mit 5 Sekunden Verzögerung.
- **Wischen zum Verpixeln.** Ein runder Pinsel zeigt, was erfasst wird, und die Vorschau läuft live mit.
- **Drei Effekte:** Verpixeln, Unscharf, Schwärzen. Stärke und Pinselgröße lassen sich einstellen.
- **Rechteck-Werkzeug** für saubere Kästen. `⇧` gedrückt halten wechselt beim Wischen kurz dorthin.
- **Automatisch** (läuft komplett lokal über Apples Vision):
  - Gesichter finden und unkenntlich machen
  - sensible Daten finden: E-Mail-Adressen, Telefonnummern, IBANs, Kreditkartennummern, IP-Adressen, URLs, lange Tokens und API-Schlüssel
  - allen Text unkenntlich machen
- **`⌥` gedrückt halten** zeigt kurz das Original zum Vergleich.
- **Unbegrenztes Widerrufen** mit `⌘Z` und `⇧⌘Z`.
- **Ausgabe:** `⌘C` kopiert, `⌘S` sichert als PNG oder JPEG, `⌘↩` kopiert und schließt. Mit gedrückter `⌘`-Taste lässt sich das Bild direkt aus dem Fenster nach Mail, Finder oder Slack ziehen.
- Bilder aus dem Finder lassen sich aufs Editor-Fenster ziehen. `⌘V` öffnet ein Bild aus der Zwischenablage. Fotos werden dabei richtig gedreht.

## Bilder verkleinern

Bilder (JPEG, PNG, HEIC, PSD, TIFF …) aufs **Dock-Symbol** ziehen, eine Einstellung wählen und `⏎` drücken. Das Fenster öffnet sich auch mit `⌘R`.

| Einstellung | Ergebnis |
|---|---|
| Für Claude | volle Schärfe, die Claude nutzen kann: bis 2576 px, ≈ 3,7 MP, unter 5 MB. Screenshots werden PNG, Fotos JPEG |
| Für Claude – sparsam | bis 1568 px, ≈ 1,2 MP, spart Tokens |
| Für Mail | 1600 px, JPEG, höchstens 1 MB |
| Für Web | 1920 px, JPEG, höchstens 600 KB |
| Für Webdesign (Retina) | 2560 px, JPEG in hoher Qualität |
| Für Social Media | 1080 px breit, JPEG |
| Vorschaubild | 400 px, JPEG |
| Nur als PNG / JPEG / HEIC | Originalgröße, nur das Format wird umgewandelt |
| Eigene Einstellung | Kantenlänge, Format (JPEG, PNG, HEIC, TIFF, WebP je nach macOS) und Qualität frei wählbar |

- **Mehrere Einstellungen gleichzeitig:** Kacheln anklicken, etwa *Für Claude* und *Für Mail*. Gewählte Kacheln sind orange markiert. Pro Bild entsteht dann je eine Datei.
- Die Originale erscheinen als Vorschau mit Pixelmaß, Format und Dateigröße.
- **Sichern** standardmäßig auf dem *Schreibtisch*, wahlweise neben dem Original, in *Downloads* oder in einem beliebigen Ordner (*Anderer Ordner …*). Auf Wunsch landen die Dateien dort im neuen Unterordner *Verkleinert*.
- **Schnellweg:** Bilder aufs Raster-Symbol in der Menüleiste ziehen. Dann wird sofort mit der zuletzt gewählten Einstellung verkleinert.
- **Im Finder:** Rechtsklick → Dienste → *Mit Pixelwisch verkleinern*.
- Die neuen Dateien heißen etwa `Foto (Mail).jpg`, das Original bleibt unverändert. Auf Wunsch kommt das Ergebnis gleich in die Zwischenablage, sodass es mit `⌘V` direkt in Claude oder Mail eingefügt werden kann.
- Wird die Größengrenze überschritten, senkt Pixelwisch zuerst die JPEG-Qualität und verkleinert dann schrittweise weiter.
- Metadaten wie GPS-Ort und Kameradaten werden entfernt, die Farben auf sRGB umgestellt.
- Im Verpixel-Editor gibt es dieselben Einstellungen über den Knopf mit den zwei Pfeilen: *Verkleinert kopieren* oder *Verkleinert sichern*.

### Tasten im Editor

| Taste | Wirkung |
|---|---|
| `B` / `R` | Pinsel / Rechteck |
| `1` `2` `3` | Verpixeln / Unscharf / Schwärzen |
| `+` / `−` | Pinsel größer / kleiner |
| `⌥` halten | Original zeigen |
| `⇧⌘F` / `⇧⌘D` / `⇧⌘T` | Gesichter / sensible Daten / allen Text automatisch |

## Installieren (ohne Xcode)

**Download-Seite:** https://github.com/Walther2005/Walther-L-cker/releases/latest
Direkter Download der neuesten Version: https://github.com/Walther2005/Walther-L-cker/releases/latest/download/Pixelwisch.zip
Eine Anmeldung bei GitHub ist dafür nicht nötig. In der App führt *Pixelwisch → Neueste Version herunterladen …* ebenfalls dorthin.

1. `Pixelwisch.zip` herunterladen, entpacken und `Pixelwisch.app` in den Ordner *Programme* ziehen. Eine ältere Version dabei ersetzen.
2. Die App ist nicht von Apple beglaubigt. Deshalb einmal im Terminal eingeben:
   `xattr -dr com.apple.quarantine /Applications/Pixelwisch.app`
   Alternativ: Doppelklick, die Warnung mit „Fertig“ schließen, dann **Systemeinstellungen → Datenschutz & Sicherheit → „Trotzdem öffnen“**.
3. Beim ersten Screenshot fragt macOS nach der Erlaubnis für **Bildschirmaufnahme**. Erlauben und Pixelwisch neu starten.

Neue Version veröffentlichen: In `Resources/Info.plist` die Versionsnummer (`CFBundleShortVersionString`) erhöhen und pushen. Daraus entsteht automatisch ein neues Release.

## Selbst bauen

Dazu braucht es Xcode oder die Command Line Tools (`xcode-select --install`):

```bash
./build-app.sh            # → build/Pixelwisch.app
```

## Sicherheitshinweis

Gespeichert und kopiert wird immer ein neues, flaches Bild. Der Originalinhalt unter verpixelten Stellen ist darin nicht mehr enthalten. Trotzdem gilt: Bei sehr kurzem Text, etwa Passwörtern oder PINs, kann Verpixeln oder Weichzeichnen mit Rechenaufwand teilweise erraten werden. Für wirklich Geheimes deshalb **Schwärzen (3)** nehmen.
