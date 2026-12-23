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
    /// Opens the port anew and connects, as the last "Verbinden" did. Used when the adapter dropped off USB.
    private var reopen: (() throws -> DiagnosticSession)?
    private let logFile = LogFile()
    private let mixture = MixtureTracker()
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

        let trace: (String) -> Void = { [weak self] line in self?.appendLog(line) }
        let open: () throws -> DiagnosticSession = {
                let session: DiagnosticSession
                if simulate {
                    let ecu = SimulatedECU()
                    ecu.address = config.address
                    ecu.byteHandshake = config.byteHandshake
                    ecu.kw2Ack = config.kw2Ack
                    ecu.animated = true
                    session = Session(link: ecu, config: config)
                    session.trace = trace
                    try session.connect()
                } else if opcom {
                    session = try OpcomSession.connect(
                        address: config.address,
                        open: { try PosixSerialPort(path: path, echoesTx: false) },
                        restart: { Self.restartAdapter(path: path, trace: trace) },
                        trace: trace)
                } else {
                    session = Session(link: try PosixSerialPort(path: path, echoesTx: echo), config: config)
                    session.trace = trace
                    try session.connect()
                }
                return session
        }
        queue.async { [self] in
            do {
                appendLog("— " + L("Verbinden") + " \(simulate ? "Simulation" : (path as NSString).lastPathComponent)")
                mixture.reset()
                let session = try open()
                self.reopen = open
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

    /// Restarts the adapter over USB and waits until its port is back.
    private static func restartAdapter(path: String, trace: (String) -> Void) -> Bool {
        let outcome = UsbRestart.restartAdapter()
        guard outcome == .restarted else {
            trace("USB: \(outcome)")
            return false
        }
        // The port disappears for a moment and comes back under the same name.
        Thread.sleep(forTimeInterval: 0.8)
        for _ in 0..<50 {
            if FileManager.default.fileExists(atPath: path) {
                Thread.sleep(forTimeInterval: 0.5)
                return true
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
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

    // MARK: Recording the learned values over time

    @Published var recording = false
    @Published var samples: [LearnedSample] = []
    private let record = Flag()
    private let recordFull = Flag()
    /// Counted on the K-line queue only.
    private var recordRound = 0
    private let pendingMark = TextBox()

    func startRecording() {
        samples = []
        pendingMark.value = ""
        recordFull.value = true
        recording = true
        record.value = true
    }

    func stopRecording() {
        recording = false
        record.value = false
    }

    /// The mark goes onto the next sample that is read.
    func mark(_ text: String) {
        pendingMark.value = text.trimmingCharacters(in: .whitespaces)
    }

    func discardRecording() {
        stopRecording()
        samples = []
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
            if record.value {
                // The first round reads everything once, the following ones only what moves.
                let values: [Reading], blocks: [MemoryBlock]
                if recordFull.value {
                    values = try Motronic15.poll(session, mixture: mixture)
                    blocks = try Motronic15.readAdaptation(session)
                    recordFull.value = false
                } else {
                    recordRound += 1
                    (values, blocks) = try Motronic15.pollRecording(session, extended: recordRound % 10 == 0)
                }
                let sample = LearnedSample(mark: pendingMark.take(), blocks: blocks, readings: values)
                DispatchQueue.main.async {
                    guard self.recording else { return }
                    if self.status == .connected {
                        // The quick rounds do not judge the mixture; an old verdict must not stay on screen.
                        var merged = values.contains { $0.id == "mixture" } ? self.readings
                            : self.readings.filter { $0.id != "mixture" && $0.id != "overrun" }
                        for value in values {
                            if let index = merged.firstIndex(where: { $0.id == value.id }) { merged[index] = value } else { merged.append(value) }
                        }
                        self.readings = merged
                    }
                    let fresh = Set(blocks.map(\.address))
                    self.learned = ((self.learned ?? []).filter { !fresh.contains($0.address) } + blocks).sorted { $0.address < $1.address }
                    self.samples.append(sample)
                }
            } else {
                var values = try Motronic15.poll(session, mixture: mixture)
                if let overrun = try Motronic15.overrunReading(session) {
                    values.insert(overrun, at: (values.firstIndex { $0.id == "mixture" } ?? values.count - 1) + 1)
                }
                DispatchQueue.main.async { if self.status == .connected { self.readings = values } }
            }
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

        // The adapter fell off USB and may be back under the same name: the old port is dead, open a new one.
        func openAnew(after error: Error) -> Bool {
            appendLog(L("FEHLER  ") + "\(error)")
            appendLog(L("Öffne den Anschluss neu …"))
            self.session = nil
            // An adapter that fell off USB takes a few seconds to come back, if it does.
            var fresh: DiagnosticSession?
            for _ in 0..<8 where fresh == nil {
                Thread.sleep(forTimeInterval: 1.5)
                guard !stop.value, let reopen else { return false }
                do { fresh = try reopen() } catch KW71Error.noSync { return false } catch { continue }
            }
            guard let fresh else { return false }
            self.session = fresh
            appendLog(L("Anschluss neu geöffnet, Verbindung steht wieder."))
            DispatchQueue.main.async { if self.status == .connecting { self.status = .connected } }
            return true
        }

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
                if openAnew(after: error) { return true }
                drop(ConnectionLost(text: L("Der Adapter ist nicht mehr erreichbar (%@). Abgezogen?", "\(error)")))
                return false
            } catch let error as OpcomError {
                // An adapter that stopped answering altogether: the same remedy, including the restart over USB.
                if openAnew(after: error) { return true }
                drop(error)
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
        logFile.write(line)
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

/// Everything the protocol page shows, with the time of day, kept in a file per day.
/// The page itself only holds the last lines; after a dropped connection the cause is found here.
final class LogFile {
    static let folder = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Logs/Omega Diagnose", isDirectory: true)

    private let lock = NSLock()
    private var handle: FileHandle?
    private var day = ""
    private let dayFormat = DateFormatter(), timeFormat = DateFormatter()

    init() {
        for formatter in [dayFormat, timeFormat] { formatter.locale = Locale(identifier: "en_US_POSIX") }
        dayFormat.dateFormat = "yyyy-MM-dd"
        timeFormat.dateFormat = "HH:mm:ss.SSS"
    }

    func write(_ line: String) {
        lock.lock(); defer { lock.unlock() }
        let now = Date(), today = dayFormat.string(from: now)
        if today != day || handle == nil {
            try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let url = Self.folder.appendingPathComponent("protokoll-\(today).log")
            if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
            try? handle?.close()
            handle = try? FileHandle(forWritingTo: url)
            _ = try? handle?.seekToEnd()
            day = today
        }
        try? handle?.write(contentsOf: Data("\(timeFormat.string(from: now))  \(line)\n".utf8))
    }
}

/// A text that the main thread sets and the K-line queue takes away.
private final class TextBox {
    private let lock = NSLock()
    private var stored = ""

    var value: String {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }

    func take() -> String {
        lock.lock(); defer { lock.unlock() }
        let text = stored
        stored = ""
        return text
    }
}

private struct ConnectionLost: Error, CustomStringConvertible {
    let text: String
    var description: String { text }
}
