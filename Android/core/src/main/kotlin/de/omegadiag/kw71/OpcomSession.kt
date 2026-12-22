package de.omegadiag.kw71

sealed class OpcomError : DiagnosticException() {
    object NoAdapter : OpcomError()
    data class Refused(val what: String) : OpcomError()
    data class Timeout(val what: String) : OpcomError()

    override val description: String
        get() = when (this) {
            is NoAdapter -> L("Der OP-COM-Adapter antwortet nicht. Richtiger Anschluss gewählt?")
            is Refused -> L("Der OP-COM-Adapter hat einen Befehl nicht angenommen: %@", what)
            is Timeout -> L("Zeitüberschreitung am OP-COM-Adapter: %@", what)
        }
}

/**
 * A KW71 session carried by an OP-COM adapter (FT232 plus its own controller).
 *
 * The adapter does the 5-baud wake-up, the per-byte complements and the idle ACK
 * blocks itself. The host only exchanges frames with it:
 * `[length low][length high][command][data …][sum of all previous bytes]`.
 * An answer carries the command byte plus 0x40. The command set below is what the
 * OP-COM program was recorded sending to a 1993 Omega A C20NE (firmware 1.99).
 */
class OpcomSession(private val link: ByteLink, val address: Int = 0x10) : DiagnosticSession {
    companion object {
        /**
         * Tried in this order until the adapter answers the serial number request.
         * A real adapter with firmware 1.99 answered at 500000.
         */
        val probeBauds = listOf(500_000, 115_200, 230_400, 460_800, 1_000_000, 57_600, 38_400,
                                19_200, 9_600, 250_000, 2_000_000, 3_000_000)

        /** macOS names the port after the serial number in the FT232, "OP-COMV2" on these adapters. */
        fun looksLikeOpcom(path: String): Boolean {
            val name = path.uppercase()
            return name.contains("OP_COM") || name.contains("OP-COM") || name.contains("OPCOM")
        }
    }

    /** The adapter's own serial speed; null means try the list above. */
    var adapterBaud: Int? = null
    /** How long to wait for sync and key bytes after one wake-up. */
    var wakeTimeout = 5.0
    /** The OP-COM program tries the wake-up three times before giving up. */
    var wakeAttempts = 3
    var answerTimeout = 3.0
    /** Pause after every byte sent to the adapter. */
    var byteGap = 0.002
    override var trace: ((String) -> Unit)? = null

    override var keyBytes: Pair<Int, Int>? = null
        private set
    override var idStrings: List<String> = emptyList()
        private set
    var serialNumber: String? = null
        private set
    var firmware: String? = null
        private set

    private val buffer = ArrayList<Int>()
    private val recent = ArrayList<List<Int>>()

    // Session

    override fun connect() {
        findAdapter()
        val version = command(listOf(0xAA))
        if (version.size >= 3) {
            firmware = "%X.%02X".format(version[1], version[2])
            trace?.invoke("OP-COM Firmware $firmware")
        }
        // Line and timing setup, replayed as recorded for the engine control unit on pin 7.
        val setup: List<List<Int>> = listOf(
            listOf(0xAC, 0x01), listOf(0x74), listOf(0x73, 0x01, 0x00, 0xFB), listOf(0x73, 0x02, 0x30, 0xEC),
            listOf(0x73, 0x01, 0x50, 0xE7), listOf(0x73, 0x02, 0x50, 0xE7), listOf(0x73, 0x04), listOf(0x82, 0x02),
            listOf(0x20, 0x07),
        )
        for (step in setup) {
            val answer = command(step)
            if (answer.last() != 0) throw OpcomError.Refused(hex(step) + " → " + hex(answer))
        }

        keyBytes = null
        for (attempt in 0 until wakeAttempts) {
            if (keyBytes != null) continue
            val answer = command(listOf(0x17, address))
            if (answer.last() != 0) throw OpcomError.Refused(hex(listOf(0x17, address)) + " → " + hex(answer))
            // F1 announces the wake-up, F0 carries sync byte and key bytes once the control unit answers.
            val keys = waitFrame(wakeTimeout) { it.first() == 0xF0 && it.size >= 4 && it[1] == 0x55 }
            if (keys != null) keyBytes = Pair(keys[2], keys[3])
        }
        val keys = keyBytes ?: throw KW71Error.NoSync
        trace?.invoke("SYNC 55  KW ${hex2(keys.first)} ${hex2(keys.second)}")

        // The control unit introduces itself; the adapter acknowledges each block on its own.
        idStrings = collectAnswers(L("Kennung")).filter { it.title == Title.ascii }.mapNotNull { idString(it.data) }
    }

    override fun request(title: Int, data: List<Int>): List<Block> {
        drain()
        // The adapter fills in the block counter itself.
        val length = (data.size + 3) and 0xFF
        send(listOf(0x18, length, 0x00, title) + data + listOf(Title.end))
        trace?.invoke("TX  " + hex(listOf(length, 0x00, title) + data + listOf(Title.end)))

        // 7F 78 = queued, 58 = on the wire, FE = the control unit's complements for our block.
        val deadline = now() + answerTimeout
        while (true) {
            val frame = readFrame(deadline - now())
            if (frame == null) {
                traceRecent()
                throw OpcomError.Timeout(L("Block %@ wurde nicht gesendet", hex(listOf(title))))
            }
            if (frame.first() == 0x58 && frame.last() != 0) throw OpcomError.Refused(hex(frame))
            if (frame.first() == 0x7F && (frame.size < 2 || frame[1] != 0x78)) throw OpcomError.Refused(hex(frame))
            if (frame.first() == 0xFE && frame.size >= 4 && frame[1] == inv(length) && frame[3] == inv(title)) break
        }
        return collectAnswers(L("Antwort auf %@", hex(listOf(title))))
    }

    /** The adapter keeps the session alive; reading away its reports is all that is left to do. */
    override fun keepAlive() {
        drain()
    }

    override fun end() {
        drain()
        send(listOf(0x18, 0x03, 0x00, Title.endSession, Title.end))
        waitFrame(0.5) { it.first() == 0x7F || it.first() == 0x58 }
    }

    /** Blocks from the control unit (FD frames) up to its next plain ACK. */
    private fun collectAnswers(what: String): List<Block> {
        val answers = mutableListOf<Block>()
        val deadline = now() + answerTimeout
        while (true) {
            val frame = readFrame(deadline - now())
            if (frame == null) {
                traceRecent()
                throw OpcomError.Timeout(what)
            }
            if (frame.first() != 0xFD) continue
            if (!(frame.size >= 5 && frame[1] == frame.size - 2 && frame.last() == Title.end)) {
                throw KW71Error.MalformedBlock(hex(frame))
            }
            val block = Block(frame[2], frame[3], frame.subList(4, frame.size - 1).toList())
            if (block.title == Title.ack) return answers
            trace?.invoke("RX  " + hex(frame.drop(1)))
            if (block.title == Title.nak) throw KW71Error.Rejected
            answers.add(block)
        }
    }

    // Adapter frames

    private fun findAdapter() {
        for (baud in adapterBaud?.let { listOf(it) } ?: probeBauds) {
            link.setBaud(baud)
            link.sleep(0.05)
            link.discardInput()
            buffer.clear()
            // The OP-COM program opens every session with this frame; it is not answered.
            send(listOf(0xFF, 0xC5, 0x34, 0xDA, 0x2A))
            send(listOf(0xAB))
            val answer = waitFrame(0.4) { it.first() == 0xEB }
            if (answer != null) {
                adapterBaud = baud
                serialNumber = answer.drop(1).filter { it in 0x20..0x7E }.map { it.toChar() }.joinToString("")
                trace?.invoke(L("OP-COM %@ bei %@ Baud", serialNumber ?: "", "$baud"))
                return
            }
        }
        throw OpcomError.NoAdapter
    }

    /** Sends one adapter command and returns its answer frame. */
    private fun command(payload: List<Int>): List<Int> {
        send(payload)
        val answer = waitFrame(1.0) { it.first() == (payload[0] + 0x40) and 0xFF }
            ?: throw OpcomError.Timeout(L("keine Antwort auf %@", hex(payload)))
        trace?.invoke("OP  " + hex(payload) + " → " + hex(answer))
        return answer
    }

    private fun send(payload: List<Int>) {
        val head = listOf(payload.size and 0xFF, (payload.size shr 8) and 0xFF) + payload
        // The adapter loses bytes that arrive back to back: tested on a real one, a frame sent
        // in one piece is refused (7F 7F 00), the same frame with 2 ms between bytes is answered.
        for (byte in head + listOf(head.sum() and 0xFF)) {
            link.write(listOf(byte))
            link.sleep(byteGap)
        }
    }

    private fun waitFrame(timeout: Double, wanted: (List<Int>) -> Boolean): List<Int>? {
        val deadline = now() + timeout
        while (true) {
            val frame = readFrame(deadline - now()) ?: return null
            if (wanted(frame)) return frame
        }
    }

    /** What the adapter last reported, written to the log when an answer fails to arrive. */
    private fun traceRecent() {
        trace?.invoke(if (recent.isEmpty()) L("OP< nichts mehr empfangen")
                      else L("OP< zuletzt: ") + recent.joinToString(" | ") { hex(it) })
        if (buffer.isNotEmpty()) trace?.invoke(L("OP< unvollständig: ") + hex(buffer))
    }

    private fun readFrame(timeout: Double): List<Int>? {
        val deadline = now() + timeout
        while (true) {
            val frame = nextFrame()
            if (frame != null) {
                recent.add(frame)
                if (recent.size > 8) recent.removeAt(0)
                return frame
            }
            val left = deadline - now()
            if (left <= 0) return null
            link.readByte(minOf(left, 0.25))?.let { buffer.add(it) }
        }
    }

    /** Takes everything that already arrived, so idle reports do not pile up in the serial buffer. */
    private fun drain() {
        while (true) {
            val byte = link.readByte(0.0) ?: break
            buffer.add(byte)
        }
        while (nextFrame() != null) { /* thrown away */ }
    }

    /** The next frame with a correct checksum; bytes that fit no frame are skipped one at a time. */
    private fun nextFrame(): List<Int>? {
        while (buffer.size >= 3) {
            val length = buffer[0] or (buffer[1] shl 8)
            if (length !in 1..300) { buffer.removeAt(0); continue }
            if (buffer.size < length + 3) return null
            if (buffer.subList(0, length + 2).sum() and 0xFF == buffer[length + 2]) {
                val payload = buffer.subList(2, length + 2).toList()
                buffer.subList(0, length + 3).clear()
                return payload
            }
            buffer.removeAt(0)
        }
        return null
    }
}
