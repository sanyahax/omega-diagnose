package de.omegadiag.kw71

// Copied one to one from Sources/KW71/L10n.swift. The German text is the key,
// the pair holds English and Russian.
internal val translationTable: Map<String, Pair<String, String>> = mapOf(
    "Drehzahl" to
        Pair("Engine speed", "Обороты"),
    "Batteriespannung" to
        Pair("Battery voltage", "Напряжение АКБ"),
    "Kühlmitteltemperatur" to
        Pair("Coolant temperature", "Температура ОЖ"),
    "Ansauglufttemperatur" to
        Pair("Intake air temperature", "Температура воздуха на впуске"),
    "Drosselklappe" to
        Pair("Throttle position", "Дроссельная заслонка"),
    "Luftmengenmesser" to
        Pair("Air flow meter", "Расходомер воздуха"),
    "Lambdasonde / CO-Poti" to
        Pair("Oxygen sensor / CO pot", "Лямбда-зонд / CO-потенциометр"),
    "Oktanstecker" to
        Pair("Octane plug", "Октан-корректор"),
    "Zündwinkel" to
        Pair("Ignition advance", "Угол зажигания"),
    "Einspritzzeit" to
        Pair("Injection time", "Время впрыска"),
    "1/min" to
        Pair("rpm", "об/мин"),
    "V" to
        Pair("V", "В"),
    "ms" to
        Pair("ms", "мс"),
    "mV" to
        Pair("mV", "мВ"),
    "° v. OT" to
        Pair("° BTDC", "° до ВМТ"),
    "Sonde ≈ %.0f mV" to
        Pair("sensor ≈ %.0f mV", "зонд ≈ %.0f мВ"),
    "Soll %@ (warm, Leerlauf)" to
        Pair("Target %@ (warm, idle)", "Норма %@ (прогрет, холостой ход)"),
    "Soll 13,0–15,9 (Motor läuft)" to
        Pair("Target 13.0–15.9 (engine running)", "Норма 13,0–15,9 (двигатель работает)"),
    "Soll 11,5–13,5 (Zündung ein)" to
        Pair("Target 11.5–13.5 (ignition on)", "Норма 11,5–13,5 (зажигание включено)"),
    "Soll 80–110 (betriebswarm)" to
        Pair("Target 80–110 (operating temperature)", "Норма 80–110 (рабочая температура)"),
    "Soll 10–50 (warm, Leerlauf)" to
        Pair("Target 10–50 (warm, idle)", "Норма 10–50 (прогрет, холостой ход)"),
    "Soll zu 0,15–1,22 · auf 3,90–4,80" to
        Pair("Target closed 0.15–1.22 · open 3.90–4.80", "Норма закр. 0,15–1,22 · откр. 3,90–4,80"),
    "Diagnose-Beginn" to
        Pair("Start of diagnosis", "Начало диагностики"),
    "Lambdasonde" to
        Pair("Oxygen sensor", "Лямбда-зонд"),
    "Kühlmitteltemperaturfühler" to
        Pair("Coolant temperature sensor", "Датчик температуры ОЖ"),
    "Kurbelwellensensor" to
        Pair("Crankshaft sensor", "Датчик коленвала"),
    "Drosselklappenpotentiometer" to
        Pair("Throttle position sensor", "Датчик положения дроссельной заслонки"),
    "Einspritzventil" to
        Pair("Injector", "Форсунка"),
    "Steuergerät" to
        Pair("Control unit", "Блок управления"),
    "Motorkontrollleuchte" to
        Pair("Check engine lamp", "Контрольная лампа двигателя"),
    "Kraftstoffpumpenrelais" to
        Pair("Fuel pump relay", "Реле бензонасоса"),
    "Leerlaufsteller" to
        Pair("Idle air control valve", "Регулятор холостого хода"),
    "CO-Potentiometer" to
        Pair("CO potentiometer", "CO-потенциометр"),
    "Leerlaufschalter" to
        Pair("Idle switch", "Концевик холостого хода"),
    "Ansauglufttemperaturfühler" to
        Pair("Intake air temperature sensor", "Датчик температуры воздуха на впуске"),
    "Volllastschalter" to
        Pair("Full-load switch", "Концевик полной нагрузки"),
    "Drehmomentsteuerung" to
        Pair("Torque control", "Управление крутящим моментом"),
    "Unbekannter Fehlercode" to
        Pair("Unknown fault code", "Неизвестный код неисправности"),
    "Kein Fehler, zeigt nur den Start der Diagnose an." to
        Pair("Not a fault, only marks the start of the diagnosis.", "Не ошибка, только отмечает начало диагностики."),
    "Signal ändert sich nicht: Unterbrechung oder Sonde kalt/defekt." to
        Pair("Signal does not change: open circuit, or sensor cold or defective.", "Сигнал не меняется: обрыв либо зонд холодный или неисправен."),
    "Spannung zu niedrig: Fühler oder Leitung hat Masseschluss." to
        Pair("Voltage too low: sensor or wiring shorted to ground.", "Напряжение слишком низкое: датчик или провод замкнут на массу."),
    "Spannung zu hoch: Unterbrechung oder Stecker ohne Kontakt." to
        Pair("Voltage too high: open circuit or connector without contact.", "Напряжение слишком высокое: обрыв или нет контакта в разъёме."),
    "Falsches oder gestörtes Drehzahlsignal." to
        Pair("Wrong or disturbed engine speed signal.", "Неверный или искажённый сигнал оборотов."),
    "Spannung zu hoch: Stecker ab, Masse unterbrochen oder Schluss nach Plus." to
        Pair("Voltage too high: connector off, ground interrupted or short to positive.", "Напряжение слишком высокое: разъём снят, обрыв массы или замыкание на плюс."),
    "Spannung zu niedrig: Masseschluss oder 5-V-Versorgung fehlt." to
        Pair("Voltage too low: short to ground or 5 V supply missing.", "Напряжение слишком низкое: замыкание на массу или нет питания 5 В."),
    "Spannung zu hoch: Schluss nach Plus oder Wicklung defekt." to
        Pair("Voltage too high: short to positive or winding defective.", "Напряжение слишком высокое: замыкание на плюс или неисправна обмотка."),
    "Kein Drehzahlsignal. Bei Zündung an und stehendem Motor normal." to
        Pair("No engine speed signal. Normal with ignition on and engine stopped.", "Нет сигнала оборотов. При включённом зажигании и заглушенном двигателе это нормально."),
    "Spannung niedrig: mageres Signal oder Masseschluss." to
        Pair("Voltage low: lean signal or short to ground.", "Низкое напряжение: бедная смесь или замыкание на массу."),
    "Spannung hoch: fettes Signal oder Schluss nach Plus." to
        Pair("Voltage high: rich signal or short to positive.", "Высокое напряжение: богатая смесь или замыкание на плюс."),
    "Gemisch zu mager: Falschluft, zu wenig Kraftstoffdruck, Ventil verstopft oder Sonde defekt." to
        Pair("Mixture too lean: air leak, fuel pressure too low, injector clogged or sensor defective.", "Смесь слишком бедная: подсос воздуха, низкое давление топлива, засорена форсунка или неисправен зонд."),
    "Gemisch zu fett: zu viel Kraftstoffdruck, undichtes Ventil, Tankentlüftung oder Sonde defekt." to
        Pair("Mixture too rich: fuel pressure too high, leaking injector, tank ventilation or sensor defective.", "Смесь слишком богатая: высокое давление топлива, негерметичная форсунка, вентиляция бака или неисправен зонд."),
    "Zu niedrig: schwache Batterie, Ladung unzureichend oder schlechter Polkontakt." to
        Pair("Too low: weak battery, insufficient charging or poor terminal contact.", "Слишком низкое: слабый аккумулятор, недостаточный заряд или плохой контакт на клеммах."),
    "Zu hoch: Laderegler überlädt." to
        Pair("Too high: regulator overcharges.", "Слишком высокое: регулятор напряжения перезаряжает."),
    "Fehler im Programmspeicher (PROM)." to
        Pair("Fault in program memory (PROM).", "Ошибка памяти программы (ПЗУ)."),
    "Spannung niedrig: Lampe defekt, Leitung unterbrochen oder Kurzschluss." to
        Pair("Voltage low: lamp defective, wire interrupted or short circuit.", "Низкое напряжение: лампа неисправна, обрыв провода или короткое замыкание."),
    "Spannung niedrig: Steuerleitung hat Masseschluss oder Spule kurzgeschlossen." to
        Pair("Voltage low: control wire shorted to ground or coil shorted.", "Низкое напряжение: управляющий провод замкнут на массу или замкнута катушка."),
    "Spannung hoch: Steuerleitung unterbrochen oder Schluss nach Plus." to
        Pair("Voltage high: control wire interrupted or short to positive.", "Высокое напряжение: обрыв управляющего провода или замыкание на плюс."),
    "Selbsttest (RAM/ROM) fehlgeschlagen: Steuergerät defekt." to
        Pair("Self-test (RAM/ROM) failed: control unit defective.", "Самотест (ОЗУ/ПЗУ) не пройден: блок управления неисправен."),
    "Spannung hoch: Wicklung kurzgeschlossen oder Schluss nach Plus." to
        Pair("Voltage high: winding shorted or short to positive.", "Высокое напряжение: обмотка замкнута или замыкание на плюс."),
    "Spannung niedrig: Wicklung/Leitung unterbrochen oder Masseschluss." to
        Pair("Voltage low: winding or wire interrupted, or short to ground.", "Низкое напряжение: обрыв обмотки или провода либо замыкание на массу."),
    "Spannung zu niedrig: Poti oder Leitung hat Masseschluss." to
        Pair("Voltage too low: potentiometer or wiring shorted to ground.", "Напряжение слишком низкое: потенциометр или провод замкнут на массу."),
    "Spannung zu hoch: Unterbrechung." to
        Pair("Voltage too high: open circuit.", "Напряжение слишком высокое: обрыв."),
    "Signal falsch: Schalter verstellt, öffnet nicht oder Leitungsfehler." to
        Pair("Wrong signal: switch misadjusted, does not open, or wiring fault.", "Неверный сигнал: концевик сбит, не размыкается или неисправна проводка."),
    "Signal falsch: Schalter verstellt, schließt nicht oder Leitungsfehler." to
        Pair("Wrong signal: switch misadjusted, does not close, or wiring fault.", "Неверный сигнал: концевик сбит, не замыкается или неисправна проводка."),
    "Signal zu niedrig: Stecker-/Leitungsfehler oder Sensor defekt." to
        Pair("Signal too low: connector or wiring fault, or sensor defective.", "Сигнал слишком низкий: неисправен разъём или проводка либо датчик."),
    "Signal zu hoch: Unterbrechung, Leitungsfehler oder Sensor defekt." to
        Pair("Signal too high: open circuit, wiring fault or sensor defective.", "Сигнал слишком высокий: обрыв, неисправна проводка или датчик."),
    "Signal vom Getriebesteuergerät falsch (nur Automatik)." to
        Pair("Wrong signal from the transmission control unit (automatic only).", "Неверный сигнал от блока управления коробкой (только автомат)."),
    "Für Code %@ ist kein Text hinterlegt." to
        Pair("No text is stored for code %@.", "Для кода %@ нет описания."),
    "liegt jetzt an" to
        Pair("present now", "активна сейчас"),
    "sporadisch, liegt gerade nicht an" to
        Pair("intermittent, not present right now", "непостоянная, сейчас не активна"),
    "verzögert gespeichert" to
        Pair("stored with delay", "записана с задержкой"),
    "abgasrelevant" to
        Pair("emission-related", "влияет на выхлоп"),
    "ungültiger Betriebsbereich" to
        Pair("invalid operating range", "недопустимый режим работы"),
    "unzulässiger Wert" to
        Pair("implausible value", "недопустимое значение"),
    "Schluss nach Masse" to
        Pair("short to ground", "замыкание на массу"),
    "Schluss nach Plus" to
        Pair("short to positive", "замыкание на плюс"),
    "dauerhaft gespeichert" to
        Pair("stored permanently", "записана постоянно"),
    "Der OP-COM-Adapter antwortet nicht. Richtiger Anschluss gewählt?" to
        Pair("The OP-COM adapter does not answer. Right port selected?", "Адаптер OP-COM не отвечает. Выбран правильный порт?"),
    "Der OP-COM-Adapter hat einen Befehl nicht angenommen: %@" to
        Pair("The OP-COM adapter did not accept a command: %@", "Адаптер OP-COM не принял команду: %@"),
    "Zeitüberschreitung am OP-COM-Adapter: %@" to
        Pair("Timeout at the OP-COM adapter: %@", "Тайм-аут адаптера OP-COM: %@"),
    "Kennung" to
        Pair("identification", "идентификация"),
    "Antwort auf %@" to
        Pair("answer to %@", "ответ на %@"),
    "Block %@ wurde nicht gesendet" to
        Pair("block %@ was not sent", "блок %@ не отправлен"),
    "keine Antwort auf %@" to
        Pair("no answer to %@", "нет ответа на %@"),
    "OP-COM %@ bei %@ Baud" to
        Pair("OP-COM %@ at %@ baud", "OP-COM %@ на %@ бод"),
    "OP< nichts mehr empfangen" to
        Pair("OP< nothing more received", "OP< больше ничего не получено"),
    "OP< zuletzt: " to
        Pair("OP< last: ", "OP< последнее: "),
    "OP< unvollständig: " to
        Pair("OP< incomplete: ", "OP< неполное: "),
    "Kann %@ nicht öffnen: %@" to
        Pair("Cannot open %@: %@", "Не удаётся открыть %@: %@"),
    "%@ fehlgeschlagen: %@" to
        Pair("%@ failed: %@", "%@: ошибка: %@"),
    "Baudrate %@ setzen" to
        Pair("Setting baud rate %@", "Установка скорости %@ бод"),
    "Break setzen" to
        Pair("Setting break", "Установка break"),
    "nichts" to
        Pair("nothing", "ничего"),
    "Keine Antwort vom Steuergerät (Sync-Byte 0x55 fehlt). Zündung an? Adresse und Baudrate richtig?" to
        Pair("No answer from the control unit (sync byte 0x55 missing). Ignition on? Address and baud rate correct?", "Блок управления не отвечает (нет синхробайта 0x55). Зажигание включено? Адрес и скорость верны?"),
    "Zeitüberschreitung: %@" to
        Pair("Timeout: %@", "Тайм-аут: %@"),
    "Kabel-Echo falsch: gesendet %@, gelesen %@" to
        Pair("Wrong cable echo: sent %@, read %@", "Неверное эхо кабеля: отправлено %@, прочитано %@"),
    "Steuergerät hat Byte %@ nicht bestätigt (gelesen %@)" to
        Pair("Control unit did not acknowledge byte %@ (read %@)", "Блок управления не подтвердил байт %@ (прочитано %@)"),
    "Ungültiger Block: %@" to
        Pair("Invalid block: %@", "Недопустимый блок: %@"),
    "Steuergerät hat den Befehl abgelehnt (NAK)" to
        Pair("Control unit rejected the command (NAK)", "Блок управления отклонил команду (NAK)"),
    "Antwortblock mit Titel %@ fehlt" to
        Pair("Answer block with title %@ is missing", "Нет ответного блока с заголовком %@"),
    "Schlüsselbyte 1" to
        Pair("key byte 1", "ключевой байт 1"),
    "Schlüsselbyte 2" to
        Pair("key byte 2", "ключевой байт 2"),
    "Blockanfang" to
        Pair("start of block", "начало блока"),
    "Länge %@" to
        Pair("length %@", "длина %@"),
    "Byte %@ von %@" to
        Pair("byte %@ of %@", "байт %@ из %@"),
    "Endmarke 03 fehlt" to
        Pair("end marker 03 missing", "нет конечной метки 03"),
    "Steuergerät nicht geprüft: Kennung und Fehlerspeicher stimmen, Messwerte und Lernwerte können falsch sein." to
        Pair("Control unit not verified: identification and fault memory are correct, live values and learned values may be wrong.", "Блок управления не проверен: идентификация и память ошибок верны, текущие и адаптационные значения могут быть неверными."),
    "Software " to
        Pair("Software ", "ПО "),
    "Messwerte" to
        Pair("Live values", "Параметры"),
    "Lernwerte" to
        Pair("Learned values", "Адаптации"),
    "Fehlerspeicher" to
        Pair("Fault memory", "Память ошибок"),
    "Protokoll" to
        Pair("Log", "Журнал"),
    "Anschluss" to
        Pair("Port", "Порт"),
    "Simulation (ohne Auto)" to
        Pair("Simulation (no car)", "Симуляция (без автомобиля)"),
    "Anschlüsse neu suchen" to
        Pair("Search ports again", "Обновить список портов"),
    "Einstellungen …" to
        Pair("Settings …", "Настройки …"),
    "Trennen" to
        Pair("Disconnect", "Отключить"),
    "Verbinden" to
        Pair("Connect", "Подключить"),
    "Nicht verbunden" to
        Pair("Not connected", "Не подключено"),
    "Am besten bei stehendem Motor verbinden." to
        Pair("Best connect with the engine stopped.", "Лучше подключаться при заглушенном двигателе."),
    "Steuergerät wird geweckt, das dauert etwa 2 Sekunden …" to
        Pair("Waking the control unit, this takes about 2 seconds …", "Блок управления пробуждается, это занимает около 2 секунд …"),
    "Steuergerät wird geweckt …" to
        Pair("Waking the control unit …", "Блок управления пробуждается …"),
    " (Simulation, erfundene Werte)" to
        Pair(" (simulation, invented values)", " (симуляция, вымышленные значения)"),
    "Verbunden" to
        Pair("Connected", "Подключено"),
    "Keine Verbindung" to
        Pair("No connection", "Нет связи"),
    "Warte auf Messwerte …" to
        Pair("Waiting for values …", "Ожидание значений …"),
    "Verbinde dich, um Messwerte zu sehen." to
        Pair("Connect to see live values.", "Подключитесь, чтобы увидеть параметры."),
    "Sollwerte aus der Opel-Prüfanleitung für den C20NE. Bewertet wird erst, wenn die Bedingung dahinter erfüllt ist. Die kleine Zeile zeigt die Rohbytes." to
        Pair("Target values from the Opel test instructions for the C20NE. A value is judged only once the condition behind it is met. The small line shows the raw bytes.", "Нормы из инструкции Opel по проверке C20NE. Значение оценивается, только когда выполнено условие в скобках. Мелкая строка показывает сырые байты."),
    "Lernwerte lesen" to
        Pair("Read learned values", "Считать адаптации"),
    "Noch nicht gelesen." to
        Pair("Not read yet.", "Ещё не считано."),
    "Verbinde dich, um die Lernwerte zu lesen." to
        Pair("Connect to read the learned values.", "Подключитесь, чтобы считать адаптации."),
    "Fehlerspeicher lesen" to
        Pair("Read fault memory", "Считать память ошибок"),
    "Fehlerspeicher löschen …" to
        Pair("Clear fault memory …", "Стереть память ошибок …"),
    "Fehlerspeicher leer." to
        Pair("Fault memory empty.", "Память ошибок пуста."),
    "Eintrag roh: %@" to
        Pair("Raw entry: %@", "Запись (сырая): %@"),
    "Die Zuordnung der Codes ist noch nicht am Auto geprüft." to
        Pair("The assignment of the codes has not been verified on the car yet.", "Соответствие кодов ещё не проверено на автомобиле."),
    "Verbinde dich, um den Fehlerspeicher zu lesen." to
        Pair("Connect to read the fault memory.", "Подключитесь, чтобы считать память ошибок."),
    "Fehlerspeicher im Steuergerät löschen?" to
        Pair("Clear the fault memory in the control unit?", "Стереть память ошибок в блоке управления?"),
    "Löschen" to
        Pair("Clear", "Стереть"),
    "Löschen …" to
        Pair("Clear …", "Стереть …"),
    "Abbrechen" to
        Pair("Cancel", "Отмена"),
    "Die gespeicherten Fehler sind danach weg und lassen sich nicht wiederherstellen." to
        Pair("The stored faults are gone afterwards and cannot be restored.", "Сохранённые ошибки будут удалены, восстановить их нельзя."),
    "Mitschreiben" to
        Pair("Record", "Записывать"),
    "Kopieren" to
        Pair("Copy", "Копировать"),
    "Leeren" to
        Pair("Empty", "Очистить"),
    "Adapter" to
        Pair("Adapter", "Адаптер"),
    "Adresse (hex)" to
        Pair("Address (hex)", "Адрес (hex)"),
    "Baudrate" to
        Pair("Baud rate", "Скорость (бод)"),
    "Jedes Byte mit Komplement bestätigen" to
        Pair("Acknowledge every byte with its complement", "Подтверждать каждый байт его дополнением"),
    "Schlüsselbyte 2 beantworten" to
        Pair("Answer key byte 2", "Отвечать на ключевой байт 2"),
    "Kabel liest eigene Sendebytes zurück" to
        Pair("Cable reads back its own sent bytes", "Кабель возвращает собственные отправленные байты"),
    "Voreinstellung für Motronic 1.5: Adresse 10, 9600 Baud, Bestätigung je Byte an. „Automatisch“ erkennt einen OP-COM-Adapter am Namen des Anschlusses. Bei OP-COM gilt nur die Adresse; Anwahl und Bestätigungen übernimmt der Adapter selbst." to
        Pair("Default for Motronic 1.5: address 10, 9600 baud, per-byte acknowledgement on. “Automatic” recognises an OP-COM adapter by the name of the port. With OP-COM only the address applies; the adapter handles wake-up and acknowledgements itself.", "По умолчанию для Motronic 1.5: адрес 10, 9600 бод, подтверждение каждого байта включено. «Автоматически» распознаёт адаптер OP-COM по имени порта. Для OP-COM действует только адрес; пробуждение и подтверждения адаптер выполняет сам."),
    "Fertig" to
        Pair("Done", "Готово"),
    "Automatisch" to
        Pair("Automatic", "Автоматически"),
    "KKL-Kabel" to
        Pair("KKL cable", "Кабель KKL"),
    "Die Adresse muss eine Hex-Zahl zwischen 00 und 7F sein." to
        Pair("The address must be a hex number between 00 and 7F.", "Адрес должен быть шестнадцатеричным числом от 00 до 7F."),
    "Die Baudrate muss eine positive Zahl sein." to
        Pair("The baud rate must be a positive number.", "Скорость должна быть положительным числом."),
    "Das Steuergerät hat die Abfrage abgelehnt." to
        Pair("The control unit rejected the request.", "Блок управления отклонил запрос."),
    "Fehlerspeicher gelöscht." to
        Pair("Fault memory cleared.", "Память ошибок стёрта."),
    "Das Steuergerät hat das Löschen abgelehnt." to
        Pair("The control unit refused to clear it.", "Блок управления отказал в стирании."),
    "Verbindung verloren: %@" to
        Pair("Connection lost: %@", "Связь потеряна: %@"),
    "Verbinde neu, Versuch %@ von 3 …" to
        Pair("Reconnecting, attempt %@ of 3 …", "Переподключение, попытка %@ из 3 …"),
    "Das Steuergerät antwortet nicht mehr. Zündung aus?" to
        Pair("The control unit no longer answers. Ignition off?", "Блок управления больше не отвечает. Зажигание выключено?"),
    "Der Adapter ist nicht mehr erreichbar (%@). Abgezogen?" to
        Pair("The adapter is no longer reachable (%@). Unplugged?", "Адаптер больше не доступен (%@). Отключён?"),
    "FEHLER  " to
        Pair("ERROR  ", "ОШИБКА  "),
    "Speicher ab %@" to
        Pair("Memory from %@", "Память с адреса %@"),
    "Verbindung" to
        Pair("Connection", "Соединение"),
    "Adapter zurücksetzen" to
        Pair("Resetting the adapter", "Сброс адаптера"),
    "Flusskontrolle abschalten" to
        Pair("Turning off flow control", "Отключение управления потоком"),
    "8N1 einstellen" to
        Pair("Setting 8N1", "Установка 8N1"),
    "Wartezeit einstellen" to
        Pair("Setting the latency timer", "Установка таймера задержки"),
    "DTR setzen" to
        Pair("Setting DTR", "Установка DTR"),
    "RTS löschen" to
        Pair("Clearing RTS", "Сброс RTS"),
    "Senden fehlgeschlagen (Code %@). Adapter abgezogen?" to
        Pair("Sending failed (code %@). Adapter unplugged?", "Ошибка отправки (код %@). Адаптер отключён?"),
    "Lesen fehlgeschlagen (Code %@). Adapter abgezogen?" to
        Pair("Reading failed (code %@). Adapter unplugged?", "Ошибка чтения (код %@). Адаптер отключён?"),
    "Empfangspuffer leeren" to
        Pair("Emptying the receive buffer", "Очистка буфера приёма"),
    "%@ fehlgeschlagen (Code %@)." to
        Pair("%@ failed (code %@).", "%@: ошибка (код %@)."),
    "iPhone empfängt die Werte" to
        Pair("iPhone is receiving the values", "iPhone получает значения"),
    "Kein iPhone verbunden" to
        Pair("No iPhone connected", "iPhone не подключён"),
    "Simulation, erfundene Werte" to
        Pair("Simulation, invented values", "Симуляция, вымышленные значения"),
    "Am Auto" to
        Pair("On the car", "На автомобиле"),
    "Erfundene Werte, ohne Auto." to
        Pair("Invented values, no car.", "Вымышленные значения, без автомобиля."),
    "Adapter am iPad und am Auto anstecken, Zündung an, dann „Verbinden“." to
        Pair("Plug the adapter into the iPad and the car, ignition on, then “Connect”.", "Подключите адаптер к iPad и к автомобилю, включите зажигание, затем «Подключить»."),
    "Simulation" to
        Pair("Simulation", "Симуляция"),
    "Bluetooth ist für diese App nicht erlaubt (Einstellungen › Apps › Omega Diagnose)." to
        Pair("Bluetooth is not allowed for this app (Settings › Apps › Omega Diagnose).", "Bluetooth для этого приложения не разрешён (Настройки › Приложения › Omega Diagnose)."),
    "Bluetooth ist ausgeschaltet." to
        Pair("Bluetooth is turned off.", "Bluetooth выключен."),
    "Dieses Gerät kann nicht per Bluetooth senden." to
        Pair("This device cannot send over Bluetooth.", "Это устройство не может передавать по Bluetooth."),
    "Schreiben zum Gerät" to
        Pair("Writing to the device", "Запись в устройство"),
    "Lesen vom Gerät" to
        Pair("Reading from the device", "Чтение с устройства"),
    "Lesen" to
        Pair("Read", "Считать"),
    "Gemisch" to
        Pair("Mixture", "Смесь"),
    "fett" to
        Pair("rich", "богатая"),
    "mager" to
        Pair("lean", "бедная"),
    "Motor aus" to
        Pair("Engine off", "Двигатель выключен"),
    "Sonde nicht aktiv: Spannung bleibt am Ruhewert" to
        Pair("Sensor not active: voltage stays at its rest value", "Датчик не активен: напряжение остаётся на уровне покоя"),
    "fett in %@ von %@ Messungen" to
        Pair("rich in %@ of %@ readings", "богатая в %@ из %@ измерений"),
    "Soll wechselnd (warm, Leerlauf)" to
        Pair("Nominal: alternating (warm, idle)", "Норма: чередуется (прогрет, холостой ход)"),
)
