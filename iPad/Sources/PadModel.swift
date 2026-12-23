import Foundation
import KW71

/// Owns the connection. Everything that touches the K-line runs on one serial queue,
/// so polling and commands such as "read fault memory" never overlap.
final class PadModel: ObservableObject {
    enum Status: Equatable {
        case disconnected
        case connecting
        case connected
        case failed(String)
    }

    @Published var status = Status.disconnected
    @Published var idStrings: [String] = []
    @Published var readings: [Reading] = []
    @Published var faults: [Motronic15.Fault]?
    @Published var faultMessage: String?
    @Published var learned: [MemoryBlock]?
    @Published var learnedMessage: String?
    @Published var log: [String] = []
    @Published var logging = true

    enum Port: String, CaseIterable, Identifiable {
        case simulation = "Simulation"
        case opcom = "OP-COM (USB)"

        var id: String { rawValue }
    }

    @Published var port = Port.simulation
    private let mixture = MixtureTracker()

    var isSimulation: Bool { port == .simulation }

    /// The title line: the car's name once its control unit was recognised.
    var title: String {
        status == .connected ? Vehicle.title(idStrings: idStrings) : "OPEL OMEGA"
    }

    private static func makeSession(_ port: Port) throws -> DiagnosticSession {
        switch port {
        case .simulation:
            let ecu = SimulatedECU()
            ecu.animated = true
            return Session(link: ecu, config: Config())
        case .opcom:
            return OpcomSession(link: try OpcomUSBLink())
        }
    }

    private let queue = DispatchQueue(label: "kline")
    private var session: DiagnosticSession?
    private let stop = Flag()

    var isBusy: Bool { status == .connecting || status == .connected }

    func connect() {
        guard !isBusy else { return }
        status = .connecting
        idStrings = []
        readings = []
        faults = nil
        faultMessage = nil
        learned = nil
        learnedMessage = nil
        stop.value = false
        let port = port

        queue.async { [self] in
            do {
                mixture.reset()
                let session = try Self.makeSession(port)
                session.trace = { [weak self] line in self?.appendLog(line) }
                try session.connect()
                self.session = session
                let ids = session.idStrings
                DispatchQueue.main.async {
                    self.idStrings = ids
                    self.status = .connected
                }
                pollLoop()
            } catch {
                drop(error)
            }
        }
    }

    func disconnect() {
        stop.value = true
        queue.async { [self] in
            try? session?.end()
            session = nil
            DispatchQueue.main.async {
                if self.isBusy { self.status = .disconnected }
            }
        }
    }

    func readFaults() {
        queue.async { [self] in
            guard let session else { return }
            do {
                let entries = try Motronic15.readFaults(session)
                DispatchQueue.main.async {
                    self.faults = entries
                    self.faultMessage = nil
                }
            } catch KW71Error.rejected {
                DispatchQueue.main.async { self.faultMessage = L("Das Steuergerät hat die Abfrage abgelehnt.") }
            } catch {
                drop(error)
            }
        }
    }

    // MARK: Remembered learned values

    @Published var snapshots: [LearnedSnapshot] = LearnedStore.load()

    /// Cells that differ from the last remembered state: address → the value then.
    var learnedChanges: [Int: UInt8] {
        guard let learned, let last = snapshots.last else { return [:] }
        return LearnedSnapshot.changes(from: last.blocks, to: learned)
    }

    func rememberLearned(note: String) {
        guard let learned else { return }
        snapshots.append(LearnedSnapshot(note: note.trimmingCharacters(in: .whitespaces), blocks: learned, readings: readings))
        LearnedStore.save(snapshots)
    }

    func forgetSnapshots() {
        snapshots = []
        LearnedStore.save(snapshots)
    }

    func readLearned() {
        queue.async { [self] in
            guard let session else { return }
            do {
                let blocks = try Motronic15.readAdaptation(session)
                DispatchQueue.main.async {
                    self.learned = blocks
                    self.learnedMessage = nil
                }
            } catch KW71Error.rejected {
                DispatchQueue.main.async { self.learnedMessage = L("Das Steuergerät hat die Abfrage abgelehnt.") }
            } catch {
                drop(error)
            }
        }
    }

    func clearFaults() {
        queue.async { [self] in
            guard let session else { return }
            do {
                try session.clearDTC()
                DispatchQueue.main.async { self.faultMessage = L("Fehlerspeicher gelöscht.") }
            } catch KW71Error.rejected {
                DispatchQueue.main.async { self.faultMessage = L("Das Steuergerät hat das Löschen abgelehnt.") }
            } catch {
                drop(error)
                return
            }
        }
        readFaults()
    }

    // MARK: Runs on the K-line queue

    private func pollLoop() {
        guard !stop.value, let session else { return }
        do {
            let values = try Motronic15.poll(session, mixture: mixture)
            DispatchQueue.main.async { if self.status == .connected { self.readings = values } }
        } catch KW71Error.rejected {
            // A control unit that refuses one value still keeps the session; try again next round.
            try? session.keepAlive()
        } catch {
            // Cranking the engine or a glitch on the line ends the session; wake the control unit again.
            guard reconnect(session, after: error) else { return }
        }
        queue.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.pollLoop() }
    }

    private func reconnect(_ session: DiagnosticSession, after error: Error) -> Bool {
        appendLog(L("Verbindung verloren: %@", "\(error)"))
        DispatchQueue.main.async { if self.status == .connected { self.status = .connecting } }
        var last = error
        for attempt in 1...3 {
            Thread.sleep(forTimeInterval: 1)
            if stop.value { return false }
            appendLog(L("Verbinde neu, Versuch %@ von 3 …", "\(attempt)"))
            do {
                try session.connect()
                DispatchQueue.main.async { if self.status == .connecting { self.status = .connected } }
                return true
            } catch {
                last = error
            }
        }
        drop(last)
        return false
    }

    private func drop(_ error: Error) {
        session = nil
        let message = "\(error)"
        appendLog(L("FEHLER  ") + message)
        DispatchQueue.main.async { self.status = .failed(message) }
    }

    private func appendLog(_ line: String) {
        DispatchQueue.main.async {
            guard self.logging else { return }
            self.log.append(line)
            if self.log.count > 400 { self.log.removeFirst(self.log.count - 400) }
        }
    }
}

/// A boolean that the main thread sets and the K-line queue reads.
private final class Flag {
    private let lock = NSLock()
    private var stored = false

    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
