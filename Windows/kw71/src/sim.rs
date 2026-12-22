use crate::link::ByteLink;
use crate::session::{title, Block, Error};
use rand::Rng;
use std::time::Duration;

/// A stand-in control unit that speaks KW71, so the program can be tried without a car.
/// All values it returns are invented.
pub struct SimulatedEcu {
    pub address: u8,
    pub byte_handshake: bool,
    pub kw2_ack: bool,
    pub id_blocks: Vec<String>,
    pub ram: Vec<u8>,
    pub faults: Vec<Vec<u8>>,
    animated: bool,

    rx: Vec<u8>,
    break_on: bool,
    wake_bits: Option<Vec<bool>>,
    wake_pending: bool,
    waiting_for_kw2_ack: bool,

    counter: u8,
    outgoing: Vec<u8>,
    awaited_complement: Option<u8>,
    incoming: Vec<u8>,
    queued: Vec<(u8, Vec<u8>)>,
}

impl Default for SimulatedEcu {
    fn default() -> Self {
        Self::new()
    }
}

impl SimulatedEcu {
    pub fn new() -> Self {
        SimulatedEcu {
            address: 0x10,
            byte_handshake: true,
            kw2_ack: false,
            id_blocks: vec!["SIMULIERT M1.5".into(), "C20NE".into()],
            ram: (0..1024).map(|i| (i & 0xFF) as u8).collect(),
            faults: vec![vec![13, 0x40, 22, 203, 0], vec![73, 0x82, 60, 200, 0]],
            animated: false,
            rx: Vec::new(),
            break_on: false,
            wake_bits: None,
            wake_pending: false,
            waiting_for_kw2_ack: false,
            counter: 0,
            outgoing: Vec::new(),
            awaited_complement: None,
            incoming: Vec::new(),
            queued: Vec::new(),
        }
    }

    /// Makes the values look like an idling engine instead of a fixed test pattern.
    pub fn set_animated(&mut self, animated: bool) {
        self.animated = animated;
        if animated {
            self.ram[0x3B] = 22;
            self.ram[0x3C] = 88;
            self.ram[0x51] = 128;
            self.ram[0x5B] = 0x06;
            self.ram[0x5C] = 0x40;
        }
    }

    fn accept(&mut self, byte: u8) {
        self.incoming.push(byte);
        let complete = self.incoming.len() == self.incoming[0] as usize + 1;
        if self.byte_handshake && !complete {
            self.rx.push(!byte);
        }
        if !complete {
            return;
        }
        let block = std::mem::take(&mut self.incoming);
        if !(block.len() >= 4 && block.last() == Some(&title::END)) {
            return;
        }
        self.counter = block[1];
        self.handle(block[2], &block[3..block.len() - 1]);
    }

    fn handle(&mut self, block_title: u8, data: &[u8]) {
        if block_title == title::END_SESSION {
            self.queued.clear();
            return;
        }
        if block_title != title::ACK {
            self.queued = self.answers(block_title, data);
        }
        self.send_next();
    }

    /// What the control unit sends back for one request block, before its closing ACK.
    pub fn answers(&mut self, block_title: u8, data: &[u8]) -> Vec<(u8, Vec<u8>)> {
        match block_title {
            title::ACK | title::END_SESSION => vec![],
            title::READ_RAM if data.len() == 3 => {
                let start = (data[1] as usize) << 8 | data[2] as usize;
                let end = start + data[0] as usize;
                if end <= self.ram.len() {
                    vec![(title::RAM_DATA, self.ram[start..end].to_vec())]
                } else {
                    vec![(title::NAK, vec![])]
                }
            }
            title::READ_ADC if data.len() == 1 => vec![(title::ADC_DATA, vec![0x00, self.adc_value(data[0])])],
            title::READ_DTC => self.faults.iter().map(|f| (title::DTC_DATA, f.clone())).collect(),
            title::CLEAR_DTC => {
                self.faults.clear();
                vec![]
            }
            _ => vec![(title::NAK, vec![])],
        }
    }

    fn adc_value(&mut self, channel: u8) -> u8 {
        if !self.animated {
            return 0x80;
        }
        let idle = match channel {
            1 => 203,
            2 => 175,
            3 => 74,
            4 => 28,
            5 => 110,
            6 => 150,
            8 => 60,
            _ => 0,
        };
        let mut rng = rand::rng();
        let jitter: i32 = rng.random_range(-2..=2);
        self.ram[0x3C] = (88 + rng.random_range(-3..=3i32)).clamp(0, 255) as u8;
        (idle + if channel == 5 { jitter * 20 } else { jitter }).clamp(0, 255) as u8
    }

    fn send_next(&mut self) {
        let (block_title, data) = if self.queued.is_empty() { (title::ACK, vec![]) } else { self.queued.remove(0) };
        self.counter = self.counter.wrapping_add(1);
        self.outgoing = Block::new(self.counter, block_title, &data).bytes();
        self.pump();
    }

    fn pump(&mut self) {
        while !self.outgoing.is_empty() {
            let byte = self.outgoing.remove(0);
            self.rx.push(byte);
            if self.byte_handshake && !self.outgoing.is_empty() {
                self.awaited_complement = Some(!byte);
                return;
            }
        }
    }
}

impl ByteLink for SimulatedEcu {
    fn echoes_tx(&self) -> bool {
        true
    }

    fn set_baud(&mut self, _baud: u32) -> Result<(), Error> {
        Ok(())
    }

    fn set_break(&mut self, on: bool) -> Result<(), Error> {
        if on && self.wake_bits.is_none() {
            self.wake_bits = Some(Vec::new());
        }
        self.break_on = on;
        Ok(())
    }

    fn sleep(&mut self, time: Duration) {
        if time < Duration::from_millis(150) {
            return;
        }
        let Some(bits) = self.wake_bits.as_mut() else { return };
        bits.push(!self.break_on);
        if bits.len() != 10 {
            return;
        }
        let bits = self.wake_bits.take().unwrap();
        let mut value = 0u8;
        for i in 0..7 {
            if bits[i + 1] {
                value |= 1 << i;
            }
        }
        self.wake_pending = !bits[0] && bits[9] && value == self.address & 0x7F;
    }

    fn discard_input(&mut self) -> Result<(), Error> {
        self.rx.clear();
        Ok(())
    }

    fn read_byte(&mut self, _timeout: Duration) -> Result<Option<u8>, Error> {
        if self.wake_pending {
            self.wake_pending = false;
            self.counter = 0;
            self.rx.extend_from_slice(&[0x55, 0xC7, 0x80]);
            self.queued = self.id_blocks.iter().map(|s| (title::ASCII, s.as_bytes().to_vec())).collect();
            if self.kw2_ack {
                self.waiting_for_kw2_ack = true;
            } else {
                self.send_next();
            }
        }
        // Without the answer to key byte 2 it starts over, like a real one.
        if self.rx.is_empty() && self.waiting_for_kw2_ack {
            self.rx.extend_from_slice(&[0x55, 0xC7, 0x80]);
        }
        Ok(if self.rx.is_empty() { None } else { Some(self.rx.remove(0)) })
    }

    fn write(&mut self, bytes: &[u8]) -> Result<(), Error> {
        for &byte in bytes {
            self.rx.push(byte);
            if self.waiting_for_kw2_ack {
                self.waiting_for_kw2_ack = false;
                if byte == !0x80u8 {
                    self.send_next();
                }
            } else if let Some(expected) = self.awaited_complement.take() {
                if byte == expected {
                    self.pump();
                } else {
                    self.outgoing.clear();
                }
            } else {
                self.accept(byte);
            }
        }
        Ok(())
    }
}
