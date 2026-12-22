//! A serial port as the operating system offers it: a COM port on Windows.

use crate::l10n::{l, lf};
use crate::link::ByteLink;
use crate::session::Error;
use serialport::{ClearBuffer, DataBits, FlowControl, Parity, SerialPort, StopBits};
use std::io::{ErrorKind, Read, Write};
use std::time::Duration;

/// One port the user can pick.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PortInfo {
    /// What is passed to `open`, "COM3" for example.
    pub name: String,
    /// The name plus what the system knows about the device behind it.
    pub label: String,
    /// The USB descriptors mention the OP-COM adapter.
    pub looks_like_opcom: bool,
}

pub fn available_ports() -> Vec<PortInfo> {
    let mut ports: Vec<PortInfo> = serialport::available_ports()
        .unwrap_or_default()
        .into_iter()
        .filter(|port| !port.port_name.contains("Bluetooth") && !port.port_name.contains("debug") && !port.port_name.starts_with("/dev/tty."))
        .map(|port| {
            let mut details = String::new();
            if let serialport::SerialPortType::UsbPort(usb) = &port.port_type {
                for part in [&usb.product, &usb.serial_number].into_iter().flatten() {
                    details.push(' ');
                    details.push_str(part);
                }
            }
            let short = port.port_name.trim_start_matches("/dev/cu.").to_string();
            let looks_like_opcom = crate::OpcomSession::looks_like_opcom(&format!("{}{}", port.port_name, details));
            let label = if details.is_empty() { short } else { format!("{short} –{details}") };
            PortInfo { name: port.port_name, label, looks_like_opcom }
        })
        .collect();
    ports.sort_by(|a, b| a.name.cmp(&b.name));
    ports
}

/// A USB KKL cable or the FT232 of an OP-COM adapter.
pub struct SerialLink {
    port: Box<dyn SerialPort>,
    echoes_tx: bool,
}

fn failed(what: String, error: impl std::fmt::Display) -> Error {
    Error::Serial(lf("%@ fehlgeschlagen: %@", &[&what, &error.to_string()]))
}

impl SerialLink {
    pub fn open(name: &str, echoes_tx: bool) -> Result<Self, Error> {
        let mut port = serialport::new(name, 9600)
            .data_bits(DataBits::Eight)
            .parity(Parity::None)
            .stop_bits(StopBits::One)
            .flow_control(FlowControl::None)
            .timeout(Duration::from_millis(100))
            .open()
            .map_err(|error| Error::Serial(lf("Kann %@ nicht öffnen: %@", &[name, &error.to_string()])))?;
        // Most KKL cables power their level shifter from DTR; RTS low keeps the L-line idle.
        let _ = port.write_data_terminal_ready(true);
        let _ = port.write_request_to_send(false);
        Ok(SerialLink { port, echoes_tx })
    }
}

impl ByteLink for SerialLink {
    fn echoes_tx(&self) -> bool {
        self.echoes_tx
    }

    fn set_baud(&mut self, baud: u32) -> Result<(), Error> {
        self.port.set_baud_rate(baud).map_err(|e| failed(lf("Baudrate %@ setzen", &[&baud.to_string()]), e))
    }

    fn set_break(&mut self, on: bool) -> Result<(), Error> {
        if on { self.port.set_break() } else { self.port.clear_break() }.map_err(|e| failed(l("Break setzen"), e))
    }

    fn write(&mut self, bytes: &[u8]) -> Result<(), Error> {
        self.port.write_all(bytes).map_err(|e| failed(l("Schreiben zum Gerät"), e))?;
        self.port.flush().map_err(|e| failed(l("Schreiben zum Gerät"), e))
    }

    fn read_byte(&mut self, timeout: Duration) -> Result<Option<u8>, Error> {
        if timeout.is_zero() {
            // A zero timeout means "only what already arrived".
            match self.port.bytes_to_read() {
                Ok(0) => return Ok(None),
                Ok(_) => {}
                Err(e) => return Err(failed(l("Lesen vom Gerät"), e)),
            }
        }
        self.port
            .set_timeout(timeout.max(Duration::from_millis(1)))
            .map_err(|e| failed(l("Lesen vom Gerät"), e))?;
        let mut byte = [0u8];
        match self.port.read(&mut byte) {
            Ok(1) => Ok(Some(byte[0])),
            Ok(_) => Ok(None),
            Err(e) if matches!(e.kind(), ErrorKind::TimedOut | ErrorKind::WouldBlock | ErrorKind::Interrupted) => Ok(None),
            Err(e) => Err(failed(l("Lesen vom Gerät"), e)),
        }
    }

    fn discard_input(&mut self) -> Result<(), Error> {
        self.port.clear(ClearBuffer::Input).map_err(|e| failed(l("Lesen vom Gerät"), e))
    }

    fn sleep(&mut self, time: Duration) {
        std::thread::sleep(time);
    }
}
