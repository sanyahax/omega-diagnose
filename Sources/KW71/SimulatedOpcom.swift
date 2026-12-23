import Foundation

/// A stand-in OP-COM adapter with a control unit behind it. It answers the adapter
/// frames the way the recorded sessions show; the measured values are invented.
public final class SimulatedOpcom: ByteLink {
    public let echoesTx = false
    public var address: UInt8 = 0x10
    /// The adapter only understands frames sent at this speed.
    public var adapterBaud = 500_000
    public let ecu = SimulatedECU()
    /// As recorded from a real control unit: three text blocks and one filler block.
    public var idBlocks: [[UInt8]] = [Array("8630021620".utf8), Array("SIMULIERT".utf8),
                                      Array("C20NE".utf8), [0xFF, 0xFF, 0xFF]]

    private var baud = 0
    private var rx: [UInt8] = []
    private var incoming: [UInt8] = []
    private var active = false
    private var counter: UInt8 = 0

    public init() {}

    public func setBaud(_ baud: Int) { self.baud = baud }
    public func setBreak(_ on: Bool) {}
    public func sleep(_ seconds: TimeInterval) {}
    public func discardInput() { rx.removeAll() }

    public func readByte(timeout: TimeInterval) -> UInt8? {
        // While a session is open the adapter keeps exchanging ACK blocks and reports each one.
        if rx.isEmpty && active && timeout > 0 {
            testerAck(stale: Title.end)
            ecuBlock(Title.ack, [])
        }
        return rx.isEmpty ? nil : rx.removeFirst()
    }

    /// An adapter that hangs: it takes bytes and answers nothing until it is restarted.
    public var deaf = false

    public func write(_ bytes: [UInt8]) {
        guard baud == adapterBaud, !deaf else { return }
        incoming += bytes
        while incoming.count >= 3 {
            let length = Int(incoming[0]) | Int(incoming[1]) << 8
            guard incoming.count >= length + 3 else { return }
            let payload = Array(incoming[2..<length + 2])
            let valid = incoming[0..<length + 2].reduce(0, &+) == incoming[length + 2]
            incoming.removeFirst(length + 3)
            if valid && !payload.isEmpty { handle(payload) }
        }
    }

    private func handle(_ p: [UInt8]) {
        switch p[0] {
        case 0xFF: break
        case 0xAB: emit([0xEB] + Array("OI123456-1234".utf8))
        case 0xAA: emit([0xEA, 0x01, 0x99])
        case 0x74: emit([0xB4, 0x75, 0x00])
        case 0xAC, 0x73, 0x82, 0x20: emit([p[0] &+ 0x40, p.count > 1 ? p[1] : 0, 0x00])
        case 0x17 where p.count == 2:
            emit([0x57, p[1], 0x00])
            guard p[1] == address else { return }
            emit([0xF1, 0x30, 0x00])
            emit([0xF0, 0x55, 0xC7, 0x80])
            counter = 0
            active = true
            for block in idBlocks {
                ecuBlock(Title.ascii, block)
                testerAck(stale: block[0])
            }
            ecuBlock(Title.ack, [])
        case 0x18 where p.count >= 5:
            emit([0x7F, 0x78, 0x04])
            guard active else { return }
            let length = p[1], title = p[3], data = Array(p[4..<p.count - 1])
            emit([0x58, length, 0x00])
            counter &+= 1
            emit([0xFE, ~length, ~counter, ~title, Title.end])
            if title == Title.endSession {
                active = false
                return
            }
            for (answerTitle, answerData) in ecu.answers(title: title, data: data) {
                ecuBlock(answerTitle, answerData)
                testerAck(stale: answerData.first ?? Title.end)
            }
            ecuBlock(Title.ack, [])
        default:
            emit([0x7F, p[0], 0x11])
        }
    }

    /// One block from the control unit, reported as an FD frame.
    private func ecuBlock(_ title: UInt8, _ data: [UInt8]) {
        counter &+= 1
        emit([0xFD] + Block(counter: counter, title: title, data: data).bytes)
    }

    /// The adapter's own ACK block, reported as the complements the control unit sent back.
    private func testerAck(stale: UInt8) {
        counter &+= 1
        emit([0xFE, ~UInt8(3), ~counter, ~Title.ack, stale])
    }

    private func emit(_ payload: [UInt8]) {
        let head = [UInt8(payload.count & 0xFF), UInt8(payload.count >> 8)] + payload
        rx += head + [head.reduce(0, &+)]
    }
}
