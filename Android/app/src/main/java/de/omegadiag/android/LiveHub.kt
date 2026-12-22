package de.omegadiag.android

import de.omegadiag.kw71.CarBoard
import de.omegadiag.kw71.RelayFrame

/**
 * The meeting point of the phone screen and the car screen: what this phone's own
 * connection (adapter on its USB port, or the simulation) shows right now. Set by
 * DiagModel, read by the Android Auto screen. Main thread only.
 */
object LiveHub {
    val listeners = HashSet<() -> Unit>()

    /** null while the phone is not connected itself, or only receives over Bluetooth. */
    var local: RelayFrame? = null
        set(value) {
            if (field == value) return
            field = value
            listeners.toList().forEach { it() }
        }

    fun board(limit: Int): CarBoard = CarBoard.build(local, RelayReceiver.picture, limit)
}
