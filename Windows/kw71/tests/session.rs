use kw71::l10n::{set_language, Language};
use kw71::motronic15 as m;
use kw71::{title, vehicle, Block, Config, DiagnosticSession, Error, OpcomSession, Session, SimulatedEcu, SimulatedOpcom};
use std::time::Duration;

fn connected_with(ecu: SimulatedEcu, config: Config) -> Result<Session, Error> {
    set_language(Language::De);
    let mut session = Session::new(Box::new(ecu), config);
    session.connect()?;
    Ok(session)
}

fn connected() -> Session {
    connected_with(SimulatedEcu::new(), Config::default()).unwrap()
}

fn close(a: f64, b: f64, accuracy: f64) -> bool {
    (a - b).abs() <= accuracy
}

#[test]
fn connect_reads_key_word_and_identification() {
    let session = connected();
    assert_eq!(session.key_word(), Some(71));
    assert_eq!(session.id_strings(), ["SIMULIERT M1.5", "C20NE"]);
}

#[test]
fn block_bytes_match_the_known_read_ram_frame() {
    let block = Block::new(0, title::READ_RAM, &[0x01, 0x00, 0x36]);
    assert_eq!(block.bytes(), [0x06, 0x00, 0x01, 0x01, 0x00, 0x36, 0x03]);
}

#[test]
fn read_ram_and_adc() {
    let mut session = connected();
    assert_eq!(session.read_ram(0x0036, 4).unwrap(), [0x36, 0x37, 0x38, 0x39]);
    assert_eq!(session.read_ram(0x0100, 2).unwrap(), [0x00, 0x01]);
    assert_eq!(session.read_adc(3).unwrap(), [0x00, 0x80]);
}

#[test]
fn motronic15_conversions() {
    assert_eq!(m::rpm(22, 88), 880.0);
    assert_eq!(m::rpm(100, 255), 4000.0);
    assert_eq!(m::ignition_advance(128), 12.0);
    assert!(close(m::injection_milliseconds(0x06, 0x40), 3.2, 0.001));
    assert!(close(m::battery_volts(203), 13.82, 0.01));
    assert!(close(m::volts(255), 5.0, 0.001));
    assert!(close(m::temperature(255), -32.8, 0.1));
    assert!(close(m::temperature(111), 52.7, 0.1));
    assert!(close(m::temperature(95), 60.4, 0.1));
    assert!(close(m::temperature(0), 118.3, 0.1));
    // Cold engine at the car: coolant D8, intake air D6.
    assert!(close(m::temperature(0xD8), 1.7, 0.2));
    assert!(close(m::temperature(0xD6), 2.9, 0.2));
}

#[test]
fn mixture_follows_the_lambda_sensor() {
    let mut tracker = m::MixtureTracker::new();
    let off = tracker.reading(92, false, false);
    assert_eq!((off.value.as_str(), off.raw.as_str()), ("–", "Motor aus"));

    // A cold sensor rests between the two sides: that is no mixture.
    let mut resting = off.clone();
    for raw in [92, 90, 104, 110, 88] {
        resting = tracker.reading(raw, true, true);
    }
    assert_eq!(resting.value, "–");
    assert_eq!(resting.in_target, Some(false));

    tracker.reset();
    let mut swinging = off.clone();
    for raw in [20, 160, 12, 170, 30, 150, 160, 25] {
        swinging = tracker.reading(raw, true, true);
    }
    assert_eq!((swinging.value.as_str(), swinging.raw.as_str()), ("mager", "fett in 4 von 8 Messungen"));
    assert_eq!(swinging.in_target, Some(true));

    tracker.reset();
    let mut rich = off;
    for _ in 0..20 {
        rich = tracker.reading(160, true, true);
    }
    assert_eq!((rich.value.as_str(), rich.raw.as_str()), ("fett", "fett in 15 von 15 Messungen"));
    assert_eq!(rich.in_target, Some(false));
    assert_eq!(tracker.reading(160, true, false).in_target, None);

    let mut session = connected_with(SimulatedEcu::new(), Config::default()).unwrap();
    let readings = m::poll_with(&mut session, Some(&mut m::MixtureTracker::new())).unwrap();
    assert_eq!(readings.len(), 11);
    assert_eq!(readings[7].id, "mixture");
    assert_eq!(readings[6].id, "lambda");
}

#[test]
fn poll_returns_all_values_and_judges_them() {
    let mut ecu = SimulatedEcu::new();
    ecu.set_animated(true);
    let mut session = connected_with(ecu, Config::default()).unwrap();
    let readings = m::poll(&mut session).unwrap();
    let ids: Vec<_> = readings.iter().map(|r| r.id).collect();
    assert_eq!(ids, ["rpm", "battery", "coolant", "intake", "throttle", "airflow", "lambda", "octane", "advance", "injection"]);
    assert_eq!(readings.iter().find(|r| r.id == "advance").unwrap().value, "12.0");
    assert_eq!(readings.iter().find(|r| r.id == "battery").unwrap().unit, "V");
    assert!(readings.iter().find(|r| r.id == "rpm").unwrap().target.is_some());
    // The simulated engine is not warm, so idle values are not judged; the battery always is.
    assert_eq!(readings.iter().find(|r| r.id == "rpm").unwrap().in_target, None);
    assert_eq!(readings.iter().find(|r| r.id == "battery").unwrap().in_target, Some(true));
    assert_eq!(readings.iter().find(|r| r.id == "lambda").unwrap().target, None);
}

#[test]
fn learned_values_are_read_from_four_ranges() {
    let blocks = m::read_adaptation(&mut connected()).unwrap();
    assert_eq!(blocks.iter().map(|b| b.address).collect::<Vec<_>>(), [0x0201, 0x020E, 0x0249, 0x0256]);
    assert_eq!(blocks[0].bytes, (1..=13).collect::<Vec<u8>>());
    assert_eq!(blocks[3].bytes.len(), 13);
}

#[test]
fn fault_memory_read_decode_and_clear() {
    let mut session = connected();
    assert_eq!(session.read_dtc_raw().unwrap(), [[13, 0x40, 22, 203, 0], [73, 0x82, 60, 200, 0]]);
    let faults = m::read_faults(&mut session).unwrap();
    assert_eq!(faults.iter().map(|f| f.code).collect::<Vec<_>>(), [13, 73]);
    assert_eq!(faults[0].title, "Lambdasonde");
    assert_eq!(faults[0].status, ["liegt jetzt an"]);
    assert_eq!(faults[0].raw, "0D 40 16 CB 00");
    assert_eq!(faults[1].status, ["sporadisch, liegt gerade nicht an", "Schluss nach Masse"]);
    let unknown = m::decode_faults(&[0, 0, 0, 0, 0, 99, 0, 0, 0, 0, 13, 0x40]);
    assert_eq!(unknown.iter().map(|f| f.title.as_str()).collect::<Vec<_>>(), ["Unbekannter Fehlercode"]);
    session.clear_dtc().unwrap();
    assert!(session.read_dtc_raw().unwrap().is_empty());
}

#[test]
fn real_fault_record_and_empty_memory() {
    set_language(Language::De);
    // Recorded from the Omega: code 31 as one record, and a single 00 for an empty memory.
    let faults = m::decode_faults(&[0x1F, 0x60, 0xC2, 0xEE, 0x14]);
    assert_eq!(faults.len(), 1);
    assert_eq!(faults[0].code, 31);
    assert_eq!(faults[0].title, "Kurbelwellensensor");
    assert_eq!(faults[0].status, ["liegt jetzt an", "verzögert gespeichert"]);
    assert!(m::decode_faults(&[0x00]).is_empty());
}

#[test]
fn keep_alive_and_repeated_requests() {
    let mut session = connected();
    for _ in 0..300 {
        session.keep_alive().unwrap();
        assert_eq!(session.read_ram(0x10, 1).unwrap(), [0x10]);
    }
}

#[test]
fn repeated_sync_gets_key_byte_acknowledge() {
    let mut ecu = SimulatedEcu::new();
    ecu.kw2_ack = true;
    let mut session = connected_with(ecu, Config::default()).unwrap();
    assert_eq!(session.id_strings().len(), 2);
    assert_eq!(session.read_ram(0x0036, 3).unwrap(), [0x36, 0x37, 0x38]);
}

#[test]
fn key_byte_acknowledge_and_plain_blocks() {
    let mut ecu = SimulatedEcu::new();
    ecu.kw2_ack = true;
    let mut session = connected_with(ecu, Config { kw2_ack: true, ..Config::default() }).unwrap();
    assert_eq!(session.id_strings().len(), 2);
    assert_eq!(session.read_ram(0x0036, 3).unwrap(), [0x36, 0x37, 0x38]);
    assert_eq!(session.read_dtc_raw().unwrap().len(), 2);

    let mut ecu = SimulatedEcu::new();
    ecu.byte_handshake = false;
    let mut session = connected_with(ecu, Config { byte_handshake: false, ..Config::default() }).unwrap();
    assert_eq!(session.read_ram(0x0036, 3).unwrap(), [0x36, 0x37, 0x38]);
}

#[test]
fn addresses_and_refusals() {
    let mut ecu = SimulatedEcu::new();
    ecu.address = 0x11;
    let session = connected_with(ecu, Config { address: 0x11, ..Config::default() }).unwrap();
    assert_eq!(session.key_word(), Some(71));

    let wrong = connected_with(SimulatedEcu::new(), Config { address: 0x16, ..Config::default() });
    assert_eq!(wrong.err(), Some(Error::NoSync));

    let mut session = connected();
    assert_eq!(session.request(0x7E, &[]).err(), Some(Error::Rejected));
    let mut session = connected();
    assert_eq!(session.read_ram(0x03FF, 4).err(), Some(Error::Rejected));
}

fn opcom() -> OpcomSession {
    set_language(Language::De);
    let mut adapter = SimulatedOpcom::new();
    adapter.adapter_baud = 115_200;
    let mut session = OpcomSession::new(Box::new(adapter), 0x10);
    session.wake_timeout = Duration::from_millis(50);
    session.answer_timeout = Duration::from_millis(200);
    session.connect().unwrap();
    session
}

#[test]
fn opcom_connect_finds_baud_and_reads_identification() {
    let session = opcom();
    assert_eq!(session.adapter_baud, Some(115_200));
    assert_eq!(session.serial_number.as_deref(), Some("OI123456-1234"));
    assert_eq!(session.firmware.as_deref(), Some("1.99"));
    assert_eq!(session.key_word(), Some(71));
    assert_eq!(session.id_strings(), ["8630021620", "SIMULIERT", "C20NE"]);
    assert_eq!(vehicle::title(session.id_strings()), "OPEL OMEGA A 2.0i");
}

#[test]
fn opcom_requests() {
    let mut session = opcom();
    assert_eq!(session.read_ram(0x0124, 4).unwrap(), [0x24, 0x25, 0x26, 0x27]);
    assert_eq!(session.read_adc(3).unwrap(), [0x00, 0x80]);
    assert_eq!(m::read_faults(&mut session).unwrap().iter().map(|f| f.code).collect::<Vec<_>>(), [13, 73]);
    session.clear_dtc().unwrap();
    assert!(session.read_dtc_raw().unwrap().is_empty());
    assert_eq!(m::poll(&mut session).unwrap().len(), 10);
    assert_eq!(session.read_ram(0xFFF0, 13).err(), Some(Error::Rejected));
    // The session survives a refused request and a long idle stretch.
    for _ in 0..50 {
        session.keep_alive().unwrap();
    }
    assert_eq!(session.read_adc(1).unwrap(), [0x00, 0x80]);
    session.end().unwrap();
}

#[test]
fn opcom_without_control_unit_or_adapter() {
    let mut wrong_address = OpcomSession::new(Box::new(SimulatedOpcom::new()), 0x11);
    wrong_address.wake_timeout = Duration::from_millis(50);
    assert_eq!(wrong_address.connect().err(), Some(Error::NoSync));

    let mut silent = SimulatedOpcom::new();
    silent.adapter_baud = 1234;
    let mut session = OpcomSession::new(Box::new(silent), 0x10);
    session.adapter_baud = Some(9600);
    assert_eq!(session.connect().err(), Some(Error::NoAdapter));
}

#[test]
fn vehicle_identification_reads_like_the_label() {
    set_language(Language::De);
    let ids: Vec<String> = ["8630021620", "4407537621", "05615309GG"].iter().map(|s| s.to_string()).collect();
    assert_eq!(vehicle::identification(&ids), ["Bosch 0 261 200 368", "Software 1 267 357 044", "GM 90 351 650 GG"]);
    assert_eq!(vehicle::name(&ids), Some("OPEL OMEGA A 2.0i"));
    assert!(vehicle::is_verified(&ids));
    let simulated = vec!["SIMULIERT M1.5".to_string()];
    assert_eq!(vehicle::identification(&simulated), ["SIMULIERT M1.5"]);
    // Bosch 0 261 200 372, a number another C20NE unit could report.
    let other = vec!["2730021620".to_string()];
    assert_eq!(vehicle::name(&other), None);
    assert_eq!(vehicle::title(&other), "OPEL MOTRONIC");
    assert!(!vehicle::is_verified(&other));
    assert_eq!(vehicle::identification(&other), ["Bosch 0 261 200 372"]);
}
