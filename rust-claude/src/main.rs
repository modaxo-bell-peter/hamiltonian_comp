use std::hint::black_box;
use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Instant;

use route::{loader, solver};

const USAGE: &str =
    "usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--file PATH]";
const RUNS: usize = 10;

struct Options {
    threads: usize,
    start: String,
    regions: Option<Vec<String>>,
    file: PathBuf,
}

fn options(mut args: impl Iterator<Item = String>) -> Result<Options, String> {
    let mut options = Options {
        threads: 1,
        start: "wdc".to_string(),
        regions: None,
        file: PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/states.json")),
    };
    while let Some(flag) = args.next() {
        if !["--threads", "--start", "--regions", "--file"].contains(&flag.as_str()) {
            return Err(format!("unknown argument '{flag}'\n{USAGE}"));
        }
        let value = args
            .next()
            .ok_or_else(|| format!("{flag} needs a value\n{USAGE}"))?;
        match flag.as_str() {
            "--threads" => {
                options.threads =
                    value.parse().ok().filter(|&n| n > 0).ok_or_else(|| {
                        format!("--threads needs a positive integer, not '{value}'")
                    })?;
            }
            "--start" => options.start = value,
            "--regions" => {
                options.regions = Some(value.split(',').map(|c| c.trim().to_string()).collect());
            }
            _ => options.file = PathBuf::from(value),
        }
    }
    Ok(options)
}

fn run() -> Result<(), String> {
    let options = options(std::env::args().skip(1))?;
    let mut map = loader::load(&options.file)?;
    if let Some(regions) = &options.regions {
        map = map.restrict(regions)?;
    }
    let start = map
        .index_of(&options.start)
        .ok_or_else(|| format!("start region '{}' is not among the regions", options.start))?;
    // Never start more threads than there are cores to run them.
    let cores = std::thread::available_parallelism().map_or(1, |n| n.get());
    let threads = options.threads.min(cores);

    let mut times = [0.0; RUNS];
    let mut route = None;
    for time in &mut times {
        let began = Instant::now();
        let result = solver::solve(black_box(&map.borders), black_box(start), threads);
        route = black_box(result?);
        *time = began.elapsed().as_secs_f64() * 1000.0;
    }
    times.sort_by(f64::total_cmp);
    let median = (times[RUNS / 2 - 1] + times[RUNS / 2]) / 2.0;

    match route {
        Some(path) => {
            let codes: Vec<&str> = path.iter().map(|&v| map.codes[v].as_str()).collect();
            println!("{}", codes.join("->"));
        }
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
