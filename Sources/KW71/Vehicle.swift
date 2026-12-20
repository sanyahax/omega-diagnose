/// Which car a control unit belongs to, as far as its identification tells.
///
/// The control unit only reports part and software numbers, never the model, and
/// the Motronic 1.5 of the C20NE was fitted to several Opels. So this is a table of
/// units that were actually seen; an unknown one gets no name.
public enum Vehicle {
    private static let known: [(ids: Set<String>, name: String)] = [
        // Read from a 1993 Omega A with the C20NE. The digits arrive back to front:
        // Bosch 0 261 200 368, software 1 267 357 044, GM 90 351 650 GG.
        (["8630021620", "4407537621", "05615309GG"], "OPEL OMEGA A 2.0i"),
        // The built-in simulation.
        (["SIMULIERT M1.5"], "OPEL OMEGA A 2.0i"),
    ]

    public static func name(idStrings: [String]) -> String? {
        let reported = Set(idStrings.map { $0.filter { !$0.isWhitespace } })
        return known.first { entry in
            !reported.isDisjoint(with: Set(entry.ids.map { $0.filter { !$0.isWhitespace } }))
        }?.name
    }

    /// Whether the readings and learned values were checked against this control unit.
    ///
    /// They are read from fixed memory addresses, which were only confirmed for the
    /// units in the table above. Another Motronic 1.5 answers the same requests, but
    /// its software may keep the values elsewhere.
    public static func isVerified(idStrings: [String]) -> Bool { name(idStrings: idStrings) != nil }

    /// The title line for a connected control unit: the car when it is known,
    /// otherwise a neutral name, because the unit never reports the model.
    public static func title(idStrings: [String]) -> String { name(idStrings: idStrings) ?? unknownTitle }

    public static let unknownTitle = "OPEL MOTRONIC"

    /// Shown wherever values of a unit outside the table are displayed.
    public static var unverifiedNotice: String {
        L("Steuergerät nicht geprüft: Kennung und Fehlerspeicher stimmen, Messwerte und Lernwerte können falsch sein.")
    }

    /// The identification in the form printed on the control unit's label.
    ///
    /// The Motronic 1.5 sends the digits of each number back to front
    /// ("8630021620" for Bosch 0 261 200 368). Checked against the published
    /// numbers of the Omega A unit; anything that fits no known pattern is passed on as it came.
    public static func identification(idStrings: [String]) -> [String] {
        idStrings.map { raw in
            let text = raw.filter { !$0.isWhitespace }
            let digits = String(text.prefix { $0.isNumber }.reversed())
            let suffix = String(text.drop { $0.isNumber })
            func grouped(_ sizes: [Int]) -> String {
                var rest = Substring(digits), parts: [Substring] = []
                for size in sizes { parts.append(rest.prefix(size)); rest = rest.dropFirst(size) }
                return parts.joined(separator: " ")
            }
            if digits.count == 10, digits.hasPrefix("0261"), suffix.isEmpty {
                return "Bosch " + grouped([1, 3, 3, 3])
            }
            if digits.count == 10, digits.hasPrefix("1267"), suffix.isEmpty {
                return L("Software ") + grouped([1, 3, 3, 3])
            }
            if digits.count == 8, digits.hasPrefix("90"), suffix.allSatisfy(\.isLetter) {
                return "GM " + grouped([2, 3, 3]) + (suffix.isEmpty ? "" : " " + suffix)
            }
            return raw
        }
    }
}
