package de.omegadiag.kw71

/**
 * A stand-in OP-COM adapter with a control unit behind it. It answers the adapter
 * frames the way the recorded sessions show; the measured values are invented.
 */
class SimulatedOpcom : ByteLink {
    override val echoesTx = false
    var address = 0x10
    /** The adapter only understands frames sent at this speed. */
    var adapterBaud = 500_000
    val ecu = SimulatedECU()
    /** As recorded from a real control unit: three text blocks and one filler block. */
    var idBlocks: List<List<Int>> = listOf(ascii("8630021620"), ascii("SIMULIERT"), ascii("C20NE"),
                                           listOf(0xFF, 0xFF, 0xFF))

    private var baud = 0
    private val rx = ArrayDeque<Int>()
    private val incoming = ArrayList<Int>()
    private var active = false
    private var counter = 0

    override fun setBaud(baud: Int) { this.baud = baud }
    override fun setBreak(on: Boolean) {}
    override fun sleep(seconds: Double) {}
    override fun discardInput() { rx.clear() }

    override fun readByte(timeout: Double): Int? {
        // While a session is open the adapter keeps exchanging ACK blocks and reports each one.
        if (rx.isEmpty() && active && timeout > 0) {
            testerAck(Title.end)
            ecuBlock(Title.ack, emptyList())
        }
        return rx.removeFirstOrNull()
    }

    override fun write(bytes: List<Int>) {
        if (baud != adapterBaud) return
        incoming.addAll(bytes)
        while (incoming.size >= 3) {
            val length = incoming[0] or (incoming[1] shl 8)
            if (incoming.size < length + 3) return
            val payload = incoming.subList(2, length + 2).toList()
            val valid = incoming.subList(0, length + 2).sum() and 0xFF == incoming[length + 2]
            incoming.subList(0, length + 3).clear()
            if (valid && payload.isNotEmpty()) handle(payload)
        }
    }

    private fun handle(p: List<Int>) {
        when {
            p[0] == 0xFF -> {}
            p[0] == 0xAB -> emit(listOf(0xEB) + ascii("OI123456-1234"))
            p[0] == 0xAA -> emit(listOf(0xEA, 0x01, 0x99))
            p[0] == 0x74 -> emit(listOf(0xB4, 0x75, 0x00))
            p[0] == 0xAC || p[0] == 0x73 || p[0] == 0x82 || p[0] == 0x20 ->
                emit(listOf((p[0] + 0x40) and 0xFF, if (p.size > 1) p[1] else 0, 0x00))
            p[0] == 0x17 && p.size == 2 -> {
                emit(listOf(0x57, p[1], 0x00))
                if (p[1] != address) return
                emit(listOf(0xF1, 0x30, 0x00))
                emit(listOf(0xF0, 0x55, 0xC7, 0x80))
                counter = 0
                active = true
                for (block in idBlocks) {
                    ecuBlock(Title.ascii, block)
                    testerAck(block[0])
                }
                ecuBlock(Title.ack, emptyList())
            }
            p[0] == 0x18 && p.size >= 5 -> {
                emit(listOf(0x7F, 0x78, 0x04))
                if (!active) return
                val length = p[1]
                val title = p[3]
                val data = p.subList(4, p.size - 1)
                emit(listOf(0x58, length, 0x00))
                counter = (counter + 1) and 0xFF
                emit(listOf(0xFE, inv(length), inv(counter), inv(title), Title.end))
                if (title == Title.endSession) {
                    active = false
                    return
                }
                for ((answerTitle, answerData) in ecu.answers(title, data)) {
                    ecuBlock(answerTitle, answerData)
                    testerAck(answerData.firstOrNull() ?: Title.end)
                }
                ecuBlock(Title.ack, emptyList())
            }
            else -> emit(listOf(0x7F, p[0], 0x11))
        }
    }

    /** One block from the control unit, reported as an FD frame. */
    private fun ecuBlock(title: Int, data: List<Int>) {
        counter = (counter + 1) and 0xFF
        emit(listOf(0xFD) + Block(counter, title, data).bytes)
    }

    /** The adapter's own ACK block, reported as the complements the control unit sent back. */
    private fun testerAck(stale: Int) {
        counter = (counter + 1) and 0xFF
        emit(listOf(0xFE, inv(3), inv(counter), inv(Title.ack), stale))
    }

    private fun emit(payload: List<Int>) {
        val head = listOf(payload.size and 0xFF, (payload.size shr 8) and 0xFF) + payload
        rx.addAll(head + listOf(head.sum() and 0xFF))
    }

    private companion object {
        fun ascii(text: String): List<Int> = text.toByteArray(Charsets.UTF_8).map { it.toInt() and 0xFF }
    }
}
