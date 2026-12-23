//! Everything that talks to the car runs on one worker thread; the window only reads the shared state.

use eframe::egui;
use kw71::motronic15::{self, Fault, MemoryBlock, MixtureTracker, Reading};
use kw71::{l, lf, Config, DiagnosticSession, Error, OpcomSession, Session, SimulatedEcu};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use std::sync::{Arc, Mutex};
use std::time::Duration;

#[derive(Debug, Clone, PartialEq)]
pub enum Status {
    Disconnected,
    Connecting,
    Connected,
    Failed(String),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Adapter {
    Automatic,
    Kkl,
    Opcom,
}

impl Adapter {
    pub const ALL: [Adapter; 3] = [Adapter::Automatic, Adapter::Kkl, Adapter::Opcom];

    /// The German name, which is also the key of its translation.
    pub fn name(self) -> &'static str {
        match self {
            Adapter::Automatic => "Automatisch",
            Adapter::Kkl => "KKL-Kabel",
            Adapter::Opcom => "OP-COM",
        }
    }
}

/// What the window shows. Written by the worker, read by the window.
pub struct Shared {
    pub status: Status,
    pub id_strings: Vec<String>,
    pub readings: Vec<Reading>,
    pub faults: Option<Vec<Fault>>,
    pub fault_message: Option<String>,
    pub learned: Option<Vec<MemoryBlock>>,
    pub learned_message: Option<String>,
    pub log: Vec<String>,
    pub logging: bool,
    pub simulated: bool,
}

/// Where and how to connect, as chosen in the window.
pub struct Target {
    /// `None` is the built-in simulation.
    pub port: Option<String>,
    pub opcom: bool,
    pub cable_echo: bool,
    pub config: Config,
}

enum Command {
    Connect(Target),
    Disconnect,
    ReadFaults,
    ReadLearned,
    ClearFaults,
}

pub struct Model {
    pub shared: Arc<Mutex<Shared>>,
    commands: Sender<Command>,
    stop: Arc<AtomicBool>,
}

impl Model {
    pub fn new(ctx: egui::Context) -> Self {
        let shared = Arc::new(Mutex::new(Shared {
            status: Status::Disconnected,
            id_strings: Vec::new(),
            readings: Vec::new(),
            faults: None,
            fault_message: None,
            learned: None,
            learned_message: None,
            log: Vec::new(),
            logging: true,
            simulated: false,
        }));
        let (commands, inbox) = mpsc::channel();
        let stop = Arc::new(AtomicBool::new(false));
        let worker = Worker { shared: shared.clone(), stop: stop.clone(), ctx, session: None, mixture: MixtureTracker::new() };
        std::thread::Builder::new().name("kline".into()).spawn(move || worker.run(inbox)).expect("worker thread");
        Model { shared, commands, stop }
    }

    pub fn status(&self) -> Status {
        self.shared.lock().unwrap().status.clone()
    }

    pub fn fail(&self, message: String) {
        self.shared.lock().unwrap().status = Status::Failed(message);
    }

    pub fn connect(&self, target: Target) {
        {
            let mut shared = self.shared.lock().unwrap();
            if matches!(shared.status, Status::Connecting | Status::Connected) {
                return;
            }
            shared.status = Status::Connecting;
            shared.id_strings.clear();
            shared.readings.clear();
            shared.faults = None;
            shared.fault_message = None;
            shared.learned = None;
            shared.learned_message = None;
            shared.simulated = target.port.is_none();
        }
        self.stop.store(false, Ordering::SeqCst);
        let _ = self.commands.send(Command::Connect(target));
    }

    pub fn disconnect(&self) {
        self.stop.store(true, Ordering::SeqCst);
        let _ = self.commands.send(Command::Disconnect);
    }

    pub fn read_faults(&self) {
        let _ = self.commands.send(Command::ReadFaults);
    }

    pub fn read_learned(&self) {
        let _ = self.commands.send(Command::ReadLearned);
    }

    pub fn clear_faults(&self) {
        let _ = self.commands.send(Command::ClearFaults);
        let _ = self.commands.send(Command::ReadFaults);
    }
}

struct Worker {
    shared: Arc<Mutex<Shared>>,
    stop: Arc<AtomicBool>,
    ctx: egui::Context,
    session: Option<Box<dyn DiagnosticSession>>,
    mixture: MixtureTracker,
}

impl Worker {
    fn run(mut self, inbox: Receiver<Command>) {
        loop {
            // While connected, the pause between two commands is the pause between two polls.
            let command = if self.session.is_some() {
                match inbox.recv_timeout(Duration::from_millis(150)) {
                    Ok(command) => Some(command),
                    Err(RecvTimeoutError::Timeout) => None,
                    Err(RecvTimeoutError::Disconnected) => return,
                }
            } else {
                match inbox.recv() {
                    Ok(command) => Some(command),
                    Err(_) => return,
                }
            };
            match command {
                Some(Command::Connect(target)) => self.connect(target),
                Some(Command::Disconnect) => {
                    if let Some(mut session) = self.session.take() {
                        let _ = session.end();
                    }
                    self.update(|shared| {
                        if matches!(shared.status, Status::Connected | Status::Connecting) {
                            shared.status = Status::Disconnected;
                        }
                    });
                }
                Some(Command::ReadFaults) => self.read_faults(),
                Some(Command::ReadLearned) => self.read_learned(),
                Some(Command::ClearFaults) => self.clear_faults(),
                None => self.poll(),
            }
        }
    }

    fn update(&self, change: impl FnOnce(&mut Shared)) {
        change(&mut self.shared.lock().unwrap());
        self.ctx.request_repaint();
    }

    fn log(&self, line: String) {
        append_log(&self.shared, &self.ctx, line);
    }

    fn open(&self, target: &Target) -> Result<Box<dyn DiagnosticSession>, Error> {
        let mut session: Box<dyn DiagnosticSession> = match &target.port {
            None => {
                let mut ecu = SimulatedEcu::new();
                ecu.address = target.config.address;
                ecu.byte_handshake = target.config.byte_handshake;
                ecu.kw2_ack = target.config.kw2_ack;
                ecu.set_animated(true);
                Box::new(Session::new(Box::new(ecu), target.config.clone()))
            }
            Some(port) if target.opcom => {
                let link = kw71::serial::SerialLink::open(port, false)?;
                Box::new(OpcomSession::new(Box::new(link), target.config.address))
            }
            Some(port) => {
                let link = kw71::serial::SerialLink::open(port, target.cable_echo)?;
                Box::new(Session::new(Box::new(link), target.config.clone()))
            }
        };
        let (shared, ctx) = (self.shared.clone(), self.ctx.clone());
        session.set_trace(Some(Box::new(move |line| append_log(&shared, &ctx, line))));
        session.connect()?;
        Ok(session)
    }

    fn connect(&mut self, target: Target) {
        self.mixture.reset();
        match self.open(&target) {
            Ok(session) => {
                let ids = session.id_strings().to_vec();
                self.session = Some(session);
                self.update(|shared| {
                    shared.id_strings = ids;
                    shared.status = Status::Connected;
                });
            }
            Err(error) => self.drop_session(error.to_string()),
        }
    }

    fn read_faults(&mut self) {
        let Some(session) = self.session.as_mut() else { return };
        match motronic15::read_faults(session.as_mut()) {
            Ok(faults) => self.update(|shared| {
                shared.faults = Some(faults);
                shared.fault_message = None;
            }),
            Err(Error::Rejected) => {
                self.update(|shared| shared.fault_message = Some(l("Das Steuergerät hat die Abfrage abgelehnt.")))
            }
            Err(error) => self.drop_session(error.to_string()),
        }
    }

    fn read_learned(&mut self) {
        let Some(session) = self.session.as_mut() else { return };
        match motronic15::read_adaptation(session.as_mut()) {
            Ok(blocks) => self.update(|shared| {
                shared.learned = Some(blocks);
                shared.learned_message = None;
            }),
            Err(Error::Rejected) => {
                self.update(|shared| shared.learned_message = Some(l("Das Steuergerät hat die Abfrage abgelehnt.")))
            }
            Err(error) => self.drop_session(error.to_string()),
        }
    }

    fn clear_faults(&mut self) {
        let Some(session) = self.session.as_mut() else { return };
        match session.clear_dtc() {
            Ok(()) => self.update(|shared| shared.fault_message = Some(l("Fehlerspeicher gelöscht."))),
            Err(Error::Rejected) => {
                self.update(|shared| shared.fault_message = Some(l("Das Steuergerät hat das Löschen abgelehnt.")))
            }
            Err(error) => self.drop_session(error.to_string()),
        }
    }

    fn poll(&mut self) {
        if self.stop.load(Ordering::SeqCst) {
            return;
        }
        let Some(session) = self.session.as_mut() else { return };
        match motronic15::poll_with(session.as_mut(), Some(&mut self.mixture)) {
            Ok(values) => self.update(|shared| {
                if shared.status == Status::Connected {
                    shared.readings = values;
                }
            }),
            // A control unit that refuses one value still keeps the session; try again next round.
            Err(Error::Rejected) => {
                let _ = session.keep_alive();
            }
            // Cranking the engine or a glitch on the line ends the session; wake the control unit again.
            Err(error) => self.reconnect(error),
        }
    }

    fn reconnect(&mut self, error: Error) {
        self.log(lf("Verbindung verloren: %@", &[&error.to_string()]));
        self.update(|shared| {
            if shared.status == Status::Connected {
                shared.status = Status::Connecting;
            }
        });
        let Some(mut session) = self.session.take() else { return };
        // One wake-up is enough to tell a glitch from a control unit that is switched off.
        let attempts = session.wake_attempts();
        session.set_wake_attempts(1);

        let mut last = error;
        for attempt in 1..=3 {
            std::thread::sleep(Duration::from_secs(1));
            if self.stop.load(Ordering::SeqCst) {
                return;
            }
            self.log(lf("Verbinde neu, Versuch %@ von 3 …", &[&attempt.to_string()]));
            match session.connect() {
                Ok(()) => {
                    if let Some(attempts) = attempts {
                        session.set_wake_attempts(attempts);
                    }
                    self.session = Some(session);
                    self.update(|shared| {
                        if shared.status == Status::Connecting {
                            shared.status = Status::Connected;
                        }
                    });
                    return;
                }
                Err(Error::NoSync) => {
                    return self.drop_session(l("Das Steuergerät antwortet nicht mehr. Zündung aus?"));
                }
                Err(Error::Serial(text)) => {
                    return self.drop_session(lf("Der Adapter ist nicht mehr erreichbar (%@). Abgezogen?", &[&text]));
                }
                Err(error) => last = error,
            }
        }
        self.drop_session(last.to_string());
    }

    fn drop_session(&mut self, message: String) {
        self.session = None;
        self.log(l("FEHLER  ") + &message);
        self.update(|shared| shared.status = Status::Failed(message));
    }
}

fn append_log(shared: &Arc<Mutex<Shared>>, ctx: &egui::Context, line: String) {
    let mut shared = shared.lock().unwrap();
    if !shared.logging {
        return;
    }
    shared.log.push(line);
    let extra = shared.log.len().saturating_sub(400);
    shared.log.drain(..extra);
    drop(shared);
    ctx.request_repaint();
}
