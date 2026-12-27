mod common;

use std::path::Path;
use std::time::{Duration, Instant};

use common::{assert_valid, graph, DATA};
use tour::finder::{find_route, FindError};
use tour::loader::{self, Map};

fn usa() -> Map {
    loader::load(Path::new(DATA)).unwrap()
}

fn strings(codes: &[&str]) -> Vec<String> {
    codes.iter().map(|c| c.to_string()).collect()
}

/// Exhaustive search with no pruning, to check the answers of the real one.
fn brute_force(map: &Map, path: &mut Vec<String>) -> bool {
    if path.len() == map.len() {
        return true;
    }
    for next in &map[path.last().unwrap()].borders {
        if !path.contains(next) {
            path.push(next.clone());
            if brute_force(map, path) {
                return true;
            }
            path.pop();
        }
    }
    false
}

#[test]
fn solves_the_task() {
    let map = usa();
    assert_eq!(map.len(), 49);
    let route = find_route(&map, "wdc", None)
        .unwrap()
        .expect("a route exists");
    let all: Vec<&str> = map.keys().map(String::as_str).collect();
    assert_valid(&map, &route, "wdc", &all);
}

#[test]
fn every_start_region_is_answered_quickly() {
    let map = usa();
    let all: Vec<&str> = map.keys().map(String::as_str).collect();
    for &start in &all {
        let began = Instant::now();
        if let Some(route) = find_route(&map, start, None).unwrap() {
            assert_valid(&map, &route, start, &all);
        }
        // Generous, because tests are built without optimisation.
        assert!(
            began.elapsed() < Duration::from_secs(20),
            "{start} was slow"
        );
    }
}

#[test]
fn visits_only_the_regions_of_interest() {
    let map = usa();
    let regions = ["me", "nh", "vt", "ma", "ri", "ct", "ny"];
    let list = strings(&regions);
    let route = find_route(&map, "me", Some(&list)).unwrap().unwrap();
    assert_valid(&map, &route, "me", &regions);
}

#[test]
fn does_not_route_through_excluded_regions() {
    // Virginia and Pennsylvania only connect through excluded regions.
    let list = strings(&["va", "pa"]);
    assert_eq!(find_route(&usa(), "va", Some(&list)).unwrap(), None);
}

#[test]
fn reports_impossible_routes() {
    let map = usa();
    // Maine has one neighbour, so it can only be the first or last region.
    let list = strings(&["nh", "me", "vt"]);
    assert_eq!(find_route(&map, "nh", Some(&list)).unwrap(), None);

    let star = graph(&["a", "b", "c", "d"], &[("a", "b"), ("a", "c"), ("a", "d")]);
    assert_eq!(find_route(&star, "b", None).unwrap(), None);

    let split = graph(&["a", "b", "c"], &[("a", "b")]);
    assert_eq!(find_route(&split, "a", None).unwrap(), None);
}

#[test]
fn single_region() {
    let map = graph(&["a"], &[]);
    assert_eq!(find_route(&map, "a", None).unwrap(), Some(vec!["a"]));
}

#[test]
fn rejects_bad_requests() {
    let map = usa();
    assert_eq!(
        find_route(&map, "zz", None),
        Err(FindError::UnknownRegion("zz".into()))
    );
    assert_eq!(
        find_route(&map, "wdc", Some(&strings(&["wdc", "zz"]))),
        Err(FindError::UnknownRegion("zz".into()))
    );
    assert_eq!(
        find_route(&map, "wdc", Some(&strings(&["md", "va"]))),
        Err(FindError::StartNotIncluded("wdc".into()))
    );
    assert_eq!(
        find_route(&map, "wdc", Some(&strings(&["wdc", "md", "md"]))),
        Err(FindError::DuplicateRegion("md".into()))
    );
}

#[test]
fn agrees_with_brute_force_on_random_graphs() {
    let mut seed = 0x2545_f491_4f6c_dd1du64;
    let mut random = move |below: u64| {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        seed % below
    };
    let names = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"];
    let (mut found, mut missing) = (0, 0);
    for _ in 0..20_000 {
        let codes = &names[..2 + random(9) as usize];
        let density = 10 + random(60);
        let mut edges = Vec::new();
        for (i, &a) in codes.iter().enumerate() {
            for &b in &codes[i + 1..] {
                if random(100) < density {
                    edges.push((a, b));
                }
            }
        }
        let map = graph(codes, &edges);
        let start = codes[random(codes.len() as u64) as usize];
        let expected = brute_force(&map, &mut vec![start.to_string()]);
        match find_route(&map, start, None).unwrap() {
            Some(route) => {
                assert!(expected);
                assert_valid(&map, &route, start, codes);
                found += 1;
            }
            None => {
                assert!(!expected, "missed a route from {start} with {edges:?}");
                missing += 1;
            }
        }
    }
    assert!(found > 1000 && missing > 1000);
}

/// Maps too big for one or two machine words use other bitset types.
#[test]
fn handles_large_maps() {
    for size in [64, 65, 128, 129, 300] {
        let names: Vec<String> = (0..size).map(|i| format!("r{i:03}")).collect();
        let codes: Vec<&str> = names.iter().map(String::as_str).collect();
        // A ladder: two parallel chains joined by rungs.
        let mut edges: Vec<(&str, &str)> =
            codes.windows(2).step_by(2).map(|w| (w[0], w[1])).collect();
        edges.extend(
            codes
                .iter()
                .zip(codes.iter().skip(2))
                .map(|(&a, &b)| (a, b)),
        );
        let map = graph(&codes, &edges);
        let route = find_route(&map, codes[0], None)
            .unwrap()
            .expect("ladder has a route");
        assert_valid(&map, &route, codes[0], &codes);
    }
}
