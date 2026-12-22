package de.omegadiag.android

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.os.SystemClock
import androidx.core.content.ContextCompat
import de.omegadiag.kw71.L
import de.omegadiag.kw71.Relay
import de.omegadiag.kw71.RelayAssembler
import de.omegadiag.kw71.RelayFrame
import de.omegadiag.kw71.RelayLink
import de.omegadiag.kw71.RelayPicture
import de.omegadiag.kw71.RelayReading
import java.util.UUID

/**
 * Picks up the readings a second device (the iPad app, say) sends over Bluetooth LE.
 * One instance serves the phone screen and the car screen; it runs while at least
 * one of them holds it. Everything here happens on the main thread.
 */
@SuppressLint("MissingPermission") // Checked in start(); the screen asks for the permissions.
object RelayReceiver {
    private val service = UUID.fromString(Relay.SERVICE)
    private val frames = UUID.fromString(Relay.FRAMES)
    private val clientConfig = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

    private val main = Handler(Looper.getMainLooper())
    private val holders = HashSet<Any>()
    private var context: Context? = null
    private var adapter: BluetoothAdapter? = null
    private var gatt: BluetoothGatt? = null
    private var scanning = false
    private var assembler = RelayAssembler()
    private var lastFrame = 0L
    private var demo = false
    private var demoNumber = 0

    /** Called on the main thread with every change. */
    val listeners = HashSet<(RelayPicture) -> Unit>()

    var picture = RelayPicture()
        private set(value) {
            if (field == value) return
            field = value
            listeners.toList().forEach { it(value) }
        }

    /** The permissions the user still has to grant before Bluetooth can be searched. */
    fun missingPermissions(context: Context): Array<String> {
        val wanted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
            listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        else listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        return wanted.filter { ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED }
            .toTypedArray()
    }

    /** Made-up frames instead of Bluetooth, for trying the screens without a second device. */
    fun useDemo() { demo = true }

    fun acquire(holder: Any, context: Context) {
        val first = holders.isEmpty()
        holders.add(holder)
        if (!first) {
            // A second try after the user allowed Bluetooth or switched it on.
            if (picture.link is RelayLink.Unavailable) begin()
            return
        }
        this.context = context.applicationContext
        ContextCompat.registerReceiver(this.context!!, stateReceiver,
                                       IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED),
                                       ContextCompat.RECEIVER_EXPORTED)
        main.postDelayed(staleCheck, 2000)
        begin()
    }

    fun release(holder: Any) {
        if (!holders.remove(holder) || holders.isNotEmpty()) return
        main.removeCallbacksAndMessages(null)
        stopScan()
        closeGatt()
        runCatching { context?.unregisterReceiver(stateReceiver) }
        context = null
        picture = RelayPicture()
    }

    private fun begin() {
        val context = context ?: return
        if (demo) {
            picture = RelayPicture(RelayLink.Connected)
            main.removeCallbacks(demoTick)
            main.post(demoTick)
            return
        }
        val adapter = (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        this.adapter = adapter
        picture = when {
            adapter == null -> RelayPicture(RelayLink.Unavailable(L("Bluetooth fehlt auf diesem Gerät")))
            missingPermissions(context).isNotEmpty() ->
                RelayPicture(RelayLink.Unavailable(L("Bluetooth ist für diese App nicht erlaubt")))
            !adapter.isEnabled -> RelayPicture(RelayLink.Unavailable(L("Bluetooth ist ausgeschaltet")))
            else -> return search()
        }
    }

    private fun search() {
        if (holders.isEmpty()) return
        closeGatt()
        val scanner = adapter?.takeIf { it.isEnabled }?.bluetoothLeScanner
        if (scanner == null) {
            picture = RelayPicture(RelayLink.Unavailable(L("Bluetooth ist ausgeschaltet")))
            return
        }
        picture = RelayPicture(RelayLink.Searching)
        if (scanning) return
        scanning = true
        val filter = ScanFilter.Builder().setServiceUuid(ParcelUuid(service)).build()
        val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
        runCatching { scanner.startScan(listOf(filter), settings, scanCallback) }.onFailure { scanning = false }
    }

    private fun stopScan() {
        if (!scanning) return
        scanning = false
        runCatching { adapter?.bluetoothLeScanner?.stopScan(scanCallback) }
    }

    private fun closeGatt() {
        runCatching { gatt?.disconnect() }
        runCatching { gatt?.close() }
        gatt = null
        assembler = RelayAssembler()
    }

    private fun take(chunk: ByteArray) {
        val frame = assembler.add(chunk) ?: return
        lastFrame = SystemClock.elapsedRealtime()
        picture = picture.copy(frame = frame, stale = false)
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            main.post { found(result.device) }
        }

        override fun onScanFailed(errorCode: Int) {
            main.post {
                scanning = false
                main.postDelayed({ if (picture.link == RelayLink.Searching) search() }, 3000)
            }
        }
    }

    private fun found(device: BluetoothDevice) {
        if (!scanning || gatt != null) return
        stopScan()
        val context = context ?: return
        gatt = device.connectGatt(context, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
    }

    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            main.post {
                if (gatt !== this@RelayReceiver.gatt) return@post
                if (newState == BluetoothProfile.STATE_CONNECTED && status == BluetoothGatt.GATT_SUCCESS) {
                    // Bigger notifications mean fewer pieces per frame; the sender adapts to whatever results.
                    if (!gatt.requestMtu(247)) gatt.discoverServices()
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                    // The sender went away or its app was closed: look for it again.
                    closeGatt()
                    main.postDelayed({ search() }, 1000)
                }
            }
        }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            main.post { if (gatt === this@RelayReceiver.gatt) gatt.discoverServices() }
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            main.post {
                if (gatt !== this@RelayReceiver.gatt) return@post
                val characteristic = gatt.getService(service)?.getCharacteristic(frames)
                val descriptor = characteristic?.getDescriptor(clientConfig)
                if (characteristic == null || descriptor == null || !gatt.setCharacteristicNotification(characteristic, true)) {
                    gatt.disconnect()
                    return@post
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    gatt.writeDescriptor(descriptor, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                } else {
                    @Suppress("DEPRECATION")
                    descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    @Suppress("DEPRECATION")
                    gatt.writeDescriptor(descriptor)
                }
                lastFrame = SystemClock.elapsedRealtime()
                picture = RelayPicture(RelayLink.Connected)
            }
        }

        // Android 13 and newer.
        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray) {
            main.post { if (gatt === this@RelayReceiver.gatt) take(value) }
        }

        @Deprecated("Android 12 and older")
        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            @Suppress("DEPRECATION")
            val value = characteristic.value?.clone() ?: return
            main.post { if (gatt === this@RelayReceiver.gatt) take(value) }
        }

        override fun onServiceChanged(gatt: BluetoothGatt) {
            // The sender's app was restarted and published its service anew.
            main.post { if (gatt === this@RelayReceiver.gatt) gatt.disconnect() }
        }
    }

    private val stateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (demo || holders.isEmpty()) return
            when (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)) {
                BluetoothAdapter.STATE_ON -> begin()
                BluetoothAdapter.STATE_OFF, BluetoothAdapter.STATE_TURNING_OFF -> {
                    scanning = false
                    closeGatt()
                    picture = RelayPicture(RelayLink.Unavailable(L("Bluetooth ist ausgeschaltet")))
                }
            }
        }
    }

    private val staleCheck = object : Runnable {
        override fun run() {
            val late = picture.link == RelayLink.Connected && SystemClock.elapsedRealtime() - lastFrame > 6000
            if (late != picture.stale) picture = picture.copy(stale = late)
            main.postDelayed(this, 2000)
        }
    }

    /** Made-up readings, sent through the same splitting and joining as the real ones. */
    private val demoTick = object : Runnable {
        override fun run() {
            demoNumber = (demoNumber + 1) and 0xFF
            val rpm = 840 + (-20..20).random()
            val frame = RelayFrame(RelayFrame.State.connected, "OPEL OMEGA A 2.0i", listOf(
                RelayReading("rpm", "Drehzahl", "$rpm", "1/min", "Soll 720–880 (warm, Leerlauf)", true),
                RelayReading("coolant", "Kühlmitteltemperatur", "88", "°C", "Soll 80–110 (betriebswarm)", true),
                RelayReading("battery", "Batteriespannung", "13.9", "V", "Soll 13,0–15,9 (Motor läuft)", true),
                RelayReading("lambda", "Lambdasonde / CO-Poti", "0.92", "V", null, null),
                RelayReading("throttle", "Drosselklappe", "0.10", "V", "Soll zu 0,15–1,22 · auf 3,90–4,80", false),
                RelayReading("injection", "Einspritzzeit", "2.60", "ms", "Soll 2,0–2,8 (warm, Leerlauf)", true),
                RelayReading("advance", "Zündwinkel", "11.3", "° v. OT", "Soll 8–12 (warm, Leerlauf)", true),
            ))
            for (chunk in frame.chunks(demoNumber, 182)) take(chunk)
            main.postDelayed(this, 500)
        }
    }
}
