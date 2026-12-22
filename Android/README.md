# Omega Diagnose für Android

Die Android-Fassung von Omega Diagnose: liest Messwerte, Lernwerte und den Fehlerspeicher
einer Bosch Motronic 1.5 (Opel C20NE, Protokoll KW71) über einen OP-COM-Adapter am USB-Anschluss
des Telefons oder Tablets. Ohne Auto lässt sich alles mit der eingebauten Simulation ansehen.

Oberfläche und Verhalten entsprechen der iPad-App: Seiten „Messwerte“, „Lernwerte“,
„Fehlerspeicher“ und „Protokoll“, Auswahl Simulation / OP-COM (USB), dunkle Darstellung,
Deutsch, Englisch und Russisch nach der Sprache des Geräts.

![Messwerte in der Simulation](../docs/android.png)

## Aufbau

- `core/` – das Protokoll, reines Kotlin ohne Android. Eine Übertragung von `Sources/KW71`
  aus dem Swift-Paket: KW71-Sitzung (KKL), OP-COM-Sitzung, Motronic 1.5 (Messwerte, Umrechnung,
  Sollwerte, Fehlertexte, Lernwerte), beide Simulationen, Fahrzeugerkennung und die Texte
  (`L10nTable.kt` ist die Tabelle aus `L10n.swift`, `L10nAndroid.kt` enthält die wenigen
  Texte, die nur diese App braucht).
- `app/` – die App (Jetpack Compose). `UsbSerialLink.kt` spricht den FT232 im Adapter
  (USB-Kennung 0403:6001) über die Bibliothek usb-serial-for-android an.

Die App schreibt nichts ins Steuergerät, außer beim Löschen des Fehlerspeichers, und das erst
nach einer Rückfrage.

## Voraussetzungen

- Android 8.0 oder neuer, Gerät mit USB-Host (USB-OTG)
- USB-OTG-Kabel oder -Adapter
- OP-COM-Adapter (FT232, Firmware 1.99 wurde am Mac und iPad verwendet)

Beim Anstecken des Adapters bietet Android die App an; spätestens beim „Verbinden“ fragt es
nach der Erlaubnis für das USB-Gerät.

## Bauen

Gebraucht werden ein JDK 17 oder neuer und das Android-SDK (Plattform 36). Der Pfad zum SDK
steht in `local.properties` (`sdk.dir=…`, die Datei gehört nicht ins Repository) oder in
`ANDROID_HOME`.

    ./gradlew :core:test            # Tests des Protokolls, laufen ohne Android
    ./gradlew :app:assembleDebug    # app/build/outputs/apk/debug/app-debug.apk

Oder den Ordner `Android` in Android Studio öffnen.

## Schrift

Liegt in `app/src/main/assets/fonts/` eine Schriftdatei (.otf/.ttf), wird die erste für
Titel und große Zahlen genommen, sonst die Systemschrift. Gedacht ist Eurostile Bold Extended;
die Schrift ist lizenzpflichtig und deshalb nicht im Repository (siehe `LIESMICH.txt` dort).

## Was geprüft ist

- Die Tests in `core` (aus den Swift-Tests übertragen): Verbindungsaufbau und Abfragen gegen
  beide Simulationen, Umrechnungen, Sollwert-Bewertung, Fehlerspeicher, Fahrzeugerkennung,
  Übersetzungen.
- Die App im Android-Emulator (Telefon, Android 16) mit der Simulation: Verbinden, Messwerte,
  Lernwerte, Fehlerspeicher lesen und löschen, Protokoll, Hoch- und Querformat,
  Deutsch, Englisch und Russisch.

## Was nicht geprüft ist

- **Der echte OP-COM-Adapter an einem Android-Gerät.** Der USB-Teil (`UsbSerialLink.kt`,
  Erlaubnis-Abfrage) ist geschrieben, aber noch nie mit einem Adapter gelaufen. Die
  OP-COM-Sitzung selbst ist dieselbe wie am Mac und iPad und dort am Auto erprobt.
- Ein Tablet. Die Darstellung mit Seitenleiste wurde nur am quer gehaltenen Telefon angesehen.
- Der Test mit einer aufgezeichneten OP-COM-Sitzung läuft nur, wenn eine Aufzeichnung
  angegeben wird (`OPCOM_CAPTURE=<Datei> ./gradlew :core:test`); sie liegt nicht im Repository.
