//! Helpers shared by the tests.
#![allow(dead_code)]

use std::collections::BTreeSet;

use tour::loader::{Map, Region};

pub const DATA: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/states.json");

/// Builds a map with the given regions and (mutual) borders.
pub fn graph(codes: &[&str], edges: &[(&str, &str)]) -> Map {
    let mut map: Map = codes
        .iter()
        .map(|c| {
            (
                c.to_string(),
                Region {
                    name: c.to_string(),
                    borders: BTreeSet::new(),
                },
            )
        })
        .collect();
    for (a, b) in edges {
        map.get_mut(*a).unwrap().borders.insert(b.to_string());
        map.get_mut(*b).unwrap().borders.insert(a.to_string());
    }
    map
}

/// Checks all four conditions of the task.
pub fn assert_valid(map: &Map, route: &[&str], start: &str, regions: &[&str]) {
    assert_eq!(route.first(), Some(&start), "wrong start: {route:?}");
    let visited: BTreeSet<&str> = route.iter().copied().collect();
    assert_eq!(visited.len(), route.len(), "repeated region: {route:?}");
    assert_eq!(
        visited,
        regions.iter().copied().collect(),
        "wrong regions: {route:?}"
    );
    for step in route.windows(2) {
        assert!(map[step[0]].borders.contains(step[1]), "no border {step:?}");
    }
}
