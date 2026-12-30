//! Reads the lists as they come from their makers and puts them into plain rules.

use std::path::Path;

use serde::Deserialize;

pub struct List {
    pub text: String,
    pub trusted: bool,
}

pub struct Lists {
    pub all: Vec<List>,
}

#[derive(Deserialize)]
struct Entry {
    file: String,
    #[serde(default)]
    trusted: bool,
}

impl Lists {
    /// `lists.json` holds `[{"file": "easylist.txt", "trusted": false}, ...]`.
    pub fn read(folder: &Path) -> Result<Lists, String> {
        let text = std::fs::read(folder.join("lists.json")).map_err(|e| format!("lists.json: {e}"))?;
        let entries: Vec<Entry> = serde_json::from_slice(&text).map_err(|e| format!("lists.json: {e}"))?;
        let all: Vec<List> = entries
            .iter()
            .filter_map(|e| {
                // A name, never a way out of the folder.
                let text = std::fs::read_to_string(folder.join(Path::new(&e.file).file_name()?)).ok()?;
                Some(List { text: plain(&text), trusted: e.trusted })
            })
            .collect();
        if all.is_empty() { Err("no lists".into()) } else { Ok(Lists { all }) }
    }
}

/// Follows `!#if`, turns hosts files into rules and leaves out remarks.
pub fn plain(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut open: Vec<bool> = vec![];
    for line in text.lines() {
        let line = line.trim();
        if let Some(rest) = line.strip_prefix("!#") {
            if let Some(c) = rest.strip_prefix("if ") {
                open.push(holds(c));
            } else if rest.trim() == "else" {
                if let Some(last) = open.last_mut() {
                    *last = !*last;
                }
            } else if rest.trim() == "endif" {
                open.pop();
            }
            continue;
        }
        if line.is_empty() || line.starts_with('!') || line.starts_with('[') || open.contains(&false) {
            continue;
        }
        if line == "#" || line.starts_with("# ") {
            continue;
        }
        if let Some(host) = line.strip_prefix("127.0.0.1 ").or_else(|| line.strip_prefix("0.0.0.0 ")) {
            let host = host.split(['#', ' ']).next().unwrap_or("").trim();
            if host.contains('.') {
                out.push_str(&format!("||{host}^\n"));
            }
            continue;
        }
        out.push_str(line);
        out.push('\n');
    }
    out
}

/// The conditions the lists use, for a WebKit browser with uBlock Origin's scriptlets.
fn holds(condition: &str) -> bool {
    fn word(w: &str) -> bool {
        matches!(w, "true" | "ext_ublock" | "env_safari" | "cap_user_stylesheet")
    }
    condition.split("||").any(|any| {
        any.split("&&").all(|w| {
            let w = w.trim_matches([' ', '(', ')']);
            match w.strip_prefix('!') {
                Some(w) => !word(w.trim()),
                None => word(w),
            }
        })
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn conditions_and_hosts() {
        let t = "[Adblock Plus]\n! x\n||a.com^\n!#if env_firefox\n||b.com^\n!#else\n||c.com^\n!#endif\n!#if (ext_ublock || adguard)\n||d.com^\n!#endif\n127.0.0.1 e.com\n127.0.0.1 localhost\n###ad\n# remark";
        assert_eq!(plain(t), "||a.com^\n||c.com^\n||d.com^\n||e.com^\n###ad\n");
    }
}
