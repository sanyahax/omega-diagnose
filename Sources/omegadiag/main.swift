import Foundation
import KW71

// The command line speaks German only; its own messages are not translated.
L10n.language = .de

let usage = """
omegadiag – KW71-Diagnose für Bosch Motronic (Opel)

Aufruf:
  omegadiag ports
  omegadiag [Optionen] info
  omegadiag [Optionen] dtc
  omegadiag [Optionen] clear-dtc --yes
  omegadiag [Optionen] values
  omegadiag [Optionen] learned
  omegadiag [Optionen] ram <Adresse> <Anzahl>
  omegadiag [Optionen] adc <Kanal>
  omegadiag [Optionen] watch <Adresse> <Anzahl> [--count N]
  omegadiag --port <Pfad> sniff [--out <Datei>]

sniff hört nur mit und sendet nichts: Ein zweites KKL-Kabel hängt an derselben K-Leitung,
während ein anderes Diagnosegerät mit dem Steuergerät spricht. Ende mit Ctrl-C.
Mit --simulate zeigt sniff eine erfundene Sitzung, um die Ausgabe kennenzulernen.

Optionen:
  --port <Pfad>      KKL-Kabel oder OP-COM, z. B. /dev/cu.usbserial-XXXX
  --simulate         simuliertes Steuergerät statt Kabel (erfundene Werte)
  --address <Hex>    5-Baud-Adresse (Standard 10)
  --baud <Zahl>      Baudrate (Standard 9600)
  --no-handshake     Bytes nicht einzeln mit Komplement bestätigen
  --opcom            Anschluss ist ein OP-COM-Adapter (wird am Namen meist selbst erkannt)
  --kw2-ack          Schlüsselbyte 2 mit Komplement beantworten
  --no-echo          Kabel liest die eigenen Sendebytes nicht zurück
  --trace            alle Blöcke als Hex ausgeben
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func number(_ text: String, hex: Bool = false) -> Int? {
    let lower = text.lowercased()
    if lower.hasPrefix("0x") { return Int(lower.dropFirst(2), radix: 16) }
    return Int(lower, radix: hex ? 16 : 10)
}

func hex(_ bytes: [UInt8]) -> String {
    bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
}

var arguments = Array(CommandLine.arguments.dropFirst())

func flag(_ name: String) -> Bool {
    guard let i = arguments.firstIndex(of: name) else { return false }
    arguments.remove(at: i)
    return true
}

func option(_ name: String) -> String? {
    guard let i = arguments.firstIndex(of: name) else { return nil }
    guard i + 1 < arguments.count else { fail("\(name) braucht einen Wert") }
    let value = arguments[i + 1]
    arguments.removeSubrange(i...i + 1)
    return value
}

var config = Config()
let portPath = option("--port")
let simulate = flag("--simulate")
let trace = flag("--trace")
let confirmed = flag("--yes")
let noEcho = flag("--no-echo")
config.byteHandshake = !flag("--no-handshake")
let forceOpcom = flag("--opcom")
config.kw2Ack = flag("--kw2-ack")
if let text = option("--address") {
    guard let value = number(text, hex: true), (0...0x7F).contains(value) else { fail("Ungültige Adresse: \(text)") }
    config.address = UInt8(value)
}
if let text = option("--baud") {
    guard let value = number(text), value > 0 else { fail("Ungültige Baudrate: \(text)") }
    config.baud = value
}
let outPath = option("--out")
let repeatCount = option("--count").map { text -> Int in
    guard let value = number(text), value > 0 else { fail("Ungültige Anzahl: \(text)") }
    return value
}

guard let command = arguments.first else { print(usage); exit(0) }
let parameters = Array(arguments.dropFirst())

if command == "ports" {
    let ports = PosixSerialPort.availablePorts()
    print(ports.isEmpty ? "Kein serielles Gerät gefunden. Kabel eingesteckt, Treiber installiert?" : ports.joined(separator: "\n"))
    exit(0)
}

/// Names of the block titles this program knows; everything else is what sniffing is for.
let titleNames: [UInt8: String] = [
    Title.readRAM: "RAM lesen", Title.clearDTC: "Fehlerspeicher löschen", Title.endSession: "Ende",
    Title.readDTC: "Fehlerspeicher lesen", Title.readADC: "ADC lesen", Title.ack: "ACK", Title.nak: "NAK",
    Title.ascii: "Kennung", Title.adcData: "ADC-Daten", Title.dtcData: "Fehlerdaten", Title.ramData: "RAM-Daten",
]

func describe(_ event: SniffEvent) -> String {
    switch event {
    case .sync(let kw1, let kw2):
        let word = Int(kw1 & 0x7F) | Int(kw2 & 0x7F) << 7
        return String(format: "SYNC 55  Schlüsselbytes %02X %02X (KW%d)", kw1, kw2, word)
    case .kw2Ack(let byte):
        return String(format: "Schlüsselbyte 2 bestätigt mit %02X", byte)
    case .block(let block, let handshake):
        let name = titleNames[block.title] ?? "UNBEKANNT"
        let data = block.data.isEmpty ? "" : "  Daten " + hex(block.data)
        return String(format: "BLOCK  Zähler %02X  Titel %02X (%@)", block.counter, block.title, name) + data
            + (handshake ? "" : "  [ohne Byte-Bestätigung]")
    case .noise(let bytes):
        return "??     " + hex(bytes)
    }
}

if command == "sniff" {
    let sniffer = LineSniffer()
    var file: FileHandle?
    if let outPath {
        FileManager.default.createFile(atPath: outPath, contents: nil)
        guard let handle = FileHandle(forWritingAtPath: outPath) else { fail("Kann \(outPath) nicht anlegen") }
        file = handle
    }
    func emit(_ time: TimeInterval, _ events: [SniffEvent]) {
        for event in events {
            let line = String(format: "%9.3f  ", time) + describe(event)
            print(line)
            file?.write(Data((line + "\n").utf8))
        }
    }
    setvbuf(stdout, nil, _IOLBF, 0)
    do {
        if simulate {
            // An invented session, heard through a tap, to show what the output looks like.
            let ecu = SimulatedECU()
            let tap = TapLink(ecu)
            var clock: TimeInterval = 0
            tap.onByte = { byte in
                clock += 0.002
                emit(clock, sniffer.feed(byte, at: clock))
            }
            print("Simulation: alle Werte sind erfunden.")
            let session = Session(link: tap, config: config)
            try session.connect()
            _ = try Motronic15.poll(session)
            _ = try Motronic15.readFaults(session)
            try session.end()
            emit(clock, sniffer.flush())
            exit(0)
        }
        guard let portPath else { fail("sniff braucht --port <Pfad> (das mithörende KKL-Kabel) oder --simulate") }
        let port = try PosixSerialPort(path: portPath, echoesTx: false)
        try port.setBaud(config.baud)
        try port.discardInput()
        print("Höre auf \(portPath) mit \(config.baud) Baud mit. Es wird nichts gesendet. Ende mit Ctrl-C.")
        let start = Date()
        var quiet = true
        while true {
            let byte = try port.readByte(timeout: 0.3)
            let time = Date().timeIntervalSince(start)
            if let byte {
                quiet = false
                emit(time, sniffer.feed(byte, at: time))
            } else if !quiet {
                // A pause: hand out what is left, so an unfinished rest is not kept back.
                quiet = true
                emit(time, sniffer.flush())
            }
        }
    } catch {
        fail("Fehler: \(error)")
    }
}

func memoryRange() -> (UInt16, UInt8) {
    guard parameters.count == 2,
          let address = number(parameters[0], hex: true), (0...0xFFFF).contains(address),
          let count = number(parameters[1]), (1...13).contains(count)
    else { fail("Erwartet: <Adresse hex> <Anzahl 1–13>") }
    return (UInt16(address), UInt8(count))
}

if command == "clear-dtc" && !confirmed {
    fail("Löscht den Fehlerspeicher im Steuergerät. Zum Bestätigen --yes anhängen.")
}

do {
    let session: DiagnosticSession
    if simulate && forceOpcom {
        let adapter = SimulatedOpcom()
        adapter.address = config.address
        session = OpcomSession(link: adapter, address: config.address)
        print("Simulation (OP-COM): alle Werte sind erfunden.")
    } else if simulate {
        let ecu = SimulatedECU()
        ecu.byteHandshake = config.byteHandshake
        ecu.kw2Ack = config.kw2Ack
        ecu.address = config.address
        session = Session(link: ecu, config: config)
        print("Simulation: alle Werte sind erfunden.")
    } else if let portPath {
        if forceOpcom || OpcomSession.looksLikeOpcom(portPath) {
            let opcom = OpcomSession(link: try PosixSerialPort(path: portPath, echoesTx: false), address: config.address)
            session = opcom
            print("OP-COM-Adapter: Anwahl und Bestätigungen übernimmt der Adapter.")
        } else {
            session = Session(link: try PosixSerialPort(path: portPath, echoesTx: !noEcho), config: config)
        }
    } else {
        fail("Bitte --port <Pfad> oder --simulate angeben. Verfügbare Anschlüsse zeigt: omegadiag ports")
    }

    if trace { session.trace = { print("  " + $0) } }

    print(String(format: "Wecke Steuergerät an Adresse %02X (dauert 2 Sekunden) …", config.address))
    try session.connect()
    if let keys = session.keyBytes, let word = session.keyWord {
        print(String(format: "Verbunden. Schlüsselbytes %02X %02X (KW%d), %d Baud", keys.0, keys.1, word, config.baud))
    }

    switch command {
    case "info":
        print(session.idStrings.isEmpty ? "Keine Kennung gemeldet." : session.idStrings.joined(separator: "\n"))
        if !session.idStrings.isEmpty, !Vehicle.isVerified(idStrings: session.idStrings) { print(Vehicle.unverifiedNotice) }
    case "dtc":
        let faults = try Motronic15.readFaults(session)
        if faults.isEmpty { print("Fehlerspeicher leer.") }
        for fault in faults {
            print("Code \(fault.code): \(fault.title) – \(fault.detail)")
            print("  \(fault.status.joined(separator: ", ")) · roh \(fault.raw)")
        }
    case "clear-dtc":
        try session.clearDTC()
        print("Fehlerspeicher gelöscht.")
    case "values":
        for reading in try Motronic15.poll(session) {
            let mark = reading.inTarget.map { $0 ? "  ✓" : "  ✗ außerhalb" } ?? ""
            print("\(reading.name): \(reading.value) \(reading.unit)" + (reading.target.map { "  [\($0)]" } ?? "") + mark)
        }
    case "learned":
        for block in try Motronic15.readAdaptation(session) {
            print(String(format: "%04X: ", block.address) + hex(block.bytes))
            print("      " + block.bytes.map { String(format: "%3d", $0) }.joined(separator: " "))
        }
    case "ram":
        let (address, count) = memoryRange()
        print(String(format: "%04X: ", address) + hex(try session.readRAM(address: address, count: count)))
    case "adc":
        guard parameters.count == 1, let channel = number(parameters[0], hex: true), (0...0xFF).contains(channel)
        else { fail("Erwartet: <Kanal hex>") }
        print("ADC \(parameters[0]): " + hex(try session.readADC(channel: UInt8(channel))))
    case "watch":
        let (address, count) = memoryRange()
        var round = 0
        while repeatCount.map({ round < $0 }) ?? true {
            print(String(format: "%04X: ", address) + hex(try session.readRAM(address: address, count: count)))
            round += 1
            Thread.sleep(forTimeInterval: 0.2)
        }
    default:
        fail("Unbekannter Befehl: \(command)\n\n" + usage)
    }
    try session.end()
} catch {
    fail("Fehler: \(error)")
}
