<p align="center">
  <a href="README.md">Deutsch</a> · <a href="README.en.md">English</a> · <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <img src="docs/icon.png" width="128" alt="Omega Diagnose">
</p>

<h1 align="center">Omega Diagnose</h1>

<h3 align="center">Diagnose für ältere Opel mit Bosch Motronic 1.5</h3>

<p align="center"><b>Selbst geschrieben. Mac, iPad, iPhone und CarPlay – dazu Windows und Android.</b></p>

<p align="center">
  Steuergerät auslesen über die KW71-Diagnoseleitung: Messwerte live, Fehlerspeicher, Lernwerte –<br>
  mit einem OP-COM-Adapter oder einem einfachen KKL-Kabel.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Lizenz-Alle%20Rechte%20vorbehalten-blue" alt="Lizenz: Alle Rechte vorbehalten">
  <img src="https://img.shields.io/badge/Plattform-macOS%20%C2%B7%20iPadOS%20%C2%B7%20iOS-lightgrey" alt="Plattform: macOS, iPadOS, iOS">
  <img src="https://img.shields.io/badge/Status-Experimentell-orange" alt="Status: Experimentell">
  <img src="https://img.shields.io/github/stars/sanyahax/omega-diagnose?style=flat&label=stars" alt="Sterne">
  <a href="https://ko-fi.com/ajkdev"><img src="https://img.shields.io/badge/Ko--fi-Unterstützen-ff5e5b?logo=kofi&logoColor=white" alt="Ko-fi"></a>
</p>

<p align="center">
  <a href="#kompatibilität">Läuft es an meinem Auto?</a> ·
  <a href="#was-es-kann">Funktionen</a> ·
  <a href="#bauen">Bauen</a> ·
  <a href="https://github.com/sanyahax/omega-diagnose/issues">Problem melden</a> ·
  <a href="https://ko-fi.com/ajkdev">☕ Unterstützen</a>
</p>

> [!WARNING]
> **Getestet nur am Opel Omega A 2.0i** (C20NE, Bosch Motronic 1.5, Steuergerät 0 261 200 368).
> Andere Modelle und Steuergeräte sind offen: Sie können funktionieren, sind aber nicht geprüft.
> Bei ihnen können Messwerte und Lernwerte falsch sein. Rückmeldungen sind willkommen.
>
> **KKL-Kabel bestätigt:** Ein Nutzer hat mit der Android-App und einem einfachen KKL-Kabel an einem Vectra
> verbunden und Messwerte gelesen. Ob dort jeder Wert stimmt, ist nicht nachgeprüft.

## Vorschau

<p align="center">
  <img src="docs/ipad.png" width="420" alt="iPad-App mit Messwerten aus der eingebauten Simulation">
</p>

<p align="center"><sub>iPad-App im Simulator, Werte aus der eingebauten Simulation.</sub></p>

<p align="center">
  <img src="docs/windows.png" width="560" alt="Windows-Programm mit Messwerten aus der Simulation">
</p>

<p align="center"><sub>Windows-Programm, auf dem Mac gestartet, Werte aus der Simulation.</sub></p>

<p align="center">
  <img src="docs/android.png" width="250" alt="Android-App: Messwerte">
  &nbsp;
  <img src="docs/android-fehlerspeicher.png" width="250" alt="Android-App: Fehlerspeicher">
</p>

<p align="center"><sub>Android-App im Emulator: Messwerte und Fehlerspeicher der Simulation.</sub></p>

## Kompatibilität

| Fahrzeug | Motor | Steuerung | Stand |
|---|---|---|---|
| Omega A 2.0i | C20NE | Motronic 1.5 | **getestet** (0 261 200 368, Software 1 267 357 044) |
| Vectra A 2.0i | C20NE | Motronic 1.5 | sollte laufen, ungeprüft |
| Calibra 2.0i | C20NE | Motronic 1.5 | sollte laufen, ungeprüft |
| Kadett E 2.0i | C20NE | Motronic 1.5 | sollte laufen, ungeprüft |
| Astra F 2.0i | C20NE | Motronic 1.5.2 | sollte laufen, ungeprüft |
| Frontera A 2.0i / 2.4i | C20NE / C24NE | Motronic 1.5 | sollte laufen, ungeprüft |
| Omega A 2.4i / 2.6i / 3.0i | C24NE / C26NE / C30NE | Motronic 1.5 | sollte laufen, ungeprüft |
| Omega A 3.0 24V, Senator B | C26NE / C30NE / C30SE | Motronic 1.5 | sollte laufen, ungeprüft |

Die Zuordnung der ungeprüften Zeilen stammt aus der Literatur, nicht aus eigenen Messungen.
Entsprechendes gilt für die baugleichen Vauxhall (Cavalier, Carlton, Astra).

Was „ungeprüft“ heißt:

- **Verbindung, Kennung, Fehlerspeicher lesen und löschen** laufen über das KW71-Protokoll selbst
  und sind bei allen Motronic 1.5 gleich.
- **Messwerte und Lernwerte** werden aus festen Speicheradressen gelesen. Die sind nur für den
  Softwarestand des getesteten Omega bestätigt. Bei einem anderen Stand können sie verschoben sein;
  dann stehen plausibel aussehende, aber falsche Zahlen da.
- **Sollwerte** in der Anzeige gelten für den C20NE, nicht für die Sechszylinder.

Das Steuergerät meldet nur Teilenummern, nie das Modell. Ein Gerät, das die App nicht kennt,
erscheint deshalb als „OPEL MOTRONIC“ mit dem Hinweis, dass die Messwerte nicht geprüft sind.
Wer ein solches Fahrzeug ausliest, kann die gemeldete Kennung als Issue einreichen.

## Was es kann

- Steuergerät erkennen und Kennung anzeigen
- Messwerte live lesen (Drehzahl, Temperaturen, Lambdasonde, Zündwinkel, Einspritzzeit …) mit Sollwerten für den C20NE
- Fehlerspeicher lesen und löschen
- Lernwerte als Rohbytes lesen
- Protokoll der Kommunikation mitschreiben
- Simulation ohne Auto
- Oberfläche auf Deutsch, Englisch und Russisch (folgt der Systemsprache; die Kommandozeile spricht nur Deutsch)

## Bestandteile

| Teil | Ordner | Stand |
|---|---|---|
| Bibliothek `KW71` (Protokoll, Motronic 1.5, OP-COM-Adapter) | `Sources/KW71` | am Auto getestet |
| Mac-Programm „Omega Diagnose“ | `Sources/OmegaDiagApp` | am Auto getestet |
| Kommandozeile `omegadiag` | `Sources/omegadiag` | am Auto getestet |
| iPad-App mit USB-Treiber für den OP-COM-Adapter | `iPad/` | nur im Simulator geprüft |
| iPhone-App „Omega Anzeige“ mit CarPlay-Liste | `iPad/Phone` | läuft auf dem iPhone, Bluetooth-Strecke und CarPlay nicht geprüft |
| Windows-Programm (Rust) | `Windows/` | Tests und Simulation geprüft; unter Windows und am Auto noch nicht |
| Android-App (Kotlin) für OP-COM-Adapter oder KKL-Kabel am USB-Anschluss, mit Android-Auto-Liste und Bluetooth-Empfang | `Android/` | mit KKL-Kabel von einem Nutzer am Auto bestätigt (Verbindung, Messwerte); mit OP-COM-Adapter und an einem Radio noch nicht |

## Voraussetzungen

- Mac mit macOS 13 oder neuer und Xcode
- OP-COM-Adapter (USB, FT232) oder ein einfaches KKL-Kabel

## Bauen

Mac-Programm:

```sh
./make-app.sh
```

Kommandozeile:

```sh
swift build
.build/debug/omegadiag ports
.build/debug/omegadiag values --port /dev/cu.usbserial-…
.build/debug/omegadiag values --simulate
```

Mithören: `omegadiag --port /dev/cu.usbserial-… sniff --out mitschnitt.txt` zeichnet mit einem zweiten
KKL-Kabel auf, was ein anderes Diagnosegerät auf der K-Leitung mit dem Steuergerät spricht, zerlegt in
KW71-Blöcke. Es wird nichts gesendet. `omegadiag --simulate sniff` zeigt die Ausgabe ohne Auto.
Am Auto ist das Mithören noch nicht erprobt.

Lernwerte vergleichen: In der Mac- und iPad-App speichert „Stand merken“ die Lernwert-Zellen mit Uhrzeit,
Notiz und Messwerten. Beim nächsten Lesen sind geänderte Zellen orange markiert; „Alle kopieren“ gibt
alle Stände als Text aus. Am Steuergerät ändert das nichts.

Gemisch: Unter der Lambdasonde steht „fett“ oder „mager“ mit dem Anteil der letzten 15 Messungen. Bleibt
die Spannung am Ruhewert, heißt es „Sonde nicht aktiv“. Die Schwelle (etwa 450 mV) stammt aus Messungen an
einem Omega A; bei Autos ohne Kat hängt an dem Eingang ein CO-Poti, dort sagt die Zeile nichts aus.

Nur in der Mac-App: „Aufzeichnung starten“ auf der Seite „Lernwerte“ schreibt die Zellen Runde für Runde
zusammen mit Drehzahl, Drosselklappe und Sonde mit, auf Wunsch mit Marken („Licht an“), und gibt das als
Tabelle aus. Einige Zellen tragen daraus abgeleitete Namen (Lambda-Integrator, Leerlaufregelung,
Schubabschaltung). Diese Zuordnungen sind an einem einzigen Auto gemessen und nicht gesichert. Das
Protokoll liegt mit Uhrzeiten unter `~/Library/Logs/Omega Diagnose`.

Tests:

```sh
swift test
```

iPad und iPhone: siehe [iPad/README.md](iPad/README.md).

Windows und Android gibt es fertig gebaut unter [Releases](https://github.com/sanyahax/omega-diagnose/releases) (`.exe` und `.apk`, Vorabversion).

Windows: siehe [Windows/README.md](Windows/README.md).

Android: siehe [Android/README.md](Android/README.md).

## Schrift

Titel und Zahlen benutzen die erste Schriftdatei im Ordner `iPad/Shared/Fonts`. Gedacht ist Eurostile Bold Extended;
die Datei liegt aus Lizenzgründen nicht bei. Ohne sie nehmen die Programme die Systemschrift.

## Lizenz

Alle Rechte vorbehalten. Ansehen und privater Gebrauch am eigenen Fahrzeug sind erlaubt; Weitergabe, eigene Apps auf dieser Grundlage und kommerzielle Nutzung nur mit Zustimmung. Einzelheiten in [LICENSE](LICENSE).

## Hinweise

- Benutzung auf eigene Gefahr. Das Programm liest überwiegend; „Fehlerspeicher löschen“ schreibt ins Steuergerät und fragt vorher nach.
- Die Zuordnung der Fehlercodes und einige Umrechnungen sind noch nicht vollständig am Fahrzeug bestätigt.
- Kein Bezug zu Opel, Bosch oder dem Hersteller des OP-COM-Adapters. Der Code ist selbst geschrieben.
