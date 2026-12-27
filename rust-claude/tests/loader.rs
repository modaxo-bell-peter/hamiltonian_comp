mod common;

use std::path::Path;

use common::DATA;
use tour::loader::{load, parse, LoadError};

fn rejected(text: &str, reason: &str) {
    match parse(text) {
        Err(e) => assert!(e.to_string().contains(reason), "unexpected message: {e}"),
        Ok(map) => panic!("accepted {map:?}"),
    }
}

#[test]
fn loads_the_supplied_data() {
    let map = load(Path::new(DATA)).unwrap();
    assert_eq!(map.len(), 49);
    assert_eq!(map["wdc"].name, "District of Columbia");
    assert!(map["wdc"].borders.iter().eq(["md", "va"].iter()));
}

#[test]
fn missing_file() {
    assert!(matches!(
        load(Path::new("/no/such/file")),
        Err(LoadError::Io(_))
    ));
}

#[test]
fn invalid_input() {
    rejected("{", "malformed JSON");
    rejected("[]", "states");
    rejected(r#"{"states": []}"#, "states");
    rejected(
        r#"{"states": {"": {"name": "A", "borders": []}}}"#,
        "empty region code",
    );
    rejected(r#"{"states": {"a": {"borders": []}}}"#, "name");
    rejected(r#"{"states": {"a": {"name": "A"}}}"#, "borders");
    rejected(
        r#"{"states": {"a": {"name": "A", "borders": [1]}}}"#,
        "non-string",
    );
    rejected(
        r#"{"states": {"a": {"name": "A", "borders": ["a"]}}}"#,
        "itself",
    );
    rejected(
        r#"{"states": {"a": {"name": "A", "borders": ["b"]}}}"#,
        "unknown",
    );
    rejected(
        r#"{"states": {"a": {"name": "A", "borders": ["b"]},
                       "b": {"name": "B", "borders": []}}}"#,
        "not mutual",
    );
    rejected(
        r#"{"states": {"a": {"name": "A", "borders": ["b", "b"]},
                       "b": {"name": "B", "borders": ["a"]}}}"#,
        "twice",
    );
}
