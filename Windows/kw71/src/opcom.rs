use crate::l10n::{l, lf};
use crate::link::ByteLink;
use crate::session::{id_string, title, Block, DiagnosticSession, Error, Trace};
use crate::hex;
use std::time::{Duration, Instant};

/// A KW71 session carried by an OP-COM adapter (FT232 plus its own controller).
///
/// The adapter does the 5-baud wake-up, the per-byte complements and the idle ACK
/// blocks itself. The host only exchanges frames with it:
/// `[length low][length high][command][data …][sum of all previous bytes]`.
/// An answer carries the command byte plus 0x40. The command set below is what the
/// OP-COM program was recorded sending to a 1993 Omega A C20NE (firmware 1.99).
pub struct OpcomSession {
    link: Box<dyn ByteLink>,
    pub address: u8,
    /// The adapter's own serial speed; `None` means try the list below.
    pub adapter_baud: Option<u32>,
    /// How long to wait for sync and key bytes after one wake-up.
    pub wake_timeout: Duration,
    /// The OP-COM program tries the wake-up three times before giving up.
    pub wake_attempts: u32,
    pub answer_timeout: Duration,
    /// Pause after every byte sent to the adapter.
    pub byte_gap: Duration,
    trace: Option<Trace>,
    key_bytes: Option<(u8, u8)>,
    id_strings: Vec<String>,
    pub serial_number: Option<String>,
    pub firmware: Option<String>,
    buffer: Vec<u8>,
    recent: Vec<Vec<u8>>,
}

impl OpcomSession {
    /// Tried in this order until the adapter answers the serial number request.
    /// A real adapter with firmware 1.99 answered at 500000.
    pub const PROBE_BAUDS: [u32; 12] =
        [500_000, 115_200, 230_400, 460_800, 1_000_000, 57_600, 38_400, 19_200, 9_600, 250_000, 2_000_000, 3_000_000];

    pub fn new(link: Box<dyn ByteLink>, address: u8) -> Self {
        OpcomSession {
            link,
            address,
            adapter_baud: None,
            wake_timeout: Duration::from_secs(5),
            wake_attempts: 3,
            answer_timeout: Duration::from_secs(3),
            byte_gap: Duration::from_millis(2),
            trace: None,
            key_bytes: None,
            id_strings: Vec::new(),
            serial_number: None,
            firmware: None,
            buffer: Vec::new(),
            recent: Vec::new(),
        }
    }

    /// Ports are often named after the serial number in the FT232, "OP-COMV2" on these adapters.
    pub fn looks_like_opcom(name: &str) -> bool {
        let name = name.to_uppercase();
        name.contains("OP_COM") || name.contains("OP-COM") || name.contains("OPCOM")
    }

    fn trace(&mut self, line: String) {
        if let Some(trace) = self.trace.as_mut() {
            trace(line);
        }
    }

    /// Blocks from the control unit (FD frames) up to its next plain ACK.
    fn collect_answers(&mut self, what: String) -> Result<Vec<Block>, Error> {
        let mut answers = Vec::new();
        let deadline = Instant::now() + self.answer_timeout;
        loop {
            let Some(frame) = self.read_frame(deadline.saturating_duration_since(Instant::now()))? else {
                self.trace_recent();
                return Err(Error::OpcomTimeout(what));
            };
            if frame.first() != Some(&0xFD) {
                continue;
            }
            if !(frame.len() >= 5 && frame[1] as usize == frame.len() - 2 && frame.last() == Some(&title::END)) {
                return Err(Error::MalformedBlock(hex(&frame)));
            }
            let block = Block::new(frame[2], frame[3], &frame[4..frame.len() - 1]);
            if block.title == title::ACK {
                return Ok(answers);
            }
            self.trace(format!("RX  {}", hex(&frame[1..])));
            if block.title == title::NAK {
                return Err(Error::Rejected);
            }
            answers.push(block);
        }
    }

    fn find_adapter(&mut self) -> Result<(), Error> {
        let bauds: Vec<u32> = self.adapter_baud.map(|b| vec![b]).unwrap_or_else(|| Self::PROBE_BAUDS.to_vec());
        for baud in bauds {
            self.link.set_baud(baud)?;
            self.link.sleep(Duration::from_millis(50));
            self.link.discard_input()?;
            self.buffer.clear();
            // The OP-COM program opens every session with this frame; it is not answered.
            self.send(&[0xFF, 0xC5, 0x34, 0xDA, 0x2A])?;
            self.send(&[0xAB])?;
            if let Some(answer) = self.wait_frame(Duration::from_millis(400), |f| f.first() == Some(&0xEB))? {
                self.adapter_baud = Some(baud);
                let serial: String =
                    answer[1..].iter().filter(|b| (0x20..=0x7E).contains(*b)).map(|&b| b as char).collect();
                self.trace(lf("OP-COM %@ bei %@ Baud", &[&serial, &baud.to_string()]));
                self.serial_number = Some(serial);
                return Ok(());
            }
        }
        Err(Error::NoAdapter)
    }

    /// Sends one adapter command and returns its answer frame.
    fn command(&mut self, payload: &[u8]) -> Result<Vec<u8>, Error> {
        self.send(payload)?;
        let wanted = payload[0].wrapping_add(0x40);
        let Some(answer) = self.wait_frame(Duration::from_secs(1), |f| f.first() == Some(&wanted))? else {
            return Err(Error::OpcomTimeout(lf("keine Antwort auf %@", &[&hex(payload)])));
        };
        self.trace(format!("OP  {} → {}", hex(payload), hex(&answer)));
        Ok(answer)
    }

    fn send(&mut self, payload: &[u8]) -> Result<(), Error> {
        let mut frame = vec![(payload.len() & 0xFF) as u8, (payload.len() >> 8) as u8];
        frame.extend_from_slice(payload);
        frame.push(frame.iter().fold(0u8, |sum, b| sum.wrapping_add(*b)));
        // The adapter loses bytes that arrive back to back: tested on a real one, a frame sent
        // in one piece is refused (7F 7F 00), the same frame with 2 ms between bytes is answered.
        for byte in frame {
            self.link.write(&[byte])?;
            self.link.sleep(self.byte_gap);
        }
        Ok(())
    }

    fn wait_frame(&mut self, timeout: Duration, wanted: impl Fn(&[u8]) -> bool) -> Result<Option<Vec<u8>>, Error> {
        let deadline = Instant::now() + timeout;
        while let Some(frame) = self.read_frame(deadline.saturating_duration_since(Instant::now()))? {
            if wanted(&frame) {
                return Ok(Some(frame));
            }
        }
        Ok(None)
    }

    /// What the adapter last reported, written to the log when an answer fails to arrive.
    fn trace_recent(&mut self) {
        let line = if self.recent.is_empty() {
            l("OP< nichts mehr empfangen")
        } else {
            l("OP< zuletzt: ") + &self.recent.iter().map(|f| hex(f)).collect::<Vec<_>>().join(" | ")
        };
        self.trace(line);
        if !self.buffer.is_empty() {
            let line = l("OP< unvollständig: ") + &hex(&self.buffer);
            self.trace(line);
        }
    }

    fn read_frame(&mut self, timeout: Duration) -> Result<Option<Vec<u8>>, Error> {
        let deadline = Instant::now() + timeout;
        loop {
            if let Some(frame) = self.next_frame() {
                self.recent.push(frame.clone());
                if self.recent.len() > 8 {
                    self.recent.remove(0);
                }
                return Ok(Some(frame));
            }
            let left = deadline.saturating_duration_since(Instant::now());
            if left.is_zero() {
                return Ok(None);
            }
            if let Some(byte) = self.link.read_byte(left.min(Duration::from_millis(250)))? {
                self.buffer.push(byte);
            }
        }
    }

    /// Takes everything that already arrived, so idle reports do not pile up in the serial buffer.
    fn drain(&mut self) -> Result<(), Error> {
        while let Some(byte) = self.link.read_byte(Duration::ZERO)? {
            self.buffer.push(byte);
        }
        while self.next_frame().is_some() {}
        Ok(())
    }

    /// The next frame with a correct checksum; bytes that fit no frame are skipped one at a time.
    fn next_frame(&mut self) -> Option<Vec<u8>> {
        while self.buffer.len() >= 3 {
            let length = self.buffer[0] as usize | (self.buffer[1] as usize) << 8;
            if !(1..=300).contains(&length) {
                self.buffer.remove(0);
                continue;
            }
            if self.buffer.len() < length + 3 {
                return None;
            }
            let sum = self.buffer[..length + 2].iter().fold(0u8, |sum, b| sum.wrapping_add(*b));
            if sum == self.buffer[length + 2] {
                let payload = self.buffer[2..length + 2].to_vec();
                self.buffer.drain(..length + 3);
                return Some(payload);
            }
            self.buffer.remove(0);
        }
        None
    }
}

impl DiagnosticSession for OpcomSession {
    fn set_trace(&mut self, trace: Option<Trace>) {
        self.trace = trace;
    }

    fn key_bytes(&self) -> Option<(u8, u8)> {
        self.key_bytes
    }

    fn id_strings(&self) -> &[String] {
        &self.id_strings
    }

    fn wake_attempts(&self) -> Option<u32> {
        Some(self.wake_attempts)
    }

    fn set_wake_attempts(&mut self, attempts: u32) {
        self.wake_attempts = attempts;
    }

    fn connect(&mut self) -> Result<(), Error> {
        self.find_adapter()?;
        let version = self.command(&[0xAA])?;
        if version.len() >= 3 {
            let firmware = format!("{:X}.{:02X}", version[1], version[2]);
            self.trace(format!("OP-COM Firmware {firmware}"));
            self.firmware = Some(firmware);
        }
        // Line and timing setup, replayed as recorded for the engine control unit on pin 7.
        let setup: [&[u8]; 9] = [
            &[0xAC, 0x01],
            &[0x74],
            &[0x73, 0x01, 0x00, 0xFB],
            &[0x73, 0x02, 0x30, 0xEC],
            &[0x73, 0x01, 0x50, 0xE7],
            &[0x73, 0x02, 0x50, 0xE7],
            &[0x73, 0x04],
            &[0x82, 0x02],
            &[0x20, 0x07],
        ];
        for step in setup {
            let answer = self.command(step)?;
            if answer.last() != Some(&0) {
                return Err(Error::Refused(format!("{} → {}", hex(step), hex(&answer))));
            }
        }

        self.key_bytes = None;
        for _ in 0..self.wake_attempts {
            if self.key_bytes.is_some() {
                break;
            }
            let wake = [0x17, self.address];
            let answer = self.command(&wake)?;
            if answer.last() != Some(&0) {
                return Err(Error::Refused(format!("{} → {}", hex(&wake), hex(&answer))));
            }
            // F1 announces the wake-up, F0 carries sync byte and key bytes once the control unit answers.
            let timeout = self.wake_timeout;
            if let Some(keys) = self.wait_frame(timeout, |f| f.first() == Some(&0xF0) && f.len() >= 4 && f[1] == 0x55)? {
                self.key_bytes = Some((keys[2], keys[3]));
            }
        }
        let Some((kw1, kw2)) = self.key_bytes else { return Err(Error::NoSync) };
        self.trace(format!("SYNC 55  KW {kw1:02X} {kw2:02X}"));

        // The control unit introduces itself; the adapter acknowledges each block on its own.
        self.id_strings = self
            .collect_answers(l("Kennung"))?
            .iter()
            .filter(|b| b.title == title::ASCII)
            .filter_map(|b| id_string(&b.data))
            .collect();
        Ok(())
    }

    fn request(&mut self, title: u8, data: &[u8]) -> Result<Vec<Block>, Error> {
        self.drain()?;
        // The adapter fills in the block counter itself.
        let length = (data.len() + 3) as u8;
        let mut block = vec![length, 0x00, title];
        block.extend_from_slice(data);
        block.push(title::END);
        let mut frame = vec![0x18];
        frame.extend_from_slice(&block);
        self.send(&frame)?;
        self.trace(format!("TX  {}", hex(&block)));

        // 7F 78 = queued, 58 = on the wire, FE = the control unit's complements for our block.
        let deadline = Instant::now() + self.answer_timeout;
        loop {
            let Some(frame) = self.read_frame(deadline.saturating_duration_since(Instant::now()))? else {
                self.trace_recent();
                return Err(Error::OpcomTimeout(lf("Block %@ wurde nicht gesendet", &[&hex(&[title])])));
            };
            let first = frame.first().copied();
            if first == Some(0x58) && frame.last() != Some(&0) {
                return Err(Error::Refused(hex(&frame)));
            }
            if first == Some(0x7F) && (frame.len() < 2 || frame[1] != 0x78) {
                return Err(Error::Refused(hex(&frame)));
            }
            if first == Some(0xFE) && frame.len() >= 4 && frame[1] == !length && frame[3] == !title {
                break;
            }
        }
        self.collect_answers(lf("Antwort auf %@", &[&hex(&[title])]))
    }

    /// The adapter keeps the session alive; reading away its reports is all that is left to do.
    fn keep_alive(&mut self) -> Result<(), Error> {
        self.drain()
    }

    fn end(&mut self) -> Result<(), Error> {
        self.drain()?;
        self.send(&[0x18, 0x03, 0x00, title::END_SESSION, title::END])?;
        self.wait_frame(Duration::from_millis(500), |f| matches!(f.first(), Some(0x7F) | Some(0x58)))?;
        Ok(())
    }
}
