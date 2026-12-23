import Foundation

/// The learned values and the measured values at one moment of a running recording.
/// Nothing here touches the control unit.
public struct LearnedSample: Equatable {
    public let date: Date
    /// What the user did just before ("Licht an"); empty for most samples.
    public let mark: String
    public let values: [LearnedSnapshot.Value]
    public let blocks: [MemoryBlock]

    public init(date: Date = Date(), mark: String = "", blocks: [MemoryBlock], readings: [Reading]) {
        self.date = date
        self.mark = mark
        self.blocks = blocks
        self.values = readings.map { LearnedSnapshot.Value(name: $0.name, value: $0.value, unit: $0.unit) }
    }

    /// A recording as a table: one line per sample, `;` between the columns.
    /// Cells that never moved are named once at the top instead of filling a column each.
    public static func table(_ samples: [LearnedSample]) -> String {
        guard let first = samples.first else { return "" }
        func cells(_ sample: LearnedSample) -> [Int: UInt8] {
            var result: [Int: UInt8] = [:]
            for block in sample.blocks {
                for (offset, byte) in block.bytes.enumerated() { result[block.address + offset] = byte }
            }
            return result
        }
        let rows = samples.map(cells)
        let addresses = rows[0].keys.sorted()
        // Later samples may leave out stretches that never move; a missing cell is not a changed one.
        let moving = addresses.filter { address in rows.contains { $0[address] != nil && $0[address] != rows[0][address] } }
        let still = addresses.filter { !moving.contains($0) }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        func clean(_ text: String) -> String {
            text.replacingOccurrences(of: ";", with: ",").replacingOccurrences(of: "\n", with: " ")
        }

        var lines = ["# \(formatter.string(from: first.date))  \(samples.count)"]
        lines.append("# = " + still.map { String(format: "%04X=%d", $0, rows[0][$0] ?? 0) }.joined(separator: " "))
        // The first sample may carry every reading and the later ones only a few: a column for each that comes again.
        let later = Set(samples.dropFirst().flatMap { $0.values.map(\.name) })
        let kept = samples.count > 1 ? first.values.filter { later.contains($0.name) } : first.values
        let names = kept.map { $0.unit.isEmpty ? $0.name : "\($0.name) [\($0.unit)]" }
        lines.append((["t [s]", "*"] + names.map(clean) + moving.map { String(format: "%04X", $0) }).joined(separator: ";"))
        for (sample, row) in zip(samples, rows) {
            var columns = [String(format: "%.1f", sample.date.timeIntervalSince(first.date)), clean(sample.mark)]
            columns += kept.map { wanted in sample.values.first { $0.name == wanted.name }?.value ?? "" }
            columns += moving.map { row[$0].map(String.init) ?? "" }
            lines.append(columns.joined(separator: ";"))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
