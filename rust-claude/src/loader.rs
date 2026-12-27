//! Reading and validating `states.json`.

use std::collections::{BTreeMap, BTreeSet};
use std::fmt;
use std::fs;
use std::path::Path;

use serde_json::Value;

/// A region as described by the data file.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Region {
    pub name: String,
    pub borders: BTreeSet<String>,
}

/// Region code -> region. A successfully loaded map only refers to regions it
/// contains, has no region bordering itself, and has only mutual borders.
pub type Map = BTreeMap<String, Region>;

#[derive(Debug)]
pub enum LoadError {
    Io(std::io::Error),
    Json(serde_json::Error),
    Invalid(String),
}

impl fmt::Display for LoadError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            LoadError::Io(e) => write!(f, "cannot read map: {e}"),
            LoadError::Json(e) => write!(f, "malformed JSON: {e}"),
            LoadError::Invalid(m) => write!(f, "invalid map: {m}"),
        }
    }
}

impl std::error::Error for LoadError {}

pub fn load(path: &Path) -> Result<Map, LoadError> {
    parse(&fs::read_to_string(path).map_err(LoadError::Io)?)
}

pub fn parse(text: &str) -> Result<Map, LoadError> {
    let invalid = |m: String| LoadError::Invalid(m);
    let root: Value = serde_json::from_str(text).map_err(LoadError::Json)?;
    let states = root
        .get("states")
        .and_then(Value::as_object)
        .ok_or_else(|| invalid("expected an object called \"states\"".into()))?;

    let mut map = Map::new();
    for (code, entry) in states {
        if code.is_empty() {
            return Err(invalid("empty region code".into()));
        }
        let name = entry
            .get("name")
            .and_then(Value::as_str)
            .ok_or_else(|| invalid(format!("region '{code}' needs a string \"name\"")))?;
        let list = entry
            .get("borders")
            .and_then(Value::as_array)
            .ok_or_else(|| invalid(format!("region '{code}' needs a \"borders\" array")))?;

        let mut borders = BTreeSet::new();
        for item in list {
            let other = item
                .as_str()
                .ok_or_else(|| invalid(format!("region '{code}' has a non-string border")))?;
            if other == code {
                return Err(invalid(format!("region '{code}' borders itself")));
            }
            if !borders.insert(other.to_string()) {
                return Err(invalid(format!("region '{code}' lists '{other}' twice")));
            }
        }
        let region = Region {
            name: name.to_string(),
            borders,
        };
        map.insert(code.clone(), region);
    }

    for (code, region) in &map {
        for other in &region.borders {
            let neighbour = map.get(other).ok_or_else(|| {
                invalid(format!("region '{code}' borders unknown region '{other}'"))
            })?;
            if !neighbour.borders.contains(code) {
                return Err(invalid(format!(
                    "border is not mutual: '{code}' lists '{other}' but not the reverse"
                )));
            }
        }
    }
    Ok(map)
}
