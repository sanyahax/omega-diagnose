//! KW71 diagnostics for the Bosch Motronic 1.5 of older Opels.
//!
//! A port of the Swift library of the same name; the byte-level behaviour is kept identical.

pub mod l10n;
mod link;
pub mod motronic15;
mod opcom;
#[cfg(feature = "serial")]
pub mod serial;
mod session;
mod sim;
mod sim_opcom;
pub mod vehicle;

pub use l10n::{l, lf, Language};
pub use link::ByteLink;
pub use opcom::OpcomSession;
pub use session::{title, Block, Config, DiagnosticSession, Error, Session};
pub use sim::SimulatedEcu;
pub use sim_opcom::SimulatedOpcom;

pub(crate) fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02X}")).collect::<Vec<_>>().join(" ")
}
