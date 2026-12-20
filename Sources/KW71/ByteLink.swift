import Foundation

/// A half-duplex byte channel to the K-line: a real serial port or the simulator.
public protocol ByteLink: AnyObject {
    /// True when the adapter reads back everything it sends (normal for KKL cables).
    var echoesTx: Bool { get }
    func setBaud(_ baud: Int) throws
    /// Pulls the K-line low (true) or releases it (false). Used for the 5-baud wake-up.
    func setBreak(_ on: Bool) throws
    func write(_ bytes: [UInt8]) throws
    /// Returns nil when no byte arrived within the timeout.
    func readByte(timeout: TimeInterval) throws -> UInt8?
    func discardInput() throws
    func sleep(_ seconds: TimeInterval)
}
