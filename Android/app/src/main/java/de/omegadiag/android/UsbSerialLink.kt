package de.omegadiag.android

import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import com.hoho.android.usbserial.driver.FtdiSerialDriver
import com.hoho.android.usbserial.driver.UsbSerialPort
import com.hoho.android.usbserial.driver.UsbSerialProber
import de.omegadiag.kw71.ByteLink
import de.omegadiag.kw71.DiagnosticException
import de.omegadiag.kw71.L
import java.io.Closeable
import java.io.IOException
import kotlin.math.ceil

class UsbLinkException(override val description: String) : DiagnosticException()

/**
 * An adapter on the device's USB port (USB OTG), driven by usb-serial-for-android: the OP-COM
 * adapter (FT232R) or a plain KKL cable (FT232, CH340, CP210x, PL2303). Set up like the iPad
 * app does: 8N1, no flow control, 2 ms latency on an FT232, DTR on, RTS off.
 *
 * Not tested with a real adapter yet.
 */
class UsbSerialLink private constructor(private val port: UsbSerialPort,
                                        override val echoesTx: Boolean) : ByteLink, Closeable {
    private val pending = ArrayDeque<Int>()
    // A multiple of the FT232's packet size, so the driver can strip the status bytes of every packet.
    private val buffer = ByteArray(512)

    companion object {
        const val VENDOR_ID = 0x0403
        const val PRODUCT_ID = 0x6001

        /** The OP-COM adapter: an FT232R with FTDI's own numbers. */
        fun findDevice(manager: UsbManager): UsbDevice? =
            manager.deviceList.values.firstOrNull { it.vendorId == VENDOR_ID && it.productId == PRODUCT_ID }

        /** A KKL cable: any USB serial chip the driver library knows. */
        fun findSerial(manager: UsbManager): UsbDevice? {
            val prober = UsbSerialProber.getDefaultProber()
            return manager.deviceList.values.firstOrNull { prober.probeDevice(it) != null }
        }

        /**
         * The caller must hold the USB permission for the device.
         * `echoesTx`: a KKL cable reads back what it sends, the OP-COM adapter does not.
         */
        fun open(manager: UsbManager, device: UsbDevice, echoesTx: Boolean = false): UsbSerialLink {
            val driver = UsbSerialProber.getDefaultProber().probeDevice(device)
                ?: if (device.vendorId == VENDOR_ID) FtdiSerialDriver(device)
                   else throw UsbLinkException(L("Dieser USB-Adapter wird nicht unterstützt (%@).",
                                                 "%04X:%04X".format(device.vendorId, device.productId)))
            val connection = manager.openDevice(device)
                ?: throw UsbLinkException(L("Der Zugriff auf den USB-Adapter wurde nicht erlaubt."))
            val port = driver.ports[0]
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
            return UsbSerialLink(port, echoesTx)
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
        } catch (e: UnsupportedOperationException) {
            // Not every chip can empty its buffer on command: read until nothing is left.
            try {
                while (port.read(buffer, 20) > 0) { /* drop */ }
            } catch (io: IOException) {
                throw UsbLinkException(L("%@ fehlgeschlagen: %@", L("Empfangspuffer leeren"), io.message ?: "$io"))
            }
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
