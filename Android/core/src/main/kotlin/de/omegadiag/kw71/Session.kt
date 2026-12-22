package de.omegadiag.kw71

/** One KW71 block: length byte, counter, title, data, end marker 0x03. */
data class Block(val counter: Int, val title: Int, val data: List<Int> = emptyList()) {
    /** The bytes on the wire. The length byte counts everything after itself. */
    val bytes: List<Int> get() = listOf((data.size + 3) and 0xFF, counter, title) + data + listOf(Title.end)
}

object Title {
    const val readRAM = 0x01
    const val clearDTC = 0x05
    const val endSession = 0x06
    const val readDTC = 0x07
    const val readADC = 0x08
    const val ack = 0x09
    const val nak = 0x0A
    const val ascii = 0xF6
    const val adcData = 0xFB
    const val dtcData = 0xFC
    const val ramData = 0xFE
    const val end = 0x03
}

/** Errors of the diagnostic core. `description` is the text for the user, as in the Swift core. */
abstract class DiagnosticException : Exception() {
    abstract val description: String
    override val message: String get() = description
    final override fun toString(): String = description
}

sealed class KW71Error : DiagnosticException() {
    object NoSync : KW71Error()
    data class Timeout(val what: String) : KW71Error()
    data class EchoMismatch(val sent: Int, val got: Int?) : KW71Error()
    data class BadComplement(val sent: Int, val got: Int?) : KW71Error()
    data class MalformedBlock(val why: String) : KW71Error()
    object Rejected : KW71Error()
    data class MissingAnswer(val expected: Int) : KW71Error()

    override val description: String
        get() {
            fun hex(b: Int?): String = b?.let { hex2(it) } ?: L("nichts")
            return when (this) {
                is NoSync -> L("Keine Antwort vom Steuergerät (Sync-Byte 0x55 fehlt). Zündung an? Adresse und Baudrate richtig?")
                is Timeout -> L("Zeitüberschreitung: %@", what)
                is EchoMismatch -> L("Kabel-Echo falsch: gesendet %@, gelesen %@", hex(sent), hex(got))
                is BadComplement -> L("Steuergerät hat Byte %@ nicht bestätigt (gelesen %@)", hex(sent), hex(got))
                is MalformedBlock -> L("Ungültiger Block: %@", why)
                is Rejected -> L("Steuergerät hat den Befehl abgelehnt (NAK)")
                is MissingAnswer -> L("Antwortblock mit Titel %@ fehlt", hex(expected))
            }
        }
}

/** What the program needs from a connection to the control unit, whichever adapter carries it. */
interface DiagnosticSession {
    /** Receives one line per block or event; meant for a raw log at the car. */
    var trace: ((String) -> Unit)?
    val keyBytes: Pair<Int, Int>?
    val idStrings: List<String>
    fun connect()
    /** Sends one block and returns everything the control unit answers before its closing ACK. */
    fun request(title: Int, data: List<Int> = emptyList()): List<Block>
    fun keepAlive()
    fun end()

    /** The key word as a number, with the parity bits removed (71 for KW71). */
    val keyWord: Int?
        get() = keyBytes?.let { (it.first and 0x7F) or ((it.second and 0x7F) shl 7) }

    fun readRAM(address: Int, count: Int): List<Int> {
        val answers = request(Title.readRAM, listOf(count and 0xFF, (address shr 8) and 0xFF, address and 0xFF))
        val block = answers.firstOrNull { it.title == Title.ramData }
            ?: throw KW71Error.MissingAnswer(Title.ramData)
        return block.data
    }

    fun readADC(channel: Int): List<Int> {
        val answers = request(Title.readADC, listOf(channel and 0xFF))
        val block = answers.firstOrNull { it.title == Title.adcData }
            ?: throw KW71Error.MissingAnswer(Title.adcData)
        return block.data
    }

    /** The undecoded fault memory, one entry per answer block. */
    fun readDTCRaw(): List<List<Int>> =
        request(Title.readDTC).filter { it.title == Title.dtcData }.map { it.data }

    fun clearDTC() {
        request(Title.clearDTC)
    }
}

/** The printable text of an identification block; null for filler blocks such as FF FF FF. */
internal fun idString(data: List<Int>): String? {
    val text = data.filter { it in 0x20..0x7E }.map { it.toChar() }.joinToString("").trim(' ', '\t')
    return text.ifEmpty { null }
}

data class Config(
    /** 5-baud wake-up address of the control unit. */
    var address: Int = 0x10,
    var baud: Int = 9600,
    /**
     * The receiver answers every byte except the end marker with its complement.
     * Seen on a real Motronic 1.5 (recorded through an OP-COM adapter).
     */
    var byteHandshake: Boolean = true,
    /** The tester answers key byte 2 with its complement before the first block. */
    var kw2Ack: Boolean = false,
    var interByteDelay: Double = 0.005,
    var turnaroundDelay: Double = 0.02,
    var byteTimeout: Double = 1.0,
    var blockTimeout: Double = 2.0,
)

class Session(private val link: ByteLink, val config: Config = Config()) : DiagnosticSession {
    override var trace: ((String) -> Unit)? = null

    private var lastCounter = 0
    override var keyBytes: Pair<Int, Int>? = null
        private set
    override var idStrings: List<String> = emptyList()
        private set

    // Connection

    override fun connect() {
        lastCounter = 0
        link.setBaud(config.baud)
        link.discardInput()
        sendFiveBaud(config.address)
        link.discardInput()

        var sync: Int?
        val deadline = now() + 2.0
        do {
            sync = link.readByte(0.5)
        } while (sync != 0x55 && sync != null && now() < deadline)
        if (sync != 0x55) throw KW71Error.NoSync

        val kw1 = read(config.byteTimeout, L("Schlüsselbyte 1"))
        val kw2 = read(config.byteTimeout, L("Schlüsselbyte 2"))
        keyBytes = Pair(kw1, kw2)
        trace?.invoke("SYNC 55  KW ${hex2(kw1)} ${hex2(kw2)}")
        if (config.kw2Ack) {
            link.sleep(0.03)
            transmit(inv(kw2))
        }

        // Some control units wait for the complement of key byte 2 and repeat sync and key
        // bytes until it comes. A block never starts with 55, so the repeat is unmistakable.
        var first: Int? = null
        if (!config.kw2Ack) {
            val byte = read(config.blockTimeout, L("Blockanfang"))
            if (byte == 0x55) {
                read(config.byteTimeout, L("Schlüsselbyte 1"))
                val again = read(config.byteTimeout, L("Schlüsselbyte 2"))
                link.sleep(0.03)
                transmit(inv(again))
                trace?.invoke("SYNC 55  (wiederholt)  KW2-ACK ${hex2(inv(again))}")
            } else {
                first = byte
            }
        }

        // The control unit introduces itself with ASCII blocks until it sends a plain ACK.
        idStrings = collectAnswers(first).filter { it.title == Title.ascii }.mapNotNull { idString(it.data) }
    }

    /** 7 data bits, odd parity, one stop bit at 5 baud, bit-banged with the break line. */
    private fun sendFiveBaud(address: Int) {
        val seven = address and 0x7F
        val parity = if (Integer.bitCount(seven) % 2 == 0) 0x80 else 0
        val frame = seven or parity
        trace?.invoke("5-BAUD ${hex2(address)}")
        link.setBreak(true)
        link.sleep(0.2)
        for (bit in 0 until 8) {
            link.setBreak((frame shr bit) and 1 == 0)
            link.sleep(0.2)
        }
        link.setBreak(false)
        link.sleep(0.2)
    }

    // Requests

    override fun keepAlive() {
        request(Title.ack, emptyList())
    }

    override fun end() {
        send(Title.endSession, emptyList())
    }

    override fun request(title: Int, data: List<Int>): List<Block> {
        send(title, data)
        return collectAnswers()
    }

    private fun collectAnswers(firstLength: Int? = null): List<Block> {
        val answers = mutableListOf<Block>()
        var first = firstLength
        while (true) {
            val block = receive(first)
            first = null
            if (block.title == Title.ack) return answers
            if (block.title == Title.nak) throw KW71Error.Rejected
            answers.add(block)
            send(Title.ack, emptyList())
        }
    }

    // Blocks and bytes

    private fun send(title: Int, data: List<Int>) {
        lastCounter = (lastCounter + 1) and 0xFF
        val block = Block(lastCounter, title, data)
        val bytes = block.bytes
        link.sleep(config.turnaroundDelay)
        for ((i, byte) in bytes.withIndex()) {
            transmit(byte)
            if (i == bytes.size - 1) break
            if (config.byteHandshake) {
                val answer = link.readByte(config.byteTimeout)
                if (answer != inv(byte)) throw KW71Error.BadComplement(byte, answer)
            } else {
                link.sleep(config.interByteDelay)
            }
        }
        trace?.invoke("TX  " + hex(bytes))
    }

    /** `first` is the length byte when the caller has already read it. */
    private fun receive(first: Int? = null): Block {
        val length = first ?: read(config.blockTimeout, L("Blockanfang"))
        if (length < 3) throw KW71Error.MalformedBlock(L("Länge %@", "$length"))
        if (config.byteHandshake) transmit(inv(length))
        val body = mutableListOf<Int>()
        for (i in 0 until length) {
            val byte = read(config.byteTimeout, L("Byte %@ von %@", "${i + 1}", "$length"))
            body.add(byte)
            if (config.byteHandshake && i < length - 1) transmit(inv(byte))
        }
        trace?.invoke("RX  " + hex(listOf(length) + body))
        if (body.last() != Title.end) throw KW71Error.MalformedBlock(L("Endmarke 03 fehlt"))
        lastCounter = body[0]
        return Block(body[0], body[1], body.subList(2, body.size - 1).toList())
    }

    private fun transmit(byte: Int) {
        link.write(listOf(byte))
        if (!link.echoesTx) return
        val echo = link.readByte(0.2)
        if (echo != byte) throw KW71Error.EchoMismatch(byte, echo)
    }

    private fun read(timeout: Double, what: String): Int =
        link.readByte(timeout) ?: throw KW71Error.Timeout(what)
}
