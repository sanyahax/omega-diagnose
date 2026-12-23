import Foundation

public enum OpcomError: Error, CustomStringConvertible, Equatable {
    case noAdapter
    case refused(String)
    case timeout(String)

    public var description: String {
        switch self {
        case .noAdapter: return L("Der OP-COM-Adapter antwortet nicht. Richtiger Anschluss gewählt?")
        case .refused(let what): return L("Der OP-COM-Adapter hat einen Befehl nicht angenommen: %@", what)
        case .timeout(let what): return L("Zeitüberschreitung am OP-COM-Adapter: %@", what)
        }
    }
}

/// A KW71 session carried by an OP-COM adapter (FT232 plus its own controller).
///
/// The adapter does the 5-baud wake-up, the per-byte complements and the idle ACK
/// blocks itself. The host only exchanges frames with it:
/// `[length low][length high][command][data …][sum of all previous bytes]`.
/// An answer carries the command byte plus 0x40. The command set below is what the
/// OP-COM program was recorded sending to a 1993 Omega A C20NE (firmware 1.99).
public final class OpcomSession: DiagnosticSession {
    /// Tried in this order until the adapter answers the serial number request.
    /// A real adapter with firmware 1.99 answered at 500000.
    public static let probeBauds = [500_000, 115_200, 230_400, 460_800, 1_000_000, 57_600, 38_400,
                                    19_200, 9_600, 250_000, 2_000_000, 3_000_000]

    private let link: ByteLink
    public let address: UInt8
    /// The adapter's own serial speed; nil means try the list above.
    public var adapterBaud: Int?
    /// How long to wait for sync and key bytes after one wake-up.
    public var wakeTimeout: TimeInterval = 5
    /// The OP-COM program tries the wake-up three times before giving up.
    public var wakeAttempts = 3
    public var answerTimeout: TimeInterval = 3
    /// Pause after every byte sent to the adapter.
    public var byteGap: TimeInterval = 0.002
    public var trace: ((String) -> Void)?

    public private(set) var keyBytes: (UInt8, UInt8)?
    public private(set) var idStrings: [String] = []
    public private(set) var serialNumber: String?
    public private(set) var firmware: String?

    private var buffer: [UInt8] = []
    private var recent: [[UInt8]] = []

    public init(link: ByteLink, address: UInt8 = 0x10) {
        self.link = link
        self.address = address
    }

    /// macOS names the port after the serial number in the FT232, "OP-COMV2" on these adapters.
    public static func looksLikeOpcom(_ path: String) -> Bool {
        let name = path.uppercased()
        return name.contains("OP_COM") || name.contains("OP-COM") || name.contains("OPCOM")
    }

    // MARK: Session

    public func connect() throws {
        try findAdapter()
        let version = try command([0xAA])
        if version.count >= 3 {
            firmware = String(format: "%X.%02X", version[1], version[2])
            trace?("OP-COM Firmware \(firmware!)")
        }
        // Line and timing setup, replayed as recorded for the engine control unit on pin 7.
        let setup: [[UInt8]] = [
            [0xAC, 0x01], [0x74], [0x73, 0x01, 0x00, 0xFB], [0x73, 0x02, 0x30, 0xEC],
            [0x73, 0x01, 0x50, 0xE7], [0x73, 0x02, 0x50, 0xE7], [0x73, 0x04], [0x82, 0x02], [0x20, 0x07],
        ]
        for step in setup {
            let answer = try command(step)
            guard answer.last == 0 else { throw OpcomError.refused(hex(step) + " → " + hex(answer)) }
        }

        keyBytes = nil
        for _ in 0..<wakeAttempts where keyBytes == nil {
            let answer = try command([0x17, address])
            guard answer.last == 0 else { throw OpcomError.refused(hex([0x17, address]) + " → " + hex(answer)) }
            // F1 announces the wake-up, F0 carries sync byte and key bytes once the control unit answers.
            if let keys = try waitFrame(wakeTimeout, { $0.first == 0xF0 && $0.count >= 4 && $0[1] == 0x55 }) {
                keyBytes = (keys[2], keys[3])
            }
        }
        guard let keyBytes else { throw KW71Error.noSync }
        trace?(String(format: "SYNC 55  KW %02X %02X", keyBytes.0, keyBytes.1))

        // The control unit introduces itself; the adapter acknowledges each block on its own.
        idStrings = try collectAnswers(what: L("Kennung")).filter { $0.title == Title.ascii }.compactMap { idString($0.data) }
    }

    public func request(_ title: UInt8, _ data: [UInt8]) throws -> [Block] {
        try drain()
        // The adapter fills in the block counter itself.
        let length = UInt8(data.count + 3)
        try send([0x18, length, 0x00, title] + data + [Title.end])
        trace?("TX  " + hex([length, 0x00, title] + data + [Title.end]))

        // 7F 78 = queued, 58 = on the wire, FE = the control unit's complements for our block.
        let deadline = Date().addingTimeInterval(answerTimeout)
        while true {
            guard let frame = try readFrame(deadline.timeIntervalSinceNow) else {
                traceRecent()
                throw OpcomError.timeout(L("Block %@ wurde nicht gesendet", hex([title])))
            }
            if frame.first == 0x58, frame.last != 0 { throw OpcomError.refused(hex(frame)) }
            if frame.first == 0x7F, frame.count < 2 || frame[1] != 0x78 { throw OpcomError.refused(hex(frame)) }
            if frame.first == 0xFE, frame.count >= 4, frame[1] == ~length, frame[3] == ~title { break }
        }
        return try collectAnswers(what: L("Antwort auf %@", hex([title])))
    }

    /// The adapter keeps the session alive; reading away its reports is all that is left to do.
    public func keepAlive() throws {
        try drain()
    }

    public func end() throws {
        try drain()
        try send([0x18, 0x03, 0x00, Title.endSession, Title.end])
        _ = try waitFrame(0.5) { $0.first == 0x7F || $0.first == 0x58 }
    }

    /// Blocks from the control unit (FD frames) up to its next plain ACK.
    private func collectAnswers(what: String) throws -> [Block] {
        var answers: [Block] = []
        let deadline = Date().addingTimeInterval(answerTimeout)
        while true {
            guard let frame = try readFrame(deadline.timeIntervalSinceNow) else {
                traceRecent()
                throw OpcomError.timeout(what)
            }
            guard frame.first == 0xFD else { continue }
            guard frame.count >= 5, Int(frame[1]) == frame.count - 2, frame.last == Title.end else {
                throw KW71Error.malformedBlock(hex(frame))
            }
            let block = Block(counter: frame[2], title: frame[3], data: Array(frame[4..<frame.count - 1]))
            if block.title == Title.ack { return answers }
            trace?("RX  " + hex(Array(frame.dropFirst())))
            if block.title == Title.nak { throw KW71Error.rejected }
            answers.append(block)
        }
    }

    // MARK: Adapter frames

    private func findAdapter() throws {
        for baud in adapterBaud.map({ [$0] }) ?? Self.probeBauds {
            try link.setBaud(baud)
            link.sleep(0.05)
            try link.discardInput()
            buffer.removeAll()
            // The OP-COM program opens every session with this frame; it is not answered.
            try send([0xFF, 0xC5, 0x34, 0xDA, 0x2A])
            try send([0xAB])
            if let answer = try waitFrame(0.4, { $0.first == 0xEB }) {
                adapterBaud = baud
                serialNumber = String(decoding: answer.dropFirst().filter { (0x20...0x7E).contains($0) }, as: UTF8.self)
                trace?(L("OP-COM %@ bei %@ Baud", serialNumber ?? "", "\(baud)"))
                return
            }
        }
        traceRecent()
        throw OpcomError.noAdapter
    }

    /// Sends one adapter command and returns its answer frame.
    private func command(_ payload: [UInt8]) throws -> [UInt8] {
        try send(payload)
        guard let answer = try waitFrame(1.0, { $0.first == payload[0] &+ 0x40 }) else {
            throw OpcomError.timeout(L("keine Antwort auf %@", hex(payload)))
        }
        trace?("OP  " + hex(payload) + " → " + hex(answer))
        return answer
    }

    private func send(_ payload: [UInt8]) throws {
        let head = [UInt8(payload.count & 0xFF), UInt8(payload.count >> 8)] + payload
        // The adapter loses bytes that arrive back to back: tested on a real one, a frame sent
        // in one piece is refused (7F 7F 00), the same frame with 2 ms between bytes is answered.
        for byte in head + [head.reduce(0, &+)] {
            try link.write([byte])
            link.sleep(byteGap)
        }
    }

    private func waitFrame(_ timeout: TimeInterval, _ wanted: ([UInt8]) -> Bool) throws -> [UInt8]? {
        let deadline = Date().addingTimeInterval(timeout)
        while let frame = try readFrame(deadline.timeIntervalSinceNow) {
            if wanted(frame) { return frame }
        }
        return nil
    }

    /// What the adapter last reported, written to the log when an answer fails to arrive.
    private func traceRecent() {
        trace?(recent.isEmpty ? L("OP< nichts mehr empfangen") : L("OP< zuletzt: ") + recent.map(hex).joined(separator: " | "))
        if !buffer.isEmpty { trace?(L("OP< unvollständig: ") + hex(buffer)) }
    }

    private func readFrame(_ timeout: TimeInterval) throws -> [UInt8]? {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let frame = nextFrame() {
                recent.append(frame)
                if recent.count > 8 { recent.removeFirst() }
                return frame
            }
            let left = deadline.timeIntervalSinceNow
            guard left > 0 else { return nil }
            if let byte = try link.readByte(timeout: min(left, 0.25)) { buffer.append(byte) }
        }
    }

    /// Takes everything that already arrived, so idle reports do not pile up in the serial buffer.
    private func drain() throws {
        while let byte = try link.readByte(timeout: 0) { buffer.append(byte) }
        while nextFrame() != nil {}
    }

    /// The next frame with a correct checksum; bytes that fit no frame are skipped one at a time.
    private func nextFrame() -> [UInt8]? {
        while buffer.count >= 3 {
            let length = Int(buffer[0]) | Int(buffer[1]) << 8
            guard (1...300).contains(length) else { buffer.removeFirst(); continue }
            guard buffer.count >= length + 3 else { return nil }
            if buffer[0..<length + 2].reduce(0, &+) == buffer[length + 2] {
                let payload = Array(buffer[2..<length + 2])
                buffer.removeFirst(length + 3)
                return payload
            }
            buffer.removeFirst()
        }
        return nil
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
