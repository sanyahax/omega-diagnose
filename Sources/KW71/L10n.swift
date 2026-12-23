import Foundation

/// The languages the texts exist in. German is the language they are written in.
public enum Language: String, CaseIterable {
    case de, en, ru
}

/// Picks the language and holds the translations.
///
/// The German text is the key. A text without an entry is shown in German.
public enum L10n {
    /// Follows the system (or per-app) language; anything but German and Russian gets English.
    public static var language: Language = {
        for identifier in Locale.preferredLanguages {
            if let match = Language(rawValue: String(identifier.prefix(2)).lowercased()) { return match }
        }
        return .en
    }()

    /// Ranges are written with a decimal comma; English wants a point.
    public static func decimals(_ text: String) -> String {
        language == .en ? text.replacingOccurrences(of: ",", with: ".") : text
    }

    static func translated(_ key: String) -> String {
        guard language != .de, let entry = table[key] else { return key }
        return language == .en ? entry.0 : entry.1
    }

    static let table: [String: (String, String)] = [
        "Drehzahl":
            ("Engine speed", "Обороты"),
        "Batteriespannung":
            ("Battery voltage", "Напряжение АКБ"),
        "Kühlmitteltemperatur":
            ("Coolant temperature", "Температура ОЖ"),
        "Ansauglufttemperatur":
            ("Intake air temperature", "Температура воздуха на впуске"),
        "Drosselklappe":
            ("Throttle position", "Дроссельная заслонка"),
        "Luftmengenmesser":
            ("Air flow meter", "Расходомер воздуха"),
        "Lambdasonde / CO-Poti":
            ("Oxygen sensor / CO pot", "Лямбда-зонд / CO-потенциометр"),
        "Oktanstecker":
            ("Octane plug", "Октан-корректор"),
        "Zündwinkel":
            ("Ignition advance", "Угол зажигания"),
        "Einspritzzeit":
            ("Injection time", "Время впрыска"),
        "1/min":
            ("rpm", "об/мин"),
        "V":
            ("V", "В"),
        "ms":
            ("ms", "мс"),
        "mV":
            ("mV", "мВ"),
        "° v. OT":
            ("° BTDC", "° до ВМТ"),
        "Sonde ≈ %.0f mV":
            ("sensor ≈ %.0f mV", "зонд ≈ %.0f мВ"),
        "Soll %@ (warm, Leerlauf)":
            ("Target %@ (warm, idle)", "Норма %@ (прогрет, холостой ход)"),
        "Soll 13,0–15,9 (Motor läuft)":
            ("Target 13.0–15.9 (engine running)", "Норма 13,0–15,9 (двигатель работает)"),
        "Soll 11,5–13,5 (Zündung ein)":
            ("Target 11.5–13.5 (ignition on)", "Норма 11,5–13,5 (зажигание включено)"),
        "Soll 80–110 (betriebswarm)":
            ("Target 80–110 (operating temperature)", "Норма 80–110 (рабочая температура)"),
        "Soll 10–50 (warm, Leerlauf)":
            ("Target 10–50 (warm, idle)", "Норма 10–50 (прогрет, холостой ход)"),
        "Soll zu 0,15–1,22 · auf 3,90–4,80":
            ("Target closed 0.15–1.22 · open 3.90–4.80", "Норма закр. 0,15–1,22 · откр. 3,90–4,80"),
        "Diagnose-Beginn":
            ("Start of diagnosis", "Начало диагностики"),
        "Lambdasonde":
            ("Oxygen sensor", "Лямбда-зонд"),
        "Kühlmitteltemperaturfühler":
            ("Coolant temperature sensor", "Датчик температуры ОЖ"),
        "Kurbelwellensensor":
            ("Crankshaft sensor", "Датчик коленвала"),
        "Drosselklappenpotentiometer":
            ("Throttle position sensor", "Датчик положения дроссельной заслонки"),
        "Einspritzventil":
            ("Injector", "Форсунка"),
        "Steuergerät":
            ("Control unit", "Блок управления"),
        "Motorkontrollleuchte":
            ("Check engine lamp", "Контрольная лампа двигателя"),
        "Kraftstoffpumpenrelais":
            ("Fuel pump relay", "Реле бензонасоса"),
        "Leerlaufsteller":
            ("Idle air control valve", "Регулятор холостого хода"),
        "CO-Potentiometer":
            ("CO potentiometer", "CO-потенциометр"),
        "Leerlaufschalter":
            ("Idle switch", "Концевик холостого хода"),
        "Ansauglufttemperaturfühler":
            ("Intake air temperature sensor", "Датчик температуры воздуха на впуске"),
        "Volllastschalter":
            ("Full-load switch", "Концевик полной нагрузки"),
        "Drehmomentsteuerung":
            ("Torque control", "Управление крутящим моментом"),
        "Unbekannter Fehlercode":
            ("Unknown fault code", "Неизвестный код неисправности"),
        "Kein Fehler, zeigt nur den Start der Diagnose an.":
            ("Not a fault, only marks the start of the diagnosis.", "Не ошибка, только отмечает начало диагностики."),
        "Signal ändert sich nicht: Unterbrechung oder Sonde kalt/defekt.":
            ("Signal does not change: open circuit, or sensor cold or defective.", "Сигнал не меняется: обрыв либо зонд холодный или неисправен."),
        "Spannung zu niedrig: Fühler oder Leitung hat Masseschluss.":
            ("Voltage too low: sensor or wiring shorted to ground.", "Напряжение слишком низкое: датчик или провод замкнут на массу."),
        "Spannung zu hoch: Unterbrechung oder Stecker ohne Kontakt.":
            ("Voltage too high: open circuit or connector without contact.", "Напряжение слишком высокое: обрыв или нет контакта в разъёме."),
        "Falsches oder gestörtes Drehzahlsignal.":
            ("Wrong or disturbed engine speed signal.", "Неверный или искажённый сигнал оборотов."),
        "Spannung zu hoch: Stecker ab, Masse unterbrochen oder Schluss nach Plus.":
            ("Voltage too high: connector off, ground interrupted or short to positive.", "Напряжение слишком высокое: разъём снят, обрыв массы или замыкание на плюс."),
        "Spannung zu niedrig: Masseschluss oder 5-V-Versorgung fehlt.":
            ("Voltage too low: short to ground or 5 V supply missing.", "Напряжение слишком низкое: замыкание на массу или нет питания 5 В."),
        "Spannung zu hoch: Schluss nach Plus oder Wicklung defekt.":
            ("Voltage too high: short to positive or winding defective.", "Напряжение слишком высокое: замыкание на плюс или неисправна обмотка."),
        "Kein Drehzahlsignal. Bei Zündung an und stehendem Motor normal.":
            ("No engine speed signal. Normal with ignition on and engine stopped.", "Нет сигнала оборотов. При включённом зажигании и заглушенном двигателе это нормально."),
        "Spannung niedrig: mageres Signal oder Masseschluss.":
            ("Voltage low: lean signal or short to ground.", "Низкое напряжение: бедная смесь или замыкание на массу."),
        "Spannung hoch: fettes Signal oder Schluss nach Plus.":
            ("Voltage high: rich signal or short to positive.", "Высокое напряжение: богатая смесь или замыкание на плюс."),
        "Gemisch zu mager: Falschluft, zu wenig Kraftstoffdruck, Ventil verstopft oder Sonde defekt.":
            ("Mixture too lean: air leak, fuel pressure too low, injector clogged or sensor defective.", "Смесь слишком бедная: подсос воздуха, низкое давление топлива, засорена форсунка или неисправен зонд."),
        "Gemisch zu fett: zu viel Kraftstoffdruck, undichtes Ventil, Tankentlüftung oder Sonde defekt.":
            ("Mixture too rich: fuel pressure too high, leaking injector, tank ventilation or sensor defective.", "Смесь слишком богатая: высокое давление топлива, негерметичная форсунка, вентиляция бака или неисправен зонд."),
        "Zu niedrig: schwache Batterie, Ladung unzureichend oder schlechter Polkontakt.":
            ("Too low: weak battery, insufficient charging or poor terminal contact.", "Слишком низкое: слабый аккумулятор, недостаточный заряд или плохой контакт на клеммах."),
        "Zu hoch: Laderegler überlädt.":
            ("Too high: regulator overcharges.", "Слишком высокое: регулятор напряжения перезаряжает."),
        "Fehler im Programmspeicher (PROM).":
            ("Fault in program memory (PROM).", "Ошибка памяти программы (ПЗУ)."),
        "Spannung niedrig: Lampe defekt, Leitung unterbrochen oder Kurzschluss.":
            ("Voltage low: lamp defective, wire interrupted or short circuit.", "Низкое напряжение: лампа неисправна, обрыв провода или короткое замыкание."),
        "Spannung niedrig: Steuerleitung hat Masseschluss oder Spule kurzgeschlossen.":
            ("Voltage low: control wire shorted to ground or coil shorted.", "Низкое напряжение: управляющий провод замкнут на массу или замкнута катушка."),
        "Spannung hoch: Steuerleitung unterbrochen oder Schluss nach Plus.":
            ("Voltage high: control wire interrupted or short to positive.", "Высокое напряжение: обрыв управляющего провода или замыкание на плюс."),
        "Selbsttest (RAM/ROM) fehlgeschlagen: Steuergerät defekt.":
            ("Self-test (RAM/ROM) failed: control unit defective.", "Самотест (ОЗУ/ПЗУ) не пройден: блок управления неисправен."),
        "Spannung hoch: Wicklung kurzgeschlossen oder Schluss nach Plus.":
            ("Voltage high: winding shorted or short to positive.", "Высокое напряжение: обмотка замкнута или замыкание на плюс."),
        "Spannung niedrig: Wicklung/Leitung unterbrochen oder Masseschluss.":
            ("Voltage low: winding or wire interrupted, or short to ground.", "Низкое напряжение: обрыв обмотки или провода либо замыкание на массу."),
        "Spannung zu niedrig: Poti oder Leitung hat Masseschluss.":
            ("Voltage too low: potentiometer or wiring shorted to ground.", "Напряжение слишком низкое: потенциометр или провод замкнут на массу."),
        "Spannung zu hoch: Unterbrechung.":
            ("Voltage too high: open circuit.", "Напряжение слишком высокое: обрыв."),
        "Signal falsch: Schalter verstellt, öffnet nicht oder Leitungsfehler.":
            ("Wrong signal: switch misadjusted, does not open, or wiring fault.", "Неверный сигнал: концевик сбит, не размыкается или неисправна проводка."),
        "Signal falsch: Schalter verstellt, schließt nicht oder Leitungsfehler.":
            ("Wrong signal: switch misadjusted, does not close, or wiring fault.", "Неверный сигнал: концевик сбит, не замыкается или неисправна проводка."),
        "Signal zu niedrig: Stecker-/Leitungsfehler oder Sensor defekt.":
            ("Signal too low: connector or wiring fault, or sensor defective.", "Сигнал слишком низкий: неисправен разъём или проводка либо датчик."),
        "Signal zu hoch: Unterbrechung, Leitungsfehler oder Sensor defekt.":
            ("Signal too high: open circuit, wiring fault or sensor defective.", "Сигнал слишком высокий: обрыв, неисправна проводка или датчик."),
        "Signal vom Getriebesteuergerät falsch (nur Automatik).":
            ("Wrong signal from the transmission control unit (automatic only).", "Неверный сигнал от блока управления коробкой (только автомат)."),
        "Für Code %@ ist kein Text hinterlegt.":
            ("No text is stored for code %@.", "Для кода %@ нет описания."),
        "liegt jetzt an":
            ("present now", "активна сейчас"),
        "sporadisch, liegt gerade nicht an":
            ("intermittent, not present right now", "непостоянная, сейчас не активна"),
        "verzögert gespeichert":
            ("stored with delay", "записана с задержкой"),
        "abgasrelevant":
            ("emission-related", "влияет на выхлоп"),
        "ungültiger Betriebsbereich":
            ("invalid operating range", "недопустимый режим работы"),
        "unzulässiger Wert":
            ("implausible value", "недопустимое значение"),
        "Schluss nach Masse":
            ("short to ground", "замыкание на массу"),
        "Schluss nach Plus":
            ("short to positive", "замыкание на плюс"),
        "dauerhaft gespeichert":
            ("stored permanently", "записана постоянно"),
        "Der OP-COM-Adapter antwortet nicht. Richtiger Anschluss gewählt?":
            ("The OP-COM adapter does not answer. Right port selected?", "Адаптер OP-COM не отвечает. Выбран правильный порт?"),
        "Der OP-COM-Adapter hat einen Befehl nicht angenommen: %@":
            ("The OP-COM adapter did not accept a command: %@", "Адаптер OP-COM не принял команду: %@"),
        "Zeitüberschreitung am OP-COM-Adapter: %@":
            ("Timeout at the OP-COM adapter: %@", "Тайм-аут адаптера OP-COM: %@"),
        "Kennung":
            ("identification", "идентификация"),
        "Antwort auf %@":
            ("answer to %@", "ответ на %@"),
        "Block %@ wurde nicht gesendet":
            ("block %@ was not sent", "блок %@ не отправлен"),
        "keine Antwort auf %@":
            ("no answer to %@", "нет ответа на %@"),
        "OP-COM %@ bei %@ Baud":
            ("OP-COM %@ at %@ baud", "OP-COM %@ на %@ бод"),
        "OP< nichts mehr empfangen":
            ("OP< nothing more received", "OP< больше ничего не получено"),
        "OP< zuletzt: ":
            ("OP< last: ", "OP< последнее: "),
        "OP< unvollständig: ":
            ("OP< incomplete: ", "OP< неполное: "),
        "Kann %@ nicht öffnen: %@":
            ("Cannot open %@: %@", "Не удаётся открыть %@: %@"),
        "%@ fehlgeschlagen: %@":
            ("%@ failed: %@", "%@: ошибка: %@"),
        "Baudrate %@ setzen":
            ("Setting baud rate %@", "Установка скорости %@ бод"),
        "Break setzen":
            ("Setting break", "Установка break"),
        "nichts":
            ("nothing", "ничего"),
        "Keine Antwort vom Steuergerät (Sync-Byte 0x55 fehlt). Zündung an? Adresse und Baudrate richtig?":
            ("No answer from the control unit (sync byte 0x55 missing). Ignition on? Address and baud rate correct?", "Блок управления не отвечает (нет синхробайта 0x55). Зажигание включено? Адрес и скорость верны?"),
        "Zeitüberschreitung: %@":
            ("Timeout: %@", "Тайм-аут: %@"),
        "Kabel-Echo falsch: gesendet %@, gelesen %@":
            ("Wrong cable echo: sent %@, read %@", "Неверное эхо кабеля: отправлено %@, прочитано %@"),
        "Steuergerät hat Byte %@ nicht bestätigt (gelesen %@)":
            ("Control unit did not acknowledge byte %@ (read %@)", "Блок управления не подтвердил байт %@ (прочитано %@)"),
        "Ungültiger Block: %@":
            ("Invalid block: %@", "Недопустимый блок: %@"),
        "Steuergerät hat den Befehl abgelehnt (NAK)":
            ("Control unit rejected the command (NAK)", "Блок управления отклонил команду (NAK)"),
        "Antwortblock mit Titel %@ fehlt":
            ("Answer block with title %@ is missing", "Нет ответного блока с заголовком %@"),
        "Schlüsselbyte 1":
            ("key byte 1", "ключевой байт 1"),
        "Schlüsselbyte 2":
            ("key byte 2", "ключевой байт 2"),
        "Blockanfang":
            ("start of block", "начало блока"),
        "Länge %@":
            ("length %@", "длина %@"),
        "Byte %@ von %@":
            ("byte %@ of %@", "байт %@ из %@"),
        "Endmarke 03 fehlt":
            ("end marker 03 missing", "нет конечной метки 03"),
        "Steuergerät nicht geprüft: Kennung und Fehlerspeicher stimmen, Messwerte und Lernwerte können falsch sein.":
            ("Control unit not verified: identification and fault memory are correct, live values and learned values may be wrong.", "Блок управления не проверен: идентификация и память ошибок верны, текущие и адаптационные значения могут быть неверными."),
        "Software ":
            ("Software ", "ПО "),
        "Messwerte":
            ("Live values", "Параметры"),
        "Lernwerte":
            ("Learned values", "Адаптации"),
        "Fehlerspeicher":
            ("Fault memory", "Память ошибок"),
        "Protokoll":
            ("Log", "Журнал"),
        "Anschluss":
            ("Port", "Порт"),
        "Simulation (ohne Auto)":
            ("Simulation (no car)", "Симуляция (без автомобиля)"),
        "Anschlüsse neu suchen":
            ("Search ports again", "Обновить список портов"),
        "Einstellungen …":
            ("Settings …", "Настройки …"),
        "Trennen":
            ("Disconnect", "Отключить"),
        "Verbinden":
            ("Connect", "Подключить"),
        "Nicht verbunden":
            ("Not connected", "Не подключено"),
        "Am besten bei stehendem Motor verbinden.":
            ("Best connect with the engine stopped.", "Лучше подключаться при заглушенном двигателе."),
        "Steuergerät wird geweckt, das dauert etwa 2 Sekunden …":
            ("Waking the control unit, this takes about 2 seconds …", "Блок управления пробуждается, это занимает около 2 секунд …"),
        "Steuergerät wird geweckt …":
            ("Waking the control unit …", "Блок управления пробуждается …"),
        " (Simulation, erfundene Werte)":
            (" (simulation, invented values)", " (симуляция, вымышленные значения)"),
        "Verbunden":
            ("Connected", "Подключено"),
        "Keine Verbindung":
            ("No connection", "Нет связи"),
        "Warte auf Messwerte …":
            ("Waiting for values …", "Ожидание значений …"),
        "Verbinde dich, um Messwerte zu sehen.":
            ("Connect to see live values.", "Подключитесь, чтобы увидеть параметры."),
        "Sollwerte aus der Opel-Prüfanleitung für den C20NE. Bewertet wird erst, wenn die Bedingung dahinter erfüllt ist. Die kleine Zeile zeigt die Rohbytes.":
            ("Target values from the Opel test instructions for the C20NE. A value is judged only once the condition behind it is met. The small line shows the raw bytes.", "Нормы из инструкции Opel по проверке C20NE. Значение оценивается, только когда выполнено условие в скобках. Мелкая строка показывает сырые байты."),
        "Lernwerte lesen":
            ("Read learned values", "Считать адаптации"),
        "Noch nicht gelesen.":
            ("Not read yet.", "Ещё не считано."),
        "Verbinde dich, um die Lernwerte zu lesen.":
            ("Connect to read the learned values.", "Подключитесь, чтобы считать адаптации."),
        "Fehlerspeicher lesen":
            ("Read fault memory", "Считать память ошибок"),
        "Fehlerspeicher löschen …":
            ("Clear fault memory …", "Стереть память ошибок …"),
        "Fehlerspeicher leer.":
            ("Fault memory empty.", "Память ошибок пуста."),
        "Eintrag roh: %@":
            ("Raw entry: %@", "Запись (сырая): %@"),
        "Die Zuordnung der Codes ist noch nicht am Auto geprüft.":
            ("The assignment of the codes has not been verified on the car yet.", "Соответствие кодов ещё не проверено на автомобиле."),
        "Verbinde dich, um den Fehlerspeicher zu lesen.":
            ("Connect to read the fault memory.", "Подключитесь, чтобы считать память ошибок."),
        "Fehlerspeicher im Steuergerät löschen?":
            ("Clear the fault memory in the control unit?", "Стереть память ошибок в блоке управления?"),
        "Löschen":
            ("Clear", "Стереть"),
        "Löschen …":
            ("Clear …", "Стереть …"),
        "Abbrechen":
            ("Cancel", "Отмена"),
        "Die gespeicherten Fehler sind danach weg und lassen sich nicht wiederherstellen.":
            ("The stored faults are gone afterwards and cannot be restored.", "Сохранённые ошибки будут удалены, восстановить их нельзя."),
        "Mitschreiben":
            ("Record", "Записывать"),
        "Kopieren":
            ("Copy", "Копировать"),
        "Leeren":
            ("Empty", "Очистить"),
        "Adapter":
            ("Adapter", "Адаптер"),
        "Adresse (hex)":
            ("Address (hex)", "Адрес (hex)"),
        "Baudrate":
            ("Baud rate", "Скорость (бод)"),
        "Jedes Byte mit Komplement bestätigen":
            ("Acknowledge every byte with its complement", "Подтверждать каждый байт его дополнением"),
        "Schlüsselbyte 2 beantworten":
            ("Answer key byte 2", "Отвечать на ключевой байт 2"),
        "Kabel liest eigene Sendebytes zurück":
            ("Cable reads back its own sent bytes", "Кабель возвращает собственные отправленные байты"),
        "Voreinstellung für Motronic 1.5: Adresse 10, 9600 Baud, Bestätigung je Byte an. „Automatisch“ erkennt einen OP-COM-Adapter am Namen des Anschlusses. Bei OP-COM gilt nur die Adresse; Anwahl und Bestätigungen übernimmt der Adapter selbst.":
            ("Default for Motronic 1.5: address 10, 9600 baud, per-byte acknowledgement on. “Automatic” recognises an OP-COM adapter by the name of the port. With OP-COM only the address applies; the adapter handles wake-up and acknowledgements itself.", "По умолчанию для Motronic 1.5: адрес 10, 9600 бод, подтверждение каждого байта включено. «Автоматически» распознаёт адаптер OP-COM по имени порта. Для OP-COM действует только адрес; пробуждение и подтверждения адаптер выполняет сам."),
        "Fertig":
            ("Done", "Готово"),
        "Automatisch":
            ("Automatic", "Автоматически"),
        "KKL-Kabel":
            ("KKL cable", "Кабель KKL"),
        "Die Adresse muss eine Hex-Zahl zwischen 00 und 7F sein.":
            ("The address must be a hex number between 00 and 7F.", "Адрес должен быть шестнадцатеричным числом от 00 до 7F."),
        "Die Baudrate muss eine positive Zahl sein.":
            ("The baud rate must be a positive number.", "Скорость должна быть положительным числом."),
        "Das Steuergerät hat die Abfrage abgelehnt.":
            ("The control unit rejected the request.", "Блок управления отклонил запрос."),
        "Fehlerspeicher gelöscht.":
            ("Fault memory cleared.", "Память ошибок стёрта."),
        "Das Steuergerät hat das Löschen abgelehnt.":
            ("The control unit refused to clear it.", "Блок управления отказал в стирании."),
        "Verbindung verloren: %@":
            ("Connection lost: %@", "Связь потеряна: %@"),
        "Verbinde neu, Versuch %@ von 3 …":
            ("Reconnecting, attempt %@ of 3 …", "Переподключение, попытка %@ из 3 …"),
        "Das Steuergerät antwortet nicht mehr. Zündung aus?":
            ("The control unit no longer answers. Ignition off?", "Блок управления больше не отвечает. Зажигание выключено?"),
        "Der Adapter ist nicht mehr erreichbar (%@). Abgezogen?":
            ("The adapter is no longer reachable (%@). Unplugged?", "Адаптер больше не доступен (%@). Отключён?"),
        "FEHLER  ":
            ("ERROR  ", "ОШИБКА  "),
        "Speicher ab %@":
            ("Memory from %@", "Память с адреса %@"),
        "Verbindung":
            ("Connection", "Соединение"),
        "Adapter zurücksetzen":
            ("Resetting the adapter", "Сброс адаптера"),
        "Flusskontrolle abschalten":
            ("Turning off flow control", "Отключение управления потоком"),
        "8N1 einstellen":
            ("Setting 8N1", "Установка 8N1"),
        "Wartezeit einstellen":
            ("Setting the latency timer", "Установка таймера задержки"),
        "DTR setzen":
            ("Setting DTR", "Установка DTR"),
        "RTS löschen":
            ("Clearing RTS", "Сброс RTS"),
        "Senden fehlgeschlagen (Code %@). Adapter abgezogen?":
            ("Sending failed (code %@). Adapter unplugged?", "Ошибка отправки (код %@). Адаптер отключён?"),
        "Lesen fehlgeschlagen (Code %@). Adapter abgezogen?":
            ("Reading failed (code %@). Adapter unplugged?", "Ошибка чтения (код %@). Адаптер отключён?"),
        "Empfangspuffer leeren":
            ("Emptying the receive buffer", "Очистка буфера приёма"),
        "%@ fehlgeschlagen (Code %@).":
            ("%@ failed (code %@).", "%@: ошибка (код %@)."),
        "iPhone empfängt die Werte":
            ("iPhone is receiving the values", "iPhone получает значения"),
        "Kein iPhone verbunden":
            ("No iPhone connected", "iPhone не подключён"),
        "Simulation, erfundene Werte":
            ("Simulation, invented values", "Симуляция, вымышленные значения"),
        "Am Auto":
            ("On the car", "На автомобиле"),
        "Erfundene Werte, ohne Auto.":
            ("Invented values, no car.", "Вымышленные значения, без автомобиля."),
        "Adapter am iPad und am Auto anstecken, Zündung an, dann „Verbinden“.":
            ("Plug the adapter into the iPad and the car, ignition on, then “Connect”.", "Подключите адаптер к iPad и к автомобилю, включите зажигание, затем «Подключить»."),
        "Simulation":
            ("Simulation", "Симуляция"),
        "Bluetooth ist für diese App nicht erlaubt (Einstellungen › Apps › Omega Diagnose).":
            ("Bluetooth is not allowed for this app (Settings › Apps › Omega Diagnose).", "Bluetooth для этого приложения не разрешён (Настройки › Приложения › Omega Diagnose)."),
        "Bluetooth ist ausgeschaltet.":
            ("Bluetooth is turned off.", "Bluetooth выключен."),
        "Dieses Gerät kann nicht per Bluetooth senden.":
            ("This device cannot send over Bluetooth.", "Это устройство не может передавать по Bluetooth."),
        "Schreiben zum Gerät":
            ("Writing to the device", "Запись в устройство"),
        "Lesen vom Gerät":
            ("Reading from the device", "Чтение с устройства"),
        "Lesen":
            ("Read", "Считать"),
        "Stand merken":
            ("Remember this state", "Запомнить состояние"),
        "Notiz, z. B. „kalt, Motor aus“":
            ("Note, e.g. “cold, engine off”", "Заметка, напр. «холодный, двигатель выключен»"),
        "Gemerkte Stände: %@":
            ("Remembered states: %@", "Сохранённых состояний: %@"),
        "Alle kopieren":
            ("Copy all", "Копировать все"),
        "Stände löschen":
            ("Delete states", "Удалить состояния"),
        "vorher %@":
            ("was %@", "было %@"),
        "Orange: seit dem zuletzt gemerkten Stand (%@) geändert.":
            ("Orange: changed since the last remembered state (%@).", "Оранжевым: изменилось с последнего сохранённого состояния (%@)."),
        "Merken speichert die Zellen mit Uhrzeit und Messwerten in der App. Am Steuergerät ändert das nichts.":
            ("Remembering stores the cells with the time and the readings in the app. It changes nothing in the control unit.",
             "Сохранение записывает ячейки со временем и показаниями в приложении. В блоке управления ничего не меняется."),
        "Der Adapter antwortet nicht richtig, starte ihn per USB neu …":
            ("The adapter does not answer properly, restarting it over USB …", "Адаптер отвечает неправильно, перезапускаю его по USB …"),
        "Neustart per USB nicht möglich.":
            ("Restart over USB not possible.", "Перезапуск по USB невозможен."),
        "Der Adapter antwortet nach dem Neustart.":
            ("The adapter answers after the restart.", "После перезапуска адаптер отвечает."),
        "Öffne den Anschluss neu …":
            ("Opening the port again …", "Открываю порт заново …"),
        "Anschluss neu geöffnet, Verbindung steht wieder.":
            ("Port opened again, the connection is back.", "Порт открыт заново, соединение восстановлено."),
        "Protokolldateien zeigen":
            ("Show log files", "Показать файлы журнала"),
        "Der Adapter hängt am USB und nimmt keine Einstellungen an. Kabel am Mac abziehen und neu einstecken.":
            ("The adapter is stuck on USB and accepts no settings. Unplug the cable from the Mac and plug it in again.",
             "Адаптер завис на USB и не принимает настройки. Отключите кабель от Mac и подключите снова."),
        "Lambda-Int. H": ("Lambda int. H", "Лямбда-инт. H"),
        "Lambda-Int. L": ("Lambda int. L", "Лямбда-инт. L"),
        "16-Bit H": ("16-bit H", "16 бит H"),
        "16-Bit L": ("16-bit L", "16 бит L"),
        "Schubabschaltung": ("Overrun fuel cut", "Отсечка топлива"),
        "aktiv": ("active", "активна"),
        "aus": ("off", "выкл."),
        "vermutlich": ("probably", "предположительно"),
        "Obere Hälfte einer 16-Bit-Zahl, die sich nur beim Fahren und in Sprüngen ändert. Bedeutung offen.":
            ("Upper half of a 16-bit number that changes only while driving and in jumps. Meaning open.",
             "Старшая половина 16-битного числа, которое меняется только в движении и скачками. Значение неизвестно."),
        "Untere Hälfte einer 16-Bit-Zahl, die sich nur beim Fahren und in Sprüngen ändert. Bedeutung offen.":
            ("Lower half of a 16-bit number that changes only while driving and in jumps. Meaning open.",
             "Младшая половина 16-битного числа, которое меняется только в движении и скачками. Значение неизвестно."),
        "Betriebspkt.": ("Oper. point", "Раб. точка"),
        "Leerlauf": ("Idle", "Хол. ход"),
        "LL-Int. H": ("Idle int. H", "ХХ-инт. H"),
        "LL-Int. L": ("Idle int. L", "ХХ-инт. L"),
        "Zustand": ("State", "Состояние"),
        "Gemisch": ("Mixture", "Смесь"),
        "Vermutlich der Lambda-Integrator, obere Hälfte: pendelt um 128, steigt bei magerer und fällt bei fetter Sonde. Im Schub und bei Vollgas steht er auf 128.":
            ("Probably the lambda integrator, upper half: swings around 128, rises with a lean and falls with a rich sensor. On the overrun and at full throttle it rests at 128.",
             "Вероятно, лямбда-интегратор, старшая половина: колеблется около 128, растёт при бедной и падает при богатой смеси. На принудительном холостом ходу и при полном газе стоит на 128."),
        "Vermutlich der Lambda-Integrator, untere Hälfte: im Schub und bei Vollgas 0.":
            ("Probably the lambda integrator, lower half: 0 on the overrun and at full throttle.",
             "Вероятно, лямбда-интегратор, младшая половина: 0 на принудительном холостом ходу и при полном газе."),
        "Folgt Last und Drehzahl, kein Lernwert.":
            ("Follows load and engine speed, not a learned value.", "Следует за нагрузкой и оборотами, не адаптация."),
        "Vermutlich Leerlaufregelung: steigt mit elektrischen Verbrauchern, steht bei Gas still.":
            ("Probably idle control: rises with electrical loads, stands still with the throttle open.",
             "Вероятно, регулирование холостого хода: растёт с электрической нагрузкой, замирает при нажатом газе."),
        "Vermutlich langsamer Leerlauf-Integrator, obere Hälfte einer 16-Bit-Zahl mit der Zelle daneben.":
            ("Probably the slow idle integrator, upper half of a 16-bit number with the next cell.",
             "Вероятно, медленный интегратор холостого хода, старшая половина 16-битного числа со следующей ячейкой."),
        "Vermutlich langsamer Leerlauf-Integrator, untere Hälfte einer 16-Bit-Zahl mit der Zelle davor.":
            ("Probably the slow idle integrator, lower half of a 16-bit number with the cell before.",
             "Вероятно, медленный интегратор холостого хода, младшая половина 16-битного числа с предыдущей ячейкой."),
        "Zustandsbits; Bit 2 ist vermutlich die Schubabschaltung.":
            ("State bits; bit 2 is probably the overrun fuel cut.", "Биты состояния; бит 2, вероятно, отсечка топлива."),
        "Vermutlich Gemischkorrektur für den Lastpunkt: wandert langsam, 128 ist die Mitte.":
            ("Probably the mixture correction for the load point: drifts slowly, 128 is the centre.",
             "Вероятно, коррекция смеси для точки нагрузки: медленно смещается, 128 — середина."),
        "fett": ("rich", "богатая"),
        "mager": ("lean", "бедная"),
        "Motor aus": ("Engine off", "Двигатель выключен"),
        "Sonde nicht aktiv: Spannung bleibt am Ruhewert":
            ("Sensor not active: voltage stays at its rest value", "Датчик не активен: напряжение остаётся на уровне покоя"),
        "fett in %@ von %@ Messungen":
            ("rich in %@ of %@ readings", "богатая в %@ из %@ измерений"),
        "Soll wechselnd (warm, Leerlauf)":
            ("Nominal: alternating (warm, idle)", "Норма: чередуется (прогрет, холостой ход)"),
        "Aufzeichnung starten":
            ("Start recording", "Начать запись"),
        "Aufzeichnung stoppen":
            ("Stop recording", "Остановить запись"),
        "Marke, z. B. „Licht an“":
            ("Mark, e.g. “lights on”", "Метка, напр. «свет включён»"),
        "Marke setzen":
            ("Set mark", "Поставить метку"),
        "Messungen: %@":
            ("Samples: %@", "Измерений: %@"),
        "Aufzeichnung kopieren":
            ("Copy recording", "Копировать запись"),
        "Sichern …":
            ("Save …", "Сохранить …"),
        "Verwerfen":
            ("Discard", "Отбросить"),
        "Die Aufzeichnung liest die Lernwerte bei jedem Durchgang mit und schreibt sie zusammen mit den Messwerten auf. Am Steuergerät ändert das nichts.":
            ("The recording reads the learned values on every round and writes them down together with the readings. It changes nothing in the control unit.",
             "Запись считывает адаптации на каждом проходе и сохраняет их вместе с показаниями. В блоке управления ничего не меняется."),
        "Aufzeichnung läuft seit %@.":
            ("Recording since %@.", "Запись идёт с %@."),
    ]
}

/// The text in the current language; `%@` and `%.0f` in it are filled from `arguments`.
public func L(_ key: String, _ arguments: CVarArg...) -> String {
    let text = L10n.translated(key)
    return arguments.isEmpty ? text : String(format: text, arguments: arguments)
}
