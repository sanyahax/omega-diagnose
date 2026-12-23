package de.omegadiag.android

import android.app.Application
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.compose.runtime.snapshotFlow
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.launch
import de.omegadiag.kw71.Config
import de.omegadiag.kw71.DiagnosticException
import de.omegadiag.kw71.DiagnosticSession
import de.omegadiag.kw71.KW71Error
import de.omegadiag.kw71.L
import de.omegadiag.kw71.MemoryBlock
import de.omegadiag.kw71.MixtureTracker
import de.omegadiag.kw71.Motronic15
import de.omegadiag.kw71.OpcomSession
import de.omegadiag.kw71.Reading
import de.omegadiag.kw71.RelayFrame
import de.omegadiag.kw71.RelayLink
import de.omegadiag.kw71.RelayPicture
import de.omegadiag.kw71.RelayReading
import de.omegadiag.kw71.Session
import de.omegadiag.kw71.SimulatedECU
import de.omegadiag.kw71.Vehicle
import java.io.Closeable
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Owns the connection. Everything that touches the K-line runs on one thread,
 * so polling and commands such as "read fault memory" never overlap.
 * Mirrors PadModel of the iPad app.
 */
class DiagModel(application: Application) : AndroidViewModel(application) {
    sealed interface Status {
        data object Disconnected : Status
        data object Connecting : Status
        data object Connected : Status
        data class Failed(val message: String) : Status
    }

    /** `label` is the German text, which is also the L10n key. */
    enum class Port(val label: String) {
        Simulation("Simulation"),
        Opcom("OP-COM (USB)"),
        /** A plain KKL cable: this device does the 5-baud wake-up and the KW71 timing itself. */
        Kkl("KKL-Kabel (USB)"),
        /** A second device sits at the adapter and sends the readings over Bluetooth. */
        Relay("Bluetooth"),
    }

    var status by mutableStateOf<Status>(Status.Disconnected)
        private set
    var idStrings by mutableStateOf(emptyList<String>())
        private set
    var readings by mutableStateOf(emptyList<Reading>())
        private set
    var faults by mutableStateOf<List<Motronic15.Fault>?>(null)
        private set
    var faultMessage by mutableStateOf<String?>(null)
        private set
    var learned by mutableStateOf<List<MemoryBlock>?>(null)
        private set
    var learnedMessage by mutableStateOf<String?>(null)
        private set
    val log = mutableStateListOf<String>()
    var logging by mutableStateOf(true)
    var port by mutableStateOf(Port.Simulation)
    /** True while Android's question about USB access is open. */
    var awaitingPermission by mutableStateOf(false)
        private set

    val isSimulation: Boolean get() = port == Port.Simulation
    val isRelay: Boolean get() = port == Port.Relay
    /** While receiving over Bluetooth: where the chain to the control unit stands. */
    var relayHeadline by mutableStateOf("")
        private set
    private var relayTitle by mutableStateOf("OPEL OMEGA")
    private val relayListener: (RelayPicture) -> Unit = { showRelay(it) }
    val isBusy: Boolean get() = status == Status.Connecting || status == Status.Connected

    /** The title line: the car's name once its control unit was recognised. */
    val title: String
        get() = when {
            status != Status.Connected -> "OPEL OMEGA"
            isRelay -> relayTitle
            else -> Vehicle.title(idStrings)
        }

    private val usb = application.getSystemService(Context.USB_SERVICE) as UsbManager
    private val main = Handler(Looper.getMainLooper())
    private val queue = Executors.newSingleThreadScheduledExecutor()
    private val stop = AtomicBoolean(false)

    // Only touched on the K-line thread.
    private var session: DiagnosticSession? = null
    private var link: Closeable? = null

    private val permissionAction = application.packageName + ".USB_PERMISSION"
    private val permissionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!awaitingPermission) return
            awaitingPermission = false
            val device = findAdapter(port)
            if (device != null && usb.hasPermission(device)) {
                start(port, device)
            } else {
                status = Status.Failed(L("Der Zugriff auf den USB-Adapter wurde nicht erlaubt."))
            }
        }
    }

    init {
        // The car screen shows what this phone's own connection reads.
        viewModelScope.launch {
            snapshotFlow { localFrame() }.collect { LiveHub.local = it }
        }
        ContextCompat.registerReceiver(application, permissionReceiver, IntentFilter(permissionAction),
                                       ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    override fun onCleared() {
        stop.set(true)
        LiveHub.local = null
        stopRelay()
        getApplication<Application>().unregisterReceiver(permissionReceiver)
        queue.execute {
            runCatching { session?.end() }
            session = null
            closeLink()
        }
        queue.shutdown()
    }

    fun connect() {
        if (isBusy) return
        idStrings = emptyList()
        readings = emptyList()
        faults = null
        faultMessage = null
        learned = null
        learnedMessage = null

        if (port == Port.Relay) return startRelay()

        var device: UsbDevice? = null
        if (port == Port.Opcom || port == Port.Kkl) {
            device = findAdapter(port)
            if (device == null) {
                status = Status.Failed(
                    if (port == Port.Kkl) L("Kein KKL-Kabel gefunden. Steckt es per USB-OTG-Kabel am Gerät?")
                    else L("Kein OP-COM-Adapter gefunden. Steckt er per USB-OTG-Kabel am Gerät?"))
                return
            }
            if (!usb.hasPermission(device)) {
                // Android asks the user; the answer arrives at permissionReceiver.
                status = Status.Connecting
                awaitingPermission = true
                val context = getApplication<Application>()
                val intent = Intent(permissionAction).setPackage(context.packageName)
                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
                usb.requestPermission(device, PendingIntent.getBroadcast(context, 0, intent, flags))
                return
            }
        }
        start(port, device)
    }

    private fun findAdapter(port: Port): UsbDevice? =
        if (port == Port.Kkl) UsbSerialLink.findSerial(usb) else UsbSerialLink.findDevice(usb)

    private fun start(port: Port, device: UsbDevice?) {
        status = Status.Connecting
        stop.set(false)
        queue.execute {
            try {
                mixture.reset()
                val session = makeSession(port, device)
                session.trace = { line -> appendLog(line) }
                session.connect()
                this.session = session
                val ids = session.idStrings
                main.post {
                    idStrings = ids
                    status = Status.Connected
                }
                pollLoop()
            } catch (error: Exception) {
                drop(error)
            }
        }
    }

    /** Runs on the K-line thread. */
    private fun makeSession(port: Port, device: UsbDevice?): DiagnosticSession = when (port) {
        Port.Simulation -> {
            val ecu = SimulatedECU()
            ecu.animated = true
            Session(ecu, Config())
        }
        Port.Relay -> throw IllegalStateException()
        Port.Opcom -> {
            val opened = UsbSerialLink.open(usb, device!!)
            link = opened
            OpcomSession(opened)
        }
        Port.Kkl -> {
            // A KKL cable reads back every byte it sends.
            val opened = UsbSerialLink.open(usb, device!!, echoesTx = true)
            link = opened
            Session(opened, Config())
        }
    }

    fun disconnect() {
        stop.set(true)
        if (isRelay) {
            stopRelay()
            readings = emptyList()
            status = Status.Disconnected
            return
        }
        if (awaitingPermission) {
            awaitingPermission = false
            status = Status.Disconnected
            return
        }
        queue.execute {
            runCatching { session?.end() }
            session = null
            closeLink()
            main.post { if (isBusy) status = Status.Disconnected }
        }
    }

    /** The permissions Android still has to ask for before "Verbinden" can work. */
    fun missingPermissions(): Array<String> =
        if (isRelay) RelayReceiver.missingPermissions(getApplication()) else emptyArray()

    private fun localFrame(): RelayFrame? {
        if (isRelay) return null
        val state = when (status) {
            Status.Disconnected -> return null
            Status.Connecting -> RelayFrame.State.connecting
            Status.Connected -> RelayFrame.State.connected
            is Status.Failed -> RelayFrame.State.failed
        }
        return RelayFrame(state, title, readings.map(::RelayReading))
    }

    private fun startRelay() {
        status = Status.Connecting
        RelayReceiver.listeners.add(relayListener)
        RelayReceiver.acquire(this, getApplication())
        showRelay(RelayReceiver.picture)
    }

    private fun stopRelay() {
        RelayReceiver.listeners.remove(relayListener)
        RelayReceiver.release(this)
    }

    private fun showRelay(picture: RelayPicture) {
        if (!isRelay || !isBusy) return
        val link = picture.link
        if (link is RelayLink.Unavailable) {
            stopRelay()
            readings = emptyList()
            status = Status.Failed(link.reason)
            return
        }
        relayHeadline = picture.headline
        relayTitle = picture.title
        val values = picture.readings
        readings = values.map { Reading(it.id, it.name, it.value, it.unit, "", it.target, it.inTarget) }
        status = if (picture.frame?.state == RelayFrame.State.connected && link == RelayLink.Connected && !picture.stale)
            Status.Connected else Status.Connecting
    }

    fun readFaults() {
        queue.execute {
            val session = session ?: return@execute
            try {
                val entries = Motronic15.readFaults(session)
                main.post {
                    faults = entries
                    faultMessage = null
                }
            } catch (error: KW71Error.Rejected) {
                main.post { faultMessage = L("Das Steuergerät hat die Abfrage abgelehnt.") }
            } catch (error: Exception) {
                drop(error)
            }
        }
    }

    fun readLearned() {
        queue.execute {
            val session = session ?: return@execute
            try {
                val blocks = Motronic15.readAdaptation(session)
                main.post {
                    learned = blocks
                    learnedMessage = null
                }
            } catch (error: KW71Error.Rejected) {
                main.post { learnedMessage = L("Das Steuergerät hat die Abfrage abgelehnt.") }
            } catch (error: Exception) {
                drop(error)
            }
        }
    }

    /** The only command that changes something in the control unit; the UI asks before calling it. */
    fun clearFaults() {
        queue.execute {
            val session = session ?: return@execute
            try {
                session.clearDTC()
                main.post { faultMessage = L("Fehlerspeicher gelöscht.") }
            } catch (error: KW71Error.Rejected) {
                main.post { faultMessage = L("Das Steuergerät hat das Löschen abgelehnt.") }
            } catch (error: Exception) {
                drop(error)
            }
        }
        readFaults()
    }

    fun clearLog() {
        log.clear()
    }

    // Runs on the K-line thread

    private val mixture = MixtureTracker()

    private fun pollLoop() {
        val session = session
        if (stop.get() || session == null) return
        try {
            val values = Motronic15.poll(session, mixture)
            main.post { if (status == Status.Connected) readings = values }
        } catch (error: KW71Error.Rejected) {
            // A control unit that refuses one value still keeps the session; try again next round.
            runCatching { session.keepAlive() }
        } catch (error: Exception) {
            // Cranking the engine or a glitch on the line ends the session; wake the control unit again.
            if (!reconnect(session, error)) return
        }
        if (!queue.isShutdown) queue.schedule({ pollLoop() }, 150, TimeUnit.MILLISECONDS)
    }

    private fun reconnect(session: DiagnosticSession, error: Exception): Boolean {
        appendLog(L("Verbindung verloren: %@", describe(error)))
        main.post { if (status == Status.Connected) status = Status.Connecting }
        var last = error
        for (attempt in 1..3) {
            try {
                Thread.sleep(1000)
            } catch (interrupted: InterruptedException) {
                return false
            }
            if (stop.get()) return false
            appendLog(L("Verbinde neu, Versuch %@ von 3 …", "$attempt"))
            try {
                session.connect()
                main.post { if (status == Status.Connecting) status = Status.Connected }
                return true
            } catch (again: Exception) {
                last = again
            }
        }
        drop(last)
        return false
    }

    private fun drop(error: Exception) {
        session = null
        closeLink()
        val message = describe(error)
        appendLog(L("FEHLER  ") + message)
        main.post { status = Status.Failed(message) }
    }

    private fun closeLink() {
        runCatching { link?.close() }
        link = null
    }

    private fun describe(error: Throwable): String =
        if (error is DiagnosticException) error.description else error.message ?: error.toString()

    private fun appendLog(line: String) {
        main.post {
            if (!logging) return@post
            log.add(line)
            if (log.size > 400) log.removeRange(0, log.size - 400)
        }
    }
}
