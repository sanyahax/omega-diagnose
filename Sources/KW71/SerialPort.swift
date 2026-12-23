import Foundation

public enum SerialError: Error, CustomStringConvertible {
    case open(String, Int32)
    case io(String, Int32)
    case stuck

    public var description: String {
        switch self {
        case .open(let path, let code): return L("Kann %@ nicht öffnen: %@", path, String(cString: strerror(code)))
        case .stuck: return L("Der Adapter hängt am USB und nimmt keine Einstellungen an. Kabel am Mac abziehen und neu einstecken.")
        case .io(let what, let code): return L("%@ fehlgeschlagen: %@", what, String(cString: strerror(code)))
        }
    }
}

// ioctl request codes that Swift cannot import from the C macros.
private let kTIOCSBRK: UInt = 0x2000_747B
private let kTIOCCBRK: UInt = 0x2000_747A
private let kTIOCMBIS: UInt = 0x8004_746C
private let kTIOCMBIC: UInt = 0x8004_746B
private let kIOSSIOSPEED: UInt = 0x8008_5402
private let kTIOCM_DTR: Int32 = 0x002
private let kTIOCM_RTS: Int32 = 0x004

/// A USB KKL cable (FT232 / CH340) as it appears under /dev/cu.*.
public final class PosixSerialPort: ByteLink {
    private let fd: Int32
    public let echoesTx: Bool

    public static func availablePorts() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? []
        return names.filter { $0.hasPrefix("cu.") && !$0.contains("Bluetooth") && !$0.contains("debug") }
            .sorted().map { "/dev/" + $0 }
    }

    public init(path: String, echoesTx: Bool = true) throws {
        self.echoesTx = echoesTx
        fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { throw SerialError.open(path, errno) }
        var t = termios()
        guard tcgetattr(fd, &t) == 0 else { throw SerialError.io("tcgetattr", errno) }
        cfmakeraw(&t)
        t.c_cflag |= tcflag_t(CLOCAL | CREAD | CS8)
        t.c_cflag &= ~tcflag_t(PARENB | CSTOPB | CRTSCTS)
        guard tcsetattr(fd, TCSANOW, &t) == 0 else {
            // Seen on a real OP-COM adapter: its USB chip stops answering the Mac, and then every program
            // gets "Invalid argument" here, the system's own stty included. Only pulling the cable helped.
            let code = errno
            throw code == EINVAL ? SerialError.stuck : SerialError.io("tcsetattr", code)
        }
        // Most KKL cables power their level shifter from DTR; RTS low keeps the L-line idle.
        var dtr = kTIOCM_DTR, rts = kTIOCM_RTS
        _ = ioctl(fd, kTIOCMBIS, &dtr)
        _ = ioctl(fd, kTIOCMBIC, &rts)
    }

    deinit { close(fd) }

    public func setBaud(_ baud: Int) throws {
        var speed = speed_t(baud)
        guard ioctl(fd, kIOSSIOSPEED, &speed) == 0 else { throw SerialError.io(L("Baudrate %@ setzen", "\(baud)"), errno) }
    }

    public func setBreak(_ on: Bool) throws {
        guard ioctl(fd, on ? kTIOCSBRK : kTIOCCBRK) == 0 else { throw SerialError.io(L("Break setzen"), errno) }
    }

    public func write(_ bytes: [UInt8]) throws {
        var offset = 0
        while offset < bytes.count {
            let n = bytes[offset...].withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
            if n > 0 { offset += n; continue }
            if n < 0 && errno != EAGAIN && errno != EINTR { throw SerialError.io(L("Schreiben zum Gerät"), errno) }
            usleep(500)
        }
        tcdrain(fd)
    }

    public func readByte(timeout: TimeInterval) throws -> UInt8? {
        var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = poll(&p, 1, Int32(max(0, timeout) * 1000))
        if ready < 0 && errno != EINTR { throw SerialError.io("poll", errno) }
        guard ready > 0 else { return nil }
        var byte: UInt8 = 0
        let n = read(fd, &byte, 1)
        if n < 0 && errno != EAGAIN && errno != EINTR { throw SerialError.io(L("Lesen vom Gerät"), errno) }
        return n == 1 ? byte : nil
    }

    public func discardInput() throws { tcflush(fd, TCIFLUSH) }

    public func sleep(_ seconds: TimeInterval) { usleep(useconds_t(seconds * 1_000_000)) }
}
