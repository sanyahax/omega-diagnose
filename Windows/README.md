# Omega Diagnose für Windows

Das Windows-Programm, geschrieben in Rust. Es spricht dasselbe Protokoll wie die
Apple-Fassungen: `kw71` ist der Kern aus `Sources/KW71`, Zeile für Zeile nach Rust
übertragen, `app` das Fenster (egui).

![Omega Diagnose unter Windows](../docs/windows.png)

## Was es kann

- Messwerte mit Sollwerten, Lernwerte, Fehlerspeicher lesen und (nach Rückfrage) löschen, Protokoll
- OP-COM-Adapter und einfaches KKL-Kabel am COM-Anschluss, dazu eine Simulation ohne Auto
- Deutsch, Englisch, Russisch – nach der Sprache von Windows

## Stand

Geprüft: 16 Tests des Kerns (dieselben Fälle wie in Swift) und das Fenster mit der
Simulation. **Noch nicht geprüft: der Lauf unter Windows selbst und die Verbindung
über einen echten COM-Anschluss zum Auto.**

## Bauen

Unter Windows mit [Rust](https://rustup.rs):

```
cd Windows
cargo build --release
```

Das Programm liegt danach in `target\release\omega-diagnose.exe`.

Auf einem Mac oder unter Linux für Windows bauen (braucht MinGW-w64):

```
rustup target add x86_64-pc-windows-gnu
cargo build --release --target x86_64-pc-windows-gnu
```

Tests: `cargo test`. Zum Ausprobieren ohne Auto: `cargo run -- --demo`.

## Adapter

Der OP-COM-Adapter und die üblichen KKL-Kabel melden sich über einen FTDI-Baustein
als COM-Anschluss. Fehlt der Anschluss in der Liste, fehlt meist der
FTDI-Treiber (VCP) von Windows.

## Schrift

Titel und Zahlen nutzen die erste `.otf`- oder `.ttf`-Datei aus einem Ordner
`fonts` neben der `.exe` (gedacht: Eurostile Bold Extended). Die Schrift ist
lizenzpflichtig und liegt nicht bei; ohne sie nimmt das Programm seine eingebaute.
