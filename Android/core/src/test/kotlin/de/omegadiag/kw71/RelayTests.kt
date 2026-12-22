package de.omegadiag.kw71

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class RelayTests {
    @Before fun german() { L10n.language = Language.de }

    private val rpm = RelayReading("rpm", "Drehzahl", "860", "1/min", "Soll 720–880 (warm, Leerlauf)", true)
    private val coolant = RelayReading("coolant", "Kühlmitteltemperatur", "88", "°C")
    private val lambda = RelayReading("lambda", "Lambdasonde / CO-Poti", "0,92", "V", "0,1–0,9", false)
    private val frame = RelayFrame(RelayFrame.State.connected, "OPEL OMEGA A 2.0i", listOf(rpm, coolant, lambda))

    @Test fun frameSurvivesSplittingAndJoining() {
        for (size in listOf(20, 23, 182, 512)) {
            val chunks = frame.chunks(number = 7, size = size)
            assertTrue(chunks.all { it.size <= size })
            val assembler = RelayAssembler()
            val results = chunks.map { assembler.add(it) }
            assertTrue(results.dropLast(1).all { it == null })
            assertEquals(frame, results.last())
        }
    }

    /** What Swift's JSONEncoder writes: its own key order, "/" escaped, optional keys left out. */
    @Test fun decodesWhatTheIPadSends() {
        val json = """{"r":[{"u":"1\/min","i":"rpm","o":true,"v":"860","t":"Soll 720–880 (warm, Leerlauf)","n":"Drehzahl"},""" +
            """{"n":"K\u00fchlmitteltemperatur","i":"coolant","v":"88","u":"°C"},""" +
            """{"i":"lambda","n":"Lambdasonde \/ CO-Poti","v":"0,92","u":"V","t":"0,1–0,9","o":false}],"s":"connected","h":"OPEL OMEGA A 2.0i"}"""
        assertEquals(frame, RelayFrame.decode(json.toByteArray()))
        assertEquals(RelayFrame(RelayFrame.State.idle, null, emptyList()), RelayFrame.decode("""{"s":"idle","r":[]}""".toByteArray()))
    }

    @Test fun brokenInputGivesNothing() {
        for (text in listOf("", "{", """{"s":"connected"}""", """{"s":"flying","r":[]}""", """{"s":"idle","r":[{"i":"x"}]}""",
                            """{"s":"idle","r":[]} x""", "[1,2]", """{"s":"idle","r":[],}""")) {
            assertNull(text, RelayFrame.decode(text.toByteArray()))
        }
        val assembler = RelayAssembler()
        assertNull(assembler.add(byteArrayOf(1, 0)))
        assertNull(assembler.add(byteArrayOf(1, 3, 2, 65)))
        assertNull(assembler.add(byteArrayOf(1, 0, 0)))
    }

    @Test fun newerFrameDiscardsTheUnfinishedOne() {
        val assembler = RelayAssembler()
        val old = frame.chunks(number = 1, size = 40)
        val fresh = frame.copy(title = "OPEL MOTRONIC").chunks(number = 2, size = 40)
        assertNull(assembler.add(old[0]))
        val results = fresh.map { assembler.add(it) }
        assertEquals("OPEL MOTRONIC", results.last()?.title)
        // The rest of the old frame alone never completes.
        assertTrue(old.drop(1).all { assembler.add(it) == null })
    }

    @Test fun pictureSaysWhereTheChainStands() {
        assertEquals("Suche das Gerät am Diagnosestecker …", RelayPicture(RelayLink.Searching).headline)
        assertEquals("Bluetooth ist ausgeschaltet", RelayPicture(RelayLink.Unavailable("Bluetooth ist ausgeschaltet")).headline)
        assertEquals("Das Gerät am Diagnosestecker sendet keine Werte", RelayPicture(RelayLink.Connected).headline)
        val live = RelayPicture(RelayLink.Connected, frame)
        assertEquals("Verbunden", live.headline)
        assertEquals("OPEL OMEGA A 2.0i", live.title)
        assertEquals(3, live.readings.size)
        val stale = live.copy(stale = true)
        assertEquals("Das Gerät am Diagnosestecker sendet keine Werte", stale.headline)
        assertEquals("OPEL OMEGA", stale.title)
        assertTrue(stale.readings.isEmpty())
        val idle = RelayPicture(RelayLink.Connected, frame.copy(state = RelayFrame.State.idle))
        assertEquals("Das Gerät am Diagnosestecker ist nicht mit dem Auto verbunden", idle.headline)
        assertTrue(idle.readings.isEmpty())
    }

    @Test fun boardShowsOwnConnectionFirstThenBluetooth() {
        val relay = RelayPicture(RelayLink.Connected, frame.copy(title = "VOM IPAD"))
        val own = CarBoard.build(frame, relay, limit = 6)
        assertEquals("OPEL OMEGA A 2.0i", own.title)
        assertEquals(listOf("Drehzahl", "Kühlmitteltemperatur", "Lambdasonde / CO-Poti"), own.rows.map { it.title })
        assertEquals(listOf("860 1/min"), own.rows[0].lines)
        assertEquals(listOf("0,92 V – außerhalb Soll"), own.rows[2].lines)

        assertEquals("VOM IPAD", CarBoard.build(null, relay, 6).title)
        assertEquals("VOM IPAD", CarBoard.build(frame.copy(state = RelayFrame.State.idle), relay, 6).title)

        val waking = CarBoard.build(frame.copy(state = RelayFrame.State.connecting), relay, 6)
        assertEquals("Steuergerät wird geweckt …", waking.headline)
        assertTrue(waking.rows.isEmpty())

        val off = CarBoard.build(null, RelayPicture(), 6)
        assertEquals("Nicht verbunden", off.headline)
        assertTrue(off.hint.contains("Telefon"))
        assertTrue(off.rows.isEmpty())
    }

    /** All ten values of a real poll fit a car that takes six rows; titles depend only on the ids. */
    @Test fun boardFitsTenValuesIntoSixRows() {
        val session = Session(SimulatedECU(), Config())
        session.connect()
        val readings = Motronic15.poll(session).map(::RelayReading)
        assertEquals(10, readings.size)
        val rows = CarBoard.rows(readings, limit = 6)
        assertEquals(listOf("Drehzahl", "Kühlmitteltemperatur", "Batteriespannung", "Lambdasonde / CO-Poti",
                            "Drosselklappe", "Einspritzzeit"), rows.map { it.title })
        assertEquals(listOf(2, 2, 2, 2, 1, 1), rows.map { it.lines.size })
        assertTrue(rows[0].lines[1].startsWith("Zündwinkel: "))
        assertEquals(10, rows.sumOf { it.lines.size })
        assertEquals(10, CarBoard.rows(readings, limit = 100).size)
        assertEquals(rows.map { it.title }, CarBoard.rows(readings.reversed(), limit = 6).map { it.title })
    }
}
