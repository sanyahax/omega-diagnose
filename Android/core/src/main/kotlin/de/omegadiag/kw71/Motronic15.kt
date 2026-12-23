package de.omegadiag.kw71

/** One measured value, ready to show. */
data class Reading(
    val id: String,
    val name: String,
    val value: String,
    val unit: String,
    /** The undecoded bytes, so a wrong conversion can be spotted at the car. */
    val raw: String,
    /** The workshop manual's nominal range, as text; null when it gives none. */
    val target: String? = null,
    /**
     * Whether the value is inside that range. null while the range's conditions
     * (engine warm and idling, say) are not met, so nothing can be said.
     */
    val inTarget: Boolean? = null,
)

/**
 * Tells rich from lean by the lambda sensor's voltage over the last readings.
 *
 * A narrow-band sensor only says on which side of the ideal mixture the engine is running, and with
 * the control loop closed it swings from one side to the other all the time. So the single reading
 * says little; the share of rich readings among the last ones says more. Thresholds are in steps of
 * the control unit's converter (0–255 for 0–5 V), measured on a 1993 Omega A: a working sensor swung
 * between about 5 and 175, a cold one rested near 92.
 */
class MixtureTracker {
    private val samples = ArrayDeque<Int>()

    fun reset() = samples.clear()

    /** Takes one reading of the sensor and says what the last ones add up to. */
    fun reading(raw: Int, running: Boolean, warmIdle: Boolean): Reading {
        val target = L("Soll wechselnd (warm, Leerlauf)")
        if (!running) {
            samples.clear()
            return Reading("mixture", L("Gemisch"), "–", "", L("Motor aus"), target)
        }
        samples.addLast(raw)
        while (samples.size > window) samples.removeFirst()
        val count = samples.size
        val rich = samples.count { it >= richFrom }
        if (count >= 5 && samples.all { it >= restFrom && it < richFrom }) {
            return Reading("mixture", L("Gemisch"), "–", "", L("Sonde nicht aktiv: Spannung bleibt am Ruhewert"),
                           target, if (warmIdle) false else null)
        }
        // With the loop closed about half the readings are rich; one side all the time is not regulation.
        val regulating = rich * 5 >= count && rich * 5 <= count * 4
        return Reading("mixture", L("Gemisch"), if (raw >= richFrom) L("fett") else L("mager"), "",
                       L("fett in %@ von %@ Messungen", "$rich", "$count"),
                       target, if (warmIdle && count >= 8) regulating else null)
    }

    companion object {
        const val window = 15
        /** About 450 mV at the sensor: at or above is rich, below is lean. */
        const val richFrom = 112
        /** A sensor that is cold or missing stays between this and [richFrom]. */
        const val restFrom = 77
    }
}

/** A stretch of control-unit memory, read as it is. */
data class MemoryBlock(val address: Int, val bytes: List<Int>)

/**
 * Bosch Motronic 1.5 as fitted to the Opel C20NE / 20NE.
 * Addresses, channels and conversions were worked out from how an existing
 * diagnostic app talks to this control unit; the measured values were since checked on a 1993 Omega A.
 */
object Motronic15 {
    const val address = 0x10
    const val baud = 9600

    fun volts(raw: Int): Double = raw.toDouble() * 5.0 / 255.0

    fun batteryVolts(raw: Int): Double = raw.toDouble() * 0.0681

    private val temperatureIn = doubleArrayOf(7.0, 10.0, 16.0, 30.0, 56.0, 98.0, 144.0, 176.0, 203.0, 221.0, 227.0, 235.0)
    private val temperatureOut = doubleArrayOf(0.0, 11.0, 24.0, 45.0, 70.0, 101.0, 133.0, 157.0, 189.0, 218.0, 234.0, 235.0)

    /**
     * The sensor curve is straightened with a 12-point table, then scaled to °C.
     * The sensors are NTCs, so a high reading means cold: on a real cold engine both
     * channels read about D6, which the table only turns into a plausible 2–3 °C when
     * the reading is inverted first. Not yet checked against a thermometer or a warm engine.
     */
    fun temperature(raw: Int): Double {
        val x = (255 - raw).toDouble()
        var y = temperatureOut[0]
        if (x >= temperatureIn.last()) {
            y = temperatureOut.last()
        } else if (x > temperatureIn[0]) {
            val i = temperatureIn.indexOfLast { it <= x }
            val span = temperatureIn[i + 1] - temperatureIn[i]
            y = temperatureOut[i] + (x - temperatureIn[i]) * (temperatureOut[i + 1] - temperatureOut[i]) / span
        }
        return (y - 51) * 0.643
    }

    /**
     * The fine byte counts in steps of 10 rpm and saturates at 255; above that the coarse byte (40 rpm) applies.
     * In memory the coarse byte comes first (003B), the fine byte second (003C).
     */
    fun rpm(coarse: Int, fine: Int): Double = if (fine < 255) fine.toDouble() * 10 else coarse.toDouble() * 40

    /**
     * Reads every known value once. With a [mixture] tracker the list also says rich or lean,
     * right after the lambda sensor it is derived from.
     */
    fun poll(session: DiagnosticSession, mixture: MixtureTracker? = null): List<Reading> {
        val readings = mutableListOf<Reading>()
        val numbers = mutableMapOf<String, Double>()

        val block = session.readRAM(0x003B, 6)
        if (block.size >= 2) {
            val value = rpm(block[0], block[1])
            numbers["rpm"] = value
            readings.add(Reading("rpm", L("Drehzahl"), L10n.fixed(value, 0), L("1/min"), hex(block)))
        }

        fun adc(channel: Int): Pair<Int, String>? {
            val data = session.readADC(channel)
            // A real control unit answers with two bytes, 00 and the value.
            return data.lastOrNull()?.let { Pair(it, hex(data)) }
        }
        fun add(id: String, name: String, channel: Int, unit: String, digits: Int,
                convert: (Int) -> Double, note: ((Int) -> String)? = null) {
            val (raw, text) = adc(channel) ?: return
            val extra = note?.let { " · " + it(raw) } ?: ""
            numbers[id] = convert(raw)
            readings.add(Reading(id, name, L10n.fixed(convert(raw), digits), unit, "ADC $channel: $text$extra"))
        }

        add("battery", L("Batteriespannung"), 1, L("V"), 1, ::batteryVolts)
        add("coolant", L("Kühlmitteltemperatur"), 3, "°C", 0, ::temperature)
        add("intake", L("Ansauglufttemperatur"), 2, "°C", 0, ::temperature)
        add("throttle", L("Drosselklappe"), 4, L("V"), 2, ::volts)
        add("airflow", L("Luftmengenmesser"), 8, L("V"), 2, ::volts)
        add("lambda", L("Lambdasonde / CO-Poti"), 5, L("V"), 2, ::volts) {
            L("Sonde ≈ %.0f mV", volts(it) * 1000 / 4.9)
        }
        add("octane", L("Oktanstecker"), 6, L("V"), 2, ::volts)

        session.readRAM(0x0051, 1).firstOrNull()?.let { raw ->
            numbers["advance"] = ignitionAdvance(raw)
            readings.add(Reading("advance", L("Zündwinkel"), L10n.fixed(ignitionAdvance(raw), 1),
                                 L("° v. OT"), "RAM 0051: " + hex(listOf(raw))))
        }
        val injection = session.readRAM(0x005B, 2)
        if (injection.size == 2) {
            numbers["injection"] = injectionMilliseconds(injection[0], injection[1])
            readings.add(Reading("injection", L("Einspritzzeit"),
                                 L10n.fixed(injectionMilliseconds(injection[0], injection[1]), 2),
                                 L("ms"), "RAM 005B: " + hex(injection)))
        }
        val result = readings.map { judged(it, numbers) }.toMutableList()
        val sensor = numbers["lambda"]
        val at = result.indexOfFirst { it.id == "lambda" }
        if (mixture != null && sensor != null && at >= 0) {
            val running = (numbers["rpm"] ?: 0.0) > 0
            val warmIdle = running && (numbers["coolant"] ?: 0.0) >= 80 && (numbers["throttle"] ?: 0.0) <= 1.22
            result.add(at + 1, mixture.reading(Math.round(sensor * 51).toInt(), running, warmIdle))
        }
        return result
    }

    /**
     * Adds the nominal values of the Opel test instructions for the C20NE (Tech 1 data list).
     * Most of them hold only for a warm engine at idle, so a value is judged only then.
     */
    internal fun judged(reading: Reading, numbers: Map<String, Double>): Reading {
        val value = numbers[reading.id] ?: return reading
        val running = (numbers["rpm"] ?: 0.0) > 0
        val warmIdle = running && (numbers["coolant"] ?: 0.0) >= 80 && (numbers["throttle"] ?: 0.0) <= 1.22
        fun idle(range: ClosedFloatingPointRange<Double>, text: String) = reading.copy(
            target = L("Soll %@ (warm, Leerlauf)", L10n.decimals(text)),
            inTarget = if (warmIdle) value in range else null,
        )
        return when (reading.id) {
            "rpm" -> idle(720.0..880.0, "720–880")
            "advance" -> idle(8.0..12.0, "8–12")
            "injection" -> idle(2.0..2.8, "2,0–2,8")
            "airflow" -> idle(0.5..1.5, "0,5–1,5")
            "battery" -> reading.copy(
                target = if (running) L("Soll 13,0–15,9 (Motor läuft)") else L("Soll 11,5–13,5 (Zündung ein)"),
                inTarget = value in (if (running) 13.0..15.9 else 11.5..13.5),
            )
            "coolant" -> reading.copy(
                target = L("Soll 80–110 (betriebswarm)"),
                inTarget = if (value > 110) false else (if (value >= 80) true else null),
            )
            "intake" -> reading.copy(
                target = L("Soll 10–50 (warm, Leerlauf)"),
                inTarget = if (warmIdle) value in 10.0..50.0 else null,
            )
            "throttle" -> reading.copy(
                target = L("Soll zu 0,15–1,22 · auf 3,90–4,80"),
                inTarget = if (value < 0.15 || value > 4.80) false
                           else if (value <= 1.22 || value >= 3.90) true
                           else reading.inTarget,
            )
            else -> reading
        }
    }

    // Learned values

    /**
     * Where the control unit keeps what it has learned (idle and mixture adaptation).
     * The four stretches are the ones an existing diagnostic app reads for its
     * adaptation page; which byte is which value is not known yet.
     */
    val adaptationRanges: List<Pair<Int, Int>> =
        listOf(Pair(0x0201, 13), Pair(0x020E, 13), Pair(0x0249, 13), Pair(0x0256, 13))

    /** Only reads; nothing in the control unit changes. */
    fun readAdaptation(session: DiagnosticSession): List<MemoryBlock> =
        adaptationRanges.map { MemoryBlock(it.first, session.readRAM(it.first, it.second)) }

    fun ignitionAdvance(raw: Int): Double = (144 - raw.toDouble()) * 0.75

    /** Two bytes in steps of 2 µs; includes the injector dead time. */
    fun injectionMilliseconds(high: Int, low: Int): Double = ((high shl 8) or low).toDouble() * 0.002

    // Fault memory

    data class Fault(
        val id: Int,
        val code: Int,
        val title: String,
        val detail: String,
        val status: List<String>,
        /**
         * The whole 5-byte record. The three bytes after the status are operating
         * data stored with the fault; their meaning is not confirmed on a real car.
         */
        val raw: String,
    )

    private val faultTexts: Map<Int, Pair<String, String>> = mapOf(
        12 to Pair("Diagnose-Beginn", "Kein Fehler, zeigt nur den Start der Diagnose an."),
        13 to Pair("Lambdasonde", "Signal ändert sich nicht: Unterbrechung oder Sonde kalt/defekt."),
        14 to Pair("Kühlmitteltemperaturfühler", "Spannung zu niedrig: Fühler oder Leitung hat Masseschluss."),
        15 to Pair("Kühlmitteltemperaturfühler", "Spannung zu hoch: Unterbrechung oder Stecker ohne Kontakt."),
        19 to Pair("Kurbelwellensensor", "Falsches oder gestörtes Drehzahlsignal."),
        21 to Pair("Drosselklappenpotentiometer", "Spannung zu hoch: Stecker ab, Masse unterbrochen oder Schluss nach Plus."),
        22 to Pair("Drosselklappenpotentiometer", "Spannung zu niedrig: Masseschluss oder 5-V-Versorgung fehlt."),
        25 to Pair("Einspritzventil", "Spannung zu hoch: Schluss nach Plus oder Wicklung defekt."),
        31 to Pair("Kurbelwellensensor", "Kein Drehzahlsignal. Bei Zündung an und stehendem Motor normal."),
        38 to Pair("Lambdasonde", "Spannung niedrig: mageres Signal oder Masseschluss."),
        39 to Pair("Lambdasonde", "Spannung hoch: fettes Signal oder Schluss nach Plus."),
        44 to Pair("Lambdasonde", "Gemisch zu mager: Falschluft, zu wenig Kraftstoffdruck, Ventil verstopft oder Sonde defekt."),
        45 to Pair("Lambdasonde", "Gemisch zu fett: zu viel Kraftstoffdruck, undichtes Ventil, Tankentlüftung oder Sonde defekt."),
        48 to Pair("Batteriespannung", "Zu niedrig: schwache Batterie, Ladung unzureichend oder schlechter Polkontakt."),
        49 to Pair("Batteriespannung", "Zu hoch: Laderegler überlädt."),
        51 to Pair("Steuergerät", "Fehler im Programmspeicher (PROM)."),
        52 to Pair("Motorkontrollleuchte", "Spannung niedrig: Lampe defekt, Leitung unterbrochen oder Kurzschluss."),
        53 to Pair("Kraftstoffpumpenrelais", "Spannung niedrig: Steuerleitung hat Masseschluss oder Spule kurzgeschlossen."),
        54 to Pair("Kraftstoffpumpenrelais", "Spannung hoch: Steuerleitung unterbrochen oder Schluss nach Plus."),
        55 to Pair("Steuergerät", "Selbsttest (RAM/ROM) fehlgeschlagen: Steuergerät defekt."),
        56 to Pair("Leerlaufsteller", "Spannung hoch: Wicklung kurzgeschlossen oder Schluss nach Plus."),
        57 to Pair("Leerlaufsteller", "Spannung niedrig: Wicklung/Leitung unterbrochen oder Masseschluss."),
        65 to Pair("CO-Potentiometer", "Spannung zu niedrig: Poti oder Leitung hat Masseschluss."),
        66 to Pair("CO-Potentiometer", "Spannung zu hoch: Unterbrechung."),
        67 to Pair("Leerlaufschalter", "Signal falsch: Schalter verstellt, öffnet nicht oder Leitungsfehler."),
        69 to Pair("Ansauglufttemperaturfühler", "Spannung zu niedrig: Fühler oder Leitung hat Masseschluss."),
        71 to Pair("Ansauglufttemperaturfühler", "Spannung zu hoch: Unterbrechung oder Stecker ohne Kontakt."),
        72 to Pair("Volllastschalter", "Signal falsch: Schalter verstellt, schließt nicht oder Leitungsfehler."),
        73 to Pair("Luftmengenmesser", "Signal zu niedrig: Stecker-/Leitungsfehler oder Sensor defekt."),
        74 to Pair("Luftmengenmesser", "Signal zu hoch: Unterbrechung, Leitungsfehler oder Sensor defekt."),
        75 to Pair("Drehmomentsteuerung", "Signal vom Getriebesteuergerät falsch (nur Automatik)."),
    )

    private val statusTexts: List<Pair<Int, String>> = listOf(
        Pair(0x40, "liegt jetzt an"),
        Pair(0x80, "sporadisch, liegt gerade nicht an"),
        Pair(0x20, "verzögert gespeichert"),
        Pair(0x10, "abgasrelevant"),
        Pair(0x08, "ungültiger Betriebsbereich"),
        Pair(0x04, "unzulässiger Wert"),
        Pair(0x02, "Schluss nach Masse"),
        Pair(0x01, "Schluss nach Plus"),
    )

    /**
     * The fault memory answer is a run of 5-byte records: code, status bits and three
     * bytes of stored operating data. Code 0 marks an empty slot; an empty memory
     * answers with a single 00. A real Motronic 1.5 sent 1F 60 C2 EE 14 for code 31.
     */
    fun decodeFaults(bytes: List<Int>): List<Fault> {
        val faults = mutableListOf<Fault>()
        var offset = 0
        while (offset + 5 <= bytes.size) {
            val record = bytes.subList(offset, offset + 5)
            offset += 5
            if (record[0] == 0) continue
            val code = record[0]
            val text = faultTexts[code]?.let { Pair(L(it.first), L(it.second)) }
                ?: Pair(L("Unbekannter Fehlercode"), L("Für Code %@ ist kein Text hinterlegt.", "$code"))
            val status = statusTexts.filter { record[1] and it.first != 0 }.map { L(it.second) }
            faults.add(Fault(faults.size, code, text.first, text.second,
                             status.ifEmpty { listOf(L("dauerhaft gespeichert")) }, hex(record)))
        }
        return faults
    }

    fun readFaults(session: DiagnosticSession): List<Fault> = decodeFaults(session.readDTCRaw().flatten())
}
