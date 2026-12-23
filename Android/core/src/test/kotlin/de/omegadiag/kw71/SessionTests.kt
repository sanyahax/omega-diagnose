package de.omegadiag.kw71

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.util.zip.Inflater

// Ported from Tests/KW71Tests/SessionTests.swift.
class SessionTests {
    @Before fun german() { L10n.language = Language.de }

    private fun connected(ecu: SimulatedECU = SimulatedECU(), config: Config = Config()): Session {
        val session = Session(ecu, config)
        session.connect()
        return session
    }

    @Test fun connectReadsKeyWordAndIdentification() {
        val session = connected()
        assertEquals(71, session.keyWord)
        assertEquals(listOf("SIMULIERT M1.5", "C20NE"), session.idStrings)
    }

    @Test fun blockBytesMatchTheKnownReadRamFrame() {
        val block = Block(0, Title.readRAM, listOf(0x01, 0x00, 0x36))
        assertEquals(listOf(0x06, 0x00, 0x01, 0x01, 0x00, 0x36, 0x03), block.bytes)
    }

    @Test fun readRam() {
        val session = connected()
        assertEquals(listOf(0x36, 0x37, 0x38, 0x39), session.readRAM(0x0036, 4))
        assertEquals(listOf(0x00, 0x01), session.readRAM(0x0100, 2))
    }

    @Test fun readAdc() {
        assertEquals(listOf(0x00, 0x80), connected().readADC(3))
    }

    @Test fun motronic15Conversions() {
        assertEquals(880.0, Motronic15.rpm(22, 88), 0.0)
        assertEquals(4000.0, Motronic15.rpm(100, 255), 0.0)
        assertEquals(12.0, Motronic15.ignitionAdvance(128), 0.0)
        assertEquals(3.2, Motronic15.injectionMilliseconds(0x06, 0x40), 0.001)
        assertEquals(13.82, Motronic15.batteryVolts(203), 0.01)
        assertEquals(5.0, Motronic15.volts(255), 0.001)
        assertEquals(-32.8, Motronic15.temperature(255), 0.1)
        assertEquals(52.7, Motronic15.temperature(111), 0.1)
        assertEquals(60.4, Motronic15.temperature(95), 0.1)
        assertEquals(118.3, Motronic15.temperature(0), 0.1)
        // Cold engine at the car: coolant D8, intake air D6.
        assertEquals(1.7, Motronic15.temperature(0xD8), 0.2)
        assertEquals(2.9, Motronic15.temperature(0xD6), 0.2)
    }

    @Test fun motronic15PollReturnsAllValues() {
        val ecu = SimulatedECU()
        ecu.animated = true
        val readings = Motronic15.poll(connected(ecu))
        assertEquals(listOf("rpm", "battery", "coolant", "intake", "throttle", "airflow", "lambda", "octane", "advance", "injection"),
                     readings.map { it.id })
        assertEquals("12.0", readings.first { it.id == "advance" }.value)
        assertEquals("V", readings.first { it.id == "battery" }.unit)
    }

    @Test fun nominalValuesAreJudgedOnlyWhenTheirConditionHolds() {
        fun reading(id: String) = Reading(id, id, "", "", "")
        val cold = mapOf("rpm" to 1100.0, "coolant" to 2.0, "throttle" to 0.5, "battery" to 13.8, "advance" to 16.0)
        assertNull(Motronic15.judged(reading("rpm"), cold).inTarget)
        assertNull(Motronic15.judged(reading("advance"), cold).inTarget)
        assertNull(Motronic15.judged(reading("coolant"), cold).inTarget)
        assertEquals(true, Motronic15.judged(reading("battery"), cold).inTarget)
        assertNotNull(Motronic15.judged(reading("rpm"), cold).target)

        val warm = mapOf("rpm" to 950.0, "coolant" to 90.0, "throttle" to 0.5, "battery" to 12.4, "advance" to 10.0)
        assertEquals(false, Motronic15.judged(reading("rpm"), warm).inTarget)
        assertEquals(true, Motronic15.judged(reading("advance"), warm).inTarget)
        assertEquals(false, Motronic15.judged(reading("battery"), warm).inTarget)
        assertEquals(true, Motronic15.judged(reading("battery"), mapOf("rpm" to 0.0, "battery" to 12.4)).inTarget)
        assertNull(Motronic15.judged(reading("lambda"), mapOf("lambda" to 0.4)).target)
    }

    @Test fun learnedValuesAreReadFromFourRanges() {
        val blocks = Motronic15.readAdaptation(connected())
        assertEquals(listOf(0x0201, 0x020E, 0x0249, 0x0256), blocks.map { it.address })
        assertEquals((1..13).toList(), blocks[0].bytes)
        assertEquals(13, blocks[3].bytes.size)
    }

    @Test fun faultMemoryReadAndClear() {
        val session = connected()
        assertEquals(listOf(listOf(13, 0x40, 22, 203, 0), listOf(73, 0x82, 60, 200, 0)), session.readDTCRaw())
        session.clearDTC()
        assertEquals(emptyList<List<Int>>(), session.readDTCRaw())
    }

    @Test fun faultDecoding() {
        val faults = Motronic15.readFaults(connected())
        assertEquals(listOf(13, 73), faults.map { it.code })
        assertEquals("Lambdasonde", faults[0].title)
        assertEquals(listOf("liegt jetzt an"), faults[0].status)
        assertEquals("0D 40 16 CB 00", faults[0].raw)
        assertEquals(listOf("sporadisch, liegt gerade nicht an", "Schluss nach Masse"), faults[1].status)
        assertEquals(listOf("Unbekannter Fehlercode"),
                     Motronic15.decodeFaults(listOf(0, 0, 0, 0, 0, 99, 0, 0, 0, 0, 13, 0x40)).map { it.title })
    }

    @Test fun keepAliveAndRepeatedRequests() {
        val session = connected()
        repeat(300) {
            session.keepAlive()
            assertEquals(listOf(0x10), session.readRAM(0x10, 1))
        }
    }

    @Test fun byteHandshakeAndKeyByteAcknowledge() {
        val ecu = SimulatedECU()
        ecu.byteHandshake = true
        ecu.kw2Ack = true
        val session = connected(ecu, Config(byteHandshake = true, kw2Ack = true))
        assertEquals(2, session.idStrings.size)
        assertEquals(listOf(0x36, 0x37, 0x38), session.readRAM(0x0036, 3))
        assertEquals(2, session.readDTCRaw().size)
    }

    @Test fun repeatedSyncGetsKeyByteAcknowledge() {
        val ecu = SimulatedECU()
        ecu.kw2Ack = true
        val lines = mutableListOf<String>()
        val session = Session(ecu, Config())
        session.trace = { lines.add(it) }
        session.connect()
        assertEquals(2, session.idStrings.size)
        assertEquals(true, lines.contains("SYNC 55  (wiederholt)  KW2-ACK 7F"))
        assertEquals(listOf(0x36, 0x37, 0x38), session.readRAM(0x0036, 3))
    }

    @Test fun addressWithEvenBitCountGetsParityBit() {
        val ecu = SimulatedECU()
        ecu.address = 0x11
        connected(ecu, Config(address = 0x11))
    }

    @Test fun wrongAddressGivesNoSync() {
        val error = assertThrows(KW71Error::class.java) { connected(SimulatedECU(), Config(address = 0x16)) }
        assertEquals(KW71Error.NoSync, error)
    }

    @Test fun unknownCommandIsRejected() {
        val session = connected()
        assertEquals(KW71Error.Rejected, assertThrows(KW71Error::class.java) { session.request(0x7E) })
    }

    @Test fun readBeyondMemoryIsRejected() {
        val session = connected()
        assertEquals(KW71Error.Rejected, assertThrows(KW71Error::class.java) { session.readRAM(0x03FF, 4) })
    }

    // OP-COM adapter

    private fun opcom(adapter: SimulatedOpcom = SimulatedOpcom()): OpcomSession {
        adapter.adapterBaud = 115_200
        val session = OpcomSession(adapter)
        session.wakeTimeout = 0.05
        session.answerTimeout = 0.2
        session.connect()
        return session
    }

    @Test fun opcomConnectFindsBaudAndReadsIdentification() {
        val session = opcom()
        assertEquals(115_200, session.adapterBaud)
        assertEquals("OI123456-1234", session.serialNumber)
        assertEquals("1.99", session.firmware)
        assertEquals(71, session.keyWord)
        assertEquals(listOf("8630021620", "SIMULIERT", "C20NE"), session.idStrings)
    }

    @Test fun mixtureFollowsTheLambdaSensor() {
        val tracker = MixtureTracker()
        val off = tracker.reading(92, running = false, warmIdle = false)
        assertEquals(listOf("–", "Motor aus"), listOf(off.value, off.raw))

        // A cold sensor rests between the two sides: that is no mixture.
        var resting = off
        for (raw in listOf(92, 90, 104, 110, 88)) resting = tracker.reading(raw, running = true, warmIdle = true)
        assertEquals("–", resting.value)
        assertEquals(false, resting.inTarget)

        tracker.reset()
        var swinging = off
        for (raw in listOf(20, 160, 12, 170, 30, 150, 160, 25)) swinging = tracker.reading(raw, running = true, warmIdle = true)
        assertEquals(listOf("mager", "fett in 4 von 8 Messungen"), listOf(swinging.value, swinging.raw))
        assertEquals(true, swinging.inTarget)

        tracker.reset()
        var rich = off
        repeat(20) { rich = tracker.reading(160, running = true, warmIdle = true) }
        assertEquals(listOf("fett", "fett in 15 von 15 Messungen"), listOf(rich.value, rich.raw))
        assertEquals(false, rich.inTarget)
        assertEquals(null, tracker.reading(160, running = true, warmIdle = false).inTarget)

        val readings = Motronic15.poll(opcom(SimulatedOpcom()), MixtureTracker())
        assertEquals(11, readings.size)
        assertEquals(readings.indexOfFirst { it.id == "lambda" } + 1, readings.indexOfFirst { it.id == "mixture" })
    }

    @Test fun opcomRequests() {
        val session = opcom(SimulatedOpcom())
        assertEquals(listOf(0x24, 0x25, 0x26, 0x27), session.readRAM(0x0124, 4))
        assertEquals(listOf(0x00, 0x80), session.readADC(3))
        assertEquals(listOf(13, 73), Motronic15.readFaults(session).map { it.code })
        session.clearDTC()
        assertEquals(emptyList<List<Int>>(), session.readDTCRaw())
        assertEquals(10, Motronic15.poll(session).size)
        assertEquals(KW71Error.Rejected, assertThrows(KW71Error::class.java) { session.readRAM(0xFFF0, 13) })
        // The session survives a refused request and a long idle stretch.
        repeat(50) { session.keepAlive() }
        assertEquals(listOf(0x00, 0x80), session.readADC(1))
        session.end()
    }

    @Test fun opcomWithoutControlUnitOrAdapter() {
        val wrongAddress = OpcomSession(SimulatedOpcom(), address = 0x11)
        wrongAddress.wakeTimeout = 0.05
        assertEquals(KW71Error.NoSync, assertThrows(KW71Error::class.java) { wrongAddress.connect() })

        val silent = SimulatedOpcom()
        silent.adapterBaud = 1234
        val session = OpcomSession(silent)
        session.adapterBaud = 9600
        assertEquals(OpcomError.NoAdapter, assertThrows(OpcomError::class.java) { session.connect() })
    }

    @Test fun realFaultRecordAndEmptyMemory() {
        // Recorded from the Omega: code 31 as one record, and a single 00 for an empty memory.
        val faults = Motronic15.decodeFaults(listOf(0x1F, 0x60, 0xC2, 0xEE, 0x14))
        assertEquals(listOf(31), faults.map { it.code })
        assertEquals("Kurbelwellensensor", faults[0].title)
        assertEquals(listOf("liegt jetzt an", "verzögert gespeichert"), faults[0].status)
        assertEquals(emptyList<Motronic15.Fault>(), Motronic15.decodeFaults(listOf(0x00)))
    }

    /**
     * Replays a session recorded by the OP-COM program at the car, when a capture is at hand:
     * OPCOM_CAPTURE=<zlib file from DebugFiles> ./gradlew :core:test --tests '*recordedSessionReplay'
     * The capture is not part of the repository, so the test is skipped without it.
     */
    @Test fun recordedSessionReplay() {
        val path = System.getenv("OPCOM_CAPTURE")
        assumeTrue("no capture given", path != null)
        val packed = File(path!!).readBytes()
        // As in the Swift test: skip the two-byte zlib header and inflate the raw stream.
        val inflater = Inflater(true)
        inflater.setInput(packed, 2, packed.size - 2)
        val raw = ArrayList<Int>()
        val chunk = ByteArray(4096)
        while (!inflater.finished()) {
            val n = inflater.inflate(chunk)
            if (n == 0 && (inflater.needsInput() || inflater.needsDictionary())) break
            for (i in 0 until n) raw.add(chunk[i].toInt() and 0xFF)
        }
        val link = ReplayLink(raw)
        val session = OpcomSession(link)
        session.adapterBaud = 1
        session.connect()
        assertEquals(71, session.keyWord)
        assertEquals(3, session.idStrings.size)
        val first = Motronic15.readFaults(session)
        val second = Motronic15.readFaults(session)
        assertEquals(first, second)
        assertEquals(listOf(31), first.map { it.code })
        session.end()
        assertEquals(emptyList<String>(), link.mismatches)
        assertTrue("${link.hostFramesLeft} recorded commands were never sent", link.hostFramesLeft == 0)
    }
}

/**
 * Plays back the adapter's side of a recorded session and checks that the program
 * sends exactly the commands the original program sent, in the same order.
 */
private class ReplayLink(log: List<Int>) : ByteLink {
    override val echoesTx = false
    private val frames = ArrayList<List<Int>>()
    private var position = 0
    private val rx = ArrayDeque<Int>()
    private val incoming = ArrayList<Int>()
    val mismatches = ArrayList<String>()

    private val hostCommands = setOf(0xFF, 0xAB, 0xAA, 0xAC, 0x74, 0x73, 0x82, 0x20, 0x17, 0x18)

    init {
        var i = 0
        while (i + 3 <= log.size) {
            val n = log[i] or (log[i + 1] shl 8)
            if (i + n + 3 > log.size) break
            frames.add(log.subList(i, i + n + 3).toList())
            i += n + 3
        }
    }

    private fun isHost(frame: List<Int>) = frame[2] in hostCommands
    val hostFramesLeft: Int get() = frames.drop(position).count(::isHost)

    override fun setBaud(baud: Int) {}
    override fun setBreak(on: Boolean) {}
    override fun sleep(seconds: Double) {}
    override fun discardInput() { rx.clear() }
    override fun readByte(timeout: Double): Int? = rx.removeFirstOrNull()

    override fun write(bytes: List<Int>) {
        incoming.addAll(bytes)
        while (incoming.size >= 3) {
            val n = incoming[0] or (incoming[1] shl 8)
            if (incoming.size < n + 3) return
            val sent = incoming.subList(0, n + 3).toList()
            incoming.subList(0, n + 3).clear()
            // Everything the adapter reported before the next recorded command has arrived by now.
            while (position < frames.size && !isHost(frames[position])) { rx.addAll(frames[position]); position += 1 }
            if (position >= frames.size) { mismatches.add("extra $sent"); return }
            if (frames[position] != sent) mismatches.add("sent $sent, recorded ${frames[position]}")
            position += 1
            while (position < frames.size && !isHost(frames[position])) { rx.addAll(frames[position]); position += 1 }
        }
    }
}

class VehicleTests {
    @Before fun german() { L10n.language = Language.de }

    @Test fun identificationReadsLikeTheLabel() {
        val ids = listOf("8630021620", "4407537621", "05615309GG")
        assertEquals(listOf("Bosch 0 261 200 368", "Software 1 267 357 044", "GM 90 351 650 GG"),
                     Vehicle.identification(ids))
        assertEquals("OPEL OMEGA A 2.0i", Vehicle.name(ids))
        assertEquals(listOf("SIMULIERT M1.5"), Vehicle.identification(listOf("SIMULIERT M1.5")))
        assertNull(Vehicle.name(listOf("1234")))
    }

    @Test fun anUnknownUnitGetsANeutralTitleAndCountsAsUnverified() {
        // Bosch 0 261 200 372, a number another C20NE unit could report.
        val other = listOf("2730021620")
        assertEquals("OPEL MOTRONIC", Vehicle.title(other))
        assertFalse(Vehicle.isVerified(other))
        assertEquals(listOf("Bosch 0 261 200 372"), Vehicle.identification(other))
        val omega = listOf("8630021620", "4407537621", "05615309GG")
        assertEquals("OPEL OMEGA A 2.0i", Vehicle.title(omega))
        assertTrue(Vehicle.isVerified(omega))
    }
}

class LocalizationTests {
    @Before fun german() { L10n.language = Language.de }

    @Test fun everyTranslationKeepsThePlaceholders() {
        fun placeholders(text: String): List<String> {
            val found = ArrayList<String>()
            var rest = text
            while (true) {
                val start = rest.indexOf('%')
                if (start < 0) break
                val tail = rest.substring(start + 1)
                val end = tail.indexOfFirst { it == '@' || it == 'f' }
                if (end < 0) break
                found.add(tail.substring(0, end + 1))
                rest = tail.substring(end + 1)
            }
            return found
        }
        assertEquals(197, translationTable.size)
        for ((german, other) in L10n.table) {
            assertEquals("English: $german", placeholders(german), placeholders(other.first))
            assertEquals("Russian: $german", placeholders(german), placeholders(other.second))
            assertFalse(german, other.first.isEmpty() || other.second.isEmpty())
        }
    }

    @Test fun textsFollowTheLanguage() {
        val record = listOf(13, 0x40, 0, 0, 0)
        L10n.language = Language.en
        assertEquals("Oxygen sensor", Motronic15.decodeFaults(record).first().title)
        assertEquals(listOf("present now"), Motronic15.decodeFaults(record).first().status)
        assertEquals("Reconnecting, attempt 2 of 3 …", L("Verbinde neu, Versuch %@ von 3 …", "2"))
        assertEquals("2.0–2.8", L10n.decimals("2,0–2,8"))
        L10n.language = Language.ru
        assertEquals("Лямбда-зонд", Motronic15.decodeFaults(record).first().title)
        assertEquals("2,0–2,8", L10n.decimals("2,0–2,8"))
        L10n.language = Language.de
        assertEquals("Lambdasonde", Motronic15.decodeFaults(record).first().title)
        assertEquals("Ein Text ohne Eintrag", L("Ein Text ohne Eintrag"))
    }

    @Test fun languageIsPickedLikeTheSwiftCore() {
        assertEquals(Language.de, L10n.pick(listOf("de-DE")))
        assertEquals(Language.ru, L10n.pick(listOf("fr-FR", "ru-RU", "de-DE")))
        assertEquals(Language.en, L10n.pick(listOf("fr-FR")))
        assertEquals(Language.en, L10n.pick(emptyList()))
    }

    @Test fun numbersAreFormattedLikePrintf() {
        assertEquals("12.0", L10n.fixed(12.0, 1))
        // Ties of the exact binary value go to the even digit, as in C.
        assertEquals("11.2", L10n.fixed(11.25, 1))
        assertEquals("12.8", L10n.fixed(12.75, 1))
        assertEquals("0", L10n.fixed(0.5, 0))
        assertEquals("2", L10n.fixed(1.5, 0))
        assertEquals("-0", L10n.fixed(-0.3, 0))
        assertEquals("0.55", L10n.fixed(0.549, 2))
        assertEquals("Sonde ≈ 449 mV", L("Sonde ≈ %.0f mV", 449.2))
    }
}
