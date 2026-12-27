use std::hint::black_box;
use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Instant;

use tour::{finder, loader};

const RUNS: usize = 10;
const USAGE: &str = "usage: run.sh [--start CODE] [--regions CODE,CODE,...] [--file PATH]
  --start    region to start from (default: wdc)
  --regions  regions to visit (default: every region in the file)
  --file     map to read (default: the states.json beside the program's source)";

struct Options {
    start: String,
    regions: Option<Vec<String>>,
    file: PathBuf,
}

/// Returns `None` if help was requested.
fn parse_args(mut args: impl Iterator<Item = String>) -> Result<Option<Options>, String> {
    let mut options = Options {
        start: "wdc".to_string(),
        regions: None,
        file: PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/states.json")),
    };
    while let Some(flag) = args.next() {
        if flag == "--help" || flag == "-h" {
            return Ok(None);
        }
        if !["--start", "--regions", "--file"].contains(&flag.as_str()) {
            return Err(format!("unknown argument '{flag}'\n{USAGE}"));
        }
        let value = args
            .next()
            .ok_or_else(|| format!("{flag} needs a value\n{USAGE}"))?;
        match flag.as_str() {
            "--start" => options.start = value,
            "--file" => options.file = value.into(),
            _ => {
                let codes = value.split(',').map(str::trim).filter(|c| !c.is_empty());
                options.regions = Some(codes.map(String::from).collect());
            }
        }
    }
    Ok(Some(options))
}

fn run() -> Result<(), String> {
    let Some(options) = parse_args(std::env::args().skip(1))? else {
        println!("{USAGE}");
        return Ok(());
    };
    let map =
        loader::load(&options.file).map_err(|e| format!("{}: {e}", options.file.display()))?;
    let find = || {
        finder::find_route(
            black_box(&map),
            black_box(&options.start),
            options.regions.as_deref(),
        )
        .map_err(|e| e.to_string())
    };

    let mut times = [0.0f64; RUNS];
    let mut route = None;
    for time in &mut times {
        let began = Instant::now();
        let found = black_box(find()?);
        *time = began.elapsed().as_secs_f64() * 1000.0;
        route = found;
    }
    times.sort_by(f64::total_cmp);
    let median = (times[RUNS / 2 - 1] + times[RUNS / 2]) / 2.0;

    match route {
        Some(route) => println!("{}", route.join("->")),
        None => println!("No route exists"),
    }
    println!("Median time: {median:.2} ms");
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("error: {message}");
            ExitCode::FAILURE
        }
    }
}
