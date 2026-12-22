import Foundation
import KW71

/// Owns the connection. Everything that touches the K-line runs on one serial queue,
/// so polling and commands such as "read fault memory" never overlap.
final class AppModel: ObservableObject {
    enum Status: Equatable {
        case disconnected
        case connecting
        case connected
        case failed(String)
    }

    enum Adapter: String, CaseIterable, Identifiable {
        case automatic = "Automatisch"
        case kkl = "KKL-Kabel"
        case opcom = "OP-COM"

        var id: String { rawValue }
    }

    static let simulation = "simulation"

    @Published var ports: [String] = []
    @Published var selection = AppModel.simulation
    @Published var status = Status.disconnected
    @Published var idStrings: [String] = []
    @Published var keyWord: String?
    @Published var readings: [Reading] = []
    @Published var faults: [Motronic15.Fault]?
    @Published var faultMessage: String?
    @Published var learned: [MemoryBlock]?
    @Published var learnedMessage: String?
    @Published var log: [String] = []
    @Published var logging = true

    @Published var address = String(format: "%02X", Motronic15.address)
    @Published var baud = String(Motronic15.baud)
    @Published var adapter = Adapter.automatic
    @Published var byteHandshake = true
    @Published var kw2Ack = false
    @Published var cableEcho = true

    private let queue = DispatchQueue(label: "kline")
    private var session: DiagnosticSession?
    private let stop = Flag()

    var isSimulation: Bool { selection == AppModel.simulation }
    var isBusy: Bool { status == .connecting || status == .connected }

    func refreshPorts() {
        ports = PosixSerialPort.availablePorts()
        if !isSimulation && !ports.contains(selection) { selection = ports.first ?? AppModel.simulation }
    }

    func connect() {
        guard !isBusy else { return }
        guard let addressValue = UInt8(address, radix: 16), addressValue < 0x80 else {
            status = .failed(L("Die Adresse muss eine Hex-Zahl zwischen 00 und 7F sein."))
            return
        }
        guard let baudValue = Int(baud), baudValue > 0 else {
            status = .failed(L("Die Baudrate muss eine positive Zahl sein."))
            return
        }
        var config = Config()
        config.address = addressValue
        config.baud = baudValue
        config.byteHandshake = byteHandshake
        config.kw2Ack = kw2Ack
        let path = selection, simulate = isSimulation, echo = cableEcho
        let opcom = adapter == .opcom || (adapter == .automatic && OpcomSession.looksLikeOpcom(path))

        status = .connecting
        idStrings = []
        keyWord = nil
        readings = []
        faults = nil
        faultMessage = nil
        learned = nil
        learnedMessage = nil
        stop.value = false

        queue.async { [self] in
            do {
                let session: DiagnosticSession
                if simulate {
                    let ecu = SimulatedECU()
                    ecu.address = config.address
                    ecu.byteHandshake = config.byteHandshake
                    ecu.kw2Ack = config.kw2Ack
                    ecu.animated = true
                    session = Session(link: ecu, config: config)
                } else if opcom {
                    session = OpcomSession(link: try PosixSerialPort(path: path, echoesTx: false), address: config.address)
                } else {
                    session = Session(link: try PosixSerialPort(path: path, echoesTx: echo), config: config)
                }
                session.trace = { [weak self] line in self?.appendLog(line) }
                try session.connect()
                self.session = session
                let ids = session.idStrings
                let key = session.keyBytes.map { String(format: "%02X %02X", $0.0, $0.1) }
                DispatchQueue.main.async {
                    self.idStrings = ids
                    self.keyWord = key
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
                if self.status == .connected || self.status == .connecting { self.status = .disconnected }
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
            let values = try Motronic15.poll(session)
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
        // One wake-up is enough to tell a glitch from a control unit that is switched off.
        let opcom = session as? OpcomSession
        let attempts = opcom?.wakeAttempts
        opcom?.wakeAttempts = 1
        defer { if let attempts { opcom?.wakeAttempts = attempts } }

        var last = error
        for attempt in 1...3 {
            Thread.sleep(forTimeInterval: 1)
            if stop.value { return false }
            appendLog(L("Verbinde neu, Versuch %@ von 3 …", "\(attempt)"))
            do {
                try session.connect()
                DispatchQueue.main.async { if self.status == .connecting { self.status = .connected } }
                return true
            } catch KW71Error.noSync {
                drop(ConnectionLost(text: L("Das Steuergerät antwortet nicht mehr. Zündung aus?")))
                return false
            } catch let error as SerialError {
                drop(ConnectionLost(text: L("Der Adapter ist nicht mehr erreichbar (%@). Abgezogen?", "\(error)")))
                return false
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

private struct ConnectionLost: Error, CustomStringConvertible {
    let text: String
    var description: String { text }
}
