"""The speed ring, the reader, the picker, the dark page and the translator's texts, in the same
bench as run.py: python3 tools.py DATA_FOLDER."""
import sys
sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("tools.py", "run.py")).read().split("\ncases, failed")[0])

bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {'' if is_ else shown}", flush=True)
def open_(at, wait=1.0, dark=False):
    t = Tab(); t.view.load_uri(f"http://{at}/"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(wait); return t
def late(t, code):
    t.js("globalThis.r=undefined;Promise.resolve(" + code + ").then(x=>r=x,e=>r=String(e));0", WORLD); spin(3, lambda: t.js("globalThis.r!==undefined", WORLD) is True); return t.js("globalThis.r", WORLD)
load = lambda t, *f: t.js("\n".join((scripts / x).read_text() for x in f) + "\n0", WORLD)

t = open_("ok-player.com")
t.js("v.setAttribute('disablepictureinpicture','');v.play();0"); spin(1.5)
ok("動画を見つける", t.video and t.video["playing"], t.video)
ok("小窓の禁止を外す", t.js("v.hasAttribute('disablepictureinpicture')") is False)
for r in (0.25, 2, 5):
    t.js(f"tsugiVideo.rate({r})", WORLD); a = t.js("[v.currentTime,performance.now()]"); spin(1.2); b = t.js("[v.currentTime,performance.now()]")
    real = (b[0] - a[0]) / (b[1] - a[1]) * 1000
    ok(f"{r}倍速（実測 {real:.2f}）", abs(real - r) < r * 0.25 + 0.1, real)
t.js("v.playbackRate=1;0"); spin(0.5); ok("サイトが速度を戻しても保つ", t.js("v.playbackRate") == 5)
t.js("tsugiVideo.skip(10)", WORLD); t.js("tsugiVideo.loop()", WORLD); spin(0.3); ok("繰り返し", t.js("v.loop") is True)
t.js("tsugiVideo.toggle()", WORLD); spin(0.4); ok("止める", t.js("v.paused") is True)

t = open_("native-feed.com"); load(t, "tools.js")
t.js("tsugiTools.pick(true)", WORLD); tap(120, 60); spin(0.2)
t.js("tsugiTools.wider()", WORLD); s = t.js("tsugiTools.take()", WORLD)
ok(f"選んで消す（{s}）", bool(s) and t.js(f"[...document.querySelectorAll({json.dumps(s)})].length===1&&document.querySelector({json.dumps(s)}).offsetHeight===0") is True)
t.js("tsugiTools.pick(false)", WORLD)

t = open_("banner-script.com"); load(t, "third/Readability.js", "tools.js")
a = t.js("tsugiTools.read()", WORLD); ok("リーダー表示", isinstance(a, dict) and "山の天気" in a["body"] and "adsbygoogle" not in a["body"], a)
g = t.js("tsugiTools.gather()", WORLD); t.js(f"tsugiTools.put({g['from']},{json.dumps(['TRANSLATED'] * len(g['texts']))})", WORLD)
ok("訳文に置き換える", "TRANSLATED" in t.js("document.body.innerText") and "山の天気" not in t.js("document.body.innerText"))
t.js("""document.head.insertAdjacentHTML('beforeend','<link rel="shortcut icon" href="https://a.test/s.ico" sizes="16x16"><link rel="icon" href="https://a.test/v.svg"><link rel="icon" sizes="96x96" href="https://a.test/96.png"><link rel="apple-touch-icon" href="https://a.test/t.png"><link rel="icon" href="http://a.test/open.png"><link rel="mask-icon" href="https://a.test/m.png">');0""")
i = t.js("tsugiTools.icons()", WORLD); ok("サイトのアイコン", i == ["https://a.test/96.png", "https://a.test/t.png", "https://a.test/s.ico"], i)
t.js("tsugiTools.original()", WORLD); ok("原文に戻す", "山の天気" in t.js("document.body.innerText"))

load(t, "third/darkreader.js", "dark.js"); spin(1)
c = t.js("getComputedStyle(document.body).backgroundColor"); ok(f"暗い表示（{c}）", sum(int(x) for x in __import__("re").findall(r"\d+", c)[:3]) < 160, c)

# A page must not find anything of Tsugi's.
ok("ページからTsugiに触れられない", t.js("typeof tsugiTools+typeof tsugiVideo+typeof DarkReader+(window.webkit&&webkit.messageHandlers&&webkit.messageHandlers.tsugi?'handler':'')") == "undefined" * 3)
print(f"\n{bad} failed"); sys.exit(bool(bad))
