use crate::l10n::{l, lf};
use crate::link::ByteLink;
use crate::hex;
use std::fmt;
use std::time::{Duration, Instant};

/// One KW71 block: length byte, counter, title, data, end marker 0x03.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Block {
    pub counter: u8,
    pub title: u8,
    pub data: Vec<u8>,
}

impl Block {
    pub fn new(counter: u8, title: u8, data: &[u8]) -> Self {
        Block { counter, title, data: data.to_vec() }
    }

    /// The bytes on the wire. The length byte counts everything after itself.
    pub fn bytes(&self) -> Vec<u8> {
        let mut bytes = vec![(self.data.len() + 3) as u8, self.counter, self.title];
        bytes.extend_from_slice(&self.data);
        bytes.push(title::END);
        bytes
    }
}

pub mod title {
    pub const READ_RAM: u8 = 0x01;
    pub const CLEAR_DTC: u8 = 0x05;
    pub const END_SESSION: u8 = 0x06;
    pub const READ_DTC: u8 = 0x07;
    pub const READ_ADC: u8 = 0x08;
    pub const ACK: u8 = 0x09;
    pub const NAK: u8 = 0x0A;
    pub const ASCII: u8 = 0xF6;
    pub const ADC_DATA: u8 = 0xFB;
    pub const DTC_DATA: u8 = 0xFC;
    pub const RAM_DATA: u8 = 0xFE;
    pub const END: u8 = 0x03;
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Error {
    NoSync,
    Timeout(String),
    EchoMismatch { sent: u8, got: Option<u8> },
    BadComplement { sent: u8, got: Option<u8> },
    MalformedBlock(String),
    Rejected,
    MissingAnswer(u8),
    /// The OP-COM adapter does not answer at all.
    NoAdapter,
    /// The OP-COM adapter did not accept a command.
    Refused(String),
    OpcomTimeout(String),
    /// The serial port could not be opened or failed; the text is already complete.
    Serial(String),
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let h = |b: &Option<u8>| b.map(|b| format!("{b:02X}")).unwrap_or_else(|| l("nichts"));
        let text = match self {
            Error::NoSync => l("Keine Antwort vom Steuergerät (Sync-Byte 0x55 fehlt). Zündung an? Adresse und Baudrate richtig?"),
            Error::Timeout(what) => lf("Zeitüberschreitung: %@", &[what]),
            Error::EchoMismatch { sent, got } => {
                lf("Kabel-Echo falsch: gesendet %@, gelesen %@", &[&format!("{sent:02X}"), &h(got)])
            }
            Error::BadComplement { sent, got } => {
                lf("Steuergerät hat Byte %@ nicht bestätigt (gelesen %@)", &[&format!("{sent:02X}"), &h(got)])
            }
            Error::MalformedBlock(why) => lf("Ungültiger Block: %@", &[why]),
            Error::Rejected => l("Steuergerät hat den Befehl abgelehnt (NAK)"),
            Error::MissingAnswer(t) => lf("Antwortblock mit Titel %@ fehlt", &[&format!("{t:02X}")]),
            Error::NoAdapter => l("Der OP-COM-Adapter antwortet nicht. Richtiger Anschluss gewählt?"),
            Error::Refused(what) => lf("Der OP-COM-Adapter hat einen Befehl nicht angenommen: %@", &[what]),
            Error::OpcomTimeout(what) => lf("Zeitüberschreitung am OP-COM-Adapter: %@", &[what]),
            Error::Serial(text) => text.clone(),
        };
        f.write_str(&text)
    }
}

impl std::error::Error for Error {}

pub type Trace = Box<dyn FnMut(String) + Send>;

/// What the program needs from a connection to the control unit, whichever adapter carries it.
pub trait DiagnosticSession: Send {
    /// Receives one line per block or event; meant for a raw log at the car.
    fn set_trace(&mut self, trace: Option<Trace>);
    fn key_bytes(&self) -> Option<(u8, u8)>;
    fn id_strings(&self) -> &[String];
    fn connect(&mut self) -> Result<(), Error>;
    /// Sends one block and returns everything the control unit answers before its closing ACK.
    fn request(&mut self, title: u8, data: &[u8]) -> Result<Vec<Block>, Error>;
    fn keep_alive(&mut self) -> Result<(), Error>;
    fn end(&mut self) -> Result<(), Error>;
    /// How often an OP-COM adapter tries the wake-up; `None` for sessions without that setting.
    fn wake_attempts(&self) -> Option<u32> {
        None
    }
    fn set_wake_attempts(&mut self, _attempts: u32) {}

    /// The key word as a number, with the parity bits removed (71 for KW71).
    fn key_word(&self) -> Option<u32> {
        self.key_bytes().map(|(a, b)| (a & 0x7F) as u32 | ((b & 0x7F) as u32) << 7)
    }

    fn read_ram(&mut self, address: u16, count: u8) -> Result<Vec<u8>, Error> {
        let answers = self.request(title::READ_RAM, &[count, (address >> 8) as u8, (address & 0xFF) as u8])?;
        answers
            .into_iter()
            .find(|b| b.title == title::RAM_DATA)
            .map(|b| b.data)
            .ok_or(Error::MissingAnswer(title::RAM_DATA))
    }

    fn read_adc(&mut self, channel: u8) -> Result<Vec<u8>, Error> {
        let answers = self.request(title::READ_ADC, &[channel])?;
        answers
            .into_iter()
            .find(|b| b.title == title::ADC_DATA)
            .map(|b| b.data)
            .ok_or(Error::MissingAnswer(title::ADC_DATA))
    }

    /// The undecoded fault memory, one entry per answer block.
    fn read_dtc_raw(&mut self) -> Result<Vec<Vec<u8>>, Error> {
        Ok(self.request(title::READ_DTC, &[])?.into_iter().filter(|b| b.title == title::DTC_DATA).map(|b| b.data).collect())
    }

    fn clear_dtc(&mut self) -> Result<(), Error> {
        self.request(title::CLEAR_DTC, &[]).map(|_| ())
    }
}

/// The printable text of an identification block; `None` for filler blocks such as FF FF FF.
pub(crate) fn id_string(data: &[u8]) -> Option<String> {
    let text: String = data.iter().filter(|b| (0x20..=0x7E).contains(*b)).map(|&b| b as char).collect();
    let text = text.trim_matches(|c: char| c == ' ' || c == '\t');
    (!text.is_empty()).then(|| text.to_string())
}

#[derive(Debug, Clone)]
pub struct Config {
    /// 5-baud wake-up address of the control unit.
    pub address: u8,
    pub baud: u32,
    /// The receiver answers every byte except the end marker with its complement.
    /// Seen on a real Motronic 1.5 (recorded through an OP-COM adapter).
    pub byte_handshake: bool,
    /// The tester answers key byte 2 with its complement before the first block.
    pub kw2_ack: bool,
    pub inter_byte_delay: Duration,
    pub turnaround_delay: Duration,
    pub byte_timeout: Duration,
    pub block_timeout: Duration,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            address: 0x10,
            baud: 9600,
            byte_handshake: true,
            kw2_ack: false,
            inter_byte_delay: Duration::from_millis(5),
            turnaround_delay: Duration::from_millis(20),
            byte_timeout: Duration::from_secs(1),
            block_timeout: Duration::from_secs(2),
        }
    }
}

/// A KW71 session over a plain KKL cable.
pub struct Session {
    link: Box<dyn ByteLink>,
    pub config: Config,
    trace: Option<Trace>,
    last_counter: u8,
    key_bytes: Option<(u8, u8)>,
    id_strings: Vec<String>,
}

impl Session {
    pub fn new(link: Box<dyn ByteLink>, config: Config) -> Self {
        Session { link, config, trace: None, last_counter: 0, key_bytes: None, id_strings: Vec::new() }
    }

    fn trace(&mut self, line: String) {
        if let Some(trace) = self.trace.as_mut() {
            trace(line);
        }
    }

    /// 7 data bits, odd parity, one stop bit at 5 baud, bit-banged with the break line.
    fn send_five_baud(&mut self, address: u8) -> Result<(), Error> {
        let seven = address & 0x7F;
        let parity: u8 = if seven.count_ones() % 2 == 0 { 0x80 } else { 0 };
        let frame = seven | parity;
        self.trace(format!("5-BAUD {address:02X}"));
        let bit_time = Duration::from_millis(200);
        self.link.set_break(true)?;
        self.link.sleep(bit_time);
        for bit in 0..8 {
            self.link.set_break(frame >> bit & 1 == 0)?;
            self.link.sleep(bit_time);
        }
        self.link.set_break(false)?;
        self.link.sleep(bit_time);
        Ok(())
    }

    fn collect_answers(&mut self, mut first: Option<u8>) -> Result<Vec<Block>, Error> {
        let mut answers = Vec::new();
        loop {
            let block = self.receive(first.take())?;
            if block.title == title::ACK {
                return Ok(answers);
            }
            if block.title == title::NAK {
                return Err(Error::Rejected);
            }
            answers.push(block);
            self.send(title::ACK, &[])?;
        }
    }

    fn send(&mut self, title: u8, data: &[u8]) -> Result<(), Error> {
        self.last_counter = self.last_counter.wrapping_add(1);
        let bytes = Block::new(self.last_counter, title, data).bytes();
        self.link.sleep(self.config.turnaround_delay);
        for (i, &byte) in bytes.iter().enumerate() {
            self.transmit(byte)?;
            if i == bytes.len() - 1 {
                break;
            }
            if self.config.byte_handshake {
                let answer = self.link.read_byte(self.config.byte_timeout)?;
                if answer != Some(!byte) {
                    return Err(Error::BadComplement { sent: byte, got: answer });
                }
            } else {
                self.link.sleep(self.config.inter_byte_delay);
            }
        }
        self.trace(format!("TX  {}", hex(&bytes)));
        Ok(())
    }

    /// `first` is the length byte when the caller has already read it.
    fn receive(&mut self, first: Option<u8>) -> Result<Block, Error> {
        let length = match first {
            Some(byte) => byte,
            None => self.read(self.config.block_timeout, l("Blockanfang"))?,
        };
        if length < 3 {
            return Err(Error::MalformedBlock(lf("Länge %@", &[&length.to_string()])));
        }
        if self.config.byte_handshake {
            self.transmit(!length)?;
        }
        let mut body = Vec::with_capacity(length as usize);
        for i in 0..length as usize {
            let what = lf("Byte %@ von %@", &[&(i + 1).to_string(), &length.to_string()]);
            let byte = self.read(self.config.byte_timeout, what)?;
            body.push(byte);
            if self.config.byte_handshake && i < length as usize - 1 {
                self.transmit(!byte)?;
            }
        }
        let mut all = vec![length];
        all.extend_from_slice(&body);
        self.trace(format!("RX  {}", hex(&all)));
        if body.last() != Some(&title::END) {
            return Err(Error::MalformedBlock(l("Endmarke 03 fehlt")));
        }
        self.last_counter = body[0];
        Ok(Block::new(body[0], body[1], &body[2..body.len() - 1]))
    }

    fn transmit(&mut self, byte: u8) -> Result<(), Error> {
        self.link.write(&[byte])?;
        if !self.link.echoes_tx() {
            return Ok(());
        }
        let echo = self.link.read_byte(Duration::from_millis(200))?;
        if echo != Some(byte) {
            return Err(Error::EchoMismatch { sent: byte, got: echo });
        }
        Ok(())
    }

    fn read(&mut self, timeout: Duration, what: String) -> Result<u8, Error> {
        self.link.read_byte(timeout)?.ok_or(Error::Timeout(what))
    }
}

impl DiagnosticSession for Session {
    fn set_trace(&mut self, trace: Option<Trace>) {
        self.trace = trace;
    }

    fn key_bytes(&self) -> Option<(u8, u8)> {
        self.key_bytes
    }

    fn id_strings(&self) -> &[String] {
        &self.id_strings
    }

    fn connect(&mut self) -> Result<(), Error> {
        self.last_counter = 0;
        self.link.set_baud(self.config.baud)?;
        self.link.discard_input()?;
        self.send_five_baud(self.config.address)?;
        self.link.discard_input()?;

        let deadline = Instant::now() + Duration::from_secs(2);
        let mut sync;
        loop {
            sync = self.link.read_byte(Duration::from_millis(500))?;
            if sync == Some(0x55) || sync.is_none() || Instant::now() >= deadline {
                break;
            }
        }
        if sync != Some(0x55) {
            return Err(Error::NoSync);
        }

        let kw1 = self.read(self.config.byte_timeout, l("Schlüsselbyte 1"))?;
        let kw2 = self.read(self.config.byte_timeout, l("Schlüsselbyte 2"))?;
        self.key_bytes = Some((kw1, kw2));
        self.trace(format!("SYNC 55  KW {kw1:02X} {kw2:02X}"));
        if self.config.kw2_ack {
            self.link.sleep(Duration::from_millis(30));
            self.transmit(!kw2)?;
        }

        // Some control units wait for the complement of key byte 2 and repeat sync and key
        // bytes until it comes. A block never starts with 55, so the repeat is unmistakable.
        let mut first = None;
        if !self.config.kw2_ack {
            let byte = self.read(self.config.block_timeout, l("Blockanfang"))?;
            if byte == 0x55 {
                self.read(self.config.byte_timeout, l("Schlüsselbyte 1"))?;
                let again = self.read(self.config.byte_timeout, l("Schlüsselbyte 2"))?;
                self.link.sleep(Duration::from_millis(30));
                self.transmit(!again)?;
                self.trace(format!("SYNC 55  (wiederholt)  KW2-ACK {:02X}", !again));
            } else {
                first = Some(byte);
            }
        }

        // The control unit introduces itself with ASCII blocks until it sends a plain ACK.
        self.id_strings =
            self.collect_answers(first)?.iter().filter(|b| b.title == title::ASCII).filter_map(|b| id_string(&b.data)).collect();
        Ok(())
    }

    fn request(&mut self, title: u8, data: &[u8]) -> Result<Vec<Block>, Error> {
        self.send(title, data)?;
        self.collect_answers(None)
    }

    fn keep_alive(&mut self) -> Result<(), Error> {
        self.request(title::ACK, &[]).map(|_| ())
    }

    fn end(&mut self) -> Result<(), Error> {
        self.send(title::END_SESSION, &[])
    }
}
