mod common;

use std::time::{Duration, Instant};

use common::{assert_route, data_file, graph};
use route::{loader, solver};

/// Solves on one thread and on several, with and without the sequential probe,
/// checks every route and that all agree on whether one exists.
fn solve_every_way(borders: &[Vec<usize>], start: usize) -> bool {
    let ways = [
        (1, solver::PROBE_NODES),
        (4, solver::PROBE_NODES),
        (4, 0),
        (4, 3),
    ];
    let answers = ways.map(|(threads, probe)| {
        let route = solver::solve_with_probe(borders, start, threads, probe).unwrap();
        if let Some(path) = &route {
            assert_route(borders, start, path);
        }
        route.is_some()
    });
    assert!(
        answers.iter().all(|&a| a == answers[0]),
        "disagreement: {answers:?}"
    );
    answers[0]
}

#[test]
fn supplied_map_from_the_district_of_columbia() {
    let map = loader::load(&data_file()).unwrap();
    assert_eq!(map.codes.len(), 49);
    assert!(solve_every_way(&map.borders, map.index_of("wdc").unwrap()));
}

#[test]
fn supplied_map_from_every_start_is_quick() {
    let map = loader::load(&data_file()).unwrap();
    for start in 0..map.codes.len() {
        let began = Instant::now();
        let found = solve_every_way(&map.borders, start);
        assert!(
            began.elapsed() < Duration::from_secs(5),
            "{}",
            map.codes[start]
        );
        // New England can only be a dead end reached from New York.
        let impossible = ["ct", "ga", "ma", "nh", "ny", "ri", "vt"];
        assert_eq!(
            found,
            !impossible.contains(&map.codes[start].as_str()),
            "{}",
            map.codes[start]
        );
    }
}

#[test]
fn subsets_of_the_supplied_map() {
    let map = loader::load(&data_file()).unwrap();
    let solve = |codes: &[&str], start: &str| {
        let part = map.restrict(codes).unwrap();
        solve_every_way(&part.borders, part.index_of(start).unwrap())
    };
    let west = ["wa", "or", "ca", "nv", "id", "ut", "az"];
    assert!(solve(&west, "wa"));
    assert!(solve(&["wdc"], "wdc"));
    // These three all border one another.
    assert!(solve(&["wdc", "md", "va"], "md"));
    // Delaware and Virginia touch only through Maryland.
    assert!(!solve(&["de", "md", "va"], "md"));
    // Washington and Maine are not connected.
    assert!(!solve(&["wa", "me"], "wa"));
}

#[test]
fn small_shapes() {
    assert!(solve_every_way(&graph(1, &[]), 0));
    let line = graph(4, &[(0, 1), (1, 2), (2, 3)]);
    assert!(solve_every_way(&line, 0));
    assert!(!solve_every_way(&line, 1));
    let star = graph(4, &[(0, 1), (0, 2), (0, 3)]);
    assert!(!solve_every_way(&star, 1));
    // A triangle with a tail on each corner: no dead-end count rules out the
    // start, only the shape of the blocks does.
    let net = graph(6, &[(0, 1), (1, 2), (2, 0), (0, 3), (1, 4), (2, 5)]);
    assert!(!solve_every_way(&net, 3));
}

/// Tries every path, with no pruning.
fn brute_force(borders: &[Vec<usize>], at: usize, seen: &mut [bool], left: usize) -> bool {
    seen[at] = true;
    let found = left == 1
        || borders[at]
            .iter()
            .any(|&u| !seen[u] && brute_force(borders, u, seen, left - 1));
    seen[at] = false;
    found
}

#[test]
fn agrees_with_brute_force_on_random_graphs() {
    let mut state = 0x2545_f491_4f6c_dd1d_u64;
    let mut random = move |below: u64| {
        state ^= state << 13;
        state ^= state >> 7;
        state ^= state << 17;
        state % below
    };
    for _ in 0..1500 {
        let n = 1 + random(9) as usize;
        let density = 10 + random(70);
        let mut edges = Vec::new();
        for a in 0..n {
            for b in a + 1..n {
                if random(100) < density {
                    edges.push((a, b));
                }
            }
        }
        let borders = graph(n, &edges);
        for start in 0..n {
            let expected = brute_force(&borders, start, &mut vec![false; n], n);
            assert_eq!(
                solve_every_way(&borders, start),
                expected,
                "{n} {edges:?} from {start}"
            );
        }
    }
}

#[test]
fn maps_wider_than_one_machine_word() {
    for n in [64, 65, 128, 129, 300] {
        let edges: Vec<_> = (1..n).map(|v| (v - 1, v)).collect();
        assert!(solve_every_way(&graph(n, &edges), 0), "line of {n}");
        assert!(!solve_every_way(&graph(n, &edges), 1), "line of {n}");
    }
    let side = 12;
    let mut edges = Vec::new();
    for v in 0..side * side {
        if v % side + 1 < side {
            edges.push((v, v + 1));
        }
        if v + side < side * side {
            edges.push((v, v + side));
        }
    }
    assert!(solve_every_way(&graph(side * side, &edges), 0));
}

#[test]
fn rejects_bad_requests() {
    assert!(solver::solve(&graph(2, &[(0, 1)]), 2, 1).is_err());
    assert!(solver::solve(&graph(solver::MAX_VERTICES + 1, &[]), 0, 1).is_err());
}
