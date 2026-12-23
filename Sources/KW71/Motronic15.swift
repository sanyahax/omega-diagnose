import Foundation

/// One measured value, ready to show.
public struct Reading: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let value: String
    public let unit: String
    /// The undecoded bytes, so a wrong conversion can be spotted at the car.
    public let raw: String
    /// The workshop manual's nominal range, as text; nil when it gives none.
    public var target: String? = nil
    /// Whether the value is inside that range. nil while the range's conditions
    /// (engine warm and idling, say) are not met, so nothing can be said.
    public var inTarget: Bool? = nil
}

/// A stretch of control-unit memory, read as it is.
public struct MemoryBlock: Identifiable, Equatable, Codable {
    public let address: Int
    public let bytes: [UInt8]
    public var id: Int { address }

    public init(address: Int, bytes: [UInt8]) {
        self.address = address
        self.bytes = bytes
    }
}

/// Bosch Motronic 1.5 as fitted to the Opel C20NE / 20NE.
/// Addresses, channels and conversions were worked out from how an existing
/// diagnostic app talks to this control unit; the measured values were since checked on a 1993 Omega A.
public enum Motronic15 {
    public static let address: UInt8 = 0x10
    public static let baud = 9600

    public static func volts(_ raw: UInt8) -> Double { Double(raw) * 5.0 / 255.0 }

    public static func batteryVolts(_ raw: UInt8) -> Double { Double(raw) * 0.0681 }

    private static let temperatureIn: [Double] = [7, 10, 16, 30, 56, 98, 144, 176, 203, 221, 227, 235]
    private static let temperatureOut: [Double] = [0, 11, 24, 45, 70, 101, 133, 157, 189, 218, 234, 235]

    /// The sensor curve is straightened with a 12-point table, then scaled to °C.
    /// The sensors are NTCs, so a high reading means cold: on a real cold engine both
    /// channels read about D6, which the table only turns into a plausible 2–3 °C when
    /// the reading is inverted first. Not yet checked against a thermometer or a warm engine.
    public static func temperature(_ raw: UInt8) -> Double {
        let x = Double(255 - raw)
        var y = temperatureOut[0]
        if x >= temperatureIn.last! {
            y = temperatureOut.last!
        } else if x > temperatureIn[0] {
            let i = temperatureIn.lastIndex { $0 <= x }!
            let span = temperatureIn[i + 1] - temperatureIn[i]
            y = temperatureOut[i] + (x - temperatureIn[i]) * (temperatureOut[i + 1] - temperatureOut[i]) / span
        }
        return (y - 51) * 0.643
    }

    /// The fine byte counts in steps of 10 rpm and saturates at 255; above that the coarse byte (40 rpm) applies.
    /// In memory the coarse byte comes first (003B), the fine byte second (003C).
    public static func rpm(coarse: UInt8, fine: UInt8) -> Double {
        fine < 255 ? Double(fine) * 10 : Double(coarse) * 40
    }

    private static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    /// Reads every known value once. With a `mixture` tracker the list also says rich or lean,
    /// right after the lambda sensor it is derived from.
    public static func poll(_ session: DiagnosticSession, mixture: MixtureTracker? = nil) throws -> [Reading] {
        var readings: [Reading] = []
        var numbers: [String: Double] = [:]

        let block = try session.readRAM(address: 0x003B, count: 6)
        if block.count >= 2 {
            let value = rpm(coarse: block[0], fine: block[1])
            numbers["rpm"] = value
            readings.append(Reading(id: "rpm", name: L("Drehzahl"), value: String(format: "%.0f", value),
                                    unit: L("1/min"), raw: hex(block)))
        }

        func adc(_ channel: UInt8) throws -> (UInt8, String)? {
            let data = try session.readADC(channel: channel)
            // A real control unit answers with two bytes, 00 and the value.
            return data.last.map { ($0, hex(data)) }
        }
        func add(_ id: String, _ name: String, _ channel: UInt8, _ unit: String,
                 _ format: String, _ convert: (UInt8) -> Double, note: ((UInt8) -> String)? = nil) throws {
            guard let (raw, text) = try adc(channel) else { return }
            let extra = note.map { " · " + $0(raw) } ?? ""
            numbers[id] = convert(raw)
            readings.append(Reading(id: id, name: name, value: String(format: format, convert(raw)),
                                    unit: unit, raw: "ADC \(channel): \(text)\(extra)"))
        }

        try add("battery", L("Batteriespannung"), 1, L("V"), "%.1f", batteryVolts)
        try add("coolant", L("Kühlmitteltemperatur"), 3, "°C", "%.0f", temperature)
        try add("intake", L("Ansauglufttemperatur"), 2, "°C", "%.0f", temperature)
        try add("throttle", L("Drosselklappe"), 4, L("V"), "%.2f", volts)
        try add("airflow", L("Luftmengenmesser"), 8, L("V"), "%.2f", volts)
        try add("lambda", L("Lambdasonde / CO-Poti"), 5, L("V"), "%.2f", volts) {
            L("Sonde ≈ %.0f mV", volts($0) * 1000 / 4.9)
        }
        try add("octane", L("Oktanstecker"), 6, L("V"), "%.2f", volts)

        if let raw = try session.readRAM(address: 0x0051, count: 1).first {
            numbers["advance"] = ignitionAdvance(raw)
            readings.append(Reading(id: "advance", name: L("Zündwinkel"), value: String(format: "%.1f", ignitionAdvance(raw)),
                                    unit: L("° v. OT"), raw: "RAM 0051: " + hex([raw])))
        }
        let injection = try session.readRAM(address: 0x005B, count: 2)
        if injection.count == 2 {
            numbers["injection"] = injectionMilliseconds(injection[0], injection[1])
            readings.append(Reading(id: "injection", name: L("Einspritzzeit"), value: String(format: "%.2f", injectionMilliseconds(injection[0], injection[1])),
                                    unit: L("ms"), raw: "RAM 005B: " + hex(injection)))
        }
        var result = readings.map { judged($0, numbers) }
        if let mixture, let sensor = numbers["lambda"], let at = result.firstIndex(where: { $0.id == "lambda" }) {
            let running = (numbers["rpm"] ?? 0) > 0
            let warmIdle = running && (numbers["coolant"] ?? 0) >= 80 && (numbers["throttle"] ?? 0) <= 1.22
            result.insert(mixture.reading(raw: Int((sensor * 51).rounded()), running: running, warmIdle: warmIdle), at: at + 1)
        }
        return result
    }

    /// Adds the nominal values of the Opel test instructions for the C20NE (Tech 1 data list).
    /// Most of them hold only for a warm engine at idle, so a value is judged only then.
    static func judged(_ reading: Reading, _ numbers: [String: Double]) -> Reading {
        guard let value = numbers[reading.id] else { return reading }
        let running = (numbers["rpm"] ?? 0) > 0
        let warmIdle = running && (numbers["coolant"] ?? 0) >= 80 && (numbers["throttle"] ?? 0) <= 1.22
        var result = reading
        func idle(_ range: ClosedRange<Double>, _ text: String) {
            result.target = L("Soll %@ (warm, Leerlauf)", L10n.decimals(text))
            result.inTarget = warmIdle ? range.contains(value) : nil
        }
        switch reading.id {
        case "rpm": idle(720...880, "720–880")
        case "advance": idle(8...12, "8–12")
        case "injection": idle(2.0...2.8, "2,0–2,8")
        case "airflow": idle(0.5...1.5, "0,5–1,5")
        case "battery":
            result.target = running ? L("Soll 13,0–15,9 (Motor läuft)") : L("Soll 11,5–13,5 (Zündung ein)")
            result.inTarget = (running ? 13.0...15.9 : 11.5...13.5).contains(value)
        case "coolant":
            result.target = L("Soll 80–110 (betriebswarm)")
            result.inTarget = value > 110 ? false : (value >= 80 ? true : nil)
        case "intake":
            result.target = L("Soll 10–50 (warm, Leerlauf)")
            result.inTarget = warmIdle ? (10...50).contains(value) : nil
        case "throttle":
            result.target = L("Soll zu 0,15–1,22 · auf 3,90–4,80")
            if value < 0.15 || value > 4.80 { result.inTarget = false }
            else if value <= 1.22 || value >= 3.90 { result.inTarget = true }
        default: break
        }
        return result
    }

    // MARK: Learned values

    /// Where the control unit keeps what it has learned (idle and mixture adaptation).
    /// The four stretches are the ones an existing diagnostic app reads for its
    /// adaptation page; which byte is which value is not known yet.
    public static let adaptationRanges: [(address: Int, count: Int)] =
        [(0x0201, 13), (0x020E, 13), (0x0249, 13), (0x0256, 13)]

    /// Only reads; nothing in the control unit changes.
    public static func readAdaptation(_ session: DiagnosticSession) throws -> [MemoryBlock] {
        try adaptationRanges.map { MemoryBlock(address: $0.address, bytes: try session.readRAM(address: UInt16($0.address), count: UInt8($0.count))) }
    }

    /// What a cell of the learned values probably is: a short name for under the number and a sentence on
    /// how it behaved. Worked out from recordings on a 1993 Omega A (idle, electrical load, 2600 rpm,
    /// a seven-minute drive); none of it is confirmed by documentation.
    public static func cellName(_ address: Int) -> (short: String, detail: String)? {
        switch address {
        case 0x0204, 0x0207, 0x0253: return (L("16-Bit H"), L("Obere Hälfte einer 16-Bit-Zahl, die sich nur beim Fahren und in Sprüngen ändert. Bedeutung offen."))
        case 0x0205, 0x0206, 0x0254: return (L("16-Bit L"), L("Untere Hälfte einer 16-Bit-Zahl, die sich nur beim Fahren und in Sprüngen ändert. Bedeutung offen."))
        case 0x020F: return (L("Lambda-Int. H"), L("Vermutlich der Lambda-Integrator, obere Hälfte: pendelt um 128, steigt bei magerer und fällt bei fetter Sonde. Im Schub und bei Vollgas steht er auf 128."))
        case 0x0210: return (L("Lambda-Int. L"), L("Vermutlich der Lambda-Integrator, untere Hälfte: im Schub und bei Vollgas 0."))
        case 0x0211, 0x0212, 0x0213: return (L("Betriebspkt."), L("Folgt Last und Drehzahl, kein Lernwert."))
        case 0x0250, 0x0255: return (L("Leerlauf"), L("Vermutlich Leerlaufregelung: steigt mit elektrischen Verbrauchern, steht bei Gas still."))
        case 0x0251: return (L("LL-Int. H"), L("Vermutlich langsamer Leerlauf-Integrator, obere Hälfte einer 16-Bit-Zahl mit der Zelle daneben."))
        case 0x0252: return (L("LL-Int. L"), L("Vermutlich langsamer Leerlauf-Integrator, untere Hälfte einer 16-Bit-Zahl mit der Zelle davor."))
        case 0x0261: return (L("Zustand"), L("Zustandsbits; Bit 2 ist vermutlich die Schubabschaltung."))
        case 0x0262: return (L("Gemisch"), L("Vermutlich Gemischkorrektur für den Lastpunkt: wandert langsam, 128 ist die Mitte."))
        default: return nil
        }
    }

    /// Whether the control unit has cut the fuel on the overrun. Bit 2 of the state byte at 0261 was set
    /// in every sample of a drive in which the throttle was closed above about 1500 rpm and the lambda
    /// sensor read no fuel at all, and in no other; that is the whole evidence. Only reads.
    public static func overrunReading(_ session: DiagnosticSession) throws -> Reading? {
        guard let state = try session.readRAM(address: 0x0261, count: 1).first else { return nil }
        return Reading(id: "overrun", name: L("Schubabschaltung"), value: state & 0x04 != 0 ? L("aktiv") : L("aus"), unit: "",
                       raw: "RAM 0261: " + hex([state]) + " · " + L("vermutlich"))
    }

    /// One quick round for a recording: engine speed, throttle and lambda sensor, and the three
    /// stretches of learned values in which cells were seen moving on the car. Six requests
    /// instead of fourteen; the sensor is read right next to the cells that may follow it.
    /// Only reads; nothing in the control unit changes.
    /// `extended` adds the battery voltage and the first stretch, which changes rarely.
    public static func pollRecording(_ session: DiagnosticSession, extended: Bool = false) throws -> (readings: [Reading], blocks: [MemoryBlock]) {
        var readings: [Reading] = []
        let speed = try session.readRAM(address: 0x003B, count: 6)
        if speed.count >= 2 {
            readings.append(Reading(id: "rpm", name: L("Drehzahl"), value: String(format: "%.0f", rpm(coarse: speed[0], fine: speed[1])),
                                    unit: L("1/min"), raw: hex(speed)))
        }
        func adc(_ id: String, _ name: String, _ channel: UInt8) throws {
            let data = try session.readADC(channel: channel)
            guard let raw = data.last else { return }
            readings.append(Reading(id: id, name: name, value: String(format: "%.2f", volts(raw)), unit: L("V"),
                                    raw: "ADC \(channel): " + hex(data)))
        }
        func block(_ index: Int) throws -> MemoryBlock {
            let range = adaptationRanges[index]
            return MemoryBlock(address: range.address, bytes: try session.readRAM(address: UInt16(range.address), count: UInt8(range.count)))
        }
        try adc("throttle", L("Drosselklappe"), 4)
        let idle = try block(2), mixture = try block(3)
        try adc("lambda", L("Lambdasonde / CO-Poti"), 5)
        let regulator = try block(1)
        guard extended else { return (readings, [regulator, idle, mixture]) }
        if let raw = try session.readADC(channel: 1).last {
            readings.append(Reading(id: "battery", name: L("Batteriespannung"), value: String(format: "%.1f", batteryVolts(raw)),
                                    unit: L("V"), raw: ""))
        }
        return (readings, [try block(0), regulator, idle, mixture])
    }

    public static func ignitionAdvance(_ raw: UInt8) -> Double { (144 - Double(raw)) * 0.75 }

    /// Two bytes in steps of 2 µs; includes the injector dead time.
    public static func injectionMilliseconds(_ high: UInt8, _ low: UInt8) -> Double {
        Double(Int(high) << 8 | Int(low)) * 0.002
    }

    // MARK: Fault memory

    public struct Fault: Identifiable, Equatable {
        public let id: Int
        public let code: Int
        public let title: String
        public let detail: String
        public let status: [String]
        /// The whole 5-byte record. The three bytes after the status are operating
        /// data stored with the fault; their meaning is not confirmed on a real car.
        public let raw: String
    }

    private static let faultTexts: [Int: (String, String)] = [
        12: ("Diagnose-Beginn", "Kein Fehler, zeigt nur den Start der Diagnose an."),
        13: ("Lambdasonde", "Signal ändert sich nicht: Unterbrechung oder Sonde kalt/defekt."),
        14: ("Kühlmitteltemperaturfühler", "Spannung zu niedrig: Fühler oder Leitung hat Masseschluss."),
        15: ("Kühlmitteltemperaturfühler", "Spannung zu hoch: Unterbrechung oder Stecker ohne Kontakt."),
        19: ("Kurbelwellensensor", "Falsches oder gestörtes Drehzahlsignal."),
        21: ("Drosselklappenpotentiometer", "Spannung zu hoch: Stecker ab, Masse unterbrochen oder Schluss nach Plus."),
        22: ("Drosselklappenpotentiometer", "Spannung zu niedrig: Masseschluss oder 5-V-Versorgung fehlt."),
        25: ("Einspritzventil", "Spannung zu hoch: Schluss nach Plus oder Wicklung defekt."),
        31: ("Kurbelwellensensor", "Kein Drehzahlsignal. Bei Zündung an und stehendem Motor normal."),
        38: ("Lambdasonde", "Spannung niedrig: mageres Signal oder Masseschluss."),
        39: ("Lambdasonde", "Spannung hoch: fettes Signal oder Schluss nach Plus."),
        44: ("Lambdasonde", "Gemisch zu mager: Falschluft, zu wenig Kraftstoffdruck, Ventil verstopft oder Sonde defekt."),
        45: ("Lambdasonde", "Gemisch zu fett: zu viel Kraftstoffdruck, undichtes Ventil, Tankentlüftung oder Sonde defekt."),
        48: ("Batteriespannung", "Zu niedrig: schwache Batterie, Ladung unzureichend oder schlechter Polkontakt."),
        49: ("Batteriespannung", "Zu hoch: Laderegler überlädt."),
        51: ("Steuergerät", "Fehler im Programmspeicher (PROM)."),
        52: ("Motorkontrollleuchte", "Spannung niedrig: Lampe defekt, Leitung unterbrochen oder Kurzschluss."),
        53: ("Kraftstoffpumpenrelais", "Spannung niedrig: Steuerleitung hat Masseschluss oder Spule kurzgeschlossen."),
        54: ("Kraftstoffpumpenrelais", "Spannung hoch: Steuerleitung unterbrochen oder Schluss nach Plus."),
        55: ("Steuergerät", "Selbsttest (RAM/ROM) fehlgeschlagen: Steuergerät defekt."),
        56: ("Leerlaufsteller", "Spannung hoch: Wicklung kurzgeschlossen oder Schluss nach Plus."),
        57: ("Leerlaufsteller", "Spannung niedrig: Wicklung/Leitung unterbrochen oder Masseschluss."),
        65: ("CO-Potentiometer", "Spannung zu niedrig: Poti oder Leitung hat Masseschluss."),
        66: ("CO-Potentiometer", "Spannung zu hoch: Unterbrechung."),
        67: ("Leerlaufschalter", "Signal falsch: Schalter verstellt, öffnet nicht oder Leitungsfehler."),
        69: ("Ansauglufttemperaturfühler", "Spannung zu niedrig: Fühler oder Leitung hat Masseschluss."),
        71: ("Ansauglufttemperaturfühler", "Spannung zu hoch: Unterbrechung oder Stecker ohne Kontakt."),
        72: ("Volllastschalter", "Signal falsch: Schalter verstellt, schließt nicht oder Leitungsfehler."),
        73: ("Luftmengenmesser", "Signal zu niedrig: Stecker-/Leitungsfehler oder Sensor defekt."),
        74: ("Luftmengenmesser", "Signal zu hoch: Unterbrechung, Leitungsfehler oder Sensor defekt."),
        75: ("Drehmomentsteuerung", "Signal vom Getriebesteuergerät falsch (nur Automatik)."),
    ]

    private static let statusTexts: [(UInt8, String)] = [
        (0x40, "liegt jetzt an"),
        (0x80, "sporadisch, liegt gerade nicht an"),
        (0x20, "verzögert gespeichert"),
        (0x10, "abgasrelevant"),
        (0x08, "ungültiger Betriebsbereich"),
        (0x04, "unzulässiger Wert"),
        (0x02, "Schluss nach Masse"),
        (0x01, "Schluss nach Plus"),
    ]

    /// The fault memory answer is a run of 5-byte records: code, status bits and three
    /// bytes of stored operating data. Code 0 marks an empty slot; an empty memory
    /// answers with a single 00. A real Motronic 1.5 sent 1F 60 C2 EE 14 for code 31.
    public static func decodeFaults(_ bytes: [UInt8]) -> [Fault] {
        var faults: [Fault] = []
        var offset = 0
        while offset + 5 <= bytes.count {
            let record = Array(bytes[offset..<offset + 5])
            offset += 5
            guard record[0] != 0 else { continue }
            let code = Int(record[0])
            let text = faultTexts[code].map { (L($0.0), L($0.1)) }
                ?? (L("Unbekannter Fehlercode"), L("Für Code %@ ist kein Text hinterlegt.", "\(code)"))
            let status = statusTexts.filter { record[1] & $0.0 != 0 }.map { L($0.1) }
            faults.append(Fault(id: faults.count, code: code, title: text.0, detail: text.1,
                                status: status.isEmpty ? [L("dauerhaft gespeichert")] : status,
                                raw: hex(record)))
        }
        return faults
    }

    public static func readFaults(_ session: DiagnosticSession) throws -> [Fault] {
        decodeFaults(try session.readDTCRaw().flatMap { $0 })
    }
}
