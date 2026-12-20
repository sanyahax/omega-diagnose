import Foundation
import KW71

struct USBError: Error, CustomStringConvertible {
    let description: String
}

/// The OP-COM adapter on the iPad's USB port, reached through the app's own driver extension.
/// The adapter contains an FT232R; this class sets it up the way a serial port would be.
final class OpcomUSBLink: ByteLink {
    let echoesTx = false
    private var connection: UInt32 = 0
    private var pending: [UInt8] = []

    // FTDI vendor requests.
    private enum Request {
        static let reset: UInt8 = 0
        static let modemControl: UInt8 = 1
        static let flowControl: UInt8 = 2
        static let baudRate: UInt8 = 3
        static let lineSettings: UInt8 = 4
        static let latencyTimer: UInt8 = 9
    }

    init() throws {
        let code = opcom_usb_open(&connection)
        guard code == 0 else {
            throw USBError(description: """
                Kein OP-COM-Adapter gefunden. Steckt er am iPad, und ist der Treiber unter \
                Einstellungen › Apps › Omega Diagnose › Treiber eingeschaltet? (Code \(Self.hex(code)))
                """)
        }
        try control(Request.reset, 0, "Adapter zurücksetzen")
        try control(Request.flowControl, 0, "Flusskontrolle abschalten")
        try control(Request.lineSettings, 8, "8N1 einstellen")
        // Answer after 2 ms instead of 16, so single bytes do not wait in the chip.
        try control(Request.latencyTimer, 2, "Wartezeit einstellen")
        // Same lines as on the Mac: DTR on, RTS off.
        try control(Request.modemControl, 0x0101, "DTR setzen")
        try control(Request.modemControl, 0x0200, "RTS löschen")
    }

    deinit { opcom_usb_close(connection) }

    /// The FT232R divides 3 MHz by a divisor with eighths; the fraction is coded into the top bits.
    static func divisor(baud: Int) -> (value: UInt16, index: UInt16) {
        let eighths = max(8, Int((24_000_000.0 / Double(baud)).rounded()))
        let fractionCode = [0, 3, 2, 4, 1, 5, 6, 7][eighths & 7]
        var encoded = (eighths >> 3) | (fractionCode << 14)
        if encoded == 1 { encoded = 0 }            // 3 Mbaud
        else if encoded == 0x4001 { encoded = 1 }  // 2 Mbaud
        return (UInt16(encoded & 0xFFFF), UInt16((encoded >> 16) & 1))
    }

    func setBaud(_ baud: Int) throws {
        let d = Self.divisor(baud: baud)
        try control(Request.baudRate, d.value, index: d.index, "Baudrate \(baud) setzen")
    }

    func setBreak(_ on: Bool) throws {
        try control(Request.lineSettings, on ? 0x4008 : 0x0008, "Break setzen")
    }

    func write(_ bytes: [UInt8]) throws {
        guard !bytes.isEmpty else { return }
        let code = opcom_usb_send(connection, bytes, UInt32(bytes.count))
        guard code == 0 else { throw USBError(description: "Senden fehlgeschlagen (Code \(Self.hex(code))). Adapter abgezogen?") }
    }

    func readByte(timeout: TimeInterval) throws -> UInt8? {
        if pending.isEmpty {
            var buffer = [UInt8](repeating: 0, count: 64)
            var count: UInt32 = 0
            let code = opcom_usb_receive(connection, UInt32(max(0, timeout) * 1000), &buffer, &count)
            guard code == 0 else { throw USBError(description: "Lesen fehlgeschlagen (Code \(Self.hex(code))). Adapter abgezogen?") }
            pending = Array(buffer.prefix(Int(count)))
        }
        return pending.isEmpty ? nil : pending.removeFirst()
    }

    func discardInput() throws {
        pending.removeAll()
        try control(Request.reset, 1, "Empfangspuffer leeren")
    }

    func sleep(_ seconds: TimeInterval) { usleep(useconds_t(seconds * 1_000_000)) }

    private func control(_ request: UInt8, _ value: UInt16, index: UInt16 = 0, _ what: String) throws {
        let code = opcom_usb_control(connection, request, value, index)
        guard code == 0 else { throw USBError(description: "\(what) fehlgeschlagen (Code \(Self.hex(code))).") }
    }

    private static func hex(_ code: Int32) -> String { String(format: "%08X", UInt32(bitPattern: code)) }
}
