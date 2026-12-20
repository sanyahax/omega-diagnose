import CoreBluetooth
import Foundation

/// The Bluetooth LE link that carries the readings from the iPad (at the diagnostic
/// plug) to the iPhone (which drives CarPlay). The iPad is the peripheral and
/// notifies; the iPhone subscribes. Nothing travels the other way.
enum Relay {
    static let service = CBUUID(string: "D1186D4F-AF08-41F4-A9C5-3C7E1C0ECE0D")
    static let frames = CBUUID(string: "5799DDF2-CC27-4BD9-928E-87D39E6C544F")
    static let localName = "Omega Diagnose"
    /// Frame number, chunk index, chunk count.
    static let headerSize = 3
}

struct RelayReading: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var value: String
    var unit: String
    var target: String?
    var inTarget: Bool?

    // Short keys: every byte goes over the air in ~180-byte notifications.
    enum CodingKeys: String, CodingKey {
        case id = "i", name = "n", value = "v", unit = "u", target = "t", inTarget = "o"
    }
}

struct RelayFrame: Codable, Equatable {
    /// What the iPad's connection to the control unit is doing.
    enum State: String, Codable {
        case idle, connecting, connected, failed
    }

    var state: State
    /// The car's name once the control unit was recognised, for the title line.
    var title: String?
    var readings: [RelayReading]

    enum CodingKeys: String, CodingKey {
        case state = "s", title = "h", readings = "r"
    }

    /// Splits the frame into notifications of at most `size` bytes.
    func chunks(number: UInt8, size: Int) -> [Data] {
        guard let body = try? JSONEncoder().encode(self) else { return [] }
        let room = max(size - Relay.headerSize, 1)
        let count = max((body.count + room - 1) / room, 1)
        guard count <= 255 else { return [] }
        return (0..<count).map { index in
            let start = index * room
            let end = min(start + room, body.count)
            var chunk = Data([number, UInt8(index), UInt8(count)])
            chunk.append(body.subdata(in: start..<end))
            return chunk
        }
    }
}

/// Puts the notifications of one frame back together. A chunk of a newer frame
/// discards whatever was collected of the previous one.
struct RelayAssembler {
    private var number: UInt8?
    private var parts: [Int: Data] = [:]

    mutating func add(_ chunk: Data) -> RelayFrame? {
        guard chunk.count >= Relay.headerSize else { return nil }
        let bytes = [UInt8](chunk.prefix(Relay.headerSize))
        let index = Int(bytes[1]), count = Int(bytes[2])
        guard count > 0, index < count else { return nil }
        if number != bytes[0] {
            number = bytes[0]
            parts = [:]
        }
        parts[index] = chunk.dropFirst(Relay.headerSize)
        guard parts.count == count else { return nil }
        var body = Data()
        for i in 0..<count {
            guard let part = parts[i] else { return nil }
            body.append(part)
        }
        number = nil
        parts = [:]
        return try? JSONDecoder().decode(RelayFrame.self, from: body)
    }
}
