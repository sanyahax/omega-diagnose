import Foundation

/// What a listener on the K-line saw. It only reads; nothing is ever sent.
public enum SniffEvent: Equatable {
    /// The control unit answered a wake-up: sync byte 0x55 and its two key bytes.
    case sync(kw1: UInt8, kw2: UInt8)
    /// The tester answered key byte 2 with its complement.
    case kw2Ack(UInt8)
    /// One complete block. `handshake` tells whether every byte was answered with its complement.
    case block(Block, handshake: Bool)
    /// Bytes that fit no block, as they came.
    case noise([UInt8])
}

/// Splits the bytes heard on the K-line into KW71 blocks.
///
/// A listener hears both sides on the one wire and cannot tell who sent a byte. With the
/// per-byte handshake of the Motronic 1.5 every byte except the end marker is followed by
/// its complement from the other side; those are recognised and left out of the block.
/// The 5-baud wake-up itself cannot be read at 9600 baud and shows up as noise.
public final class LineSniffer {
    /// A pause this long ends whatever was being collected.
    public var gap: TimeInterval

    private enum State {
        case idle
        case keys([UInt8])
        case block(length: Int, body: [UInt8], awaited: UInt8?, handshake: Bool?)
    }

    private var state = State.idle
    private var raw: [UInt8] = []
    private var lastTime: TimeInterval?
    private var lastKw2: UInt8?

    public init(gap: TimeInterval = 0.25) {
        self.gap = gap
    }

    /// Takes the next byte and returns what it completed, if anything.
    public func feed(_ byte: UInt8, at time: TimeInterval) -> [SniffEvent] {
        var events: [SniffEvent] = []
        let pause = lastTime.map { time - $0 } ?? .infinity
        lastTime = time
        if pause > gap { events += flush() }
        events += take(byte)
        return events
    }

    /// Hands out an unfinished rest, for the end of a recording or after a pause.
    public func flush() -> [SniffEvent] {
        defer {
            state = .idle
            raw = []
            lastKw2 = nil
        }
        return raw.isEmpty ? [] : [.noise(raw)]
    }

    private func take(_ byte: UInt8) -> [SniffEvent] {
        switch state {
        case .idle:
            if let kw2 = lastKw2 {
                lastKw2 = nil
                if byte == ~kw2 { return [.kw2Ack(byte)] }
            }
            if byte == 0x55 {
                raw = [byte]
                state = .keys([])
                return []
            }
            // A block is at least counter, title and end marker.
            guard byte >= 3 else { return [.noise([byte])] }
            raw = [byte]
            state = .block(length: Int(byte), body: [], awaited: byte, handshake: nil)
            return []

        case .keys(var keys):
            raw.append(byte)
            keys.append(byte)
            guard keys.count == 2 else {
                state = .keys(keys)
                return []
            }
            state = .idle
            raw = []
            lastKw2 = keys[1]
            return [.sync(kw1: keys[0], kw2: keys[1])]

        case .block(let length, var body, let awaited, var handshake):
            raw.append(byte)
            if let awaited, handshake != false {
                if byte == ~awaited {
                    state = .block(length: length, body: body, awaited: nil, handshake: true)
                    return []
                }
                if handshake == true {
                    // The complement is missing: give up on this block and start over with this byte.
                    let broken = Array(raw.dropLast())
                    state = .idle
                    raw = []
                    return [.noise(broken)] + take(byte)
                }
                handshake = false
            }
            body.append(byte)
            guard body.count == length else {
                state = .block(length: length, body: body, awaited: handshake == false ? nil : byte, handshake: handshake)
                return []
            }
            let all = raw
            state = .idle
            raw = []
            guard body.last == Title.end else { return [.noise(all)] }
            let block = Block(counter: body[0], title: body[1], data: Array(body[2..<(body.count - 1)]))
            return [.block(block, handshake: handshake ?? false)]
        }
    }
}

/// Passes everything through to another link and notes each byte once, in the order
/// a listener on the wire would hear it. Used to try the sniffer without a car.
public final class TapLink: ByteLink {
    private let inner: ByteLink
    private var echoes: [UInt8] = []
    public var onByte: ((UInt8) -> Void)?

    public init(_ inner: ByteLink) {
        self.inner = inner
    }

    public var echoesTx: Bool { inner.echoesTx }
    public func setBaud(_ baud: Int) throws { try inner.setBaud(baud) }
    public func setBreak(_ on: Bool) throws { try inner.setBreak(on) }
    public func discardInput() throws { try inner.discardInput() }
    public func sleep(_ seconds: TimeInterval) { inner.sleep(seconds) }

    public func write(_ bytes: [UInt8]) throws {
        try inner.write(bytes)
        for byte in bytes {
            onByte?(byte)
            if inner.echoesTx { echoes.append(byte) }
        }
    }

    public func readByte(timeout: TimeInterval) throws -> UInt8? {
        guard let byte = try inner.readByte(timeout: timeout) else { return nil }
        // The cable's own echo is the byte already noted, not a second one on the wire.
        if echoes.first == byte {
            echoes.removeFirst()
        } else {
            onByte?(byte)
        }
        return byte
    }
}
