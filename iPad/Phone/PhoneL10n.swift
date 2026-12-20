import Foundation

/// The languages the texts exist in. German is the language they are written in.
enum Language: String, CaseIterable {
    case de, en, ru
}

/// Picks the language and holds the translations.
///
/// The German text is the key. A text without an entry is shown in German.
enum L10n {
    /// Follows the system (or per-app) language; anything but German and Russian gets English.
    static var language: Language = {
        for identifier in Locale.preferredLanguages {
            if let match = Language(rawValue: String(identifier.prefix(2)).lowercased()) { return match }
        }
        return .en
    }()

    /// Ranges are written with a decimal comma; English wants a point.
    static func decimals(_ text: String) -> String {
        language == .en ? text.replacingOccurrences(of: ",", with: ".") : text
    }

    static func translated(_ key: String) -> String {
        guard language != .de, let entry = table[key] else { return key }
        return language == .en ? entry.0 : entry.1
    }

    static let table: [String: (String, String)] = [
        "Die Werte kommen vom iPad am Diagnosestecker.":
            ("The values come from the iPad at the diagnostic connector.", "Значения приходят с iPad у диагностического разъёма."),
        "%@ – außerhalb Soll":
            ("%@ – out of range", "%@ – вне нормы"),
        "Keine Werte":
            ("No values", "Нет значений"),
        "Live":
            ("Live", "Онлайн"),
        "Die iPad-App am Diagnosestecker öffnen und verbinden.":
            ("Open the iPad app at the diagnostic connector and connect.", "Откройте приложение на iPad у диагностического разъёма и подключитесь."),
        "Soll %@":
            ("Target %@", "Норма %@"),
        "Suche iPad …":
            ("Searching for the iPad …", "Поиск iPad …"),
        "iPad sendet keine Werte":
            ("iPad is not sending values", "iPad не передаёт значения"),
        "iPad ist nicht mit dem Auto verbunden":
            ("iPad is not connected to the car", "iPad не подключён к автомобилю"),
        "Steuergerät wird geweckt …":
            ("Waking the control unit …", "Блок управления пробуждается …"),
        "Keine Verbindung zum Steuergerät":
            ("No connection to the control unit", "Нет связи с блоком управления"),
        "Verbunden":
            ("Connected", "Подключено"),
        "Bluetooth ist ausgeschaltet":
            ("Bluetooth is turned off", "Bluetooth выключен"),
        "Bluetooth ist für diese App nicht erlaubt":
            ("Bluetooth is not allowed for this app", "Bluetooth для этого приложения не разрешён"),
        "Bluetooth fehlt auf diesem Gerät":
            ("This device has no Bluetooth", "На этом устройстве нет Bluetooth"),
    ]
}

/// The text in the current language; `%@` and `%.0f` in it are filled from `arguments`.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let text = L10n.translated(key)
    return arguments.isEmpty ? text : String(format: text, arguments: arguments)
}
