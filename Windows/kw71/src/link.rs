use crate::session::Error;
use std::time::Duration;

/// A half-duplex byte channel to the K-line: a real serial port or the simulator.
pub trait ByteLink: Send {
    /// True when the adapter reads back everything it sends (normal for KKL cables).
    fn echoes_tx(&self) -> bool;
    fn set_baud(&mut self, baud: u32) -> Result<(), Error>;
    /// Pulls the K-line low (true) or releases it (false). Used for the 5-baud wake-up.
    fn set_break(&mut self, on: bool) -> Result<(), Error>;
    fn write(&mut self, bytes: &[u8]) -> Result<(), Error>;
    /// Returns `None` when no byte arrived within the timeout.
    fn read_byte(&mut self, timeout: Duration) -> Result<Option<u8>, Error>;
    fn discard_input(&mut self) -> Result<(), Error>;
    fn sleep(&mut self, time: Duration);
}
