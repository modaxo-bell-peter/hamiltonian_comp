//! Runs the built program and checks what it prints.
mod common;

use std::path::Path;
use std::process::{Command, Output};

use common::{assert_valid, DATA};
use tour::loader;

fn run(args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_tour"))
        .args(args)
        .output()
        .unwrap()
}

/// Returns the answer line, after checking the timing line that must follow it.
fn answer(args: &[&str]) -> String {
    let output = run(args);
    assert!(output.status.success(), "{output:?}");
    let text = String::from_utf8(output.stdout).unwrap();
    let lines: Vec<&str> = text.lines().collect();
    assert_eq!(lines.len(), 2, "{text}");
    let time = lines[1]
        .strip_prefix("Median time: ")
        .and_then(|t| t.strip_suffix(" ms"))
        .expect("timing line");
    assert!(time.parse::<f64>().unwrap() >= 0.0);
    assert_eq!(time.split('.').nth(1).map(str::len), Some(2));
    lines[0].to_string()
}

#[test]
fn prints_a_route_for_the_task() {
    let map = loader::load(Path::new(DATA)).unwrap();
    let line = answer(&[]);
    let route: Vec<&str> = line.split("->").collect();
    let all: Vec<&str> = map.keys().map(String::as_str).collect();
    assert_valid(&map, &route, "wdc", &all);
}

#[test]
fn accepts_a_start_and_regions() {
    assert_eq!(
        answer(&["--start", "pa", "--regions", "wdc,md,pa"]),
        "pa->md->wdc"
    );
}

#[test]
fn says_when_there_is_no_route() {
    assert_eq!(
        answer(&["--start", "va", "--regions", "va,pa"]),
        "No route exists"
    );
}

#[test]
fn reads_the_named_file() {
    let path = std::env::temp_dir().join(format!("tour-test-{}.json", std::process::id()));
    std::fs::write(
        &path,
        r#"{"states": {"x": {"name": "X", "borders": ["y"]},
                       "y": {"name": "Y", "borders": ["x"]}}}"#,
    )
    .unwrap();
    let line = answer(&["--file", path.to_str().unwrap(), "--start", "y"]);
    std::fs::remove_file(path).unwrap();
    assert_eq!(line, "y->x");
}

#[test]
fn fails_clearly_on_bad_input() {
    for args in [
        &["--start", "zz"][..],
        &["--start"],
        &["--bogus"],
        &["--file", "/no/such/file"],
    ] {
        let output = run(args);
        assert!(!output.status.success(), "{args:?}");
        assert!(output.stdout.is_empty());
        assert!(String::from_utf8_lossy(&output.stderr).starts_with("error:"));
    }
}
