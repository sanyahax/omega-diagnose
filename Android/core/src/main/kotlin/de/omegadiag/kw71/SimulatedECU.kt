package de.omegadiag.kw71

import kotlin.random.Random

/**
 * A stand-in control unit that speaks KW71, so the program can be tried without a car.
 * All values it returns are invented.
 */
class SimulatedECU : ByteLink {
    override val echoesTx = true
    var address = 0x10
    var byteHandshake = true
    var kw2Ack = false
    var idBlocks = listOf("SIMULIERT M1.5", "C20NE")
    var ram: MutableList<Int> = MutableList(1024) { it and 0xFF }
    var faults: MutableList<List<Int>> = mutableListOf(listOf(13, 0x40, 22, 203, 0), listOf(73, 0x82, 60, 200, 0))
    /** Makes the values look like an idling engine instead of a fixed test pattern. */
    var animated = false
        set(value) {
            field = value
            if (!value) return
            ram[0x3B] = 22
            ram[0x3C] = 88
            ram[0x51] = 128
            ram[0x5B] = 0x06
            ram[0x5C] = 0x40
        }

    private val rx = ArrayDeque<Int>()
    private var breakOn = false
    private var wakeBits: MutableList<Boolean>? = null
    private var wakePending = false
    private var waitingForKw2Ack = false

    private var counter = 0
    private val outgoing = ArrayDeque<Int>()
    private var awaitedComplement: Int? = null
    private val incoming = ArrayList<Int>()
    private var queued = ArrayDeque<Pair<Int, List<Int>>>()

    // ByteLink

    override fun setBaud(baud: Int) {}

    override fun setBreak(on: Boolean) {
        if (on && wakeBits == null) wakeBits = mutableListOf()
        breakOn = on
    }

    override fun sleep(seconds: Double) {
        val bits = wakeBits
        if (seconds < 0.15 || bits == null) return
        bits.add(!breakOn)
        if (bits.size != 10) return
        wakeBits = null
        var value = 0
        for (i in 0 until 7) if (bits[i + 1]) value = value or (1 shl i)
        wakePending = !bits[0] && bits[9] && value == address and 0x7F
    }

    override fun discardInput() { rx.clear() }

    override fun readByte(timeout: Double): Int? {
        if (wakePending) {
            wakePending = false
            counter = 0
            rx.addAll(listOf(0x55, 0xC7, 0x80))
            queued = ArrayDeque(idBlocks.map { Pair(Title.ascii, it.toByteArray(Charsets.UTF_8).map { b -> b.toInt() and 0xFF }) })
            if (kw2Ack) waitingForKw2Ack = true else sendNext()
        }
        // Without the answer to key byte 2 it starts over, like a real one.
        if (rx.isEmpty() && waitingForKw2Ack) rx.addAll(listOf(0x55, 0xC7, 0x80))
        return rx.removeFirstOrNull()
    }

    override fun write(bytes: List<Int>) {
        for (byte in bytes) {
            rx.addLast(byte)
            val expected = awaitedComplement
            if (waitingForKw2Ack) {
                waitingForKw2Ack = false
                if (byte == inv(0x80)) sendNext()
            } else if (expected != null) {
                awaitedComplement = null
                if (byte == expected) pump() else outgoing.clear()
            } else {
                accept(byte)
            }
        }
    }

    // Protocol

    private fun accept(byte: Int) {
        incoming.add(byte)
        val complete = incoming.size == incoming[0] + 1
        if (byteHandshake && !complete) rx.addLast(inv(byte))
        if (!complete) return
        val block = incoming.toList()
        incoming.clear()
        if (!(block.size >= 4 && block.last() == Title.end)) return
        counter = block[1]
        handle(block[2], block.subList(3, block.size - 1))
    }

    private fun handle(title: Int, data: List<Int>) {
        if (title == Title.endSession) {
            queued.clear()
            return
        }
        if (title != Title.ack) queued = ArrayDeque(answers(title, data))
        sendNext()
    }

    /** What the control unit sends back for one request block, before its closing ACK. */
    fun answers(title: Int, data: List<Int>): List<Pair<Int, List<Int>>> = when {
        title == Title.ack || title == Title.endSession -> emptyList()
        title == Title.readRAM && data.size == 3 -> {
            val start = (data[1] shl 8) or data[2]
            val end = start + data[0]
            if (end <= ram.size) listOf(Pair(Title.ramData, ram.subList(start, end).toList()))
            else listOf(Pair(Title.nak, emptyList()))
        }
        title == Title.readADC && data.size == 1 -> listOf(Pair(Title.adcData, listOf(0x00, adcValue(data[0]))))
        title == Title.readDTC -> faults.map { Pair(Title.dtcData, it) }
        title == Title.clearDTC -> {
            faults.clear()
            emptyList()
        }
        else -> listOf(Pair(Title.nak, emptyList()))
    }

    private val idle = mapOf(1 to 203, 2 to 175, 3 to 74, 4 to 28, 5 to 110, 6 to 150, 8 to 60)

    private fun adcValue(channel: Int): Int {
        if (!animated) return 0x80
        val jitter = Random.nextInt(-2, 3)
        ram[0x3C] = (88 + Random.nextInt(-3, 4)).coerceIn(0, 255)
        return ((idle[channel] ?: 0) + (if (channel == 5) jitter * 20 else jitter)).coerceIn(0, 255)
    }

    private fun sendNext() {
        val (title, data) = queued.removeFirstOrNull() ?: Pair(Title.ack, emptyList())
        counter = (counter + 1) and 0xFF
        outgoing.clear()
        outgoing.addAll(Block(counter, title, data).bytes)
        pump()
    }

    private fun pump() {
        while (outgoing.isNotEmpty()) {
            val byte = outgoing.removeFirst()
            rx.addLast(byte)
            if (byteHandshake && outgoing.isNotEmpty()) {
                awaitedComplement = inv(byte)
                return
            }
        }
    }
}
