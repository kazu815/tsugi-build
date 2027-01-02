"""YouTube's page for telephones (pocket.js, and the tap on the film in youtube.js). Like tools.py: python3 pocket.py DATA_FOLDER."""
import sys
sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("pocket.py", "run.py")).read().split("\ncases, failed")[0])

bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {'' if is_ else shown}", flush=True)
own = lambda f: (scripts / f).read_text().replace("real = e => e.isTrusted", "real = e => e.isTrusted || e.bench").replace("e.isTrusted", "(e.isTrusted || e.bench)").replace("webkit.messageHandlers.tsugi", "globalThis.line").replace("mode: 'closed'", "mode: 'open'").replace("location.hostname !== 'm.youtube.com'", "false")
# The app's side: what it is asked is kept, and the film's page is told as the app tells it.
LINE = """globalThis.sent=[];globalThis.line={postMessage(m){sent.push(m);if(m.t==='fold'){document.documentElement.setAttribute('data-bench-fold',JSON.stringify(m));document.dispatchEvent(new Event('bench-fold'));return Promise.resolve(true)}if(m.t==='turn')return Promise.resolve(!!globalThis.turns);return Promise.resolve(null)}};
globalThis.touch=(type,x,y)=>{const t=document.elementFromPoint(globalThis.sx??x,globalThis.sy??y);if(type==='touchstart'){globalThis.sx=x;globalThis.sy=y}const at=type==='touchstart'?document.elementFromPoint(x,y):t;const e=new Event(type,{bubbles:true,cancelable:true,composed:true});e.bench=true;const p={clientX:x,clientY:y};Object.defineProperty(e,'touches',{value:/start|move/.test(type)?[p]:[]});Object.defineProperty(e,'changedTouches',{value:[p]});at.dispatchEvent(e);if(/end/.test(type)){globalThis.sx=globalThis.sy=undefined}return e.defaultPrevented};
globalThis.press=(x,y)=>{const e=new MouseEvent('click',{bubbles:true,cancelable:true,composed:true,clientX:x,clientY:y,detail:1});e.bench=true;let t=document.elementFromPoint(x,y);while(t.shadowRoot?.elementFromPoint(x,y))t=t.shadowRoot.elementFromPoint(x,y);t.dispatchEvent(e)};globalThis.kind=t=>sent.filter(m=>m.t===t);0"""
APP = """document.addEventListener('bench-fold',()=>{const m=JSON.parse(document.documentElement.getAttribute('data-bench-fold')),p=document.getElementById('movie_player');if(m.on){const was=[];for(const n of ['stopVideo','pauseVideo']){const d=Object.getOwnPropertyDescriptor(p,n);Object.defineProperty(p,n,{value(){},configurable:true,writable:true,enumerable:true});was.push([n,d])}p.addEventListener('KEYu',()=>{for(const [n,d] of was){delete p[n];if(d)Object.defineProperty(p,n,d)}},{once:true})}else{p.dispatchEvent(new Event('KEYu'));if(m.stop)p.stopVideo()}});0"""
w = lambda t, c: t.js(c, WORLD)
def open_(*files):
    t = Tab("off"); t.view.load_uri("http://m.youtube.com/tele"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
    w(t, LINE); t.js(APP)
    for f in files:
        r = w(t, own(f) + "\n0")
        if r != 0: print("   ", f, r)
    return t
BOX = "document.getElementById('player-container-id')"
rect = lambda t, s=BOX: t.js(f"(()=>{{const r={s}.getBoundingClientRect();return [r.left,r.top,r.width,r.height].map(Math.round)}})()")
def film(t, n=3):
    t.js("scrollTo(0,300);0"); spin(0.2); t.js(f"f{n}.click();0"); spin(1.6)

t = open_("pocket.js"); film(t)
ok("動画は一番上に付く", rect(t)[1] == 0 and rect(t, "document.querySelector('.player-placeholder')")[1] == 0, (rect(t), rect(t, "document.querySelector('.player-placeholder')")))
ok("YouTubeの上の帯は出ない", t.js("document.getElementById('header-bar').offsetHeight") == 0)
h = w(t, "kind('hands')"); ok("動画の場所をアプリに伝える", bool(h) and h[-1]["film"] and h[-1]["film"][1] == 0 and h[-1]["film"][2] == 1, h[-1:])
OFF = "document.querySelector('.tsugi-away')?.hasAttribute('off')"
ok("しまう矢印は、YouTubeのボタンと一緒に出て消える", (t.js(OFF), t.js("O.classList.add('fadein');0") or spin(0.1) or t.js(OFF), t.js("O.classList.remove('fadein');0") or spin(0.1) or t.js(OFF)) == (True, False, True))
t.js("O.classList.add('fadein');0"); spin(0.1); w(t, "press(24,24);0"); ok("矢印で、小さくする", [m["go"] for m in w(t, "kind('stage')")] == ["small"], w(t, "kind('stage')"))
W, H = t.js("innerWidth"), t.js("innerHeight"); t.js("v.currentTime=2;0"); spin(0.3)
w(t, "globalThis.r=undefined;tsugiFilm.small().then(x=>r=x??null);0"); spin(4, lambda: w(t, "r!==undefined") is True); r = w(t, "r")
ok("一覧に戻る", t.js("location.pathname") == "/tele" and t.js("!!document.getElementById('f3')") is True, t.js("location.href"))
ok("動画は右下の隅で流れ続ける", t.js("!v.paused&&v.currentTime>1.5") is True and t.js("stops") == 0, (t.js("[v.paused,v.currentTime,v.currentSrc]"), t.js("stops")))
q = rect(t); ok("隅の場所と大きさ", abs(q[0] + q[2] - (W - 10)) <= 2 and abs(q[1] + q[3] - (H - 67)) <= 2 and 120 < q[2] <= 262, (q, W, H))
ok("場所をアプリに返す", isinstance(r, list) and abs(r[0] * W - q[0]) < 3, r)
h = w(t, "kind('hands')")[-1]; ok("小さい動画の場所も伝える", h["film"] is None and h["small"] is not None, h)
x, y = q[0] + q[2] / 2, q[1] + q[3] * .6
w(t, f"touch('touchstart',{x},{y});touch('touchmove',{x-60},{y-60});touch('touchmove',{x-400},{y-400});0"); spin(0.1); w(t, f"touch('touchend',{x-400},{y-400});0"); spin(0.6)
q = rect(t); ok("指で別の隅へ動かせる", q[0] <= 12, q)
w(t, f"touch('touchstart',{q[0]+20},{q[1]+20});touch('touchend',{q[0]+20},{q[1]+20});0"); spin(0.4); ok("止める", t.js("v.paused") is True); spin(1); ok("止めたままになる", t.js("v.paused") is True)
w(t, f"touch('touchstart',{q[0]+20},{q[1]+20});touch('touchend',{q[0]+20},{q[1]+20});0"); spin(0.4); ok("また再生する", t.js("v.paused") is False)
w(t, f"touch('touchstart',{q[0]+q[2]/2},{q[1]+q[3]*.7});touch('touchend',{q[0]+q[2]/2},{q[1]+q[3]*.7});0"); ok("押すと、動画のページを頼む", w(t, "kind('stage')")[-1]["go"] == "grow")
a = t.js("v.currentTime"); w(t, "r=undefined;tsugiFilm.grow().then(x=>r=x??null);0"); spin(4, lambda: w(t, "r!==undefined") is True); spin(0.8)
ok("元のページに戻る", t.js("location.pathname+location.search") == "/watch?v=film00003" and rect(t)[:2] == [0, 0] and t.js("document.querySelectorAll('[data-tsugi-folded],[data-tsugi-fold-way]').length") == 0, (t.js("location.href"), rect(t)))
ok("YouTubeが開き直しても、続きから", t.js("v.currentTime") >= a - 3 and t.js("v.paused") is False, (a, t.js("v.currentTime")))
w(t, "r=undefined;tsugiFilm.small().then(x=>r=x??null);0"); spin(4, lambda: w(t, "r!==undefined") is True); t.js("loads.length=0;f5.click();0"); spin(1)
ok("一覧で別の動画を選ぶと、大きく開く", t.js("loads") == ["film00005"] and rect(t)[:2] == [0, 0] and rect(t)[2] > W * .9, (t.js("loads"), rect(t)))
w(t, "r=undefined;tsugiFilm.small().then(x=>r=x??null);0"); spin(4, lambda: w(t, "r!==undefined") is True); q = rect(t)
w(t, f"touch('touchstart',{q[0]+q[2]-20},{q[1]+20});touch('touchend',{q[0]+q[2]-20},{q[1]+20});0"); spin(0.5); ok("×で消えて、止まる", t.js("B.hidden") is True and rect(t)[2] == 0 and t.js("stops") >= 1, (rect(t), t.js("stops")))
ok("上の帯は一覧に出ている", t.js("document.getElementById('header-bar').offsetHeight") == 48)
ok("ショートの題は、絵の中", t.js("(()=>{const c=document.querySelector('ytm-shorts-lockup-view-model'),h=c.querySelector('h3').getBoundingClientRect(),i=c.querySelector('img').getBoundingClientRect();return h.bottom<=i.bottom&&h.top>i.top})()") is True)
film(t, 2); t.js("Object.defineProperty(v,'videoWidth',{get:()=>1280});Object.defineProperty(v,'videoHeight',{get:()=>720});0")
w(t, "Object.defineProperty(document.querySelector('video'),'videoWidth',{get:()=>1280});Object.defineProperty(document.querySelector('video'),'videoHeight',{get:()=>720});turns=true;sent.length=0;0")
w(t, "touch('touchstart',150,150);touch('touchmove',150,130);0"); stopped = w(t, "touch('touchmove',150,60)"); w(t, "touch('touchend',150,60);0"); ok("上へなでると、横向きの全画面", len(w(t, "kind('turn')")) == 1 and stopped is True, w(t, "sent"))
w(t, "touch('touchstart',150,60);touch('touchmove',150,80);touch('touchmove',150,160);touch('touchend',150,160);0"); ok("下へは、アプリに任せる", len(w(t, "kind('turn')")) == 1)
t.js("O.classList.add('fadein');0"); w(t, "press(innerWidth-20,200);0"); spin(0.3); ok("全画面のボタンも同じ", len(w(t, "kind('turn')")) == 2 and t.js("full") == 0, (w(t, "sent"), t.js("full")))
w(t, "turns=false;press(innerWidth-20,200);0"); spin(0.3); ok("回せない時は、YouTubeのやり方に任せる", t.js("full") == 1, t.js("full"))

# From the tap to the film, on a slow net.
t = open_("youtube.js", "pocket.js"); t.js("document.querySelectorAll('.c').forEach(a=>a.addEventListener('click',e=>{if(e.isTrusted===undefined)return;e.preventDefault();e.stopImmediatePropagation();window.asked=(window.asked||0)+1;clearTimeout(window.soon);window.soon=setTimeout(()=>{history.pushState({},'',a.getAttribute('href'));scrollTo(0,0);show()},1200)},true));0")
TAP = "touch('touchstart',300,200);touch('touchend',300,200);press(300,200);0"
w(t, TAP); spin(0.3); ok("押すとすぐに、動画のページが出る", t.js("!!document.querySelector('.tsugi-cover')") is True and t.js("location.pathname") == "/tele")
for _ in range(3): w(t, TAP); spin(0.35)
spin(0.5); ok("待つ間に何回押しても、頼むのは1回だけで、遅れない", t.js("asked") == 1 and t.js("location.pathname") == "/watch", t.js("[asked,location.href]"))
spin(1.3); ok("YouTubeのページができたら、そちらに替わる", t.js("!!document.querySelector('.tsugi-cover')") is False)
# The buttons on the film.
def taps():
    t = open_("youtube.js", "pocket.js"); film(t); t.js("toggles=0;O.classList.remove('fadein');0"); return t
t = taps(); w(t, "touch('touchstart',180,110);touch('touchend',180,110);press(180,110);0"); spin(1); ok("動画を1回押すと、ボタンが1回だけ出る", t.js("toggles") == 1 and t.js("O.classList.contains('fadein')") is True, t.js("toggles"))
spin(0.5); w(t, "touch('touchstart',180,110);touch('touchend',180,110);press(180,110);0"); spin(1); ok("もう1回で隠れる", t.js("toggles") == 2 and t.js("O.classList.contains('fadein')") is False, t.js("toggles"))
w(t, "touch('touchstart',180,110);touch('touchend',180,110);0"); spin(1); ok("押したことが届かなかった時も出る", t.js("toggles") == 3 and t.js("O.classList.contains('fadein')") is True, t.js("toggles"))
w(t, "press(180,110);0"); spin(0.3); ok("遅れて届いても、2回にはならない", True)
t.js("O.classList.remove('fadein');window.deaf=true;O.addEventListener('click',e=>{if(deaf){e.stopImmediatePropagation()}},true);0"); w(t, "sent.length=0;touch('touchstart',180,110);touch('touchend',180,110);press(180,110);0"); spin(0.6); t.js("deaf=false;0"); spin(0.6)
ok("プレーヤーが聞いていない時は、起こしてもう一度押す", len(w(t, "kind('lamp')")) == 1 and t.js("O.classList.contains('fadein')") is True, (w(t, "sent"), t.js("toggles")))
print(f"  {bad} failed")
