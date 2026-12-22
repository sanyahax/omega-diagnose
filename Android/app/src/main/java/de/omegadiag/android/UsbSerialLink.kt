package de.omegadiag.android

import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import com.hoho.android.usbserial.driver.FtdiSerialDriver
import com.hoho.android.usbserial.driver.UsbSerialPort
import de.omegadiag.kw71.ByteLink
import de.omegadiag.kw71.DiagnosticException
import de.omegadiag.kw71.L
import java.io.Closeable
import java.io.IOException
import kotlin.math.ceil

class UsbLinkException(override val description: String) : DiagnosticException()

/**
 * The OP-COM adapter on the device's USB port (USB OTG). The adapter contains an FT232R;
 * usb-serial-for-android drives it. Set up like the iPad app does: 8N1, no flow control,
 * 2 ms latency, DTR on, RTS off.
 *
 * Not tested with a real adapter yet.
 */
class UsbSerialLink private constructor(private val port: UsbSerialPort) : ByteLink, Closeable {
    override val echoesTx = false
    private val pending = ArrayDeque<Int>()
    // A multiple of the FT232's packet size, so the driver can strip the status bytes of every packet.
    private val buffer = ByteArray(512)

    companion object {
        const val VENDOR_ID = 0x0403
        const val PRODUCT_ID = 0x6001

        fun findDevice(manager: UsbManager): UsbDevice? =
            manager.deviceList.values.firstOrNull { it.vendorId == VENDOR_ID && it.productId == PRODUCT_ID }

        /** The caller must hold the USB permission for the device. */
        fun open(manager: UsbManager, device: UsbDevice): UsbSerialLink {
            val connection = manager.openDevice(device)
                ?: throw UsbLinkException(L("Der Zugriff auf den USB-Adapter wurde nicht erlaubt."))
            val port = FtdiSerialDriver(device).ports[0]
            try {
                port.open(connection)
                // Answer after 2 ms instead of 16, so single bytes do not wait in the chip.
                (port as? FtdiSerialDriver.FtdiSerialPort)?.latencyTimer = 2
                // Same lines as on the Mac and the iPad: DTR on, RTS off.
                port.dtr = true
                port.rts = false
            } catch (e: IOException) {
                runCatching { port.close() }
                connection.close()
                throw UsbLinkException(L("%@ fehlgeschlagen: %@", L("Adapter öffnen"), e.message ?: "$e"))
            }
            return UsbSerialLink(port)
        }
    }

    override fun setBaud(baud: Int) {
        try {
            port.setParameters(baud, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE)
        } catch (e: Exception) {
            throw UsbLinkException(L("%@ fehlgeschlagen: %@", L("Baudrate %@ setzen", "$baud"), e.message ?: "$e"))
        }
    }

    override fun setBreak(on: Boolean) {
        try {
            port.setBreak(on)
        } catch (e: Exception) {
            throw UsbLinkException(L("%@ fehlgeschlagen: %@", L("Break setzen"), e.message ?: "$e"))
        }
    }

    override fun write(bytes: List<Int>) {
        if (bytes.isEmpty()) return
        try {
            port.write(ByteArray(bytes.size) { bytes[it].toByte() }, 1000)
        } catch (e: IOException) {
            throw UsbLinkException(L("Der Adapter ist nicht mehr erreichbar (%@). Abgezogen?", e.message ?: "$e"))
        }
    }

    override fun readByte(timeout: Double): Int? {
        if (pending.isEmpty()) {
            // The driver treats 0 as "wait for ever", so a poll gets a little more than one latency period.
            val milliseconds = if (timeout <= 0) 3 else maxOf(1, ceil(timeout * 1000).toInt())
            val count = try {
                port.read(buffer, milliseconds)
            } catch (e: IOException) {
                throw UsbLinkException(L("Der Adapter ist nicht mehr erreichbar (%@). Abgezogen?", e.message ?: "$e"))
            }
            for (i in 0 until count) pending.addLast(buffer[i].toInt() and 0xFF)
        }
        return pending.removeFirstOrNull()
    }

    override fun discardInput() {
        pending.clear()
        try {
            port.purgeHwBuffers(false, true)
        } catch (e: Exception) {
            throw UsbLinkException(L("%@ fehlgeschlagen: %@", L("Empfangspuffer leeren"), e.message ?: "$e"))
        }
    }

    override fun sleep(seconds: Double) {
        val nanos = (seconds * 1e9).toLong()
        if (nanos > 0) Thread.sleep(nanos / 1_000_000, (nanos % 1_000_000).toInt())
    }

    override fun close() {
        runCatching { port.close() }
    }
}
