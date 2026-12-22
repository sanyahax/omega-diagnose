//! Omega Diagnose for Windows: the window. The same program also runs on macOS and Linux.
#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]

mod model;

use eframe::egui::{self, Color32, CornerRadius, FontFamily, FontId, Frame, Margin, RichText, Stroke};
use kw71::motronic15::Reading;
use kw71::serial::PortInfo;
use kw71::{l, lf, vehicle, Config};
use model::{Adapter, Model, Status, Target};

const ORANGE: Color32 = Color32::from_rgb(255, 149, 0);
const GREEN: Color32 = Color32::from_rgb(48, 209, 88);
const RED: Color32 = Color32::from_rgb(255, 69, 58);
const CARD: Color32 = Color32::from_rgb(18, 18, 18);
const CARD_EDGE: Color32 = Color32::from_rgb(38, 38, 38);
const DIM: Color32 = Color32::from_rgb(150, 150, 150);
const FAINT: Color32 = Color32::from_rgb(95, 95, 95);

/// Title and big numbers: the user's own font when one lies in the `fonts` folder.
fn omega(size: f32) -> FontId {
    FontId::new(size, FontFamily::Name("omega".into()))
}

fn main() -> eframe::Result {
    if std::env::args().any(|a| a == "--lang-en") {
        kw71::l10n::set_language(kw71::Language::En);
    } else if std::env::args().any(|a| a == "--lang-ru") {
        kw71::l10n::set_language(kw71::Language::Ru);
    } else if std::env::args().any(|a| a == "--lang-de") {
        kw71::l10n::set_language(kw71::Language::De);
    }
    let mut viewport = egui::ViewportBuilder::default()
        .with_title("Omega Diagnose")
        .with_inner_size([1040.0, 760.0])
        .with_min_inner_size([760.0, 520.0]);
    if let Ok(icon) = eframe::icon_data::from_png_bytes(include_bytes!("../assets/icon.png")) {
        viewport = viewport.with_icon(icon);
    }
    let options = eframe::NativeOptions { viewport, ..Default::default() };
    eframe::run_native("Omega Diagnose", options, Box::new(|cc| Ok(Box::new(App::new(cc)))))
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Page {
    Readings,
    Learned,
    Faults,
    Log,
}

impl Page {
    const ALL: [Page; 4] = [Page::Readings, Page::Learned, Page::Faults, Page::Log];

    fn name(self) -> &'static str {
        match self {
            Page::Readings => "Messwerte",
            Page::Learned => "Lernwerte",
            Page::Faults => "Fehlerspeicher",
            Page::Log => "Protokoll",
        }
    }
}

struct App {
    model: Model,
    page: Page,
    ports: Vec<PortInfo>,
    /// `None` is the simulation.
    selection: Option<String>,
    show_settings: bool,
    confirm_clear: bool,
    address: String,
    baud: String,
    adapter: Adapter,
    byte_handshake: bool,
    kw2_ack: bool,
    cable_echo: bool,
    /// Set by `--screenshot <file>`: saves a picture of the window after a moment and quits.
    screenshot: Option<(std::path::PathBuf, std::time::Instant, bool)>,
}

impl App {
    fn new(cc: &eframe::CreationContext<'_>) -> Self {
        setup_style(&cc.egui_ctx);
        let app = App {
            model: Model::new(cc.egui_ctx.clone()),
            page: Page::Readings,
            ports: kw71::serial::available_ports(),
            selection: None,
            show_settings: false,
            confirm_clear: false,
            address: format!("{:02X}", kw71::motronic15::ADDRESS),
            baud: kw71::motronic15::BAUD.to_string(),
            adapter: Adapter::Automatic,
            byte_handshake: true,
            kw2_ack: false,
            cable_echo: true,
            screenshot: None,
        };
        let mut app = app;
        let arguments: Vec<String> = std::env::args().collect();
        if let Some(at) = arguments.iter().position(|a| a == "--screenshot") {
            if let Some(file) = arguments.get(at + 1) {
                app.screenshot = Some((file.into(), std::time::Instant::now(), false));
            }
        }
        if let Some(at) = arguments.iter().position(|a| a == "--page") {
            app.page = match arguments.get(at + 1).map(String::as_str) {
                Some("faults") => Page::Faults,
                Some("learned") => Page::Learned,
                Some("log") => Page::Log,
                _ => Page::Readings,
            };
        }
        if std::env::args().any(|a| a == "--demo") {
            app.connect();
        }
        app
    }

    fn connect(&self) {
        let address = u8::from_str_radix(self.address.trim(), 16).ok().filter(|a| *a < 0x80);
        let Some(address) = address else {
            return self.model.fail(l("Die Adresse muss eine Hex-Zahl zwischen 00 und 7F sein."));
        };
        let Some(baud) = self.baud.trim().parse::<u32>().ok().filter(|b| *b > 0) else {
            return self.model.fail(l("Die Baudrate muss eine positive Zahl sein."));
        };
        let config =
            Config { address, baud, byte_handshake: self.byte_handshake, kw2_ack: self.kw2_ack, ..Config::default() };
        let looks_like_opcom =
            self.ports.iter().any(|p| Some(&p.name) == self.selection.as_ref() && p.looks_like_opcom);
        let opcom = self.adapter == Adapter::Opcom || (self.adapter == Adapter::Automatic && looks_like_opcom);
        self.model.connect(Target { port: self.selection.clone(), opcom, cable_echo: self.cable_echo, config });
    }

    fn refresh_ports(&mut self) {
        self.ports = kw71::serial::available_ports();
        if let Some(selected) = &self.selection {
            if !self.ports.iter().any(|p| &p.name == selected) {
                self.selection = self.ports.first().map(|p| p.name.clone());
            }
        }
    }
}

fn setup_style(ctx: &egui::Context) {
    let mut fonts = egui::FontDefinitions::default();
    let mut omega_family = fonts.families.get(&FontFamily::Proportional).cloned().unwrap_or_default();
    if let Some(bytes) = user_font() {
        fonts.font_data.insert("omega".into(), std::sync::Arc::new(egui::FontData::from_owned(bytes)));
        omega_family.insert(0, "omega".into());
    }
    fonts.families.insert(FontFamily::Name("omega".into()), omega_family);
    ctx.set_fonts(fonts);

    let mut visuals = egui::Visuals::dark();
    visuals.panel_fill = Color32::BLACK;
    visuals.window_fill = Color32::from_rgb(22, 22, 22);
    visuals.extreme_bg_color = Color32::from_rgb(12, 12, 12);
    visuals.override_text_color = Some(Color32::from_rgb(235, 235, 235));
    visuals.selection.bg_fill = Color32::from_rgb(52, 52, 52);
    visuals.selection.stroke = Stroke::new(1.0, Color32::WHITE);
    visuals.widgets.inactive.corner_radius = CornerRadius::same(8);
    visuals.widgets.hovered.corner_radius = CornerRadius::same(8);
    visuals.widgets.active.corner_radius = CornerRadius::same(8);
    ctx.set_theme(egui::Theme::Dark);
    ctx.set_visuals_of(egui::Theme::Dark, visuals);
    ctx.all_styles_mut(|style| {
        style.spacing.item_spacing = egui::vec2(10.0, 8.0);
        style.spacing.button_padding = egui::vec2(12.0, 6.0);
        for (text_style, size) in [
            (egui::TextStyle::Body, 15.0),
            (egui::TextStyle::Button, 15.0),
            (egui::TextStyle::Small, 12.0),
            (egui::TextStyle::Monospace, 13.0),
            (egui::TextStyle::Heading, 20.0),
        ] {
            if let Some(font) = style.text_styles.get_mut(&text_style) {
                font.size = size;
            }
        }
    });
}

/// The first .otf/.ttf in a `fonts` folder beside the program. Eurostile Bold Extended is
/// intended; it is not shipped for licensing reasons.
fn user_font() -> Option<Vec<u8>> {
    let folder = std::env::current_exe().ok()?.parent()?.join("fonts");
    let mut files: Vec<_> = std::fs::read_dir(folder)
        .ok()?
        .filter_map(|entry| entry.ok().map(|e| e.path()))
        .filter(|path| {
            path.extension()
                .and_then(|e| e.to_str())
                .is_some_and(|e| e.eq_ignore_ascii_case("otf") || e.eq_ignore_ascii_case("ttf"))
        })
        .collect();
    files.sort();
    std::fs::read(files.first()?).ok()
}

/// A filled circle; the bundled fonts have no glyph for it.
fn dot(ui: &mut egui::Ui, color: Color32, radius: f32) {
    let (rect, _) = ui.allocate_exact_size(egui::vec2(radius * 2.0 + 2.0, radius * 2.0 + 6.0), egui::Sense::hover());
    ui.painter().circle_filled(rect.center(), radius, color);
}

fn card(alert: bool) -> Frame {
    Frame::new()
        .fill(CARD)
        .corner_radius(CornerRadius::same(12))
        .stroke(Stroke::new(1.0, if alert { ORANGE } else { CARD_EDGE }))
        .inner_margin(Margin::same(14))
}

impl eframe::App for App {
    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        let status = self.model.status();
        let busy = matches!(status, Status::Connecting | Status::Connected);

        egui::Panel::left("sidebar")
            .resizable(false)
            .show_separator_line(false)
            .exact_size(270.0)
            .frame(Frame::new().fill(Color32::BLACK).inner_margin(Margin::same(16)))
            .show(ui, |ui| self.sidebar(ui, &status, busy));

        egui::CentralPanel::default()
            .frame(Frame::new().fill(Color32::BLACK).inner_margin(Margin::same(18)))
            .show(ui, |ui| {
                ui.horizontal(|ui| {
                    ui.label(RichText::new(l(self.page.name())).size(20.0).strong());
                    ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                        if busy {
                            if ui.button(l("Trennen")).clicked() {
                                self.model.disconnect();
                            }
                        } else if ui.button(RichText::new(l("Verbinden")).strong()).clicked() {
                            self.connect();
                        }
                    });
                });
                ui.add_space(8.0);
                match self.page {
                    Page::Readings => self.readings(ui, &status),
                    Page::Learned => self.learned(ui, &status),
                    Page::Faults => self.faults(ui, &status),
                    Page::Log => self.log(ui),
                }
            });

        self.settings_window(ui.ctx());
        self.confirm_window(ui.ctx());
        self.self_check(ui.ctx());
    }
}

impl App {
    /// For `--screenshot`: reads the pages once, then saves what the window shows and closes it.
    fn self_check(&mut self, ctx: &egui::Context) {
        let Some((file, started, asked)) = self.screenshot.as_mut() else { return };
        ctx.request_repaint_after(std::time::Duration::from_millis(100));
        let age = started.elapsed().as_secs_f32();
        if age > 1.5 && !*asked {
            *asked = true;
            self.model.read_faults();
            self.model.read_learned();
        }
        if age > 3.0 {
            // Once only: the picture arrives in the callback, which also closes the window.
            let (file, closer) = (file.clone(), ctx.clone());
            self.screenshot = None;
            ctx.send_viewport_cmd(egui::ViewportCommand::Screenshot(egui::ScreenshotCallback::new(move |image| {
                let [width, height] = image.resolution();
                let _ = image::save_buffer(&file, image.as_raw(), width as u32, height as u32, image::ColorType::Rgba8);
                closer.send_viewport_cmd(egui::ViewportCommand::Close);
            })));
        }
    }

    fn sidebar(&mut self, ui: &mut egui::Ui, status: &Status, busy: bool) {
        let title = {
            let shared = self.model.shared.lock().unwrap();
            if *status == Status::Connected { vehicle::title(&shared.id_strings) } else { "OPEL OMEGA" }
        };
        ui.horizontal(|ui| {
            ui.label(RichText::new("Ω").size(26.0).strong());
            ui.label(RichText::new(title).font(omega(18.0)).strong());
        });
        ui.add_space(14.0);
        for page in Page::ALL {
            let selected = self.page == page;
            let text = RichText::new(l(page.name())).size(16.0);
            let button = egui::Button::new(text)
                .selected(selected)
                .fill(if selected { Color32::from_rgb(44, 44, 46) } else { Color32::TRANSPARENT })
                .min_size(egui::vec2(ui.available_width(), 38.0))
                .corner_radius(CornerRadius::same(10));
            if ui.add(button).clicked() {
                self.page = page;
            }
        }

        egui::Panel::bottom("sidebar_bottom").resizable(false).show_separator_line(false).frame(Frame::new()).show(ui, |ui| {
            ui.label(RichText::new(l("Anschluss")).small().color(DIM));
            ui.add_enabled_ui(!busy, |ui| {
                let current = match &self.selection {
                    None => l("Simulation (ohne Auto)"),
                    Some(name) => {
                        self.ports.iter().find(|p| &p.name == name).map(|p| p.label.clone()).unwrap_or(name.clone())
                    }
                };
                egui::ComboBox::from_id_salt("port").width(ui.available_width()).selected_text(current).show_ui(
                    ui,
                    |ui| {
                        ui.selectable_value(&mut self.selection, None, l("Simulation (ohne Auto)"));
                        for port in &self.ports {
                            ui.selectable_value(&mut self.selection, Some(port.name.clone()), port.label.clone());
                        }
                    },
                );
                if ui.add(egui::Button::new(l("Anschlüsse neu suchen")).min_size(egui::vec2(ui.available_width(), 0.0))).clicked() {
                    self.refresh_ports();
                }
            });
            if ui.add(egui::Button::new(l("Einstellungen …")).min_size(egui::vec2(ui.available_width(), 0.0))).clicked() {
                self.show_settings = true;
            }
            ui.add_space(4.0);
            self.status_card(ui, status);
        });
    }

    fn status_card(&self, ui: &mut egui::Ui, status: &Status) {
        let shared = self.model.shared.lock().unwrap();
        let (color, title) = match status {
            Status::Disconnected => (FAINT, l("Nicht verbunden")),
            Status::Connecting => (ORANGE, l("Steuergerät wird geweckt …")),
            Status::Connected => (GREEN, l("Verbunden")),
            Status::Failed(_) => (RED, l("Keine Verbindung")),
        };
        let mut detail = Vec::new();
        match status {
            Status::Failed(message) => detail.push(message.clone()),
            Status::Connected => {
                detail.push(if shared.simulated { l("Simulation, erfundene Werte") } else { l("Am Auto") });
                let id = vehicle::identification(&shared.id_strings).join(" · ");
                if !id.is_empty() {
                    detail.push(id);
                }
                if !vehicle::is_verified(&shared.id_strings) {
                    detail.push(vehicle::unverified_notice());
                }
            }
            Status::Disconnected => detail.push(l("Am besten bei stehendem Motor verbinden.")),
            _ => {}
        }
        card(false).show(ui, |ui| {
            ui.set_width(ui.available_width());
            ui.horizontal(|ui| {
                dot(ui, color, 5.0);
                ui.label(RichText::new(title).strong());
            });
            for line in detail {
                ui.label(RichText::new(line).small().color(DIM));
            }
        });
    }

    fn placeholder(ui: &mut egui::Ui, text: String) {
        ui.add_space(ui.available_height() * 0.35);
        ui.vertical_centered(|ui| ui.label(RichText::new(text).size(18.0).color(DIM)));
    }

    fn readings(&mut self, ui: &mut egui::Ui, status: &Status) {
        let readings = self.model.shared.lock().unwrap().readings.clone();
        if readings.is_empty() {
            let text = if *status == Status::Connected {
                l("Warte auf Messwerte …")
            } else {
                l("Verbinde dich, um Messwerte zu sehen.")
            };
            return Self::placeholder(ui, text);
        }
        egui::ScrollArea::vertical().auto_shrink(false).show(ui, |ui| {
            let gap = 12.0;
            let columns = ((ui.available_width() + gap) / (240.0 + gap)).floor().max(1.0) as usize;
            let width = (ui.available_width() - gap * (columns as f32 - 1.0)) / columns as f32;
            ui.spacing_mut().item_spacing = egui::vec2(gap, gap);
            for row in readings.chunks(columns) {
                ui.horizontal(|ui| {
                    for reading in row {
                        reading_card(ui, reading, width);
                    }
                });
            }
            ui.add_space(4.0);
            ui.label(RichText::new(l("Sollwerte aus der Opel-Prüfanleitung für den C20NE. Bewertet wird erst, wenn die Bedingung dahinter erfüllt ist. Die kleine Zeile zeigt die Rohbytes.")).small().color(DIM));
        });
    }

    fn learned(&mut self, ui: &mut egui::Ui, status: &Status) {
        let (blocks, message) = {
            let shared = self.model.shared.lock().unwrap();
            (shared.learned.clone(), shared.learned_message.clone())
        };
        let connected = *status == Status::Connected;
        ui.horizontal(|ui| {
            if ui.add_enabled(connected, egui::Button::new(l("Lernwerte lesen"))).clicked() {
                self.model.read_learned();
            }
            if let Some(message) = message {
                ui.label(RichText::new(message).color(ORANGE));
            }
        });
        let Some(blocks) = blocks else {
            let text =
                if connected { l("Noch nicht gelesen.") } else { l("Verbinde dich, um die Lernwerte zu lesen.") };
            return Self::placeholder(ui, text);
        };
        egui::ScrollArea::vertical().auto_shrink(false).show(ui, |ui| {
            for block in blocks {
                card(false).show(ui, |ui| {
                    ui.set_width(ui.available_width());
                    ui.label(RichText::new(lf("Speicher ab %@", &[&format!("{:04X}", block.address)])).strong());
                    ui.horizontal_wrapped(|ui| {
                        for (offset, byte) in block.bytes.iter().enumerate() {
                            ui.vertical(|ui| {
                                ui.set_width(46.0);
                                ui.label(RichText::new(byte.to_string()).font(omega(16.0)));
                                let address = block.address as usize + offset;
                                ui.label(RichText::new(format!("{address:04X}")).monospace().size(10.0).color(FAINT));
                            });
                        }
                    });
                });
            }
        });
    }

    fn faults(&mut self, ui: &mut egui::Ui, status: &Status) {
        let (faults, message) = {
            let shared = self.model.shared.lock().unwrap();
            (shared.faults.clone(), shared.fault_message.clone())
        };
        let connected = *status == Status::Connected;
        ui.horizontal(|ui| {
            if ui.add_enabled(connected, egui::Button::new(l("Fehlerspeicher lesen"))).clicked() {
                self.model.read_faults();
            }
            let clear = egui::Button::new(RichText::new(l("Fehlerspeicher löschen …")).color(RED));
            if ui.add_enabled(connected, clear).clicked() {
                self.confirm_clear = true;
            }
            if let Some(message) = message {
                ui.label(RichText::new(message).color(ORANGE));
            }
        });
        let Some(faults) = faults else {
            let text = if connected {
                l("Noch nicht gelesen.")
            } else {
                l("Verbinde dich, um den Fehlerspeicher zu lesen.")
            };
            return Self::placeholder(ui, text);
        };
        if faults.is_empty() {
            return Self::placeholder(ui, l("Fehlerspeicher leer."));
        }
        egui::ScrollArea::vertical().auto_shrink(false).show(ui, |ui| {
            for fault in faults {
                card(false).show(ui, |ui| {
                    ui.set_width(ui.available_width());
                    ui.horizontal(|ui| {
                        ui.add_sized([56.0, 30.0], egui::Label::new(RichText::new(fault.code.to_string()).font(omega(24.0)).color(ORANGE)));
                        ui.vertical(|ui| {
                            ui.label(RichText::new(&fault.title).size(16.0).strong());
                            ui.label(&fault.detail);
                            ui.label(RichText::new(fault.status.join(" · ")).color(DIM));
                            ui.label(RichText::new(lf("Eintrag roh: %@", &[&fault.raw])).monospace().size(11.0).color(FAINT));
                        });
                    });
                });
            }
            ui.label(RichText::new(l("Die Zuordnung der Codes ist noch nicht am Auto geprüft.")).small().color(DIM));
        });
    }

    fn log(&mut self, ui: &mut egui::Ui) {
        let lines = {
            let mut shared = self.model.shared.lock().unwrap();
            let mut clear = false;
            ui.horizontal(|ui| {
                ui.checkbox(&mut shared.logging, l("Mitschreiben"));
                if ui.button(l("Kopieren")).clicked() {
                    ui.ctx().copy_text(shared.log.join("\n"));
                }
                clear = ui.button(l("Leeren")).clicked();
            });
            if clear {
                shared.log.clear();
            }
            shared.log.clone()
        };
        card(false).show(ui, |ui| {
            ui.set_width(ui.available_width());
            ui.set_min_height(ui.available_height());
            egui::ScrollArea::vertical().auto_shrink(false).stick_to_bottom(true).show(ui, |ui| {
                for line in &lines {
                    ui.label(RichText::new(line).monospace().size(12.0));
                }
            });
        });
    }

    fn settings_window(&mut self, ctx: &egui::Context) {
        if !self.show_settings {
            return;
        }
        let mut open = true;
        let mut done = false;
        egui::Window::new(l("Verbindung"))
            .open(&mut open)
            .collapsible(false)
            .resizable(false)
            .anchor(egui::Align2::CENTER_CENTER, [0.0, 0.0])
            .show(ctx, |ui| {
                ui.set_width(440.0);
                egui::Grid::new("settings").num_columns(2).spacing([12.0, 8.0]).show(ui, |ui| {
                    ui.label(l("Adapter"));
                    egui::ComboBox::from_id_salt("adapter").selected_text(l(self.adapter.name())).show_ui(ui, |ui| {
                        for adapter in Adapter::ALL {
                            ui.selectable_value(&mut self.adapter, adapter, l(adapter.name()));
                        }
                    });
                    ui.end_row();
                    ui.label(l("Adresse (hex)"));
                    ui.add(egui::TextEdit::singleline(&mut self.address).desired_width(80.0));
                    ui.end_row();
                    ui.label(l("Baudrate"));
                    ui.add(egui::TextEdit::singleline(&mut self.baud).desired_width(80.0));
                    ui.end_row();
                });
                ui.checkbox(&mut self.byte_handshake, l("Jedes Byte mit Komplement bestätigen"));
                ui.checkbox(&mut self.kw2_ack, l("Schlüsselbyte 2 beantworten"));
                ui.checkbox(&mut self.cable_echo, l("Kabel liest eigene Sendebytes zurück"));
                ui.label(RichText::new(l("Voreinstellung für Motronic 1.5: Adresse 10, 9600 Baud, Bestätigung je Byte an. „Automatisch“ erkennt einen OP-COM-Adapter am Namen des Anschlusses. Bei OP-COM gilt nur die Adresse; Anwahl und Bestätigungen übernimmt der Adapter selbst.")).small().color(DIM));
                ui.add_space(6.0);
                ui.with_layout(egui::Layout::right_to_left(egui::Align::Min), |ui| {
                    done = ui.button(l("Fertig")).clicked();
                });
            });
        if !open || done {
            self.show_settings = false;
        }
    }

    fn confirm_window(&mut self, ctx: &egui::Context) {
        if !self.confirm_clear {
            return;
        }
        egui::Window::new(l("Fehlerspeicher im Steuergerät löschen?"))
            .collapsible(false)
            .resizable(false)
            .anchor(egui::Align2::CENTER_CENTER, [0.0, 0.0])
            .show(ctx, |ui| {
                ui.set_width(420.0);
                ui.label(l("Die gespeicherten Fehler sind danach weg und lassen sich nicht wiederherstellen."));
                ui.add_space(6.0);
                ui.horizontal(|ui| {
                    if ui.button(RichText::new(l("Löschen")).color(RED)).clicked() {
                        self.model.clear_faults();
                        self.confirm_clear = false;
                    }
                    if ui.button(l("Abbrechen")).clicked() {
                        self.confirm_clear = false;
                    }
                });
            });
    }
}

fn reading_card(ui: &mut egui::Ui, reading: &Reading, width: f32) {
    let alert = reading.in_target == Some(false);
    card(alert).show(ui, |ui| {
        ui.vertical(|ui| {
        ui.set_width(width - 30.0);
        ui.set_min_height(104.0);
        ui.spacing_mut().item_spacing = egui::vec2(6.0, 3.0);
        ui.label(RichText::new(reading.name.to_uppercase()).size(12.0).color(DIM));
        ui.horizontal(|ui| {
            let color = if alert { ORANGE } else { Color32::WHITE };
            ui.label(RichText::new(&reading.value).font(omega(32.0)).color(color));
            ui.with_layout(egui::Layout::left_to_right(egui::Align::BOTTOM), |ui| {
                ui.label(RichText::new(&reading.unit).size(17.0).color(DIM));
            });
        });
        ui.horizontal(|ui| {
            if reading.in_target == Some(true) {
                dot(ui, GREEN, 4.0);
            }
            ui.label(RichText::new(reading.target.as_deref().unwrap_or(" ")).size(12.0).color(DIM));
        });
        ui.label(RichText::new(&reading.raw).monospace().size(11.0).color(FAINT));
        });
    });
}
