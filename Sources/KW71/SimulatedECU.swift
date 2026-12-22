import Foundation

/// A stand-in control unit that speaks KW71, so the program can be tried without a car.
/// All values it returns are invented.
public final class SimulatedECU: ByteLink {
    public let echoesTx = true
    public var address: UInt8 = 0x10
    public var byteHandshake = true
    public var kw2Ack = false
    public var idBlocks = ["SIMULIERT M1.5", "C20NE"]
    public var ram: [UInt8] = (0..<1024).map { UInt8($0 & 0xFF) }
    public var faults: [[UInt8]] = [[13, 0x40, 22, 203, 0], [73, 0x82, 60, 200, 0]]
    /// Makes the values look like an idling engine instead of a fixed test pattern.
    public var animated = false {
        didSet {
            guard animated else { return }
            ram[0x3B] = 22
            ram[0x3C] = 88
            ram[0x51] = 128
            ram[0x5B] = 0x06
            ram[0x5C] = 0x40
        }
    }

    private var rx: [UInt8] = []
    private var breakOn = false
    private var wakeBits: [Bool]?
    private var wakePending = false
    private var waitingForKw2Ack = false

    private var counter: UInt8 = 0
    private var outgoing: [UInt8] = []
    private var awaitedComplement: UInt8?
    private var incoming: [UInt8] = []
    private var queued: [(UInt8, [UInt8])] = []

    public init() {}

    // MARK: ByteLink

    public func setBaud(_ baud: Int) {}

    public func setBreak(_ on: Bool) {
        if on && wakeBits == nil { wakeBits = [] }
        breakOn = on
    }

    public func sleep(_ seconds: TimeInterval) {
        guard seconds >= 0.15, wakeBits != nil else { return }
        wakeBits!.append(!breakOn)
        guard wakeBits!.count == 10 else { return }
        let bits = wakeBits!
        wakeBits = nil
        var value: UInt8 = 0
        for i in 0..<7 where bits[i + 1] { value |= 1 << UInt8(i) }
        wakePending = !bits[0] && bits[9] && value == address & 0x7F
    }

    public func discardInput() { rx.removeAll() }

    public func readByte(timeout: TimeInterval) -> UInt8? {
        if wakePending {
            wakePending = false
            counter = 0
            rx += [0x55, 0xC7, 0x80]
            queued = idBlocks.map { (Title.ascii, Array($0.utf8)) }
            if kw2Ack { waitingForKw2Ack = true } else { sendNext() }
        }
        // Without the answer to key byte 2 it starts over, like a real one.
        if rx.isEmpty && waitingForKw2Ack { rx += [0x55, 0xC7, 0x80] }
        return rx.isEmpty ? nil : rx.removeFirst()
    }

    public func write(_ bytes: [UInt8]) {
        for byte in bytes {
            rx.append(byte)
            if waitingForKw2Ack {
                waitingForKw2Ack = false
                if byte == ~UInt8(0x80) { sendNext() }
            } else if let expected = awaitedComplement {
                awaitedComplement = nil
                if byte == expected { pump() } else { outgoing.removeAll() }
            } else {
                accept(byte)
            }
        }
    }

    // MARK: Protocol

    private func accept(_ byte: UInt8) {
        incoming.append(byte)
        let complete = incoming.count == Int(incoming[0]) + 1
        if byteHandshake && !complete { rx.append(~byte) }
        guard complete else { return }
        let block = incoming
        incoming.removeAll()
        guard block.count >= 4, block.last == Title.end else { return }
        counter = block[1]
        handle(title: block[2], data: Array(block[3..<block.count - 1]))
    }

    private func handle(title: UInt8, data: [UInt8]) {
        if title == Title.endSession {
            queued.removeAll()
            return
        }
        if title != Title.ack { queued = answers(title: title, data: data) }
        sendNext()
    }

    /// What the control unit sends back for one request block, before its closing ACK.
    public func answers(title: UInt8, data: [UInt8]) -> [(UInt8, [UInt8])] {
        switch title {
        case Title.ack, Title.endSession:
            return []
        case Title.readRAM where data.count == 3:
            let start = Int(data[1]) << 8 | Int(data[2])
            let end = start + Int(data[0])
            return end <= ram.count ? [(Title.ramData, Array(ram[start..<end]))] : [(Title.nak, [])]
        case Title.readADC where data.count == 1:
            return [(Title.adcData, [0x00, adcValue(data[0])])]
        case Title.readDTC:
            return faults.map { (Title.dtcData, $0) }
        case Title.clearDTC:
            faults.removeAll()
            return []
        default:
            return [(Title.nak, [])]
        }
    }

    private func adcValue(_ channel: UInt8) -> UInt8 {
        guard animated else { return 0x80 }
        let idle: [UInt8: UInt8] = [1: 203, 2: 175, 3: 74, 4: 28, 5: 110, 6: 150, 8: 60]
        let jitter = Int.random(in: -2...2)
        ram[0x3C] = UInt8(clamping: 88 + Int.random(in: -3...3))
        return UInt8(clamping: Int(idle[channel] ?? 0) + (channel == 5 ? jitter * 20 : jitter))
    }

    private func sendNext() {
        let (title, data) = queued.isEmpty ? (Title.ack, []) : queued.removeFirst()
        counter &+= 1
        outgoing = Block(counter: counter, title: title, data: data).bytes
        pump()
    }

    private func pump() {
        while !outgoing.isEmpty {
            let byte = outgoing.removeFirst()
            rx.append(byte)
            if byteHandshake && !outgoing.isEmpty {
                awaitedComplement = ~byte
                return
            }
        }
    }
}
