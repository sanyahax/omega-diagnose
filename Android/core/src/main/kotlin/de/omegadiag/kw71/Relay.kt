package de.omegadiag.kw71

/**
 * The Bluetooth LE link that carries the readings from the device at the diagnostic
 * plug to the phone that drives the car's screen. Same format as Relay.swift, so an
 * iPad running Omega Diagnose is a valid sender. Nothing travels the other way.
 */
object Relay {
    const val SERVICE = "D1186D4F-AF08-41F4-A9C5-3C7E1C0ECE0D"
    const val FRAMES = "5799DDF2-CC27-4BD9-928E-87D39E6C544F"
    /** Frame number, chunk index, chunk count. */
    const val HEADER_SIZE = 3
}

data class RelayReading(
    val id: String,
    val name: String,
    val value: String,
    val unit: String,
    val target: String? = null,
    val inTarget: Boolean? = null,
) {
    constructor(reading: Reading) :
        this(reading.id, reading.name, reading.value, reading.unit, reading.target, reading.inTarget)
}

data class RelayFrame(
    val state: State,
    /** The car's name once the control unit was recognised, for the title line. */
    val title: String?,
    val readings: List<RelayReading>,
) {
    /** What the sender's connection to the control unit is doing. */
    enum class State { idle, connecting, connected, failed }

    // Short keys, as in Relay.swift: every byte goes over the air.
    fun encode(): ByteArray {
        val out = StringBuilder("{\"s\":").append(Json.quote(state.name))
        if (title != null) out.append(",\"h\":").append(Json.quote(title))
        out.append(",\"r\":[")
        readings.forEachIndexed { index, reading ->
            if (index > 0) out.append(',')
            out.append("{\"i\":").append(Json.quote(reading.id))
                .append(",\"n\":").append(Json.quote(reading.name))
                .append(",\"v\":").append(Json.quote(reading.value))
                .append(",\"u\":").append(Json.quote(reading.unit))
            if (reading.target != null) out.append(",\"t\":").append(Json.quote(reading.target))
            if (reading.inTarget != null) out.append(",\"o\":").append(reading.inTarget)
            out.append('}')
        }
        return out.append("]}").toString().toByteArray(Charsets.UTF_8)
    }

    /** Splits the frame into notifications of at most `size` bytes. */
    fun chunks(number: Int, size: Int): List<ByteArray> {
        val body = encode()
        val room = maxOf(size - Relay.HEADER_SIZE, 1)
        val count = maxOf((body.size + room - 1) / room, 1)
        if (count > 255) return emptyList()
        return (0 until count).map { index ->
            val start = index * room
            val end = minOf(start + room, body.size)
            byteArrayOf(number.toByte(), index.toByte(), count.toByte()) + body.copyOfRange(start, end)
        }
    }

    companion object {
        /** null for anything that is not a complete, well-formed frame. */
        fun decode(body: ByteArray): RelayFrame? {
            val root = Json.parse(String(body, Charsets.UTF_8)) as? Map<*, *> ?: return null
            val state = State.entries.firstOrNull { it.name == root["s"] } ?: return null
            val list = root["r"] as? List<*> ?: return null
            val readings = list.map { entry ->
                val item = entry as? Map<*, *> ?: return null
                RelayReading(
                    id = item["i"] as? String ?: return null,
                    name = item["n"] as? String ?: return null,
                    value = item["v"] as? String ?: return null,
                    unit = item["u"] as? String ?: return null,
                    target = item["t"] as? String,
                    inTarget = item["o"] as? Boolean,
                )
            }
            return RelayFrame(state, root["h"] as? String, readings)
        }
    }
}

/**
 * Puts the notifications of one frame back together. A chunk of a newer frame
 * discards whatever was collected of the previous one.
 */
class RelayAssembler {
    private var number: Byte? = null
    private val parts = HashMap<Int, ByteArray>()

    fun add(chunk: ByteArray): RelayFrame? {
        if (chunk.size < Relay.HEADER_SIZE) return null
        val index = chunk[1].toInt() and 0xFF
        val count = chunk[2].toInt() and 0xFF
        if (count == 0 || index >= count) return null
        if (number != chunk[0]) {
            number = chunk[0]
            parts.clear()
        }
        parts[index] = chunk.copyOfRange(Relay.HEADER_SIZE, chunk.size)
        if (parts.size != count) return null
        var body = ByteArray(0)
        for (i in 0 until count) body += parts[i] ?: return null
        number = null
        parts.clear()
        return RelayFrame.decode(body)
    }
}

/** Just enough JSON for the frames: objects, arrays, strings, numbers, true, false, null. */
internal object Json {
    fun quote(text: String): String {
        val out = StringBuilder("\"")
        for (c in text) {
            when {
                c == '"' -> out.append("\\\"")
                c == '\\' -> out.append("\\\\")
                c == '\n' -> out.append("\\n")
                c == '\r' -> out.append("\\r")
                c == '\t' -> out.append("\\t")
                c < ' ' -> out.append("\\u%04x".format(c.code))
                else -> out.append(c)
            }
        }
        return out.append('"').toString()
    }

    /** The parsed value, or null when the text is not valid JSON (a JSON null is null, too). */
    fun parse(text: String): Any? = try {
        val parser = Parser(text)
        val value = parser.value()
        parser.space()
        if (parser.at != text.length) null else value
    } catch (error: IllegalArgumentException) {
        null
    } catch (error: IndexOutOfBoundsException) {
        null
    }

    private class Parser(val text: String) {
        var at = 0

        fun space() {
            while (at < text.length && text[at] in " \t\r\n") at++
        }

        private fun expect(word: String) {
            require(text.startsWith(word, at))
            at += word.length
        }

        fun value(): Any? {
            space()
            return when (text[at]) {
                '{' -> obj()
                '[' -> array()
                '"' -> string()
                't' -> { expect("true"); true }
                'f' -> { expect("false"); false }
                'n' -> { expect("null"); null }
                else -> number()
            }
        }

        private fun obj(): Map<String, Any?> {
            val map = LinkedHashMap<String, Any?>()
            at++
            space()
            if (text[at] == '}') { at++; return map }
            while (true) {
                space()
                val key = string()
                space()
                expect(":")
                map[key] = value()
                space()
                if (text[at] == ',') { at++; continue }
                expect("}")
                return map
            }
        }

        private fun array(): List<Any?> {
            val list = ArrayList<Any?>()
            at++
            space()
            if (text[at] == ']') { at++; return list }
            while (true) {
                list.add(value())
                space()
                if (text[at] == ',') { at++; continue }
                expect("]")
                return list
            }
        }

        private fun string(): String {
            require(text[at] == '"')
            at++
            val out = StringBuilder()
            while (true) {
                val c = text[at++]
                when (c) {
                    '"' -> return out.toString()
                    '\\' -> when (val escaped = text[at++]) {
                        'n' -> out.append('\n')
                        'r' -> out.append('\r')
                        't' -> out.append('\t')
                        'b' -> out.append('\b')
                        'f' -> out.append('\u000C')
                        'u' -> { out.append(text.substring(at, at + 4).toInt(16).toChar()); at += 4 }
                        '"', '\\', '/' -> out.append(escaped)
                        else -> throw IllegalArgumentException()
                    }
                    else -> out.append(c)
                }
            }
        }

        private fun number(): Double {
            val start = at
            while (at < text.length && text[at] in "+-0123456789.eE") at++
            require(at > start)
            return text.substring(start, at).toDouble()
        }
    }
}
