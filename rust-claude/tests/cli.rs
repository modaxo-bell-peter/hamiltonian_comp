use std::process::Command;

/// Runs the program from a directory other than the project's.
fn route(args: &[&str]) -> (bool, String, String) {
    let out = Command::new(env!("CARGO_BIN_EXE_route"))
        .args(args)
        .current_dir(std::env::temp_dir())
        .output()
        .unwrap();
    let text = |b: Vec<u8>| String::from_utf8(b).unwrap();
    (out.status.success(), text(out.stdout), text(out.stderr))
}

/// The answer line, after checking the timing line that ends the output.
fn answer(args: &[&str]) -> String {
    let (ok, out, err) = route(args);
    assert!(ok, "{err}");
    let lines: Vec<&str> = out.lines().collect();
    assert_eq!(lines.len(), 2, "{out}");
    let ms = lines[1]
        .strip_prefix("Median time: ")
        .and_then(|t| t.strip_suffix(" ms"))
        .expect("timing line");
    assert_eq!(ms.split_once('.').expect("decimals").1.len(), 2);
    assert!(ms.parse::<f64>().unwrap() >= 0.0);
    lines[0].to_string()
}

#[test]
fn default_and_threaded_runs() {
    for args in [
        &[][..],
        &["--threads", "1"],
        &["--threads", "4"],
        &["--threads", "100000"],
    ] {
        let line = answer(args);
        assert!(line.starts_with("wdc->"), "{line}");
        assert_eq!(line.split("->").count(), 49);
    }
}

#[test]
fn other_start_and_regions() {
    assert!(answer(&["--start", "me"]).starts_with("me->nh->"));
    let line = answer(&["--regions", "md,va,wv", "--start", "md"]);
    assert!(line == "md->va->wv" || line == "md->wv->va", "{line}");
    assert_eq!(answer(&["--start", "ny"]), "No route exists");
}

#[test]
fn reads_the_map_it_is_given() {
    let file = std::env::temp_dir().join(format!("route-test-{}.json", std::process::id()));
    std::fs::write(
        &file,
        r#"{"states":{"x":{"name":"X","borders":["y"]},"y":{"name":"Y","borders":["x"]}}}"#,
    )
    .unwrap();
    let line = answer(&["--file", file.to_str().unwrap(), "--start", "y"]);
    std::fs::remove_file(file).unwrap();
    assert_eq!(line, "y->x");
}

#[test]
fn bad_arguments_fail_with_a_message() {
    for args in [
        &["--threads", "0"][..],
        &["--threads", "many"],
        &["--threads"],
        &["--bogus", "1"],
        &["--start", "zz"],
        &["--regions", "md,va"], // the default start is left out
        &["--file", "no-such-file"],
    ] {
        let (ok, out, err) = route(args);
        assert!(
            !ok && out.is_empty() && err.starts_with("error: "),
            "{args:?}: {out}{err}"
        );
    }
}
