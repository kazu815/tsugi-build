"""How fast a site's own clock really goes with speed.js. Like tools.py: python3 tempo.py DATA_FOLDER."""
import sys
sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("tempo.py", "run.py")).read().split("\ncases, failed")[0])

bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {shown}", flush=True)
class Quick(Tab):
    def __init__(self, rate): self.rate = rate; super().__init__("off")
    def equip(self, url):
        self.ucm.remove_all_scripts()
        def add(text, world):
            a = (text, WebKit.UserContentInjectedFrames.ALL_FRAMES, WebKit.UserScriptInjectionTime.START)
            self.ucm.add_script(WebKit.UserScript.new_for_world(*a, world, None, None) if world else WebKit.UserScript.new(*a, None, None))
        if self.rate: add((scripts / "speed.js").read_text().replace("/*TEMPO*/{}", json.dumps({"key": "k", "rate": self.rate})), None)
        add(f"globalThis.tsugiTempo={self.rate or 1};", WORLD); add((scripts / "video.js").read_text(), WORLD)
def go(at, rate):
    t = Quick(rate); t.equip(f"http://{at}"); t.view.load_uri(f"http://{at}"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.6); return t
look = lambda t: (t.js("performance.now()", WORLD), json.loads(t.js("state()")))
def measure(t, s=4):
    a, x = look(t); spin(s); b, y = look(t); real = b - a
    f = lambda k, per: round((y[k] - x[k]) * per / real, 2)
    return {"時計": f("date", 1), "performance": f("perf", 1), "放置(Date)": f("idle", 1000), "コマ": round((y["frames"] - x["frames"]) / (real / 1000), 1), "10ms": f("short", 10), "200ms": f("long", 200), "50msの連続": f("chain", 50),
            "CSS": f("css", 1) if y.get("css") else None, "animate": f("waapi", 1), "worker": f("worker", 100) if y["worker"] > 0 else y["worker"], "iframe": f("frame", 100), "戻り": y["back"]}
one = None
for rate in (None, 1, 2, 5, 0.5, 1.5):
    t = go("ok-player.com/tempo", rate); m = measure(t); print("   ", rate or "なし", m, flush=True)
    if rate is None: one = m; continue
    near = lambda v, w=0.12: v is not None and abs(v - rate) <= rate * w
    ok(f"×{rate}: 時計", near(m["時計"], .05) and near(m["performance"], .05)); ok(f"×{rate}: 放置", near(m["放置(Date)"]))
    ok(f"×{rate}: 待ち時間", near(m["200ms"], .15) and near(m["50msの連続"], .25)); ok(f"×{rate}: 短い待ち時間", near(m["10ms"], .25)); ok(f"×{rate}: コマで進むゲーム", near(m["コマ"] / one["コマ"], .2)); ok(f"×{rate}: CSS", near(m["CSS"]) and near(m["animate"]))
    ok(f"×{rate}: worker", near(m["worker"], .2)); ok(f"×{rate}: iframe", near(m["iframe"], .2)); ok(f"×{rate}: 時刻は戻らない", m["戻り"] == 0)
t = go("ok-player.com/tempo", 2); a = look(t)[1]; t.js("document.dispatchEvent(new CustomEvent('kt',{detail:5}));0", WORLD); b = look(t)[1]; m = measure(t)
ok("途中で変えても時刻は飛ばない", 0 <= b["date"] - a["date"] < 400 and 4.5 < m["時計"] < 5.4 and 4.2 < m["200ms"] < 5.6 and 4 < m["worker"] < 5.6, (b["date"] - a["date"], m))
t.js("document.dispatchEvent(new CustomEvent('kt',{detail:1}));0"); m = measure(t); ok("×1に戻せる", .95 < m["時計"] < 1.05 and .85 < m["200ms"] < 1.15, m)
t = go("ok-player.com/film", 3); spin(2); v = lambda: t.js("document.querySelector('video').playbackRate"); ok("動画も同じ倍率", v() == 3, v()); t.js("tsugiVideo.rate(2)", WORLD); spin(.5); ok("動画の倍速とは掛け算", v() == 6, v())
t.js("tsugiVideo.tempo(5)", WORLD); t.js("tsugiVideo.rate(5)", WORLD); spin(.5); ok("掛けて16倍より上にはしない", v() == 16, v())
print(f"\n{bad} failed"); sys.exit(bool(bad))
