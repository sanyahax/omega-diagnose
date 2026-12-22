use crate::link::ByteLink;
use crate::session::{title, Block, Error};
use crate::sim::SimulatedEcu;
use std::time::Duration;

/// A stand-in OP-COM adapter with a control unit behind it. It answers the adapter
/// frames the way the recorded sessions show; the measured values are invented.
pub struct SimulatedOpcom {
    pub address: u8,
    /// The adapter only understands frames sent at this speed.
    pub adapter_baud: u32,
    pub ecu: SimulatedEcu,
    /// As recorded from a real control unit: three text blocks and one filler block.
    pub id_blocks: Vec<Vec<u8>>,
    baud: u32,
    rx: Vec<u8>,
    incoming: Vec<u8>,
    active: bool,
    counter: u8,
}

impl Default for SimulatedOpcom {
    fn default() -> Self {
        Self::new()
    }
}

impl SimulatedOpcom {
    pub fn new() -> Self {
        SimulatedOpcom {
            address: 0x10,
            adapter_baud: 500_000,
            ecu: SimulatedEcu::new(),
            id_blocks: vec![b"8630021620".to_vec(), b"SIMULIERT".to_vec(), b"C20NE".to_vec(), vec![0xFF, 0xFF, 0xFF]],
            baud: 0,
            rx: Vec::new(),
            incoming: Vec::new(),
            active: false,
            counter: 0,
        }
    }

    fn handle(&mut self, p: &[u8]) {
        match p[0] {
            0xFF => {}
            0xAB => {
                let mut answer = vec![0xEB];
                answer.extend_from_slice(b"OI123456-1234");
                self.emit(&answer);
            }
            0xAA => self.emit(&[0xEA, 0x01, 0x99]),
            0x74 => self.emit(&[0xB4, 0x75, 0x00]),
            0xAC | 0x73 | 0x82 | 0x20 => self.emit(&[p[0].wrapping_add(0x40), if p.len() > 1 { p[1] } else { 0 }, 0x00]),
            0x17 if p.len() == 2 => {
                self.emit(&[0x57, p[1], 0x00]);
                if p[1] != self.address {
                    return;
                }
                self.emit(&[0xF1, 0x30, 0x00]);
                self.emit(&[0xF0, 0x55, 0xC7, 0x80]);
                self.counter = 0;
                self.active = true;
                for block in self.id_blocks.clone() {
                    self.ecu_block(title::ASCII, &block);
                    self.tester_ack(block[0]);
                }
                self.ecu_block(title::ACK, &[]);
            }
            0x18 if p.len() >= 5 => {
                self.emit(&[0x7F, 0x78, 0x04]);
                if !self.active {
                    return;
                }
                let (length, block_title, data) = (p[1], p[3], p[4..p.len() - 1].to_vec());
                self.emit(&[0x58, length, 0x00]);
                self.counter = self.counter.wrapping_add(1);
                self.emit(&[0xFE, !length, !self.counter, !block_title, title::END]);
                if block_title == title::END_SESSION {
                    self.active = false;
                    return;
                }
                for (answer_title, answer_data) in self.ecu.answers(block_title, &data) {
                    self.ecu_block(answer_title, &answer_data);
                    self.tester_ack(answer_data.first().copied().unwrap_or(title::END));
                }
                self.ecu_block(title::ACK, &[]);
            }
            other => self.emit(&[0x7F, other, 0x11]),
        }
    }

    /// One block from the control unit, reported as an FD frame.
    fn ecu_block(&mut self, block_title: u8, data: &[u8]) {
        self.counter = self.counter.wrapping_add(1);
        let mut frame = vec![0xFD];
        frame.extend_from_slice(&Block::new(self.counter, block_title, data).bytes());
        self.emit(&frame);
    }

    /// The adapter's own ACK block, reported as the complements the control unit sent back.
    fn tester_ack(&mut self, stale: u8) {
        self.counter = self.counter.wrapping_add(1);
        self.emit(&[0xFE, !3u8, !self.counter, !title::ACK, stale]);
    }

    fn emit(&mut self, payload: &[u8]) {
        let mut frame = vec![(payload.len() & 0xFF) as u8, (payload.len() >> 8) as u8];
        frame.extend_from_slice(payload);
        frame.push(frame.iter().fold(0u8, |sum, b| sum.wrapping_add(*b)));
        self.rx.extend_from_slice(&frame);
    }
}

impl ByteLink for SimulatedOpcom {
    fn echoes_tx(&self) -> bool {
        false
    }

    fn set_baud(&mut self, baud: u32) -> Result<(), Error> {
        self.baud = baud;
        Ok(())
    }

    fn set_break(&mut self, _on: bool) -> Result<(), Error> {
        Ok(())
    }

    fn sleep(&mut self, _time: Duration) {}

    fn discard_input(&mut self) -> Result<(), Error> {
        self.rx.clear();
        Ok(())
    }

    fn read_byte(&mut self, timeout: Duration) -> Result<Option<u8>, Error> {
        // While a session is open the adapter keeps exchanging ACK blocks and reports each one.
        if self.rx.is_empty() && self.active && !timeout.is_zero() {
            self.tester_ack(title::END);
            self.ecu_block(title::ACK, &[]);
        }
        Ok(if self.rx.is_empty() { None } else { Some(self.rx.remove(0)) })
    }

    fn write(&mut self, bytes: &[u8]) -> Result<(), Error> {
        if self.baud != self.adapter_baud {
            return Ok(());
        }
        self.incoming.extend_from_slice(bytes);
        while self.incoming.len() >= 3 {
            let length = self.incoming[0] as usize | (self.incoming[1] as usize) << 8;
            if self.incoming.len() < length + 3 {
                return Ok(());
            }
            let payload = self.incoming[2..length + 2].to_vec();
            let sum = self.incoming[..length + 2].iter().fold(0u8, |sum, b| sum.wrapping_add(*b));
            let valid = sum == self.incoming[length + 2];
            self.incoming.drain(..length + 3);
            if valid && !payload.is_empty() {
                self.handle(&payload);
            }
        }
        Ok(())
    }
}
