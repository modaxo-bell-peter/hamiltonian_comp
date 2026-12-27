use std::path::PathBuf;

pub fn data_file() -> PathBuf {
    PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/states.json"))
}

/// Checks a route against the four conditions of the task.
#[allow(dead_code)] // not every test file uses every helper
pub fn assert_route(borders: &[Vec<usize>], start: usize, path: &[usize]) {
    assert_eq!(path.first(), Some(&start), "wrong start");
    assert_eq!(path.len(), borders.len(), "wrong number of regions");
    let mut seen = vec![false; borders.len()];
    for &v in path {
        assert!(!std::mem::replace(&mut seen[v], true), "{v} visited twice");
    }
    for step in path.windows(2) {
        assert!(borders[step[0]].contains(&step[1]), "no border {step:?}");
    }
}

/// An undirected graph built from a list of edges.
#[allow(dead_code)]
pub fn graph(n: usize, edges: &[(usize, usize)]) -> Vec<Vec<usize>> {
    let mut borders = vec![Vec::new(); n];
    for &(a, b) in edges {
        borders[a].push(b);
        borders[b].push(a);
    }
    borders
}
