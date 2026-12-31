//! What is an ad and what isn't. Reads public filter lists and answers three questions:
//! what WebKit should refuse to load (`webkit`), what to hide or run on a page, and whether
//! one address is an ad. Knows nothing of Apple IDs, keys or signing, and never uses the network.

pub mod face;
pub mod ffi;
pub mod lists;
pub mod moves;
pub mod net;
pub mod webkit;

use std::path::Path;

use adblock::lists::{FilterSet, ParseOptions};
use adblock::request::Request;
use adblock::resources::{PermissionMask, Resource, ResourceType};
use adblock::Engine;
use base64::prelude::{BASE64_STANDARD, Engine as _};
use serde::{Deserialize, Serialize};

/// Lists from uBlock Origin may use scriptlets that can do more than others.
const TRUSTED: PermissionMask = PermissionMask::from_bits(1);

/// One entry of resources.json, as `assemble.js` writes it.
#[derive(Deserialize)]
struct Helper {
    name: String,
    aliases: Vec<String>,
    kind: String,
    text: String,
    dependencies: Vec<String>,
    trusted: bool,
}

pub struct Shield {
    engine: Engine,
    doubles: String,
}

/// Ad scripts pages can't do without, and what stands in for each.
const DOUBLES: [(&str, &str); 7] = [
    (r"/^https?:\/\/imasdk\.googleapis\.com\/js\/sdkloader\/ima3(_debug)?\.js/", "google-ima.js"),
    (r"/^https?:\/\/(securepubads\.g\.doubleclick\.net|www\.googletagservices\.com|pagead2\.googlesyndication\.com)\/tag\/js\/gpt\.js/", "googletagservices_gpt.js"),
    (r"/^https?:\/\/pagead2\.googlesyndication\.com\/pagead\/js\/adsbygoogle\.js/", "googlesyndication_adsbygoogle.js"),
    (r"/^https?:\/\/www\.google-analytics\.com\/analytics\.js|^https?:\/\/www\.googletagmanager\.com\/gtm\.js/", "google-analytics_analytics.js"),
    (r"/^https?:\/\/www\.google-analytics\.com\/ga\.js/", "google-analytics_ga.js"),
    (r"/^https?:\/\/c\.amazon-adsystem\.com\/aax2\/apstag\.js/", "amazon_apstag.js"),
    (r"/^https?:\/\/static\.doubleclick\.net\/instream\/ad_status\.js/", "doubleclick_instream_ad_status.js"),
];

/// What one page (or frame) gets.
#[derive(Serialize, Default)]
pub struct Page {
    /// Selectors to hide.
    pub hide: Vec<String>,
    /// Rules plain CSS can't express, as JSON objects.
    pub steps: Vec<serde_json::Value>,
    /// Classes and ids that stay visible here.
    pub keep: Vec<String>,
    /// Code for the page itself: the lists' scriptlets with this site's arguments.
    pub script: String,
    /// Whether the rules meant for every site apply here.
    pub generic: bool,
}

#[derive(Serialize, Default)]
pub struct Verdict {
    pub blocked: bool,
    /// A harmless stand-in for the blocked thing, as a data: address.
    pub instead: Option<String>,
}

impl Shield {
    /// Reads every list named in `folder/lists.json` and builds the engine from them.
    pub fn build(folder: &Path) -> Result<(Shield, lists::Lists), String> {
        let lists = lists::Lists::read(folder)?;
        let mut set = FilterSet::new(false);
        for l in &lists.all {
            let permissions = if l.trusted { TRUSTED } else { PermissionMask::default() };
            set.add_filter_list(l.text.clone(), ParseOptions { permissions, ..Default::default() });
        }
        let mut shield = Shield { engine: Engine::new_with_filter_set(set), doubles: String::new() };
        shield.equip(folder)?;
        Ok((shield, lists))
    }

    /// Opens what `save` wrote.
    pub fn open(folder: &Path) -> Result<Shield, String> {
        let data = std::fs::read(folder.join("engine.dat")).map_err(|e| e.to_string())?;
        let mut engine = Engine::new_with_filter_set(FilterSet::new(false));
        engine.deserialize(&data).map_err(|e| format!("{e:?}"))?;
        let mut shield = Shield { engine, doubles: String::new() };
        shield.equip(folder)?;
        Ok(shield)
    }

    pub fn save(&self, folder: &Path) -> Result<(), String> {
        let part = folder.join("engine.part");
        std::fs::write(&part, self.engine.serialize()).map_err(|e| e.to_string())?;
        std::fs::rename(&part, folder.join("engine.dat")).map_err(|e| e.to_string())
    }

    fn equip(&mut self, folder: &Path) -> Result<(), String> {
        let text = std::fs::read(folder.join("resources.json")).map_err(|e| format!("resources.json: {e}"))?;
        let all: Vec<Helper> = serde_json::from_slice(&text).map_err(|e| format!("resources.json: {e}"))?;
        let one = |(pattern, name): &(&str, &str)| {
            let h = all.iter().find(|h| h.name == *name)?;
            Some(format!("[{pattern}, () => {{\n{}\n}}]", h.text))
        };
        self.doubles = format!("[{}]", DOUBLES.iter().filter_map(one).collect::<Vec<_>>().join(",\n"));
        self.engine.use_resources(all.into_iter().map(|h| Resource {
            name: h.name,
            aliases: h.aliases,
            kind: ResourceType::Mime(std::borrow::Cow::from(h.kind).into()),
            content: BASE64_STANDARD.encode(h.text),
            dependencies: h.dependencies,
            permission: if h.trusted { TRUSTED } else { PermissionMask::default() },
        }));
        Ok(())
    }

    /// Code for `page.js`: a list of [address pattern, function].
    pub fn doubles(&self) -> &str {
        &self.doubles
    }

    pub fn page(&self, url: &str) -> Page {
        let r = self.engine.url_cosmetic_resources(url);
        let mut hide: Vec<_> = r.hide_selectors.into_iter().collect();
        hide.sort();
        Page {
            hide,
            steps: r.procedural_actions.iter().filter_map(|s| serde_json::from_str(s).ok()).collect(),
            keep: r.exceptions.into_iter().collect(),
            script: if r.injected_script.is_empty() {
                String::new()
            } else {
                format!("(() => {{\nconst $SCRIPTLET_GLOBALS$ = {{}};\n{}\n}})();", r.injected_script)
            },
            generic: !r.generichide,
        }
    }

    pub fn more(&self, classes: &[String], ids: &[String], keep: &[String]) -> Vec<String> {
        let keep = keep.iter().cloned().collect();
        self.engine.hidden_class_id_selectors(classes, ids, &keep)
    }

    /// `kind` is what the address is used for: script, image, xmlhttprequest, subdocument, document, popup...
    pub fn check(&self, url: &str, page: &str, kind: &str) -> Verdict {
        // An opened window is looked at as both: lists use either word.
        let kinds: &[&str] = if kind == "popup" { &["popup", "document"] } else { &[kind] };
        for kind in kinds {
            let Ok(request) = Request::new(url, page, kind, "GET") else { continue };
            let r = self.engine.check_network_request(&request);
            if r.should_block() || r.redirect.is_some() {
                return Verdict { blocked: true, instead: r.redirect };
            }
        }
        Verdict::default()
    }
}
