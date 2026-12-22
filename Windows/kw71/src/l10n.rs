//! The German text is the key. A text without an entry is shown in German.

use std::sync::atomic::{AtomicU8, Ordering};

#[path = "l10n_table.rs"]
mod table;

/// The languages the texts exist in. German is the language they are written in.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Language {
    De = 0,
    En = 1,
    Ru = 2,
}

const UNSET: u8 = 255;
static LANGUAGE: AtomicU8 = AtomicU8::new(UNSET);

/// Follows the system language; anything but German and Russian gets English.
fn detect() -> Language {
    for locale in sys_locale::get_locales() {
        match locale.to_lowercase().get(..2) {
            Some("de") => return Language::De,
            Some("ru") => return Language::Ru,
            Some("en") => return Language::En,
            _ => {}
        }
    }
    Language::En
}

pub fn language() -> Language {
    match LANGUAGE.load(Ordering::Relaxed) {
        0 => Language::De,
        1 => Language::En,
        2 => Language::Ru,
        _ => {
            let found = detect();
            LANGUAGE.store(found as u8, Ordering::Relaxed);
            found
        }
    }
}

pub fn set_language(language: Language) {
    LANGUAGE.store(language as u8, Ordering::Relaxed);
}

/// Ranges are written with a decimal comma; English wants a point.
pub fn decimals(text: &str) -> String {
    if language() == Language::En { text.replace(',', ".") } else { text.to_string() }
}

/// The text in the current language.
pub fn l(key: &str) -> String {
    let language = language();
    if language != Language::De {
        if let Some(entry) = table::TABLE.iter().find(|entry| entry.0 == key) {
            return if language == Language::En { entry.1 } else { entry.2 }.to_string();
        }
    }
    key.to_string()
}

/// The text in the current language, with each `%@` (or `%.0f`) replaced by the next argument.
pub fn lf(key: &str, arguments: &[&str]) -> String {
    let mut text = l(key);
    for argument in arguments {
        let at = [text.find("%@").map(|i| (i, 2)), text.find("%.0f").map(|i| (i, 4))];
        let Some((start, length)) = at.into_iter().flatten().min() else { break };
        text.replace_range(start..start + length, argument);
    }
    text
}

/// Every entry of the table, for the consistency test.
pub fn table() -> &'static [(&'static str, &'static str, &'static str)] {
    table::TABLE
}
