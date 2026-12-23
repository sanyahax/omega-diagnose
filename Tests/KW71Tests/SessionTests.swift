import XCTest
@testable import KW71

final class SessionTests: XCTestCase {
    override class func setUp() { L10n.language = .de }
    private func connected(_ ecu: SimulatedECU = SimulatedECU(), _ config: Config = Config()) throws -> Session {
        let session = Session(link: ecu, config: config)
        try session.connect()
        return session
    }

    func testConnectReadsKeyWordAndIdentification() throws {
        let session = try connected()
        XCTAssertEqual(session.keyWord, 71)
        XCTAssertEqual(session.idStrings, ["SIMULIERT M1.5", "C20NE"])
    }

    func testBlockBytesMatchTheKnownReadRamFrame() {
        let block = Block(counter: 0, title: Title.readRAM, data: [0x01, 0x00, 0x36])
        XCTAssertEqual(block.bytes, [0x06, 0x00, 0x01, 0x01, 0x00, 0x36, 0x03])
    }

    func testReadRam() throws {
        let session = try connected()
        XCTAssertEqual(try session.readRAM(address: 0x0036, count: 4), [0x36, 0x37, 0x38, 0x39])
        XCTAssertEqual(try session.readRAM(address: 0x0100, count: 2), [0x00, 0x01])
    }

    func testReadAdc() throws {
        let session = try connected()
        XCTAssertEqual(try session.readADC(channel: 3), [0x00, 0x80])
    }

    func testMotronic15Conversions() {
        XCTAssertEqual(Motronic15.rpm(coarse: 22, fine: 88), 880)
        XCTAssertEqual(Motronic15.rpm(coarse: 100, fine: 255), 4000)
        XCTAssertEqual(Motronic15.ignitionAdvance(128), 12)
        XCTAssertEqual(Motronic15.injectionMilliseconds(0x06, 0x40), 3.2, accuracy: 0.001)
        XCTAssertEqual(Motronic15.batteryVolts(203), 13.82, accuracy: 0.01)
        XCTAssertEqual(Motronic15.volts(255), 5.0, accuracy: 0.001)
        XCTAssertEqual(Motronic15.temperature(255), -32.8, accuracy: 0.1)
        XCTAssertEqual(Motronic15.temperature(111), 52.7, accuracy: 0.1)
        XCTAssertEqual(Motronic15.temperature(95), 60.4, accuracy: 0.1)
        XCTAssertEqual(Motronic15.temperature(0), 118.3, accuracy: 0.1)
        // Cold engine at the car: coolant D8, intake air D6.
        XCTAssertEqual(Motronic15.temperature(0xD8), 1.7, accuracy: 0.2)
        XCTAssertEqual(Motronic15.temperature(0xD6), 2.9, accuracy: 0.2)
    }

    func testMotronic15PollReturnsAllValues() throws {
        let ecu = SimulatedECU()
        ecu.animated = true
        let readings = try Motronic15.poll(try connected(ecu))
        XCTAssertEqual(readings.map(\.id), ["rpm", "battery", "coolant", "intake", "throttle", "airflow", "lambda", "octane", "advance", "injection"])
        XCTAssertEqual(readings.first { $0.id == "advance" }?.value, "12.0")
        XCTAssertEqual(readings.first { $0.id == "battery" }?.unit, "V")
    }

    func testNominalValuesAreJudgedOnlyWhenTheirConditionHolds() {
        func reading(_ id: String) -> Reading { Reading(id: id, name: id, value: "", unit: "", raw: "") }
        let cold = ["rpm": 1100.0, "coolant": 2, "throttle": 0.5, "battery": 13.8, "advance": 16]
        XCTAssertNil(Motronic15.judged(reading("rpm"), cold).inTarget)
        XCTAssertNil(Motronic15.judged(reading("advance"), cold).inTarget)
        XCTAssertNil(Motronic15.judged(reading("coolant"), cold).inTarget)
        XCTAssertEqual(Motronic15.judged(reading("battery"), cold).inTarget, true)
        XCTAssertNotNil(Motronic15.judged(reading("rpm"), cold).target)

        let warm = ["rpm": 950.0, "coolant": 90, "throttle": 0.5, "battery": 12.4, "advance": 10]
        XCTAssertEqual(Motronic15.judged(reading("rpm"), warm).inTarget, false)
        XCTAssertEqual(Motronic15.judged(reading("advance"), warm).inTarget, true)
        XCTAssertEqual(Motronic15.judged(reading("battery"), warm).inTarget, false)
        XCTAssertEqual(Motronic15.judged(reading("battery"), ["rpm": 0, "battery": 12.4]).inTarget, true)
        XCTAssertNil(Motronic15.judged(reading("lambda"), ["lambda": 0.4]).target)
    }

    func testLearnedValuesAreReadFromFourRanges() throws {
        let blocks = try Motronic15.readAdaptation(try connected())
        XCTAssertEqual(blocks.map(\.address), [0x0201, 0x020E, 0x0249, 0x0256])
        XCTAssertEqual(blocks[0].bytes, (1...13).map { UInt8($0) })
        XCTAssertEqual(blocks[3].bytes.count, 13)
    }

    func testFaultMemoryReadAndClear() throws {
        let session = try connected()
        XCTAssertEqual(try session.readDTCRaw(), [[13, 0x40, 22, 203, 0], [73, 0x82, 60, 200, 0]])
        try session.clearDTC()
        XCTAssertEqual(try session.readDTCRaw(), [])
    }

    func testFaultDecoding() throws {
        let faults = try Motronic15.readFaults(try connected())
        XCTAssertEqual(faults.map(\.code), [13, 73])
        XCTAssertEqual(faults[0].title, "Lambdasonde")
        XCTAssertEqual(faults[0].status, ["liegt jetzt an"])
        XCTAssertEqual(faults[0].raw, "0D 40 16 CB 00")
        XCTAssertEqual(faults[1].status, ["sporadisch, liegt gerade nicht an", "Schluss nach Masse"])
        XCTAssertEqual(Motronic15.decodeFaults([0, 0, 0, 0, 0, 99, 0, 0, 0, 0, 13, 0x40]).map(\.title), ["Unbekannter Fehlercode"])
    }

    func testKeepAliveAndRepeatedRequests() throws {
        let session = try connected()
        for _ in 0..<300 {
            try session.keepAlive()
            XCTAssertEqual(try session.readRAM(address: 0x10, count: 1), [0x10])
        }
    }

    func testByteHandshakeAndKeyByteAcknowledge() throws {
        let ecu = SimulatedECU()
        ecu.byteHandshake = true
        ecu.kw2Ack = true
        var config = Config()
        config.byteHandshake = true
        config.kw2Ack = true
        let session = try connected(ecu, config)
        XCTAssertEqual(session.idStrings.count, 2)
        XCTAssertEqual(try session.readRAM(address: 0x0036, count: 3), [0x36, 0x37, 0x38])
        XCTAssertEqual(try session.readDTCRaw().count, 2)
    }

    func testRepeatedSyncGetsKeyByteAcknowledge() throws {
        let ecu = SimulatedECU()
        ecu.kw2Ack = true
        var lines: [String] = []
        let session = Session(link: ecu, config: Config())
        session.trace = { lines.append($0) }
        try session.connect()
        XCTAssertEqual(session.idStrings.count, 2)
        XCTAssertTrue(lines.contains("SYNC 55  (wiederholt)  KW2-ACK 7F"))
        XCTAssertEqual(try session.readRAM(address: 0x0036, count: 3), [0x36, 0x37, 0x38])
    }

    func testAddressWithEvenBitCountGetsParityBit() throws {
        let ecu = SimulatedECU()
        ecu.address = 0x11
        var config = Config()
        config.address = 0x11
        XCTAssertNoThrow(try connected(ecu, config))
    }

    func testWrongAddressGivesNoSync() {
        var config = Config()
        config.address = 0x16
        XCTAssertThrowsError(try connected(SimulatedECU(), config)) {
            XCTAssertEqual($0 as? KW71Error, .noSync)
        }
    }

    func testUnknownCommandIsRejected() throws {
        let session = try connected()
        XCTAssertThrowsError(try session.request(0x7E)) {
            XCTAssertEqual($0 as? KW71Error, .rejected)
        }
    }

    func testReadBeyondMemoryIsRejected() throws {
        let session = try connected()
        XCTAssertThrowsError(try session.readRAM(address: 0x03FF, count: 4)) {
            XCTAssertEqual($0 as? KW71Error, .rejected)
        }
    }

    // MARK: OP-COM adapter

    private func opcom(_ adapter: SimulatedOpcom = SimulatedOpcom()) throws -> OpcomSession {
        adapter.adapterBaud = 115_200
        let session = OpcomSession(link: adapter)
        session.wakeTimeout = 0.05
        session.answerTimeout = 0.2
        try session.connect()
        return session
    }

    func testOpcomConnectFindsBaudAndReadsIdentification() throws {
        let session = try opcom()
        XCTAssertEqual(session.adapterBaud, 115_200)
        XCTAssertEqual(session.serialNumber, "OI123456-1234")
        XCTAssertEqual(session.firmware, "1.99")
        XCTAssertEqual(session.keyWord, 71)
        XCTAssertEqual(session.idStrings, ["8630021620", "SIMULIERT", "C20NE"])
    }

    func testOpcomRequests() throws {
        let adapter = SimulatedOpcom()
        let session = try opcom(adapter)
        XCTAssertEqual(try session.readRAM(address: 0x0124, count: 4), [0x24, 0x25, 0x26, 0x27])
        XCTAssertEqual(try session.readADC(channel: 3), [0x00, 0x80])
        XCTAssertEqual(try Motronic15.readFaults(session).map(\.code), [13, 73])
        try session.clearDTC()
        XCTAssertEqual(try session.readDTCRaw(), [])
        XCTAssertEqual(try Motronic15.poll(session).count, 10)
        XCTAssertThrowsError(try session.readRAM(address: 0xFFF0, count: 13)) {
            XCTAssertEqual($0 as? KW71Error, .rejected)
        }
        // The session survives a refused request and a long idle stretch.
        for _ in 0..<50 { try session.keepAlive() }
        XCTAssertEqual(try session.readADC(channel: 1), [0x00, 0x80])
        try session.end()
    }

    func testOpcomWithoutControlUnitOrAdapter() {
        let wrongAddress = OpcomSession(link: SimulatedOpcom(), address: 0x11)
        wrongAddress.wakeTimeout = 0.05
        XCTAssertThrowsError(try wrongAddress.connect()) { XCTAssertEqual($0 as? KW71Error, .noSync) }

        let silent = SimulatedOpcom()
        silent.adapterBaud = 1234
        let session = OpcomSession(link: silent)
        session.adapterBaud = 9600
        XCTAssertThrowsError(try session.connect()) { XCTAssertEqual($0 as? OpcomError, .noAdapter) }
    }

    func testHangingAdapterIsRestartedOnce() throws {
        let adapter = SimulatedOpcom()
        adapter.deaf = true
        var lines: [String] = [], opened = 0, restarts = 0
        let session = try OpcomSession.connect(
            address: 0x10,
            open: { opened += 1; return adapter },
            restart: { restarts += 1; adapter.deaf = false; return true },
            trace: { lines.append($0) },
            configure: { $0.adapterBaud = 500_000; $0.wakeTimeout = 0.05; $0.answerTimeout = 0.2 })
        XCTAssertEqual(session.keyWord, 71)
        XCTAssertEqual([opened, restarts], [2, 1])
        XCTAssertTrue(lines.contains { $0.contains("nach dem Neustart") })
    }

    func testAdapterIsNotRestartedForASilentControlUnitOrTwice() {
        var restarts = 0
        func connect(_ adapter: SimulatedOpcom, address: UInt8) throws -> OpcomSession {
            try OpcomSession.connect(address: address, open: { adapter }, restart: { restarts += 1; return true },
                                     configure: { $0.adapterBaud = 500_000; $0.wakeTimeout = 0.05 })
        }
        XCTAssertThrowsError(try connect(SimulatedOpcom(), address: 0x11)) { XCTAssertEqual($0 as? KW71Error, .noSync) }
        XCTAssertEqual(restarts, 0)

        let dead = SimulatedOpcom()
        dead.deaf = true
        XCTAssertThrowsError(try connect(dead, address: 0x10)) { XCTAssertEqual($0 as? OpcomError, .noAdapter) }
        XCTAssertEqual(restarts, 1)
    }

    func testRecordingTableNamesStillCellsOnceAndListsMovingOnes() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func sample(_ seconds: Double, _ mark: String, _ bytes: [UInt8], rpm: String) -> LearnedSample {
            LearnedSample(date: start.addingTimeInterval(seconds), mark: mark,
                          blocks: [MemoryBlock(address: 0x0201, bytes: bytes)],
                          readings: [Reading(id: "rpm", name: "Drehzahl", value: rpm, unit: "1/min", raw: "")])
        }
        let table = LearnedSample.table([sample(0, "", [123, 64, 7], rpm: "880"),
                                         sample(1.25, "Licht; an", [123, 70, 7], rpm: "840")])
        let lines = table.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines[1], "# = 0201=123 0203=7")
        XCTAssertEqual(lines[2], "t [s];*;Drehzahl [1/min];0202")
        XCTAssertEqual(lines[3], "0.0;;880;64")
        XCTAssertEqual(lines[4], "1.2;Licht, an;840;70")
        XCTAssertEqual(LearnedSample.table([]), "")
    }

    func testQuickRecordingRoundReadsThreeValuesAndThreeStretches() throws {
        let session = try opcom()
        let round = try Motronic15.pollRecording(session)
        XCTAssertEqual(round.readings.map(\.id), ["rpm", "throttle", "lambda"])
        XCTAssertEqual(round.blocks.map(\.address), [0x020E, 0x0249, 0x0256])
        XCTAssertEqual(round.blocks.map(\.bytes.count), [13, 13, 13])
        let wide = try Motronic15.pollRecording(session, extended: true)
        XCTAssertEqual(wide.readings.map(\.id), ["rpm", "throttle", "lambda", "battery"])
        XCTAssertEqual(wide.blocks.map(\.address), [0x0201, 0x020E, 0x0249, 0x0256])
        XCTAssertEqual(Motronic15.cellName(0x020F)?.short, "Lambda-Int. H")
        XCTAssertEqual(Motronic15.cellName(0x0210)?.short, "Lambda-Int. L")
        XCTAssertNil(Motronic15.cellName(0x0256))
        // The simulated memory holds its own address in every cell: 0261 → 61, bit 2 clear.
        XCTAssertEqual(try Motronic15.overrunReading(session)?.value, "aus")
        XCTAssertNil(Motronic15.cellName(0x0201))
    }

    func testRecordingTableCopesWithAFullFirstSampleAndQuickLaterOnes() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func reading(_ name: String, _ value: String) -> Reading { Reading(id: name, name: name, value: value, unit: "", raw: "") }
        let full = LearnedSample(date: start, blocks: [MemoryBlock(address: 0x0201, bytes: [1, 2]), MemoryBlock(address: 0x020E, bytes: [5, 6])],
                                 readings: [reading("Drehzahl", "880"), reading("Batterie", "13.6")])
        let quick = LearnedSample(date: start.addingTimeInterval(3), blocks: [MemoryBlock(address: 0x020E, bytes: [5, 9])],
                                  readings: [reading("Drehzahl", "900")])
        let wide = LearnedSample(date: start.addingTimeInterval(6), blocks: [MemoryBlock(address: 0x0201, bytes: [1, 3])],
                                 readings: [reading("Drehzahl", "910"), reading("Batterie", "13.4")])
        let lines = LearnedSample.table([full, quick, wide]).split(separator: "\n").map(String.init)
        XCTAssertEqual(lines[1], "# = 0201=1 020E=5")
        XCTAssertEqual(lines[2], "t [s];*;Drehzahl;Batterie;0202;020F")
        XCTAssertEqual(lines[3], "0.0;;880;13.6;2;6")
        XCTAssertEqual(lines[4], "3.0;;900;;;9")
        XCTAssertEqual(lines[5], "6.0;;910;13.4;3;")
    }

    func testMixtureFollowsTheLambdaSensor() throws {
        let tracker = MixtureTracker()
        let off = tracker.reading(raw: 92, running: false, warmIdle: false)
        XCTAssertEqual([off.value, off.raw], ["–", "Motor aus"])

        // A cold sensor rests between the two sides: that is no mixture.
        var resting = off
        for raw in [92, 90, 104, 110, 88] { resting = tracker.reading(raw: raw, running: true, warmIdle: true) }
        XCTAssertEqual(resting.value, "–")
        XCTAssertEqual(resting.inTarget, false)

        tracker.reset()
        var swinging = off
        for raw in [20, 160, 12, 170, 30, 150, 160, 25] { swinging = tracker.reading(raw: raw, running: true, warmIdle: true) }
        XCTAssertEqual([swinging.value, swinging.raw], ["mager", "fett in 4 von 8 Messungen"])
        XCTAssertEqual(swinging.inTarget, true)

        tracker.reset()
        var rich = off
        for _ in 0..<20 { rich = tracker.reading(raw: 160, running: true, warmIdle: true) }
        XCTAssertEqual([rich.value, rich.raw], ["fett", "fett in 15 von 15 Messungen"])
        XCTAssertEqual(rich.inTarget, false)
        XCTAssertNil(tracker.reading(raw: 160, running: true, warmIdle: false).inTarget)

        let readings = try Motronic15.poll(try opcom(), mixture: MixtureTracker())
        XCTAssertEqual(readings.count, 11)
        XCTAssertEqual(readings.firstIndex { $0.id == "mixture" }, readings.firstIndex { $0.id == "lambda" }.map { $0 + 1 })
    }

    func testRealFaultRecordAndEmptyMemory() {
        // Recorded from the Omega: code 31 as one record, and a single 00 for an empty memory.
        let faults = Motronic15.decodeFaults([0x1F, 0x60, 0xC2, 0xEE, 0x14])
        XCTAssertEqual(faults.map(\.code), [31])
        XCTAssertEqual(faults[0].title, "Kurbelwellensensor")
        XCTAssertEqual(faults[0].status, ["liegt jetzt an", "verzögert gespeichert"])
        XCTAssertEqual(Motronic15.decodeFaults([0x00]), [])
    }

    /// Replays a session recorded by the OP-COM program at the car, when a capture is at hand:
    /// OPCOM_CAPTURE=<zlib file from DebugFiles> swift test --filter testRecordedSession
    func testRecordedSessionReplay() throws {
        guard let path = ProcessInfo.processInfo.environment["OPCOM_CAPTURE"] else {
            throw XCTSkip("no capture given")
        }
        let packed = try Data(contentsOf: URL(fileURLWithPath: path))
        let raw = try (packed.dropFirst(2) as NSData).decompressed(using: .zlib) as Data
        let link = ReplayLink([UInt8](raw))
        let session = OpcomSession(link: link)
        session.adapterBaud = 1
        try session.connect()
        XCTAssertEqual(session.keyWord, 71)
        XCTAssertEqual(session.idStrings.count, 3)
        let first = try Motronic15.readFaults(session)
        let second = try Motronic15.readFaults(session)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.map(\.code), [31])
        try session.end()
        XCTAssertEqual(link.mismatches, [])
        XCTAssertTrue(link.hostFramesLeft == 0, "\(link.hostFramesLeft) recorded commands were never sent")
    }
}

/// Plays back the adapter's side of a recorded session and checks that the program
/// sends exactly the commands the original program sent, in the same order.
private final class ReplayLink: ByteLink {
    let echoesTx = false
    private var frames: [[UInt8]] = []
    private var position = 0
    private var rx: [UInt8] = []
    private var incoming: [UInt8] = []
    var mismatches: [String] = []

    private static let hostCommands: Set<UInt8> = [0xFF, 0xAB, 0xAA, 0xAC, 0x74, 0x73, 0x82, 0x20, 0x17, 0x18]

    init(_ log: [UInt8]) {
        var i = 0
        while i + 3 <= log.count {
            let n = Int(log[i]) | Int(log[i + 1]) << 8
            guard i + n + 3 <= log.count else { break }
            frames.append(Array(log[i..<i + n + 3]))
            i += n + 3
        }
    }

    private func isHost(_ frame: [UInt8]) -> Bool { Self.hostCommands.contains(frame[2]) }
    var hostFramesLeft: Int { frames[position...].filter(isHost).count }

    func setBaud(_ baud: Int) {}
    func setBreak(_ on: Bool) {}
    func sleep(_ seconds: TimeInterval) {}
    func discardInput() { rx.removeAll() }
    func readByte(timeout: TimeInterval) -> UInt8? { rx.isEmpty ? nil : rx.removeFirst() }

    func write(_ bytes: [UInt8]) {
        incoming += bytes
        while incoming.count >= 3 {
            let n = Int(incoming[0]) | Int(incoming[1]) << 8
            guard incoming.count >= n + 3 else { return }
            let sent = Array(incoming[0..<n + 3])
            incoming.removeFirst(n + 3)
            // Everything the adapter reported before the next recorded command has arrived by now.
            while position < frames.count, !isHost(frames[position]) { rx += frames[position]; position += 1 }
            guard position < frames.count else { mismatches.append("extra \(sent)"); return }
            if frames[position] != sent { mismatches.append("sent \(sent), recorded \(frames[position])") }
            position += 1
            while position < frames.count, !isHost(frames[position]) { rx += frames[position]; position += 1 }
        }
    }
}

final class VehicleTests: XCTestCase {
    override class func setUp() { L10n.language = .de }
    func testIdentificationReadsLikeTheLabel() {
        let ids = ["8630021620", "4407537621", "05615309GG"]
        XCTAssertEqual(Vehicle.identification(idStrings: ids),
                       ["Bosch 0 261 200 368", "Software 1 267 357 044", "GM 90 351 650 GG"])
        XCTAssertEqual(Vehicle.name(idStrings: ids), "OPEL OMEGA A 2.0i")
        XCTAssertEqual(Vehicle.identification(idStrings: ["SIMULIERT M1.5"]), ["SIMULIERT M1.5"])
        XCTAssertNil(Vehicle.name(idStrings: ["1234"]))
    }

    func testAnUnknownUnitGetsANeutralTitleAndCountsAsUnverified() {
        // Bosch 0 261 200 372, a number another C20NE unit could report.
        let other = ["2730021620"]
        XCTAssertEqual(Vehicle.title(idStrings: other), "OPEL MOTRONIC")
        XCTAssertFalse(Vehicle.isVerified(idStrings: other))
        XCTAssertEqual(Vehicle.identification(idStrings: other), ["Bosch 0 261 200 372"])
        let omega = ["8630021620", "4407537621", "05615309GG"]
        XCTAssertEqual(Vehicle.title(idStrings: omega), "OPEL OMEGA A 2.0i")
        XCTAssertTrue(Vehicle.isVerified(idStrings: omega))
    }
}

final class LocalizationTests: XCTestCase {
    override func tearDown() { L10n.language = .de }

    func testEveryTranslationKeepsThePlaceholders() {
        func placeholders(_ text: String) -> [String] {
            var found: [String] = [], rest = Substring(text)
            while let start = rest.firstIndex(of: "%") {
                let tail = rest[rest.index(after: start)...]
                guard let end = tail.firstIndex(where: { $0 == "@" || $0 == "f" }) else { break }
                found.append(String(tail[...end]))
                rest = tail[tail.index(after: end)...]
            }
            return found
        }
        for (german, other) in L10n.table {
            XCTAssertEqual(placeholders(other.0), placeholders(german), "English: \(german)")
            XCTAssertEqual(placeholders(other.1), placeholders(german), "Russian: \(german)")
            XCTAssertFalse(other.0.isEmpty || other.1.isEmpty, german)
        }
    }

    func testTextsFollowTheLanguage() {
        let record: [UInt8] = [13, 0x40, 0, 0, 0]
        L10n.language = .en
        XCTAssertEqual(Motronic15.decodeFaults(record).first?.title, "Oxygen sensor")
        XCTAssertEqual(Motronic15.decodeFaults(record).first?.status, ["present now"])
        XCTAssertEqual(L("Verbinde neu, Versuch %@ von 3 …", "2"), "Reconnecting, attempt 2 of 3 …")
        XCTAssertEqual(L10n.decimals("2,0–2,8"), "2.0–2.8")
        L10n.language = .ru
        XCTAssertEqual(Motronic15.decodeFaults(record).first?.title, "Лямбда-зонд")
        XCTAssertEqual(L10n.decimals("2,0–2,8"), "2,0–2,8")
        L10n.language = .de
        XCTAssertEqual(Motronic15.decodeFaults(record).first?.title, "Lambdasonde")
        XCTAssertEqual(L("Ein Text ohne Eintrag"), "Ein Text ohne Eintrag")
    }
}
