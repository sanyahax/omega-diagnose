# Omega Diagnose für Android

Die Android-Fassung von Omega Diagnose: liest Messwerte, Lernwerte und den Fehlerspeicher
einer Bosch Motronic 1.5 (Opel C20NE, Protokoll KW71) über einen OP-COM-Adapter am USB-Anschluss
des Telefons oder Tablets. Ohne Auto lässt sich alles mit der eingebauten Simulation ansehen.

Oberfläche und Verhalten entsprechen der iPad-App: Seiten „Messwerte“, „Lernwerte“,
„Fehlerspeicher“ und „Protokoll“, Auswahl Simulation / OP-COM (USB) / KKL-Kabel (USB), dunkle Darstellung,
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

## Bluetooth-Empfang und Android Auto

Die App zeigt die Messwerte auch auf dem Bildschirm des Autoradios (Android Auto): eine Liste,
eine Zeile je Wert, wie die CarPlay-Liste der iPhone-App. Nimmt das Radio weniger Zeilen an,
als es Werte gibt, stehen die übrigen als zweite Zeile dabei.

Woher die Werte kommen:

- **Adapter am Telefon:** geht nur mit drahtlosem Android Auto, weil das Kabel zum Radio sonst
  den USB-Anschluss belegt.
- **Bluetooth:** Ein zweites Gerät mit Omega Diagnose hängt am Diagnosestecker und sendet;
  das Telefon am Radio empfängt (Quelle „Bluetooth“, dann „Verbinden“). Senden kann bisher
  nur die iPad-App; sie muss dabei im Vordergrund bleiben. Fehlerspeicher und Lernwerte gibt es
  nur am sendenden Gerät.

![Empfang über Bluetooth, hier mit Vorführdaten](../docs/android-bluetooth.png)

Android Auto zeigt Apps, die nicht aus dem Play Store stammen, erst nach einer Freigabe:
in den Einstellungen von Android Auto mehrmals auf „Version“ tippen, dann im Menü
„Entwicklereinstellungen“ den Punkt „Unbekannte Quellen“ einschalten. Die App meldet sich
dort in der Kategorie für vernetzte Geräte an; über den Play Store ließe Google eine
Diagnose-App für Android Auto nicht zu.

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
- Das Bluetooth-Format (Tests in `core`): Zerlegen und Zusammensetzen, ein Datensatz in der
  Schreibweise des iPads, kaputte Eingaben.
- Der Bluetooth-Empfang im Emulator mit Vorführdaten
  (`adb shell am start -n de.omegadiag.android/.MainActivity --ez relayDemo true`).
- Die Android-Auto-Liste als Test ohne Auto (`./gradlew :app:testDebugUnitTest`): Sie wird so
  aufgebaut, wie das Radio sie abfragt, und die Bibliothek prüft dabei ihre Grenzen.

## Was nicht geprüft ist

- **Ein KKL-Kabel am Auto.** Die Verbindungsart „KKL-Kabel (USB)“ weckt das Steuergerät selbst
  (5 Baud über die Break-Leitung) und spricht KW71 direkt. Unterstützt werden Kabel mit FT232,
  CH340/CH341, CP2102 und PL2303. Das läuft bisher nur gegen die Simulation; an einem echten
  Steuergerät hat es noch niemand bestätigt.
- **Der echte OP-COM-Adapter an einem Android-Gerät.** Der USB-Teil (`UsbSerialLink.kt`,
  Erlaubnis-Abfrage) ist geschrieben, aber noch nie mit einem Adapter gelaufen. Die
  OP-COM-Sitzung selbst ist dieselbe wie am Mac und iPad und dort am Auto erprobt.
- **Android Auto an einem Radio** und auch im Prüfprogramm von Google (Desktop Head Unit):
  Die Liste ist nur im Test gebaut, noch nie auf einem Autobildschirm angezeigt worden.
- **Bluetooth mit einem echten Sender.** Der Emulator hat kein Bluetooth; der Empfang vom iPad
  ist ungetestet.
- Ein Tablet. Die Darstellung mit Seitenleiste wurde nur am quer gehaltenen Telefon angesehen.
- Der Test mit einer aufgezeichneten OP-COM-Sitzung läuft nur, wenn eine Aufzeichnung
  angegeben wird (`OPCOM_CAPTURE=<Datei> ./gradlew :core:test`); sie liegt nicht im Repository.
