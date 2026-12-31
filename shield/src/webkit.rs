//! Turns filter rules into WebKit's content rules, which its network process applies by itself.
//!
//! WebKit knows only a small part of regular expressions and its `if-domain` looks at the page
//! rather than the frame. What can't be said that way is left out here; `Shield::check` and the
//! page scripts still know those rules.

use std::collections::HashSet;
use std::path::Path;

use serde::Serialize;

use crate::lists::Lists;

/// WebKit takes 150,000 rules in one list; smaller ones compile side by side and need less memory.
const PART: usize = 40_000;

/// `example.*` stands for an address in any country. WebKit wants each spelled out.
const ENDINGS: [&str; 26] = [
    "com", "net", "org", "co", "io", "to", "me", "tv", "cc", "info", "xyz", "site", "online", "club", "top", "live", "app", "ru", "jp",
    "co.jp", "de", "fr", "co.uk", "in", "es", "it",
];

#[derive(Serialize, Clone, PartialEq, Eq, Hash)]
pub struct Rule {
    trigger: Trigger,
    action: Action,
}

#[derive(Serialize, Clone, PartialEq, Eq, Hash, Default)]
#[serde(rename_all = "kebab-case")]
struct Trigger {
    url_filter: String,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    url_filter_is_case_sensitive: bool,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    resource_type: Vec<&'static str>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    load_type: Vec<&'static str>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    load_context: Vec<&'static str>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    if_domain: Vec<String>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    unless_domain: Vec<String>,
}

#[derive(Serialize, Clone, PartialEq, Eq, Hash)]
struct Action {
    #[serde(rename = "type")]
    kind: &'static str,
}
const BLOCK: Action = Action { kind: "block" };
const ALLOW: Action = Action { kind: "ignore-previous-rules" };

#[derive(Default)]
pub struct Rules {
    /// "Everything but these hosts", which has to come before all the rest.
    first: Vec<Rule>,
    block: Vec<Rule>,
    allow: Vec<Rule>,
    /// Rules that no exception undoes.
    important: Vec<Rule>,
}

pub fn write(lists: &Lists, folder: &Path) -> Result<Vec<usize>, String> {
    let rules = convert(lists.all.iter().flat_map(|l| l.text.lines()));
    let mut counts = vec![];
    for (i, part) in rules.parts().enumerate() {
        let json = serde_json::to_vec(&part).map_err(|e| e.to_string())?;
        std::fs::write(folder.join(format!("rules-{i}.json")), json).map_err(|e| e.to_string())?;
        counts.push(part.len());
    }
    // A shorter set than last time leaves no old parts behind.
    for i in counts.len().. {
        if std::fs::remove_file(folder.join(format!("rules-{i}.json"))).is_err() {
            break;
        }
    }
    Ok(counts)
}

impl Rules {
    /// Exceptions reach only rules of their own list, so every part carries all of them.
    pub fn parts(&self) -> impl Iterator<Item = Vec<&Rule>> {
        let pages = Rule {
            // Typed addresses and links are judged by the app, not here.
            trigger: Trigger { url_filter: ".*".into(), resource_type: vec!["document"], load_context: vec!["top-frame"], ..Default::default() },
            action: ALLOW,
        };
        let pages: &'static Rule = Box::leak(Box::new(pages));
        let count = self.block.len().div_ceil(PART).max(1);
        self.block.chunks(self.block.len().div_ceil(count).max(1)).enumerate().map(move |(i, block)| {
            let first = if i == 0 { &self.first[..] } else { &[] };
            first.iter().chain(block).chain(&self.allow).chain(&self.important).chain([pages]).collect()
        })
    }
}

pub fn convert<'a>(lines: impl Iterator<Item = &'a str>) -> Rules {
    let lines: Vec<&str> = lines.filter(|l| !cosmetic(l)).collect();
    let bad: HashSet<String> = lines.iter().filter(|l| l.contains("badfilter")).map(|l| same(l)).collect();
    let mut rules = Rules::default();
    let mut seen = HashSet::new();
    for line in lines {
        if line.contains("badfilter") || (!bad.is_empty() && bad.contains(&same(line))) {
            continue;
        }
        let Some(made) = one(line) else { continue };
        let place = match made.place {
            Place::First => &mut rules.first,
            Place::Block => &mut rules.block,
            Place::Allow => &mut rules.allow,
            Place::Important => &mut rules.important,
        };
        for r in made.rules {
            if made.place == Place::First || seen.insert(r.clone()) {
                place.push(r);
            }
        }
    }
    rules
}

fn cosmetic(line: &str) -> bool {
    // `##`, `#@#`, `#?#`, `#$#`, `#%#`, `$$` and their mixtures.
    if let Some(i) = line.find('#') {
        let rest = &line.as_bytes()[i + 1..];
        let n = rest.iter().take(4).take_while(|c| b"@?$%".contains(c)).count();
        if rest.get(n) == Some(&b'#') {
            return true;
        }
    }
    line.contains("$$") || line.contains("$@$")
}

/// A rule without `badfilter`, its options in order: what the bad one names.
fn same(line: &str) -> String {
    let (pattern, options) = split(line);
    let mut options: Vec<&str> = options.into_iter().filter(|o| *o != "badfilter").collect();
    options.sort_unstable();
    format!("{pattern}${}", options.join(","))
}

/// Pattern and options. In `/a$b/` the `$` belongs to the pattern.
fn split(line: &str) -> (&str, Vec<&str>) {
    let from = if line.trim_start_matches("@@").starts_with('/') { line.rfind('/').unwrap_or(0) } else { 0 };
    match line[from..].rfind('$').map(|i| i + from) {
        Some(i) if i + 1 < line.len() && line.as_bytes()[i + 1].is_ascii_alphanumeric() | matches!(line.as_bytes()[i + 1], b'~' | b'_') => {
            (&line[..i], line[i + 1..].split(',').map(str::trim).filter(|o| !o.is_empty()).collect())
        }
        _ => (line, vec![]),
    }
}

#[derive(PartialEq, Clone, Copy)]
enum Place { First, Block, Allow, Important }

struct Made { place: Place, rules: Vec<Rule> }

fn one(line: &str) -> Option<Made> {
    let (line, allow) = match line.strip_prefix("@@") {
        Some(l) => (l, true),
        None => (line, false),
    };
    let (pattern, options) = split(line);
    if !pattern.is_ascii() {
        return None;
    }
    let mut t = Trigger::default();
    let (mut kinds, mut not) = (HashSet::new(), HashSet::new());
    let (mut frame, mut other, mut page, mut important) = (false, false, false, false);
    let (mut to, mut deny): (Vec<&str>, Vec<&str>) = (vec![], vec![]);
    for o in options {
        let (key, value) = o.split_once('=').unwrap_or((o, ""));
        let (key, no) = key.strip_prefix('~').map_or((key, false), |k| (k, true));
        let mut kind = |names: &[&'static str]| if no { not.extend(names) } else { kinds.extend(names) };
        match key {
            "script" => kind(&["script"]),
            "image" => kind(&["image", "svg-document"]),
            "stylesheet" | "css" => kind(&["style-sheet"]),
            "font" => kind(&["font"]),
            "media" => kind(&["media"]),
            "xmlhttprequest" | "xhr" => kind(&["fetch", "raw"]),
            "websocket" => kind(&["websocket"]),
            "ping" | "beacon" => kind(&["ping"]),
            "object" | "object-subrequest" | "other" => kind(&["other"]),
            "subdocument" | "frame" => if no { not.insert("frame"); } else { frame = true },
            "document" | "doc" => if !no { page = true },
            "popup" | "popunder" => if !no { other = true },
            "all" => {}
            "third-party" | "3p" | "strict3p" => t.load_type = vec![if no { "first-party" } else { "third-party" }],
            "first-party" | "1p" | "strict1p" => t.load_type = vec![if no { "third-party" } else { "first-party" }],
            "important" => important = true,
            "match-case" => t.url_filter_is_case_sensitive = true,
            "domain" | "from" => domains(value, &mut t)?,
            "to" => to = value.split('|').collect(),
            "denyallow" => deny = value.split('|').collect(),
            // The stand-in can't be given here; refusing the original can.
            "redirect" | "empty" | "mp4" => {}
            "reason" => {}
            k if k.starts_with('_') => {}
            _ => return None,
        }
    }
    if page && allow {
        // "Leave this site alone", said of the page's address.
        let host = host_of(pattern)?;
        t = Trigger { url_filter: ".*".into(), if_domain: vec![format!("*{host}")], ..Default::default() };
        return Some(Made { place: Place::Allow, rules: vec![Rule { trigger: t, action: ALLOW }] });
    }
    if (other || page) && kinds.is_empty() && !frame {
        return None;
    }
    if !not.is_empty() && kinds.is_empty() && !frame {
        let all = ["script", "image", "svg-document", "style-sheet", "font", "media", "fetch", "raw", "websocket", "ping", "other"];
        kinds.extend(all.into_iter().filter(|k| !not.contains(k)));
        frame = !not.contains("frame");
    }
    t.resource_type = kinds.into_iter().collect();
    t.resource_type.sort_unstable();

    let filters = if to.is_empty() {
        filters(pattern)?
    } else {
        if !matches!(pattern, "" | "*") || to.iter().any(|h| h.starts_with('~') || h.starts_with('/')) {
            return None;
        }
        to.iter().flat_map(|h| spelled(h)).map(|h| host_filter(&h, "[/:]")).collect()
    };
    // A rule that would refuse everything everywhere is a misreading.
    if !allow && filters.iter().any(|f| f == ".*") && t.if_domain.is_empty() {
        return None;
    }
    let action = if allow { ALLOW } else { BLOCK };
    let mut rules = vec![];
    for f in filters {
        let r = Rule { trigger: Trigger { url_filter: f, ..t.clone() }, action: action.clone() };
        if frame {
            // Frames load documents; which of them are frames is said apart from the kind.
            if !r.trigger.resource_type.is_empty() {
                rules.push(r.clone());
            }
            let mut r = r;
            r.trigger.resource_type = vec!["document"];
            r.trigger.load_context = vec!["child-frame"];
            rules.push(r);
        } else {
            rules.push(r);
        }
    }
    if !deny.is_empty() {
        if allow || t.if_domain.is_empty() {
            return None;
        }
        for h in deny {
            rules.push(Rule { trigger: Trigger { url_filter: host_filter(h, "[/:]"), if_domain: t.if_domain.clone(), ..Default::default() }, action: ALLOW });
        }
        return Some(Made { place: Place::First, rules });
    }
    let place = if allow { Place::Allow } else if important { Place::Important } else { Place::Block };
    Some(Made { place, rules })
}

fn domains(value: &str, t: &mut Trigger) -> Option<()> {
    let mut inexact = false;
    for d in value.split('|') {
        let (d, no) = d.strip_prefix('~').map_or((d, false), |d| (d, true));
        if !d.is_ascii() || d.starts_with('/') || d.is_empty() {
            inexact = true;
            continue;
        }
        let list = if no { &mut t.unless_domain } else { &mut t.if_domain };
        list.extend(spelled(&d.to_lowercase()).map(|d| format!("*{d}")));
    }
    // WebKit takes only one of the two. "Here but not there" keeps the "here".
    if !t.if_domain.is_empty() {
        t.unless_domain.clear();
    } else if inexact {
        return None;
    }
    t.if_domain.sort();
    t.unless_domain.sort();
    Some(())
}

fn spelled(host: &str) -> impl Iterator<Item = String> {
    let base = host.strip_suffix(".*").map(str::to_string);
    let plain = base.is_none().then(|| host.to_string());
    plain.into_iter().chain(base.into_iter().flat_map(|b| ENDINGS.iter().map(move |e| format!("{b}.{e}"))))
}

fn host_of(pattern: &str) -> Option<&str> {
    let host = pattern.strip_prefix("||")?.trim_end_matches(['^', '/', '*']);
    (!host.is_empty() && host.bytes().all(|c| c.is_ascii_alphanumeric() || b".-".contains(&c))).then_some(host)
}

fn host_filter(host: &str, end: &str) -> String {
    format!("^[^:]+://+([^:/]+\\.)?{}{end}", literal(host))
}

fn literal(s: &str) -> String {
    let mut out = String::new();
    for c in s.chars() {
        push(&mut out, c);
    }
    out
}

fn push(out: &mut String, c: char) {
    if ".+?^${}()|[]\\*".contains(c) {
        out.push('\\');
    }
    out.push(c);
}

/// What may follow where a rule wants a name to end.
const BREAK: &str = "[^a-zA-Z0-9_.%-]";

/// WebKit's own expressions for one pattern: usually one, more for some regular expressions.
fn filters(pattern: &str) -> Option<Vec<String>> {
    if pattern.len() > 2 && pattern.starts_with('/') && pattern.ends_with('/') {
        return crate::webkit::regex::translate(&pattern[1..pattern.len() - 1]);
    }
    let (mut out, mut rest, mut host) = (String::new(), pattern, false);
    if let Some(r) = rest.strip_prefix("||") {
        out.push_str("^[^:]+://+([^:/]+\\.)?");
        (rest, host) = (r, true);
    } else if let Some(r) = rest.strip_prefix('|') {
        out.push('^');
        rest = r;
    }
    let end = rest.ends_with('|');
    let rest = rest.trim_end_matches('|');
    let rest = if out.is_empty() { rest.trim_start_matches('*') } else { rest };
    let rest = if end { rest } else { rest.trim_end_matches('*') };
    if rest.contains('|') {
        return None;
    }
    let last = rest.len();
    for (i, c) in rest.char_indices() {
        match c {
            '*' => out.push_str(".*"),
            '^' if i + 1 == last && !end => {
                // After a host there is always more; after a path the address may simply end.
                if host && !rest[..i].contains(['/', '^', '*']) {
                    out.push_str("[/:]");
                } else {
                    // Left open, `google.com/log^` would also mean `google.com/logos/`.
                    return Some(vec![format!("{out}{BREAK}"), format!("{out}$")]);
                }
            }
            '^' => out.push_str(BREAK),
            c => push(&mut out, c),
        }
    }
    if end {
        out.push('$');
    }
    Some(vec![if out.is_empty() { ".*".into() } else { out }])
}

/// The part of regular expressions WebKit understands: no alternatives, no counts, no classes
/// by name. Those are written out where that stays small.
mod regex {
    #[derive(Clone, Debug)]
    enum Node {
        One(String),
        Group(Vec<Vec<Node>>),
        Repeat(Box<Node>, usize, Option<usize>),
        Start,
        End,
    }

    const MOST: usize = 16;

    pub fn translate(source: &str) -> Option<Vec<String>> {
        let chars: Vec<char> = source.chars().collect();
        let mut at = 0;
        let ways = alternatives(&chars, &mut at)?;
        if at != chars.len() {
            return None;
        }
        let mut out = vec![];
        for w in &ways {
            out.extend(write(w)?);
        }
        (out.len() <= MOST && out.iter().all(|s| s.len() < 700 && good(s))).then_some(out)
    }

    /// Anchors only at the ends, and enough fixed text to mean something.
    fn good(s: &str) -> bool {
        let inner = s.strip_prefix('^').unwrap_or(s);
        let inner = inner.strip_suffix('$').unwrap_or(inner);
        !inner.is_empty() && !inner.contains('\u{1}')
    }

    fn alternatives(c: &[char], at: &mut usize) -> Option<Vec<Vec<Node>>> {
        let mut ways = vec![vec![]];
        while *at < c.len() && c[*at] != ')' {
            let node = match c[*at] {
                '|' => {
                    *at += 1;
                    ways.push(vec![]);
                    continue;
                }
                '(' => {
                    *at += 1;
                    if c.get(*at) == Some(&'?') {
                        if c.get(*at + 1) != Some(&':') {
                            return None;
                        }
                        *at += 2;
                    }
                    let inner = alternatives(c, at)?;
                    if c.get(*at) != Some(&')') {
                        return None;
                    }
                    *at += 1;
                    Node::Group(inner)
                }
                '[' => Node::One(class(c, at)?),
                '\\' => {
                    *at += 2;
                    Node::One(escaped(*c.get(*at - 1)?, false)?)
                }
                '^' => { *at += 1; Node::Start }
                '$' => { *at += 1; Node::End }
                '.' => { *at += 1; Node::One(".".into()) }
                ch if ch.is_ascii() => {
                    *at += 1;
                    let mut s = String::new();
                    super::push(&mut s, ch);
                    Node::One(s)
                }
                _ => return None,
            };
            let node = match c.get(*at) {
                Some('*') => { *at += 1; Node::Repeat(Box::new(node), 0, None) }
                Some('+') => { *at += 1; Node::Repeat(Box::new(node), 1, None) }
                Some('?') => { *at += 1; Node::Repeat(Box::new(node), 0, Some(1)) }
                Some('{') if c.get(*at + 1).is_some_and(|d| d.is_ascii_digit()) => {
                    let end = *at + c[*at..].iter().position(|x| *x == '}')?;
                    let text: String = c[*at + 1..end].iter().collect();
                    *at = end + 1;
                    let (low, high) = match text.split_once(',') {
                        None => { let n = text.parse().ok()?; (n, Some(n)) }
                        Some((l, "")) => (l.parse().ok()?, None),
                        Some((l, h)) => (l.parse().ok()?, Some(h.parse().ok()?)),
                    };
                    Node::Repeat(Box::new(node), low, high)
                }
                _ => node,
            };
            // Whether it takes much or little makes no difference to a yes or no.
            if matches!(node, Node::Repeat(..)) && c.get(*at) == Some(&'?') {
                *at += 1;
            }
            ways.last_mut()?.push(node);
        }
        Some(ways)
    }

    fn escaped(c: char, inside: bool) -> Option<String> {
        Some(match (c, inside) {
            ('d', false) => "[0-9]".into(),
            ('d', true) => "0-9".into(),
            ('w', false) => "[a-z0-9_]".into(),
            ('w', true) => "a-z0-9_".into(),
            (c, _) if c.is_ascii_alphanumeric() => return None,
            (c, true) => format!("\\{c}"),
            (c, false) => { let mut s = String::new(); super::push(&mut s, c); s }
        })
    }

    fn class(c: &[char], at: &mut usize) -> Option<String> {
        let mut s = String::from("[");
        *at += 1;
        while *c.get(*at)? != ']' {
            if c[*at] == '\\' {
                *at += 1;
                s.push_str(&escaped(*c.get(*at)?, true)?);
            } else if c[*at].is_ascii() {
                s.push(c[*at]);
            } else {
                return None;
            }
            *at += 1;
        }
        *at += 1;
        s.push(']');
        Some(s)
    }

    fn write(nodes: &[Node]) -> Option<Vec<String>> {
        let mut out = vec![String::new()];
        for (i, n) in nodes.iter().enumerate() {
            let ways: Vec<String> = match n {
                Node::Start => if i == 0 { vec!["^".into()] } else { return None },
                Node::End => if i + 1 == nodes.len() { vec!["$".into()] } else { return None },
                Node::One(s) => vec![s.clone()],
                Node::Group(ways) => {
                    let mut all = vec![];
                    for w in ways {
                        all.extend(write(w)?);
                    }
                    if all.iter().any(|w| w.starts_with('^') || w.ends_with('$') && !w.ends_with("\\$")) {
                        return None;
                    }
                    all
                }
                Node::Repeat(inner, low, high) => {
                    if *low > 24 || high.is_some_and(|h| h < *low) {
                        return None;
                    }
                    let one = match &**inner {
                        Node::One(s) => vec![s.clone()],
                        g @ Node::Group(_) => write(std::slice::from_ref(g))?.into_iter().map(|w| format!("({w})")).collect(),
                        _ => return None,
                    };
                    let tail = |s: &str| match (low, high) {
                        (0, None) => format!("{s}*"),
                        (1, None) => format!("{s}+"),
                        (_, None) => format!("{}{s}+", s.repeat(low - 1)),
                        // Beyond a few, "up to so many" is as good as "any number".
                        (_, Some(h)) if h - low > 8 => format!("{}{s}*", s.repeat(*low)),
                        (_, Some(h)) => format!("{}{}", s.repeat(*low), format!("{s}?").repeat(h - low)),
                    };
                    match (one.len(), low, high) {
                        (1, ..) => vec![tail(&one[0])],
                        (_, 0, Some(1)) => one.iter().map(|w| w[1..w.len() - 1].to_string()).chain([String::new()]).collect(),
                        _ => return None,
                    }
                }
            };
            if out.len() * ways.len() > MOST {
                return None;
            }
            out = out.iter().flat_map(|o| ways.iter().map(move |w| format!("{o}{w}"))).collect();
        }
        Some(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn json(line: &str) -> String {
        one(line).map(|m| serde_json::to_string(&m.rules).unwrap()).unwrap_or_default()
    }

    #[test]
    fn hosts_end_where_they_end() {
        assert_eq!(json("||ads.com^"), r#"[{"trigger":{"url-filter":"^[^:]+://+([^:/]+\\.)?ads\\.com[/:]"},"action":{"type":"block"}}]"#);
        assert!(json("||ads.com^$3p,script").contains(r#""resource-type":["script"],"load-type":["third-party"]"#));
        // A name in a path ends as well: Google keeps the pictures of its special days under /logos/.
        let log = json("||google.com/log^");
        assert!(log.contains(r#"google\\.com/log[^a-zA-Z0-9_.%-]""#) && log.contains(r#"google\\.com/log$""#), "{log}");
        assert!(json("/banner/ad^").contains(r#""url-filter":"/banner/ad$""#));
    }

    #[test]
    fn frames_and_pages() {
        assert!(json("||a.com^$frame").contains(r#""resource-type":["document"],"load-context":["child-frame"]"#));
        assert_eq!(json("||a.com^$popup"), "");
        assert_eq!(json("||a.com^$doc"), "");
        assert!(json("@@||a.com^$document").contains(r#""if-domain":["*a.com"]"#));
    }

    #[test]
    fn domains_are_spelled_out() {
        assert!(json("/x.js$domain=foo.*").contains("*foo.co.jp"));
        assert_eq!(json("*$3p,script"), "");
        let deny = json("*$3p,script,denyallow=ok.com,domain=bad.com");
        assert!(deny.contains("ok\\\\.com") && deny.contains("ignore-previous-rules"));
    }

    #[test]
    fn bad_filters_take_theirs_along() {
        let r = convert(["||a.com^$script,3p", "||b.com^", "||a.com^$3p,script,badfilter", "a.com##.ad"].into_iter());
        assert_eq!(r.block.len(), 1);
    }

    #[test]
    fn regular_expressions() {
        assert_eq!(regex::translate(r"^https?:\/\/[a-z]{2,3}\.x\/(?:a|b)\d+\.js$").unwrap(),
            ["^https?://[a-z][a-z][a-z]?\\.x/a[0-9]+\\.js$", "^https?://[a-z][a-z][a-z]?\\.x/b[0-9]+\\.js$"]);
        assert!(regex::translate(r"a(?=b)").is_none());
    }
}
