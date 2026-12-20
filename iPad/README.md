# Omega Diagnose für iPad

- `Sources/` – die App (SwiftUI). Protokoll und Auswertung kommen aus dem Paket `KW71` eine Ebene höher.
- `Driver/` – USB-Treiber für den OP-COM-Adapter (FT232R, USB-Kennung 0403:6001).
- `project.yml` – Beschreibung des Xcode-Projekts. Nach Änderungen daran: `xcodegen generate`.

## Auf ein iPad bringen

1. `xcodegen generate` in diesem Ordner ausführen (oder `OMEGA_TEAM=<Team-ID> xcodegen generate`, dann ist das Team schon eingetragen), dann `OmegaDiagPad.xcodeproj` in Xcode öffnen.
2. Bei beiden Targets (`OmegaDiagPad`, `OpcomDriver`) unter „Signing & Capabilities“ das eigene Team wählen.
3. iPad anschließen, als Ziel wählen, starten.
4. Auf dem iPad: Einstellungen › Apps › Omega Diagnose › Treiber einschalten.

Der Treiber läuft nur auf iPads mit M-Chip. Im Simulator gibt es ihn nicht, dort funktioniert nur „Simulation“.
Bauen für den Simulator von der Kommandozeile: `xcodebuild … CODE_SIGNING_ALLOWED=NO build`.

## Werte auf CarPlay (iPad als Zwischenstation)

- `Shared/Relay.swift` – Datenformat der Bluetooth-Strecke iPad → iPhone.
- `Sources/RelayBroadcaster.swift` – das iPad sendet Status und Messwerte, solange die App im Vordergrund ist.
- `Phone/` – die iPhone-App „Omega Anzeige“ (Target `OmegaDiagPhone`): empfängt die Werte und zeigt sie auf dem iPhone und als Liste in CarPlay.

Einrichten:

1. Beim Target `OmegaDiagPhone` das Team wählen. In `project.yml` steht als CarPlay-Berechtigung
   `com.apple.developer.carplay-driving-task`. Das ist eine Annahme; der Schlüssel muss zu der Kategorie passen, die Apple freigegeben hat.
2. „Omega Anzeige“ aufs iPhone bringen, einmal öffnen und Bluetooth erlauben.
3. Im Auto: iPad-App öffnen, verbinden, offen lassen. Das iPhone findet das iPad von selbst.

Zum Ansehen ohne iPad: die iPhone-App mit dem Startargument `-demo` starten, dann zeigt sie Beispielwerte.
Im Simulator gibt es kein Bluetooth; die Funkstrecke lässt sich nur mit echten Geräten prüfen.
