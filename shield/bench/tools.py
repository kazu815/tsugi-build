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

# One tap, one video. A finger's events can't be made up as trusted, so those of the bench carry a mark.
code = (scripts / "youtube.js").read_text().replace("e.isTrusted", "(e.isTrusted || e.bench)")
def finger(level="off"):
    t = Tab(level); t.view.load_uri("http://www.youtube.com/home"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
    t.js(code + "\n0", WORLD)
    t.js('''globalThis.go=(type,C,at={})=>{const e=new C(type,{bubbles:type!=='mouseenter',cancelable:true,composed:true,clientX:100,clientY:100,...at});e.bench=true;if(/^touch/.test(type))Object.defineProperty(e,'touches',{value:at.none?[]:[{clientX:100+(at.dx||0),clientY:100}]});document.getElementById('s').dispatchEvent(e)};
        globalThis.down=()=>{go('pointerdown',PointerEvent,{pointerType:'touch'});go('touchstart',Event);go('touchend',Event,{none:true})};globalThis.point=()=>{for(const m of ['mouseover','mouseenter','mousemove'])go(m,MouseEvent)};0''', WORLD)
    return t
t = finger(); t.js("down();point();go('click',MouseEvent);0", WORLD); spin(0.9)
ok("ひと押しで1回だけ開き、かざした扱いにならない", t.js("[clicks,hovers]") == [1, 0], t.js("[clicks,hovers]"))
t = finger(); t.js("down();point();0", WORLD); spin(0.9)
ok("WebKitが押したことにしなかった時も開く", t.js("[clicks,hovers]") == [1, 0], t.js("[clicks,hovers]"))
t.js("go('click',MouseEvent);0", WORLD); spin(0.1); ok("遅れて届いた分は数えない", t.js("clicks") == 1, t.js("clicks"))
t = finger(); t.js("down();0", WORLD); spin(1.2)
ok("押したのに何も起きない時も開く", t.js("clicks") == 1, t.js("clicks")); spin(3.4)
ok("YouTubeが動かないままなら、動画のページを普通に開く", t.js("location.pathname+location.search") == "/watch?v=1", t.js("location.href"))
t = finger(); t.js("document.getElementById('s').innerHTML='<button>後で見る</button>';0"); t.js("document.querySelector('#s button').dispatchEvent(Object.assign(new MouseEvent('click',{bubbles:true,cancelable:true,composed:true}),{bench:true}));0", WORLD); spin(3.6)
ok("動画の上のボタンでは移らない", t.js("location.pathname") == "/home", t.js("location.pathname"))
t = finger(); t.js("go('pointerdown',PointerEvent,{pointerType:'touch'});go('touchstart',Event);go('touchmove',Event,{dx:40});go('touchend',Event,{none:true});point();0", WORLD); spin(0.9)
ok("指を滑らせただけでは開かない", t.js("clicks") == 0)
t = finger(); t.js("go('pointerdown',PointerEvent,{pointerType:'mouse'});point();0", WORLD); spin(0.9)
ok("マウスはそのまま", t.js("[clicks,hovers>0]") == [0, True], t.js("[clicks,hovers]"))
t = Tab(); t.view.load_uri("http://www.youtube.com/still"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(1.5)
ok("選んでいない動画は始めない", t.starts == 0, t.starts)
t = Tab(); t.view.load_uri("http://www.youtube.com/watch?v=7&still"); spin(8, lambda: not t.moving and not t.view.is_loading())
t.js("v.src='http://cdn.video-ima.com/v.mp4';v.style.cssText='width:640px;height:360px';0"); spin(2.5)
ok("選んだ動画が止まったままなら頼む", t.starts >= 1, [t.starts, t.js("[v.paused,v.readyState]")])
n = t.starts; ok("始まる", late(t, "tsugiStart()") is True and t.js("v.paused") is False); spin(1.6); t.js("v.pause();0"); spin(1.6)
ok("自分で止めた動画は始めない", t.starts <= n + 1 and t.js("v.paused") is True, [n, t.starts])

# A page must not find anything of Tsugi's.
ok("ページからTsugiに触れられない", t.js("typeof tsugiTools+typeof tsugiVideo+typeof DarkReader+(window.webkit&&webkit.messageHandlers&&webkit.messageHandlers.tsugi?'handler':'')") == "undefined" * 3)
print(f"\n{bad} failed"); sys.exit(bool(bad))
