mod common;

use route::loader;

fn error(json: &str) -> String {
    loader::parse(json).unwrap_err()
}

/// A map document from `(code, borders)` pairs.
fn document(states: &[(&str, &str)]) -> String {
    let states: Vec<String> = states
        .iter()
        .map(|(code, borders)| format!(r#""{code}":{{"name":"N","borders":[{borders}]}}"#))
        .collect();
    format!(r#"{{"states":{{{}}}}}"#, states.join(","))
}

#[test]
fn supplied_file_loads() {
    let map = loader::load(&common::data_file()).unwrap();
    let wdc = map.index_of("wdc").unwrap();
    let mut near: Vec<&str> = map.borders[wdc]
        .iter()
        .map(|&i| map.codes[i].as_str())
        .collect();
    near.sort();
    assert_eq!(near, ["md", "va"]);
}

#[test]
fn missing_file() {
    let e = loader::load("no/such/file.json".as_ref()).unwrap_err();
    assert!(e.contains("cannot read"), "{e}");
}

#[test]
fn malformed_documents() {
    assert!(error("{").contains("invalid JSON"));
    assert!(error("[]").contains("states"));
    assert!(error(r#"{"states":[]}"#).contains("states"));
    assert!(error(r#"{"states":{"a":{"borders":[]}}}"#).contains("name"));
    assert!(error(r#"{"states":{"a":{"name":"A"}}}"#).contains("borders"));
    assert!(error(&document(&[("a", "1")])).contains("not a string"));
    assert!(error(&document(&[("a b", "")])).contains("invalid region code"));
}

#[test]
fn inconsistent_borders() {
    assert!(error(&document(&[("a", r#""z""#)])).contains("unknown region 'z'"));
    assert!(error(&document(&[("a", r#""a""#)])).contains("borders itself"));
    assert!(error(&document(&[("a", r#""b","b""#), ("b", r#""a""#)])).contains("twice"));
    assert!(error(&document(&[("a", r#""b""#), ("b", "")])).contains("not mutual"));
}

#[test]
fn restriction_keeps_only_borders_between_chosen_regions() {
    let map = loader::parse(&document(&[
        ("a", r#""b""#),
        ("b", r#""a","c""#),
        ("c", r#""b""#),
    ]))
    .unwrap();
    let part = map.restrict(&["c", "b"]).unwrap();
    assert_eq!(part.codes, ["c", "b"]);
    assert_eq!(part.borders, [[1], [0]]);
    assert!(map.restrict(&["a", "a"]).unwrap_err().contains("twice"));
    assert!(map.restrict(&["q"]).unwrap_err().contains("unknown"));
}
