//! Bosch Motronic 1.5 as fitted to the Opel C20NE / 20NE.
//! Addresses, channels and conversions were worked out from how an existing
//! diagnostic app talks to this control unit; the measured values were since checked on a 1993 Omega A.

use crate::l10n::{decimals, l, lf};
use crate::session::{DiagnosticSession, Error};
use crate::hex;
use std::collections::{HashMap, VecDeque};
use std::ops::RangeInclusive;

#[path = "fault_table.rs"]
mod fault_table;

/// One measured value, ready to show.
#[derive(Debug, Clone, PartialEq)]
pub struct Reading {
    pub id: &'static str,
    pub name: String,
    pub value: String,
    pub unit: String,
    /// The undecoded bytes, so a wrong conversion can be spotted at the car.
    pub raw: String,
    /// The workshop manual's nominal range, as text; `None` when it gives none.
    pub target: Option<String>,
    /// Whether the value is inside that range. `None` while the range's conditions
    /// (engine warm and idling, say) are not met, so nothing can be said.
    pub in_target: Option<bool>,
}

/// A stretch of control-unit memory, read as it is.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MemoryBlock {
    pub address: u16,
    pub bytes: Vec<u8>,
}

pub const ADDRESS: u8 = 0x10;
pub const BAUD: u32 = 9600;

pub fn volts(raw: u8) -> f64 {
    raw as f64 * 5.0 / 255.0
}

pub fn battery_volts(raw: u8) -> f64 {
    raw as f64 * 0.0681
}

const TEMPERATURE_IN: [f64; 12] = [7.0, 10.0, 16.0, 30.0, 56.0, 98.0, 144.0, 176.0, 203.0, 221.0, 227.0, 235.0];
const TEMPERATURE_OUT: [f64; 12] = [0.0, 11.0, 24.0, 45.0, 70.0, 101.0, 133.0, 157.0, 189.0, 218.0, 234.0, 235.0];

/// The sensor curve is straightened with a 12-point table, then scaled to °C.
/// The sensors are NTCs, so a high reading means cold: on a real cold engine both
/// channels read about D6, which the table only turns into a plausible 2–3 °C when
/// the reading is inverted first.
pub fn temperature(raw: u8) -> f64 {
    let x = (255 - raw) as f64;
    let mut y = TEMPERATURE_OUT[0];
    if x >= TEMPERATURE_IN[11] {
        y = TEMPERATURE_OUT[11];
    } else if x > TEMPERATURE_IN[0] {
        let i = TEMPERATURE_IN.iter().rposition(|&v| v <= x).unwrap();
        let span = TEMPERATURE_IN[i + 1] - TEMPERATURE_IN[i];
        y = TEMPERATURE_OUT[i] + (x - TEMPERATURE_IN[i]) * (TEMPERATURE_OUT[i + 1] - TEMPERATURE_OUT[i]) / span;
    }
    (y - 51.0) * 0.643
}

/// The fine byte counts in steps of 10 rpm and saturates at 255; above that the coarse byte (40 rpm) applies.
/// In memory the coarse byte comes first (003B), the fine byte second (003C).
pub fn rpm(coarse: u8, fine: u8) -> f64 {
    if fine < 255 { fine as f64 * 10.0 } else { coarse as f64 * 40.0 }
}

pub fn ignition_advance(raw: u8) -> f64 {
    (144.0 - raw as f64) * 0.75
}

/// Two bytes in steps of 2 µs; includes the injector dead time.
pub fn injection_milliseconds(high: u8, low: u8) -> f64 {
    ((high as u32) << 8 | low as u32) as f64 * 0.002
}

fn reading(id: &'static str, name: String, value: String, unit: String, raw: String) -> Reading {
    Reading { id, name, value, unit, raw, target: None, in_target: None }
}

/// Tells rich from lean by the lambda sensor's voltage over the last readings.
///
/// A narrow-band sensor only says on which side of the ideal mixture the engine is running, and with
/// the control loop closed it swings from one side to the other all the time. So the single reading
/// says little; the share of rich readings among the last ones says more. Thresholds are in steps of
/// the control unit's converter (0–255 for 0–5 V), measured on a 1993 Omega A: a working sensor swung
/// between about 5 and 175, a cold one rested near 92.
#[derive(Debug, Default)]
pub struct MixtureTracker {
    samples: VecDeque<u8>,
}

impl MixtureTracker {
    pub const WINDOW: usize = 15;
    /// About 450 mV at the sensor: at or above is rich, below is lean.
    pub const RICH_FROM: u8 = 112;
    /// A sensor that is cold or missing stays between this and `RICH_FROM`.
    pub const REST_FROM: u8 = 77;

    pub fn new() -> Self {
        Self::default()
    }

    pub fn reset(&mut self) {
        self.samples.clear();
    }

    /// Takes one reading of the sensor and says what the last ones add up to.
    pub fn reading(&mut self, raw: u8, running: bool, warm_idle: bool) -> Reading {
        let mut result = reading("mixture", l("Gemisch"), "–".into(), String::new(), l("Motor aus"));
        result.target = Some(l("Soll wechselnd (warm, Leerlauf)"));
        if !running {
            self.samples.clear();
            return result;
        }
        self.samples.push_back(raw);
        while self.samples.len() > Self::WINDOW {
            self.samples.pop_front();
        }
        let count = self.samples.len();
        let rich = self.samples.iter().filter(|&&s| s >= Self::RICH_FROM).count();
        if count >= 5 && self.samples.iter().all(|&s| s >= Self::REST_FROM && s < Self::RICH_FROM) {
            result.raw = l("Sonde nicht aktiv: Spannung bleibt am Ruhewert");
            result.in_target = warm_idle.then_some(false);
            return result;
        }
        // With the loop closed about half the readings are rich; one side all the time is not regulation.
        let regulating = rich * 5 >= count && rich * 5 <= count * 4;
        result.value = if raw >= Self::RICH_FROM { l("fett") } else { l("mager") };
        result.raw = lf("fett in %@ von %@ Messungen", &[&rich.to_string(), &count.to_string()]);
        result.in_target = (warm_idle && count >= 8).then_some(regulating);
        result
    }
}

/// Reads every known value once.
pub fn poll(session: &mut dyn DiagnosticSession) -> Result<Vec<Reading>, Error> {
    poll_with(session, None)
}

/// Reads every known value once. With a `mixture` tracker the list also says rich or lean,
/// right after the lambda sensor it is derived from.
pub fn poll_with(session: &mut dyn DiagnosticSession, mixture: Option<&mut MixtureTracker>) -> Result<Vec<Reading>, Error> {
    let mut readings = Vec::new();
    let mut numbers: HashMap<&'static str, f64> = HashMap::new();

    let block = session.read_ram(0x003B, 6)?;
    if block.len() >= 2 {
        let value = rpm(block[0], block[1]);
        numbers.insert("rpm", value);
        readings.push(reading("rpm", l("Drehzahl"), format!("{value:.0}"), l("1/min"), hex(&block)));
    }

    let mut add = |id: &'static str,
                   name: String,
                   channel: u8,
                   unit: String,
                   digits: usize,
                   convert: fn(u8) -> f64,
                   note: Option<fn(u8) -> String>|
     -> Result<(), Error> {
        let data = session.read_adc(channel)?;
        // A real control unit answers with two bytes, 00 and the value.
        let Some(&raw) = data.last() else { return Ok(()) };
        let extra = note.map(|note| format!(" · {}", note(raw))).unwrap_or_default();
        numbers.insert(id, convert(raw));
        readings.push(reading(
            id,
            name,
            format!("{:.*}", digits, convert(raw)),
            unit,
            format!("ADC {channel}: {}{extra}", hex(&data)),
        ));
        Ok(())
    };

    add("battery", l("Batteriespannung"), 1, l("V"), 1, battery_volts, None)?;
    add("coolant", l("Kühlmitteltemperatur"), 3, "°C".into(), 0, temperature, None)?;
    add("intake", l("Ansauglufttemperatur"), 2, "°C".into(), 0, temperature, None)?;
    add("throttle", l("Drosselklappe"), 4, l("V"), 2, volts, None)?;
    add("airflow", l("Luftmengenmesser"), 8, l("V"), 2, volts, None)?;
    add(
        "lambda",
        l("Lambdasonde / CO-Poti"),
        5,
        l("V"),
        2,
        volts,
        Some(|raw| lf("Sonde ≈ %.0f mV", &[&format!("{:.0}", volts(raw) * 1000.0 / 4.9)])),
    )?;
    add("octane", l("Oktanstecker"), 6, l("V"), 2, volts, None)?;

    if let Some(&raw) = session.read_ram(0x0051, 1)?.first() {
        numbers.insert("advance", ignition_advance(raw));
        readings.push(reading(
            "advance",
            l("Zündwinkel"),
            format!("{:.1}", ignition_advance(raw)),
            l("° v. OT"),
            format!("RAM 0051: {}", hex(&[raw])),
        ));
    }
    let injection = session.read_ram(0x005B, 2)?;
    if injection.len() == 2 {
        let value = injection_milliseconds(injection[0], injection[1]);
        numbers.insert("injection", value);
        readings.push(reading(
            "injection",
            l("Einspritzzeit"),
            format!("{value:.2}"),
            l("ms"),
            format!("RAM 005B: {}", hex(&injection)),
        ));
    }
    let mut result: Vec<Reading> = readings.into_iter().map(|r| judged(r, &numbers)).collect();
    let at = result.iter().position(|r| r.id == "lambda");
    if let (Some(mixture), Some(&sensor), Some(at)) = (mixture, numbers.get("lambda"), at) {
        let get = |id: &str| numbers.get(id).copied().unwrap_or(0.0);
        let running = get("rpm") > 0.0;
        let warm_idle = running && get("coolant") >= 80.0 && get("throttle") <= 1.22;
        result.insert(at + 1, mixture.reading((sensor * 51.0).round() as u8, running, warm_idle));
    }
    Ok(result)
}

/// Adds the nominal values of the Opel test instructions for the C20NE (Tech 1 data list).
/// Most of them hold only for a warm engine at idle, so a value is judged only then.
pub fn judged(reading: Reading, numbers: &HashMap<&'static str, f64>) -> Reading {
    let Some(&value) = numbers.get(reading.id) else { return reading };
    let get = |id: &str| numbers.get(id).copied().unwrap_or(0.0);
    let running = get("rpm") > 0.0;
    let warm_idle = running && get("coolant") >= 80.0 && get("throttle") <= 1.22;
    let mut result = reading;
    let mut idle = |range: RangeInclusive<f64>, text: &str| {
        result.target = Some(lf("Soll %@ (warm, Leerlauf)", &[&decimals(text)]));
        result.in_target = warm_idle.then(|| range.contains(&value));
    };
    match result.id {
        "rpm" => idle(720.0..=880.0, "720–880"),
        "advance" => idle(8.0..=12.0, "8–12"),
        "injection" => idle(2.0..=2.8, "2,0–2,8"),
        "airflow" => idle(0.5..=1.5, "0,5–1,5"),
        "battery" => {
            result.target =
                Some(if running { l("Soll 13,0–15,9 (Motor läuft)") } else { l("Soll 11,5–13,5 (Zündung ein)") });
            result.in_target = Some(if running { (13.0..=15.9).contains(&value) } else { (11.5..=13.5).contains(&value) });
        }
        "coolant" => {
            result.target = Some(l("Soll 80–110 (betriebswarm)"));
            result.in_target = if value > 110.0 { Some(false) } else if value >= 80.0 { Some(true) } else { None };
        }
        "intake" => {
            result.target = Some(l("Soll 10–50 (warm, Leerlauf)"));
            result.in_target = warm_idle.then(|| (10.0..=50.0).contains(&value));
        }
        "throttle" => {
            result.target = Some(l("Soll zu 0,15–1,22 · auf 3,90–4,80"));
            if !(0.15..=4.80).contains(&value) {
                result.in_target = Some(false);
            } else if value <= 1.22 || value >= 3.90 {
                result.in_target = Some(true);
            }
        }
        _ => {}
    }
    result
}

/// Where the control unit keeps what it has learned (idle and mixture adaptation).
/// The four stretches are the ones an existing diagnostic app reads for its
/// adaptation page; which byte is which value is not known yet.
pub const ADAPTATION_RANGES: [(u16, u8); 4] = [(0x0201, 13), (0x020E, 13), (0x0249, 13), (0x0256, 13)];

/// Only reads; nothing in the control unit changes.
pub fn read_adaptation(session: &mut dyn DiagnosticSession) -> Result<Vec<MemoryBlock>, Error> {
    ADAPTATION_RANGES
        .iter()
        .map(|&(address, count)| Ok(MemoryBlock { address, bytes: session.read_ram(address, count)? }))
        .collect()
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Fault {
    pub code: u8,
    pub title: String,
    pub detail: String,
    pub status: Vec<String>,
    /// The whole 5-byte record. The three bytes after the status are operating
    /// data stored with the fault; their meaning is not confirmed on a real car.
    pub raw: String,
}

/// The fault memory answer is a run of 5-byte records: code, status bits and three
/// bytes of stored operating data. Code 0 marks an empty slot; an empty memory
/// answers with a single 00. A real Motronic 1.5 sent 1F 60 C2 EE 14 for code 31.
pub fn decode_faults(bytes: &[u8]) -> Vec<Fault> {
    let mut faults = Vec::new();
    for record in bytes.chunks_exact(5) {
        if record[0] == 0 {
            continue;
        }
        let code = record[0];
        let (title, detail) = fault_table::FAULT_TEXTS
            .iter()
            .find(|entry| entry.0 == code)
            .map(|entry| (l(entry.1), l(entry.2)))
            .unwrap_or_else(|| {
                (l("Unbekannter Fehlercode"), lf("Für Code %@ ist kein Text hinterlegt.", &[&code.to_string()]))
            });
        let mut status: Vec<String> =
            fault_table::STATUS_TEXTS.iter().filter(|entry| record[1] & entry.0 != 0).map(|entry| l(entry.1)).collect();
        if status.is_empty() {
            status.push(l("dauerhaft gespeichert"));
        }
        faults.push(Fault { code, title, detail, status, raw: hex(record) });
    }
    faults
}

pub fn read_faults(session: &mut dyn DiagnosticSession) -> Result<Vec<Fault>, Error> {
    Ok(decode_faults(&session.read_dtc_raw()?.concat()))
}
