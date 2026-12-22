package de.omegadiag.kw71

/** Where the Bluetooth link to the device at the diagnostic plug stands. */
sealed interface RelayLink {
    /** Nobody asked for the link. */
    data object Off : RelayLink
    data class Unavailable(val reason: String) : RelayLink
    data object Searching : RelayLink
    data object Connected : RelayLink
}

/** What the Bluetooth receiver knows at one moment. */
data class RelayPicture(
    val link: RelayLink = RelayLink.Off,
    val frame: RelayFrame? = null,
    /** True when the sender is connected but has sent nothing for a while. */
    val stale: Boolean = false,
) {
    private val live: RelayFrame?
        get() = frame?.takeIf { link == RelayLink.Connected && !stale && it.state == RelayFrame.State.connected }

    /** The readings worth showing: only while the sender really is talking to the control unit. */
    val readings: List<RelayReading> get() = live?.readings ?: emptyList()

    /** The car's name once the sender recognised the control unit. */
    val title: String get() = live?.title ?: "OPEL OMEGA"

    /** One line that says where the chain phone – sender – control unit stands. */
    val headline: String
        get() = when (link) {
            RelayLink.Off -> L("Nicht verbunden")
            is RelayLink.Unavailable -> link.reason
            RelayLink.Searching -> L("Suche das Gerät am Diagnosestecker …")
            RelayLink.Connected -> {
                val frame = frame
                if (frame == null || stale) L("Das Gerät am Diagnosestecker sendet keine Werte")
                else when (frame.state) {
                    RelayFrame.State.idle -> L("Das Gerät am Diagnosestecker ist nicht mit dem Auto verbunden")
                    RelayFrame.State.connecting -> L("Steuergerät wird geweckt …")
                    RelayFrame.State.failed -> L("Keine Verbindung zum Steuergerät")
                    RelayFrame.State.connected -> L("Verbunden")
                }
            }
        }
}

/**
 * The car's screen as plain data: a title, and either rows or one line that says why
 * there are none. Row titles stay the same from one update to the next, only the text
 * under them changes; the car treats that as a refresh and keeps the scroll position.
 */
data class CarBoard(val title: String, val headline: String, val hint: String, val rows: List<Row>) {
    data class Row(val title: String, val lines: List<String>)

    companion object {
        /** The most telling values first: cars show only a handful of rows. */
        private val order = listOf("rpm", "coolant", "battery", "lambda", "throttle", "injection",
                                   "advance", "airflow", "intake", "octane")

        /**
         * `local` is this phone's own connection (adapter on its USB port, or the simulation)
         * and wins while it is up; otherwise the picture received over Bluetooth is shown.
         * `limit` is how many rows the car accepts.
         */
        fun build(local: RelayFrame?, relay: RelayPicture, limit: Int): CarBoard {
            if (local != null && local.state != RelayFrame.State.idle) {
                val connected = local.state == RelayFrame.State.connected
                val headline = when (local.state) {
                    RelayFrame.State.connecting -> L("Steuergerät wird geweckt …")
                    RelayFrame.State.failed -> L("Keine Verbindung zum Steuergerät")
                    else -> L("Verbunden")
                }
                return CarBoard(if (connected) local.title ?: "OPEL OMEGA" else "OPEL OMEGA", headline, "",
                                if (connected) rows(local.readings, limit) else emptyList())
            }
            val hint = if (relay.link is RelayLink.Unavailable || relay.link == RelayLink.Off)
                L("Omega Diagnose auf dem Telefon öffnen und „Bluetooth“ oder den Adapter wählen.")
            else L("Die Werte kommen vom Gerät am Diagnosestecker.")
            return CarBoard(relay.title, relay.headline, hint, rows(relay.readings, limit))
        }

        internal fun rows(readings: List<RelayReading>, limit: Int): List<Row> {
            val sorted = readings.sortedBy { order.indexOf(it.id).let { at -> if (at < 0) order.size else at } }
            val shown = sorted.take(maxOf(limit, 0))
            // Values that get no row of their own ride along as a second line, so nothing is lost.
            val extra = sorted.drop(shown.size)
            return shown.mapIndexed { index, reading ->
                val second = extra.getOrNull(index)?.let { it.name + ": " + detail(it) }
                Row(reading.name, listOfNotNull(detail(reading), second))
            }
        }

        internal fun detail(reading: RelayReading): String {
            val value = if (reading.unit.isEmpty()) reading.value else reading.value + " " + reading.unit
            return if (reading.inTarget == false) L("%@ – außerhalb Soll", value) else value
        }
    }
}
