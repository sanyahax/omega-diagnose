import Foundation

/// The learned values as they were at one moment, kept to compare later readings against.
/// Nothing here touches the control unit.
public struct LearnedSnapshot: Codable, Identifiable, Equatable {
    /// One measured value at the moment of the snapshot, as it was shown.
    public struct Value: Codable, Equatable {
        public let name: String
        public let value: String
        public let unit: String
    }

    public let date: Date
    /// What the engine was doing, in the user's words ("kalt, Motor aus").
    public var note: String
    public let blocks: [MemoryBlock]
    public let values: [Value]
    public var id: Date { date }

    public init(date: Date = Date(), note: String, blocks: [MemoryBlock], readings: [Reading]) {
        self.date = date
        self.note = note
        self.blocks = blocks
        self.values = readings.map { Value(name: $0.name, value: $0.value, unit: $0.unit) }
    }

    /// The cells that differ between two readings: address → the earlier value.
    public static func changes(from old: [MemoryBlock], to new: [MemoryBlock]) -> [Int: UInt8] {
        var before: [Int: UInt8] = [:]
        for block in old {
            for (offset, byte) in block.bytes.enumerated() { before[block.address + offset] = byte }
        }
        var changed: [Int: UInt8] = [:]
        for block in new {
            for (offset, byte) in block.bytes.enumerated() {
                let address = block.address + offset
                if let earlier = before[address], earlier != byte { changed[address] = earlier }
            }
        }
        return changed
    }

    /// All snapshots as plain text, oldest first, for copying out of the app.
    /// Cells that changed since the snapshot before are marked with `*`.
    public static func report(_ snapshots: [LearnedSnapshot]) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var lines: [String] = []
        var previous: [MemoryBlock] = []
        for snapshot in snapshots.sorted(by: { $0.date < $1.date }) {
            let changed = changes(from: previous, to: snapshot.blocks)
            lines.append("== \(formatter.string(from: snapshot.date))  \(snapshot.note)")
            for value in snapshot.values {
                lines.append("   \(value.name): \(value.value) \(value.unit)")
            }
            for block in snapshot.blocks {
                let cells = block.bytes.enumerated().map { offset, byte in
                    String(format: "%3d", byte) + (changed[block.address + offset] == nil ? " " : "*")
                }
                lines.append(String(format: "%04X: ", block.address) + cells.joined(separator: " "))
            }
            lines.append("")
            previous = snapshot.blocks
        }
        return lines.joined(separator: "\n")
    }
}

/// Keeps the snapshots between starts of the app, as JSON in the user defaults.
public enum LearnedStore {
    private static let key = "learnedSnapshots"

    public static func load(from defaults: UserDefaults = .standard) -> [LearnedSnapshot] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([LearnedSnapshot].self, from: data)) ?? []
    }

    public static func save(_ snapshots: [LearnedSnapshot], to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        defaults.set(data, forKey: key)
    }
}
