//! Which car a control unit belongs to, as far as its identification tells.
//!
//! The control unit only reports part and software numbers, never the model, and
//! the Motronic 1.5 of the C20NE was fitted to several Opels. So this is a table of
//! units that were actually seen; an unknown one gets no name.

use crate::l10n::l;

const KNOWN: &[(&[&str], &str)] = &[
    // Read from a 1993 Omega A with the C20NE. The digits arrive back to front:
    // Bosch 0 261 200 368, software 1 267 357 044, GM 90 351 650 GG.
    (&["8630021620", "4407537621", "05615309GG"], "OPEL OMEGA A 2.0i"),
    // The built-in simulation.
    (&["SIMULIERT M1.5"], "OPEL OMEGA A 2.0i"),
];

pub const UNKNOWN_TITLE: &str = "OPEL MOTRONIC";

fn compact(text: &str) -> String {
    text.chars().filter(|c| !c.is_whitespace()).collect()
}

pub fn name(id_strings: &[String]) -> Option<&'static str> {
    let reported: Vec<String> = id_strings.iter().map(|s| compact(s)).collect();
    KNOWN.iter().find(|(ids, _)| ids.iter().any(|id| reported.contains(&compact(id)))).map(|(_, name)| *name)
}

/// Whether the readings and learned values were checked against this control unit.
///
/// They are read from fixed memory addresses, which were only confirmed for the
/// units in the table above. Another Motronic 1.5 answers the same requests, but
/// its software may keep the values elsewhere.
pub fn is_verified(id_strings: &[String]) -> bool {
    name(id_strings).is_some()
}

/// The title line for a connected control unit: the car when it is known,
/// otherwise a neutral name, because the unit never reports the model.
pub fn title(id_strings: &[String]) -> &'static str {
    name(id_strings).unwrap_or(UNKNOWN_TITLE)
}

/// Shown wherever values of a unit outside the table are displayed.
pub fn unverified_notice() -> String {
    l("Steuergerät nicht geprüft: Kennung und Fehlerspeicher stimmen, Messwerte und Lernwerte können falsch sein.")
}

/// The identification in the form printed on the control unit's label.
///
/// The Motronic 1.5 sends the digits of each number back to front
/// ("8630021620" for Bosch 0 261 200 368). Anything that fits no known pattern is passed on as it came.
pub fn identification(id_strings: &[String]) -> Vec<String> {
    id_strings
        .iter()
        .map(|raw| {
            let text = compact(raw);
            let digit_count = text.chars().take_while(|c| c.is_ascii_digit()).count();
            let all_digits_len = text.chars().take_while(|c| c.is_numeric()).count();
            if digit_count != all_digits_len {
                return raw.clone();
            }
            let digits: String = text.chars().take(digit_count).collect::<Vec<_>>().into_iter().rev().collect();
            let suffix: String = text.chars().skip(digit_count).collect();
            let grouped = |sizes: &[usize]| {
                let mut rest = digits.as_str();
                let mut parts = Vec::new();
                for &size in sizes {
                    let cut = size.min(rest.len());
                    parts.push(&rest[..cut]);
                    rest = &rest[cut..];
                }
                parts.join(" ")
            };
            if digits.len() == 10 && digits.starts_with("0261") && suffix.is_empty() {
                return format!("Bosch {}", grouped(&[1, 3, 3, 3]));
            }
            if digits.len() == 10 && digits.starts_with("1267") && suffix.is_empty() {
                return l("Software ") + &grouped(&[1, 3, 3, 3]);
            }
            if digits.len() == 8 && digits.starts_with("90") && suffix.chars().all(|c| c.is_alphabetic()) {
                let tail = if suffix.is_empty() { String::new() } else { format!(" {suffix}") };
                return format!("GM {}{}", grouped(&[2, 3, 3]), tail);
            }
            raw.clone()
        })
        .collect()
}
