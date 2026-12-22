package de.omegadiag.kw71

/**
 * Which car a control unit belongs to, as far as its identification tells.
 *
 * The control unit only reports part and software numbers, never the model, and
 * the Motronic 1.5 of the C20NE was fitted to several Opels. So this is a table of
 * units that were actually seen; an unknown one gets no name.
 */
object Vehicle {
    private val known: List<Pair<Set<String>, String>> = listOf(
        // Read from a 1993 Omega A with the C20NE. The digits arrive back to front:
        // Bosch 0 261 200 368, software 1 267 357 044, GM 90 351 650 GG.
        Pair(setOf("8630021620", "4407537621", "05615309GG"), "OPEL OMEGA A 2.0i"),
        // The built-in simulation.
        Pair(setOf("SIMULIERT M1.5"), "OPEL OMEGA A 2.0i"),
    )

    private fun squeezed(text: String): String = text.filter { !it.isWhitespace() }

    fun name(idStrings: List<String>): String? {
        val reported = idStrings.map(::squeezed).toSet()
        return known.firstOrNull { entry ->
            entry.first.map(::squeezed).any { it in reported }
        }?.second
    }

    /**
     * Whether the readings and learned values were checked against this control unit.
     *
     * They are read from fixed memory addresses, which were only confirmed for the
     * units in the table above. Another Motronic 1.5 answers the same requests, but
     * its software may keep the values elsewhere.
     */
    fun isVerified(idStrings: List<String>): Boolean = name(idStrings) != null

    /**
     * The title line for a connected control unit: the car when it is known,
     * otherwise a neutral name, because the unit never reports the model.
     */
    fun title(idStrings: List<String>): String = name(idStrings) ?: unknownTitle

    const val unknownTitle = "OPEL MOTRONIC"

    /** Shown wherever values of a unit outside the table are displayed. */
    val unverifiedNotice: String
        get() = L("Steuergerät nicht geprüft: Kennung und Fehlerspeicher stimmen, Messwerte und Lernwerte können falsch sein.")

    /**
     * The identification in the form printed on the control unit's label.
     *
     * The Motronic 1.5 sends the digits of each number back to front
     * ("8630021620" for Bosch 0 261 200 368). Checked against the published
     * numbers of the Omega A unit; anything that fits no known pattern is passed on as it came.
     */
    fun identification(idStrings: List<String>): List<String> = idStrings.map { raw ->
        val text = squeezed(raw)
        val digits = text.takeWhile { it.isDigit() }.reversed()
        val suffix = text.dropWhile { it.isDigit() }
        fun grouped(sizes: List<Int>): String {
            var rest = digits
            val parts = mutableListOf<String>()
            for (size in sizes) { parts.add(rest.take(size)); rest = rest.drop(size) }
            return parts.joinToString(" ")
        }
        when {
            digits.length == 10 && digits.startsWith("0261") && suffix.isEmpty() ->
                "Bosch " + grouped(listOf(1, 3, 3, 3))
            digits.length == 10 && digits.startsWith("1267") && suffix.isEmpty() ->
                L("Software ") + grouped(listOf(1, 3, 3, 3))
            digits.length == 8 && digits.startsWith("90") && suffix.all { it.isLetter() } ->
                "GM " + grouped(listOf(2, 3, 3)) + (if (suffix.isEmpty()) "" else " $suffix")
            else -> raw
        }
    }
}
