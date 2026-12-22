package de.omegadiag.kw71

/**
 * A half-duplex byte channel to the K-line: a real serial port or the simulator.
 * Bytes are passed as Int values 0…255. Times are in seconds, as in the Swift core.
 */
interface ByteLink {
    /** True when the adapter reads back everything it sends (normal for KKL cables). */
    val echoesTx: Boolean
    fun setBaud(baud: Int)
    /** Pulls the K-line low (true) or releases it (false). Used for the 5-baud wake-up. */
    fun setBreak(on: Boolean)
    fun write(bytes: List<Int>)
    /** Returns null when no byte arrived within the timeout. */
    fun readByte(timeout: Double): Int?
    fun discardInput()
    fun sleep(seconds: Double)
}

internal fun hex(bytes: List<Int>): String = bytes.joinToString(" ") { hex2(it) }
internal fun hex2(byte: Int): String = "%02X".format(byte and 0xFF)
internal fun inv(byte: Int): Int = byte.inv() and 0xFF

/** Seconds on a clock that only runs forward, for deadlines. */
internal fun now(): Double = System.nanoTime() / 1e9
