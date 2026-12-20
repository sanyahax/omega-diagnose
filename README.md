# Omega Diagnose

Eigenes Diagnoseprogramm für ältere Opel mit Bosch Motronic über die KW71-Diagnoseleitung.

**Getestet am Opel Omega A 2.0i (C20NE, Bosch Motronic 1.5, Steuergerät 0 261 200 368).
Andere Modelle und Steuergeräte sind offen:** Sie können funktionieren, sind aber nicht geprüft.
Rückmeldungen dazu sind willkommen.

## Was es kann

- Steuergerät erkennen und Kennung anzeigen
- Messwerte live lesen (Drehzahl, Temperaturen, Lambdasonde, Zündwinkel, Einspritzzeit …) mit Sollwerten für den C20NE
- Fehlerspeicher lesen und löschen
- Lernwerte als Rohbytes lesen
- Protokoll der Kommunikation mitschreiben
- Simulation ohne Auto

## Bestandteile

| Teil | Ordner | Stand |
|---|---|---|
| Bibliothek `KW71` (Protokoll, Motronic 1.5, OP-COM-Adapter) | `Sources/KW71` | am Auto getestet |
| Mac-Programm „Omega Diagnose“ | `Sources/OmegaDiagApp` | am Auto getestet |
| Kommandozeile `omegadiag` | `Sources/omegadiag` | am Auto getestet |
| iPad-App mit USB-Treiber für den OP-COM-Adapter | `iPad/` | nur im Simulator geprüft |
| iPhone-App „Omega Anzeige“ mit CarPlay-Liste | `iPad/Phone` | läuft auf dem iPhone, Bluetooth-Strecke und CarPlay nicht geprüft |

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

Tests:

```sh
swift test
```

iPad und iPhone: siehe [iPad/README.md](iPad/README.md).

## Schrift

Titel und Zahlen benutzen die erste Schriftdatei im Ordner `iPad/Shared/Fonts`. Gedacht ist Eurostile Bold Extended;
die Datei liegt aus Lizenzgründen nicht bei. Ohne sie nehmen die Programme die Systemschrift.

## Lizenz

Alle Rechte vorbehalten. Ansehen und privater Gebrauch am eigenen Fahrzeug sind erlaubt; Weitergabe, eigene Apps auf dieser Grundlage und kommerzielle Nutzung nur mit Zustimmung. Einzelheiten in [LICENSE](LICENSE).

## Hinweise

- Benutzung auf eigene Gefahr. Das Programm liest überwiegend; „Fehlerspeicher löschen“ schreibt ins Steuergerät und fragt vorher nach.
- Die Zuordnung der Fehlercodes und einige Umrechnungen sind noch nicht vollständig am Fahrzeug bestätigt.
- Kein Bezug zu Opel, Bosch oder dem Hersteller des OP-COM-Adapters. Der Code ist selbst geschrieben.
