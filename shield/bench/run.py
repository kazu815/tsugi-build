"""Runs the made-up sites through the same rules, scripts and decisions the app uses, in WebKit
for Linux: python3 run.py DATA_FOLDER [part of a name]. Needs an X display and xdotool."""
import ctypes, json, os, pathlib, random, subprocess, sys, threading, time
import gi
gi.require_version("WebKit", "6.0"); gi.require_version("Gtk", "4.0"); gi.require_version("GdkX11", "4.0")
from gi.repository import GLib, Gtk, WebKit, JavaScriptCore as JSC, GdkX11
import server

here = pathlib.Path(__file__).parent
scripts = here / "../../ios/Web"
lib = ctypes.CDLL(str(here / "../target/release/libtsugi_shield.so"))
for f in ("open", "build", "page", "more", "check", "move", "site", "doubles"): getattr(lib, "tsugi_shield_" + f).restype = ctypes.c_void_p
def call(name, *a):
    p = getattr(lib, "tsugi_shield_" + name)(*[x.encode() if isinstance(x, str) else ctypes.c_void_p(x) for x in a])
    s = ctypes.string_at(p).decode(); lib.tsugi_shield_free(ctypes.c_void_p(p)); return s

data = pathlib.Path(sys.argv[1]).resolve(); want = sys.argv[2] if len(sys.argv) > 2 else ""
shield = lib.tsugi_shield_open(str(data).encode())
port = 8200 + random.randrange(700)
threading.Thread(target=server.Server(("127.0.0.1", port), server.Proxy).serve_forever, daemon=True).start()
loop = GLib.MainContext.default()
def spin(seconds=None, until=None):
    end = time.time() + (seconds or 20)
    while time.time() < end and not (until and until()):
        if not loop.iteration(False): time.sleep(0.004)

# The rules, compiled as on the iPad.
store = WebKit.UserContentFilterStore.new(str(data / "compiled"))
filters, t = [], time.time()
for f in sorted(data.glob("rules-*.json")):
    name = f"{f.stem}-{int(f.stat().st_mtime * 1000)}"
    def loaded(s, r):
        try: filters.append(s.load_finish(r))
        except GLib.Error: s.save(name, GLib.Bytes.new(f.read_bytes()), None, saved)
    def saved(s, r): filters.append(s.save_finish(r))
    n = len(filters); store.load(name, None, loaded); spin(200, lambda: len(filters) > n)
print(f"rules ready in {time.time() - t:.1f} s")

net = WebKit.NetworkSession.new_ephemeral()
net.set_proxy_settings(WebKit.NetworkProxyMode.CUSTOM, WebKit.NetworkProxySettings.new(f"http://127.0.0.1:{port}", None))
FRAMES = ("unknown-widgets.com", "ad.doubleclick.net")
WORLD = "tsugi"
window = Gtk.Window(default_width=1000, default_height=760, decorated=False); window.present()

PACE = [1]
class Tab:
    def __init__(self, level="strong"):
        self.level, self.url, self.said, self.windows, self.touched, self.thin, self.tally, self.wall, self.moving = level, "", [], 0, None, False, {}, False, True
        self.touched_at = 0; self.video = None; self.hits = 0; self.starts = 0; self.aimed = None; self.log = []; self.key = "k" + str(random.random())[2:]
        self.ucm = WebKit.UserContentManager()
        if level != "off":
            for f in filters: self.ucm.add_filter(f)
        self.ucm.register_script_message_handler_with_reply("tsugi", WORLD)
        self.ucm.connect("script-message-with-reply-received::tsugi", self.message)
        s = WebKit.Settings(enable_developer_extras=False, javascript_can_open_windows_automatically=True, media_playback_requires_user_gesture=False)
        self.view = WebKit.WebView(user_content_manager=self.ucm, network_session=net, settings=s)
        self.view.connect("decide-policy", self.decide); self.view.connect("create", self.create)
        self.view.connect("load-changed", self.changed)
        window.set_child(self.view)
    def changed(self, v, e):
        if e == WebKit.LoadEvent.COMMITTED: self.url, self.moving, self.thin = v.get_uri(), False, False
    def equip(self, url):
        self.ucm.remove_all_scripts()
        if self.level == "off": return
        conf = {"key": self.key, "level": self.level, "allowed": [], "site": call("site", url)}
        def add(text, world):
            a = (text, WebKit.UserContentInjectedFrames.ALL_FRAMES, WebKit.UserScriptInjectionTime.START)
            self.ucm.add_script(WebKit.UserScript.new_for_world(*a, world, None, None) if world else WebKit.UserScript.new(*a, None, None))
        for f, w in (("page.js", None), ("shield.js", WORLD), ("youtube.js", WORLD), ("tube.js", WORLD), ("video.js", WORLD), ("rapid.js", WORLD), ("hold.js", WORLD), ("watch.js", WORLD), ("sound.js", None)):
            add((scripts / f).read_text().replace("/*CONF*/{}", json.dumps(conf)).replace("/*DOUBLES*/[]", call("doubles", shield)), w)
        page = json.loads(call("page", shield, url))
        if page["script"]: add(page["script"], None)
    def judge(self, action, window):
        kinds = {WebKit.NavigationType.LINK_CLICKED: "link", WebKit.NavigationType.FORM_SUBMITTED: "form", WebKit.NavigationType.BACK_FORWARD: "back", WebKit.NavigationType.RELOAD: "reload"}
        kind = kinds.get(action.get_navigation_type(), "script")
        if window: kind = "tab" if kind == "link" else "window"  # a form sent into a new window is a window
        to = action.get_request().get_uri()
        r = json.loads(call("move", shield, json.dumps({"to": to, "from": self.url, "kind": kind, "touched": self.touched if time.time() - self.touched_at < 1.5 else None,
            "thin": self.thin, "redirect": action.is_redirect(), "level": self.level, "allowed": []})))
        if r["do"] != "allow": self.said.append((r["do"], r["why"], to))
        return r["do"] == "allow"
    def decide(self, v, d, t):
        if t == WebKit.PolicyDecisionType.RESPONSE: return False
        action = d.get_navigation_action(); to = action.get_request().get_uri()
        if t == WebKit.PolicyDecisionType.NEW_WINDOW_ACTION: d.use() if self.judge(action, True) else d.ignore(); return True
        if to.startswith("about:") or any(f"//{h}/" in to for h in FRAMES) or to.endswith("/inner"): d.use(); return True
        if not self.url or self.judge(action, False): self.equip(to); d.use()
        else: d.ignore()
        return True
    def create(self, v, a): self.windows += 1; return None
    def message(self, ucm, value, reply):
        m, out = json.loads(value.to_json(0)), None
        if m["t"] == "hello": out = json.loads(call("page", shield, m["url"])); out.pop("script")
        elif m["t"] == "names": out = json.loads(call("more", shield, json.dumps(m)))
        elif m["t"] == "ad":
            out = json.loads(call("check", shield, m["url"], self.url, m["kind"])); i = out.pop("instead")
            if i and i.startswith("data:application/javascript;base64,"):
                import base64; code = base64.b64decode(i.split(",")[1]).decode()
                self.view.evaluate_javascript(code, -1, None, None, None, None)
        elif m["t"] == "touch": self.touched, self.touched_at, self.thin = m["href"], time.time(), m["thin"]
        elif m["t"] == "page": self.thin = m["thin"]
        elif m["t"] == "window": self.said.append(("stop", "window", m["to"]))
        elif m["t"] == "start": self.starts += 1
        elif m["t"] == "video": self.video = m["state"]
        elif m["t"] == "pace":
            if "set" in m: PACE[0] = m["set"]
            else: out = PACE[0]
        elif m["t"] == "rapid": self.hits += m["hits"]
        elif m["t"] == "aim": self.aimed = (m["x"], m["y"])
        elif m["t"] == "wall": self.wall = True
        elif m["t"] in ("film", "pictures"): self.log.append(m)
        elif m["t"] == "count":
            for k, n in m["tally"].items(): self.tally[k] = self.tally.get(k, 0) + n
        reply.return_value(JSC.Value.new_from_json(value.get_context(), json.dumps(out)))
        return True
    def js(self, code, world=None):
        out = []
        def done(v, r):
            try: out.append(json.loads(v.evaluate_javascript_finish(r).to_json(0) or "null"))
            except GLib.Error as e: out.append(e.message)
        self.view.evaluate_javascript(code, -1, world, None, None, done); spin(5, lambda: out); return out[0] if out else None

def tap(x, y):
    xid = window.get_surface().get_xid()
    p = subprocess.Popen(["xdotool", "mousemove", "--window", str(xid), str(x), str(y), "click", "1"]); spin(3, lambda: p.poll() is not None); spin(0.35)

def run(c, level="strong"):
    tab = Tab(level); at = c["at"]; tab.view.load_uri("http://" + at + ("" if "/" in at else "/"))
    spin(8, lambda: not tab.moving and not tab.view.is_loading()); spin(c.get("wait", 0.7))
    bad = []
    if c.get("tap"): tap(300, 250); spin(c.get("wait_after", 0.5))
    def true(js, what):
        r = tab.js(f"(()=>{{try{{return !!({js})}}catch(e){{return String(e)}}}})()")
        if r is not True: bad.append(f"{what}: {r}")
    if "gone" in c: true(f"!document.querySelector('{c['gone']}')", "still there")
    if "flat" in c: true(f"(e=>!e||e.getClientRects().length===0)(document.querySelector('{c['flat']}'))", "still takes room")
    if "js" in c: true(c["js"], "check")
    if "title" in c and (t := tab.js("document.title")) != c["title"]: bad.append(f"title {t}")
    if tab.windows != c.get("windows", 0): bad.append(f"{tab.windows} windows")
    if bool(c.get("wall")) != tab.wall: bad.append(f"wall {tab.wall}")
    if c["kind"] != "壊さないこと" and "casino" in (tab.url or ""): bad.append("went to the ad")
    return bad, tab

cases, failed, kind = json.loads((here / "cases.json").read_text()), 0, None
part, parts = map(int, os.environ.get("SHARE", "0/1").split("/"))
for i, c in enumerate(cases):
    if i % parts != part: continue
    if want not in c["name"] + c["at"] + c["kind"]: continue
    if c["kind"] != kind: kind = c["kind"]; print(f"\n{kind}")
    bad, tab = run(c, os.environ.get("LEVEL", "strong")); failed += bool(bad)
    print(f"  {'NG' if bad else 'OK'}  {c['name']}" + (f"   <- {'; '.join(bad)}  said {tab.said} tally {tab.tally}" if bad else ""), flush=True)
print(f"\n{failed} failed"); sys.exit(bool(failed))
