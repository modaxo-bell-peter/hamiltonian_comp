//! Reads and validates a map of regions, and selects the regions of interest.

use std::collections::{HashMap, HashSet};
use std::path::Path;

use serde_json::Value;

/// A validated map. Region `i` has code `codes[i]` and neighbours `borders[i]`.
#[derive(Debug, Clone)]
pub struct Map {
    pub codes: Vec<String>,
    pub borders: Vec<Vec<usize>>,
}

impl Map {
    pub fn index_of(&self, code: &str) -> Option<usize> {
        self.codes.iter().position(|c| c == code)
    }

    /// The map containing only the listed regions and the borders between them.
    pub fn restrict<S: AsRef<str>>(&self, wanted: &[S]) -> Result<Map, String> {
        let mut new_index = vec![None; self.codes.len()];
        let mut old = Vec::with_capacity(wanted.len());
        for code in wanted {
            let code = code.as_ref();
            let i = self
                .index_of(code)
                .ok_or_else(|| format!("unknown region '{code}'"))?;
            if new_index[i].replace(old.len()).is_some() {
                return Err(format!("region '{code}' is listed twice"));
            }
            old.push(i);
        }
        Ok(Map {
            codes: old.iter().map(|&i| self.codes[i].clone()).collect(),
            borders: old
                .iter()
                .map(|&i| {
                    self.borders[i]
                        .iter()
                        .filter_map(|&j| new_index[j])
                        .collect()
                })
                .collect(),
        })
    }
}

pub fn load(path: &Path) -> Result<Map, String> {
    let text = std::fs::read_to_string(path)
        .map_err(|e| format!("cannot read {}: {e}", path.display()))?;
    parse(&text).map_err(|e| format!("{}: {e}", path.display()))
}

pub fn parse(text: &str) -> Result<Map, String> {
    let root: Value = serde_json::from_str(text).map_err(|e| format!("invalid JSON: {e}"))?;
    let states = root
        .get("states")
        .and_then(Value::as_object)
        .ok_or("expected an object with a \"states\" object")?;

    let index: HashMap<&str, usize> = states
        .keys()
        .enumerate()
        .map(|(i, code)| (code.as_str(), i))
        .collect();

    let mut borders = Vec::with_capacity(states.len());
    for (code, state) in states {
        if code.is_empty() || code.contains(|c: char| c == ',' || c.is_whitespace()) {
            return Err(format!("invalid region code '{code}'"));
        }
        if state.get("name").and_then(Value::as_str).is_none() {
            return Err(format!("region '{code}' needs a string \"name\""));
        }
        let listed = state
            .get("borders")
            .and_then(Value::as_array)
            .ok_or_else(|| format!("region '{code}' needs a \"borders\" array"))?;
        let mut seen = HashSet::new();
        let mut neighbours = Vec::with_capacity(listed.len());
        for border in listed {
            let other = border
                .as_str()
                .ok_or_else(|| format!("region '{code}' has a border that is not a string"))?;
            let &j = index
                .get(other)
                .ok_or_else(|| format!("region '{code}' borders unknown region '{other}'"))?;
            if other == code {
                return Err(format!("region '{code}' borders itself"));
            }
            if !seen.insert(j) {
                return Err(format!("region '{code}' lists '{other}' twice"));
            }
            neighbours.push(j);
        }
        borders.push(neighbours);
    }

    let codes: Vec<String> = states.keys().cloned().collect();
    for (i, neighbours) in borders.iter().enumerate() {
        if let Some(&j) = neighbours.iter().find(|&&j| !borders[j].contains(&i)) {
            return Err(format!(
                "border between '{}' and '{}' is not mutual",
                codes[i], codes[j]
            ));
        }
    }
    Ok(Map { codes, borders })
}
