package de.omegadiag.kw71

// Texts that only the Android app shows. They are not part of the Swift table.
internal val androidTable: Map<String, Pair<String, String>> = mapOf(
    "Adapter per USB-OTG-Kabel am Gerät und am Auto anstecken, Zündung an, dann „Verbinden“." to
        Pair("Plug the adapter into the device with a USB OTG cable and into the car, ignition on, then “Connect”.",
             "Подключите адаптер к устройству кабелем USB-OTG и к автомобилю, включите зажигание, затем «Подключить»."),
    "Kein OP-COM-Adapter gefunden. Steckt er per USB-OTG-Kabel am Gerät?" to
        Pair("No OP-COM adapter found. Is it plugged into the device with a USB OTG cable?",
             "Адаптер OP-COM не найден. Подключён ли он к устройству кабелем USB-OTG?"),
    "Kein KKL-Kabel gefunden. Steckt es per USB-OTG-Kabel am Gerät?" to
        Pair("No KKL cable found. Is it plugged into the device with a USB OTG cable?",
             "Кабель KKL не найден. Подключён ли он к устройству кабелем USB-OTG?"),
    "KKL-Kabel (USB)" to
        Pair("KKL cable (USB)", "Кабель KKL (USB)"),
    "Dieser USB-Adapter wird nicht unterstützt (%@)." to
        Pair("This USB adapter is not supported (%@).", "Этот USB-адаптер не поддерживается (%@)."),
    "Der Zugriff auf den USB-Adapter wurde nicht erlaubt." to
        Pair("Access to the USB adapter was not allowed.",
             "Доступ к USB-адаптеру не был разрешён."),
    "Warte auf die Erlaubnis für den USB-Adapter …" to
        Pair("Waiting for permission to use the USB adapter …",
             "Ожидание разрешения на доступ к USB-адаптеру …"),
    "Adapter öffnen" to
        Pair("Opening the adapter", "Открытие адаптера"),
    "Hier liegen die Lernwerte des Steuergeräts, als Zahlen von 0 bis 255 („Schritte“). Welche Zelle welcher Wert ist, ist noch nicht zugeordnet. Lesen ändert nichts am Steuergerät." to
        Pair("These are the control unit's learned values, as numbers from 0 to 255 (“steps”). Which cell holds which value is not known yet. Reading changes nothing in the control unit.",
             "Здесь хранятся адаптации блока управления в виде чисел от 0 до 255 («шаги»). Какая ячейка какому значению соответствует, пока не установлено. Чтение ничего не меняет в блоке управления."),
    "Sollwerte laut Prüfanleitung (Motor warm, Leerlauf): Leerlaufregler Abweichung 82–153, Integrator 96–160, Kennfeldkorrektur 75–175 · Lambda-Integrator 108–148, Leerlauf-Kennfeld 68–188, Teillast-Kennfeld 112–144. Die Mitte ist 128." to
        Pair("Nominal values from the test instructions (engine warm, idling): idle control deviation 82–153, integrator 96–160, map correction 75–175 · lambda integrator 108–148, idle map 68–188, part-load map 112–144. The centre is 128.",
             "Номинальные значения по инструкции проверки (двигатель прогрет, холостой ход): регулятор холостого хода — отклонение 82–153, интегратор 96–160, коррекция по карте 75–175 · лямбда-интегратор 108–148, карта холостого хода 68–188, карта частичной нагрузки 112–144. Середина — 128."),
    // Bluetooth reception and the Android Auto screen.
    "Bluetooth" to Pair("Bluetooth", "Bluetooth"),
    "Suche das Gerät am Diagnosestecker …" to
        Pair("Searching for the device at the diagnostic connector …", "Поиск устройства у диагностического разъёма …"),
    "Das Gerät am Diagnosestecker sendet keine Werte" to
        Pair("The device at the diagnostic connector is not sending values", "Устройство у диагностического разъёма не передаёт значения"),
    "Das Gerät am Diagnosestecker ist nicht mit dem Auto verbunden" to
        Pair("The device at the diagnostic connector is not connected to the car", "Устройство у диагностического разъёма не подключено к автомобилю"),
    "Keine Verbindung zum Steuergerät" to
        Pair("No connection to the control unit", "Нет связи с блоком управления"),
    "Die Werte kommen vom Gerät am Diagnosestecker." to
        Pair("The values come from the device at the diagnostic connector.", "Значения приходят с устройства у диагностического разъёма."),
    "Omega Diagnose auf dem Telefon öffnen und „Bluetooth“ oder den Adapter wählen." to
        Pair("Open Omega Diagnose on the phone and choose “Bluetooth” or the adapter.", "Откройте Omega Diagnose на телефоне и выберите «Bluetooth» или адаптер."),
    "%@ – außerhalb Soll" to
        Pair("%@ – out of range", "%@ – вне нормы"),
    "Bluetooth ist ausgeschaltet" to
        Pair("Bluetooth is turned off", "Bluetooth выключен"),
    "Bluetooth ist für diese App nicht erlaubt" to
        Pair("Bluetooth is not allowed for this app", "Bluetooth для этого приложения не разрешён"),
    "Bluetooth fehlt auf diesem Gerät" to
        Pair("This device has no Bluetooth", "На этом устройстве нет Bluetooth"),
    "Ein zweites Gerät mit Omega Diagnose (zum Beispiel das iPad) hängt am Diagnosestecker und sendet die Messwerte. „Verbinden“ sucht es." to
        Pair("A second device running Omega Diagnose (the iPad, for example) sits at the diagnostic connector and sends the live values. “Connect” looks for it.",
             "Второе устройство с Omega Diagnose (например, iPad) подключено к диагностическому разъёму и передаёт параметры. «Подключить» начинает поиск."),
    "Nur am Gerät, das am Diagnosestecker hängt." to
        Pair("Only on the device at the diagnostic connector.", "Только на устройстве у диагностического разъёма."),
)
