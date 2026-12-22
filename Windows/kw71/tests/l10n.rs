// Runs as its own process, so switching the language cannot disturb the other tests.
use kw71::l10n::{decimals, l, lf, set_language, table, Language};
use kw71::motronic15::decode_faults;

fn placeholders(text: &str) -> Vec<&str> {
    let mut found = Vec::new();
    let mut rest = text;
    while let Some(start) = rest.find('%') {
        let tail = &rest[start..];
        let length = if tail.starts_with("%@") { 2 } else if tail.starts_with("%.0f") { 4 } else { 1 };
        if length > 1 {
            found.push(&tail[..length]);
        }
        rest = &tail[length..];
    }
    found
}

#[test]
fn translations_keep_placeholders_and_follow_the_language() {
    assert!(table().len() > 150);
    for (german, english, russian) in table() {
        assert_eq!(placeholders(english), placeholders(german), "English: {german}");
        assert_eq!(placeholders(russian), placeholders(german), "Russian: {german}");
        assert!(!english.is_empty() && !russian.is_empty(), "{german}");
    }

    let record = [13, 0x40, 0, 0, 0];
    set_language(Language::En);
    assert_eq!(decode_faults(&record)[0].title, "Oxygen sensor");
    assert_eq!(decode_faults(&record)[0].status, ["present now"]);
    assert_eq!(lf("Verbinde neu, Versuch %@ von 3 …", &["2"]), "Reconnecting, attempt 2 of 3 …");
    assert_eq!(lf("Sonde ≈ %.0f mV", &["600"]), "sensor ≈ 600 mV");
    assert_eq!(decimals("2,0–2,8"), "2.0–2.8");
    set_language(Language::Ru);
    assert_eq!(decode_faults(&record)[0].title, "Лямбда-зонд");
    assert_eq!(decimals("2,0–2,8"), "2,0–2,8");
    set_language(Language::De);
    assert_eq!(decode_faults(&record)[0].title, "Lambdasonde");
    assert_eq!(l("Ein Text ohne Eintrag"), "Ein Text ohne Eintrag");
}
