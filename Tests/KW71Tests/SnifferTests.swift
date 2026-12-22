import XCTest
@testable import KW71

final class SnifferTests: XCTestCase {
    /// Runs a whole invented session and lets the sniffer listen on the wire.
    private func heard(handshake: Bool, kw2Ack: Bool = false, _ work: (Session) throws -> Void) throws -> [SniffEvent] {
        let ecu = SimulatedECU()
        ecu.byteHandshake = handshake
        ecu.kw2Ack = kw2Ack
        var config = Config()
        config.byteHandshake = handshake
        config.kw2Ack = kw2Ack
        let tap = TapLink(ecu)
        let sniffer = LineSniffer()
        var events: [SniffEvent] = []
        var clock: TimeInterval = 0
        tap.onByte = { byte in
            clock += 0.002
            events += sniffer.feed(byte, at: clock)
        }
        let session = Session(link: tap, config: config)
        try session.connect()
        try work(session)
        events += sniffer.flush()
        return events
    }

    private func blocks(_ events: [SniffEvent]) -> [Block] {
        events.compactMap { if case .block(let block, _) = $0 { return block } else { return nil } }
    }

    func testHearsSyncAndTheIdentificationBlocks() throws {
        let events = try heard(handshake: true) { _ in }
        guard case .sync(let kw1, let kw2) = events.first else { return XCTFail("kein Sync: \(events)") }
        XCTAssertEqual((Int(kw1 & 0x7F) | Int(kw2 & 0x7F) << 7), 71)
        XCTAssertFalse(events.contains { if case .noise = $0 { return true } else { return false } }, "\(events)")
        let ascii = blocks(events).filter { $0.title == Title.ascii }
        XCTAssertEqual(ascii.count, 2)
        XCTAssertEqual(String(decoding: ascii[0].data, as: UTF8.self), "SIMULIERT M1.5")
    }

    func testHearsARamRequestAndItsAnswerWithHandshake() throws {
        let events = try heard(handshake: true) { session in
            XCTAssertEqual(try session.readRAM(address: 0x0036, count: 4), [0x36, 0x37, 0x38, 0x39])
        }
        let all = blocks(events)
        let request = try XCTUnwrap(all.first { $0.title == Title.readRAM })
        XCTAssertEqual(request.data, [0x04, 0x00, 0x36])
        let answer = try XCTUnwrap(all.first { $0.title == Title.ramData })
        XCTAssertEqual(answer.data, [0x36, 0x37, 0x38, 0x39])
        for event in events {
            if case .block(_, let handshake) = event { XCTAssertTrue(handshake) }
        }
        // Counters run on without a gap: nothing was lost or doubled.
        let counters = all.map { Int($0.counter) }
        XCTAssertEqual(counters, Array(counters[0]..<(counters[0] + counters.count)))
    }

    func testHearsBlocksWithoutHandshake() throws {
        let events = try heard(handshake: false) { session in
            _ = try session.readRAM(address: 0x0100, count: 2)
        }
        XCTAssertFalse(events.contains { if case .noise = $0 { return true } else { return false } }, "\(events)")
        let answer = try XCTUnwrap(blocks(events).first { $0.title == Title.ramData })
        XCTAssertEqual(answer.data, [0x00, 0x01])
    }

    func testHearsTheKeyByteAcknowledgement() throws {
        let events = try heard(handshake: true, kw2Ack: true) { _ in }
        guard case .sync(_, let kw2) = events[0] else { return XCTFail() }
        XCTAssertEqual(events[1], .kw2Ack(~kw2))
    }

    func testAnUnknownTitleIsStillABlock() {
        let sniffer = LineSniffer()
        var events: [SniffEvent] = []
        var clock: TimeInterval = 0
        // Length 04, counter 07, an unknown title 0x42 with one data byte, each answered with its complement.
        for byte: UInt8 in [0x04, 0xFB, 0x07, 0xF8, 0x42, 0xBD, 0x11, 0xEE, 0x03] {
            clock += 0.002
            events += sniffer.feed(byte, at: clock)
        }
        XCTAssertEqual(events, [.block(Block(counter: 0x07, title: 0x42, data: [0x11]), handshake: true)])
    }

    func testAPauseEndsAnUnfinishedBlockAsNoise() {
        let sniffer = LineSniffer()
        XCTAssertEqual(sniffer.feed(0x05, at: 0.0), [])
        XCTAssertEqual(sniffer.feed(0xFA, at: 0.002), [])
        // After a second of silence a new block starts; the rest is handed out as it came.
        let events = sniffer.feed(0x03, at: 1.5)
        XCTAssertEqual(events, [.noise([0x05, 0xFA])])
    }
}

final class LearnedTests: XCTestCase {
    func testChangesNameOnlyTheCellsThatDiffer() {
        let old = [MemoryBlock(address: 0x0201, bytes: [128, 128, 130]), MemoryBlock(address: 0x0249, bytes: [1, 2])]
        let new = [MemoryBlock(address: 0x0201, bytes: [128, 131, 130]), MemoryBlock(address: 0x0249, bytes: [1, 9])]
        XCTAssertEqual(LearnedSnapshot.changes(from: old, to: new), [0x0202: 128, 0x024A: 2])
        XCTAssertEqual(LearnedSnapshot.changes(from: [], to: new), [:])
    }

    func testReportMarksChangedCellsAndKeepsTheOrder() {
        let reading = Reading(id: "rpm", name: "Drehzahl", value: "880", unit: "1/min", raw: "16 58")
        let first = LearnedSnapshot(date: Date(timeIntervalSince1970: 1000), note: "kalt",
                                    blocks: [MemoryBlock(address: 0x0201, bytes: [128, 128])], readings: [reading])
        let second = LearnedSnapshot(date: Date(timeIntervalSince1970: 2000), note: "warm",
                                     blocks: [MemoryBlock(address: 0x0201, bytes: [128, 140])], readings: [])
        let text = LearnedSnapshot.report([second, first])
        XCTAssertLessThan(try XCTUnwrap(text.range(of: "kalt")).lowerBound, try XCTUnwrap(text.range(of: "warm")).lowerBound)
        XCTAssertTrue(text.contains("Drehzahl: 880 1/min"))
        XCTAssertTrue(text.contains("0201: 128  128 "), text)
        XCTAssertTrue(text.contains("0201: 128  140*"), text)
    }

    func testSnapshotsSurviveSavingAndLoading() throws {
        let name = "LearnedTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let snapshot = LearnedSnapshot(date: Date(timeIntervalSince1970: 1000), note: "kalt",
                                       blocks: [MemoryBlock(address: 0x0201, bytes: [1, 2, 3])], readings: [])
        LearnedStore.save([snapshot], to: defaults)
        XCTAssertEqual(LearnedStore.load(from: defaults), [snapshot])
    }
}
