import Foundation

/// One KW71 block: length byte, counter, title, data, end marker 0x03.
public struct Block: Equatable {
    public var counter: UInt8
    public var title: UInt8
    public var data: [UInt8]

    public init(counter: UInt8, title: UInt8, data: [UInt8] = []) {
        self.counter = counter
        self.title = title
        self.data = data
    }

    /// The bytes on the wire. The length byte counts everything after itself.
    public var bytes: [UInt8] { [UInt8(data.count + 3), counter, title] + data + [Title.end] }
}

public enum Title {
    public static let readRAM: UInt8 = 0x01
    public static let clearDTC: UInt8 = 0x05
    public static let endSession: UInt8 = 0x06
    public static let readDTC: UInt8 = 0x07
    public static let readADC: UInt8 = 0x08
    public static let ack: UInt8 = 0x09
    public static let nak: UInt8 = 0x0A
    public static let ascii: UInt8 = 0xF6
    public static let adcData: UInt8 = 0xFB
    public static let dtcData: UInt8 = 0xFC
    public static let ramData: UInt8 = 0xFE
    public static let end: UInt8 = 0x03
}

public enum KW71Error: Error, CustomStringConvertible, Equatable {
    case noSync
    case timeout(String)
    case echoMismatch(sent: UInt8, got: UInt8?)
    case badComplement(sent: UInt8, got: UInt8?)
    case malformedBlock(String)
    case rejected
    case missingAnswer(expected: UInt8)

    public var description: String {
        func hex(_ b: UInt8?) -> String { b.map { String(format: "%02X", $0) } ?? L("nichts") }
        switch self {
        case .noSync: return L("Keine Antwort vom Steuergerät (Sync-Byte 0x55 fehlt). Zündung an? Adresse und Baudrate richtig?")
        case .timeout(let what): return L("Zeitüberschreitung: %@", what)
        case .echoMismatch(let s, let g): return L("Kabel-Echo falsch: gesendet %@, gelesen %@", hex(s), hex(g))
        case .badComplement(let s, let g): return L("Steuergerät hat Byte %@ nicht bestätigt (gelesen %@)", hex(s), hex(g))
        case .malformedBlock(let why): return L("Ungültiger Block: %@", why)
        case .rejected: return L("Steuergerät hat den Befehl abgelehnt (NAK)")
        case .missingAnswer(let t): return L("Antwortblock mit Titel %@ fehlt", hex(t))
        }
    }
}

/// What the program needs from a connection to the control unit, whichever adapter carries it.
public protocol DiagnosticSession: AnyObject {
    /// Receives one line per block or event; meant for a raw log at the car.
    var trace: ((String) -> Void)? { get set }
    var keyBytes: (UInt8, UInt8)? { get }
    var idStrings: [String] { get }
    func connect() throws
    /// Sends one block and returns everything the control unit answers before its closing ACK.
    func request(_ title: UInt8, _ data: [UInt8]) throws -> [Block]
    func keepAlive() throws
    func end() throws
}

extension DiagnosticSession {
    /// The key word as a number, with the parity bits removed (71 for KW71).
    public var keyWord: Int? {
        keyBytes.map { Int($0.0 & 0x7F) | Int($0.1 & 0x7F) << 7 }
    }

    public func request(_ title: UInt8) throws -> [Block] { try request(title, []) }

    public func readRAM(address: UInt16, count: UInt8) throws -> [UInt8] {
        let answers = try request(Title.readRAM, [count, UInt8(address >> 8), UInt8(address & 0xFF)])
        guard let block = answers.first(where: { $0.title == Title.ramData }) else {
            throw KW71Error.missingAnswer(expected: Title.ramData)
        }
        return block.data
    }

    public func readADC(channel: UInt8) throws -> [UInt8] {
        let answers = try request(Title.readADC, [channel])
        guard let block = answers.first(where: { $0.title == Title.adcData }) else {
            throw KW71Error.missingAnswer(expected: Title.adcData)
        }
        return block.data
    }

    /// The undecoded fault memory, one entry per answer block.
    public func readDTCRaw() throws -> [[UInt8]] {
        try request(Title.readDTC).filter { $0.title == Title.dtcData }.map(\.data)
    }

    public func clearDTC() throws {
        _ = try request(Title.clearDTC)
    }
}

/// The printable text of an identification block; nil for filler blocks such as FF FF FF.
func idString(_ data: [UInt8]) -> String? {
    let text = String(decoding: data.filter { (0x20...0x7E).contains($0) }, as: UTF8.self)
        .trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : text
}

public struct Config {
    /// 5-baud wake-up address of the control unit.
    public var address: UInt8 = 0x10
    public var baud: Int = 9600
    /// The receiver answers every byte except the end marker with its complement.
    /// Seen on a real Motronic 1.5 (recorded through an OP-COM adapter).
    public var byteHandshake = true
    /// The tester answers key byte 2 with its complement before the first block.
    public var kw2Ack = false
    public var interByteDelay: TimeInterval = 0.005
    public var turnaroundDelay: TimeInterval = 0.02
    public var byteTimeout: TimeInterval = 1.0
    public var blockTimeout: TimeInterval = 2.0

    public init() {}
}

public final class Session: DiagnosticSession {
    private let link: ByteLink
    public let config: Config
    public var trace: ((String) -> Void)?

    private var lastCounter: UInt8 = 0
    public private(set) var keyBytes: (UInt8, UInt8)?
    public private(set) var idStrings: [String] = []

    public init(link: ByteLink, config: Config = Config()) {
        self.link = link
        self.config = config
    }

    // MARK: Connection

    public func connect() throws {
        lastCounter = 0
        try link.setBaud(config.baud)
        try link.discardInput()
        try sendFiveBaud(config.address)
        try link.discardInput()

        var sync: UInt8?
        let deadline = Date().addingTimeInterval(2.0)
        repeat {
            sync = try link.readByte(timeout: 0.5)
        } while sync != 0x55 && sync != nil && Date() < deadline
        guard sync == 0x55 else { throw KW71Error.noSync }

        let kw1 = try read(config.byteTimeout, L("Schlüsselbyte 1"))
        let kw2 = try read(config.byteTimeout, L("Schlüsselbyte 2"))
        keyBytes = (kw1, kw2)
        trace?(String(format: "SYNC 55  KW %02X %02X", kw1, kw2))
        if config.kw2Ack {
            link.sleep(0.03)
            try transmit(~kw2)
        }

        // Some control units wait for the complement of key byte 2 and repeat sync and key
        // bytes until it comes. A block never starts with 55, so the repeat is unmistakable.
        var first: UInt8?
        if !config.kw2Ack {
            let byte = try read(config.blockTimeout, L("Blockanfang"))
            if byte == 0x55 {
                _ = try read(config.byteTimeout, L("Schlüsselbyte 1"))
                let again = try read(config.byteTimeout, L("Schlüsselbyte 2"))
                link.sleep(0.03)
                try transmit(~again)
                trace?(String(format: "SYNC 55  (wiederholt)  KW2-ACK %02X", ~again))
            } else {
                first = byte
            }
        }

        // The control unit introduces itself with ASCII blocks until it sends a plain ACK.
        idStrings = try collectAnswers(first: first).filter { $0.title == Title.ascii }.compactMap { idString($0.data) }
    }

    /// 7 data bits, odd parity, one stop bit at 5 baud, bit-banged with the break line.
    private func sendFiveBaud(_ address: UInt8) throws {
        let seven = address & 0x7F
        let parity: UInt8 = seven.nonzeroBitCount % 2 == 0 ? 0x80 : 0
        let frame = seven | parity
        trace?(String(format: "5-BAUD %02X", address))
        try link.setBreak(true)
        link.sleep(0.2)
        for bit in 0..<8 {
            try link.setBreak(frame >> UInt8(bit) & 1 == 0)
            link.sleep(0.2)
        }
        try link.setBreak(false)
        link.sleep(0.2)
    }

    // MARK: Requests

    public func keepAlive() throws {
        _ = try request(Title.ack, [])
    }

    public func end() throws {
        try send(Title.endSession, [])
    }

    public func request(_ title: UInt8, _ data: [UInt8]) throws -> [Block] {
        try send(title, data)
        return try collectAnswers()
    }

    private func collectAnswers(first: UInt8? = nil) throws -> [Block] {
        var answers: [Block] = []
        var first = first
        while true {
            let block = try receive(first: first)
            first = nil
            if block.title == Title.ack { return answers }
            if block.title == Title.nak { throw KW71Error.rejected }
            answers.append(block)
            try send(Title.ack, [])
        }
    }

    // MARK: Blocks and bytes

    private func send(_ title: UInt8, _ data: [UInt8]) throws {
        lastCounter &+= 1
        let block = Block(counter: lastCounter, title: title, data: data)
        let bytes = block.bytes
        link.sleep(config.turnaroundDelay)
        for (i, byte) in bytes.enumerated() {
            try transmit(byte)
            if i == bytes.count - 1 { break }
            if config.byteHandshake {
                let answer = try link.readByte(timeout: config.byteTimeout)
                guard answer == ~byte else { throw KW71Error.badComplement(sent: byte, got: answer) }
            } else {
                link.sleep(config.interByteDelay)
            }
        }
        trace?("TX  " + hex(bytes))
    }

    /// `first` is the length byte when the caller has already read it.
    private func receive(first: UInt8? = nil) throws -> Block {
        let length = try first ?? read(config.blockTimeout, L("Blockanfang"))
        guard length >= 3 else { throw KW71Error.malformedBlock(L("Länge %@", "\(length)")) }
        if config.byteHandshake { try transmit(~length) }
        var body: [UInt8] = []
        for i in 0..<Int(length) {
            let byte = try read(config.byteTimeout, L("Byte %@ von %@", "\(i + 1)", "\(length)"))
            body.append(byte)
            if config.byteHandshake && i < Int(length) - 1 { try transmit(~byte) }
        }
        trace?("RX  " + hex([length] + body))
        guard body.last == Title.end else {
            throw KW71Error.malformedBlock(L("Endmarke 03 fehlt"))
        }
        lastCounter = body[0]
        return Block(counter: body[0], title: body[1], data: Array(body[2..<body.count - 1]))
    }

    private func transmit(_ byte: UInt8) throws {
        try link.write([byte])
        guard link.echoesTx else { return }
        let echo = try link.readByte(timeout: 0.2)
        guard echo == byte else { throw KW71Error.echoMismatch(sent: byte, got: echo) }
    }

    private func read(_ timeout: TimeInterval, _ what: String) throws -> UInt8 {
        guard let byte = try link.readByte(timeout: timeout) else { throw KW71Error.timeout(what) }
        return byte
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
