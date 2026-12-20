# Omega Diagnose

Eigenes Diagnoseprogramm für ältere Opel mit Bosch Motronic über die KW71-Diagnoseleitung.

**Getestet am Opel Omega A 2.0i (C20NE, Bosch Motronic 1.5, Steuergerät 0 261 200 368).
Andere Modelle und Steuergeräte sind offen:** Sie können funktionieren, sind aber nicht geprüft.
Rückmeldungen dazu sind willkommen.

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
