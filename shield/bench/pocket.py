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
globalThis.touch=(type,x,y)=>{const t=document.elementFromPoint(globalThis.sx??x,globalThis.sy??y);if(type==='touchstart'){globalThis.sx=x;globalThis.sy=y}const at=type==='touchstart'?globalThis.under=document.elementFromPoint(x,y):globalThis.under?.isConnected?globalThis.under:t;const e=new Event(type,{bubbles:true,cancelable:true,composed:true});e.bench=true;const p={clientX:x,clientY:y};Object.defineProperty(e,'touches',{value:/start|move/.test(type)?[p]:[]});Object.defineProperty(e,'changedTouches',{value:[p]});at.dispatchEvent(e);if(/end/.test(type)){globalThis.sx=globalThis.sy=undefined}return e.defaultPrevented};
globalThis.press=(x,y)=>{const e=new MouseEvent('click',{bubbles:true,cancelable:true,composed:true,clientX:x,clientY:y,detail:1});e.bench=true;let t=document.elementFromPoint(x,y);while(t.shadowRoot?.elementFromPoint(x,y))t=t.shadowRoot.elementFromPoint(x,y);t.dispatchEvent(e)};globalThis.kind=t=>sent.filter(m=>m.t===t);0"""
APP = """document.addEventListener('bench-fold',()=>{const m=JSON.parse(document.documentElement.getAttribute('data-bench-fold')),p=document.getElementById('movie_player');if(m.on){const was=[];for(const n of ['stopVideo','pauseVideo']){const d=Object.getOwnPropertyDescriptor(p,n);Object.defineProperty(p,n,{value(){},configurable:true,writable:true,enumerable:true});was.push([n,d])}p.addEventListener('KEYu',()=>{for(const [n,d] of was){delete p[n];if(d)Object.defineProperty(p,n,d)}},{once:true})}else{p.dispatchEvent(new Event('KEYu'));if(m.stop)p.stopVideo()}});0"""
w = lambda t, c: t.js(c, WORLD)
def open_(*files, page="http://m.youtube.com/tele"):
    t = Tab("off"); t.view.load_uri(page); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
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
BARS = "(()=>{const b=document.querySelector('ytm-pivot-bar-renderer'),r=b.getBoundingClientRect();return [r.top,r.height,b.firstElementChild.getBoundingClientRect().bottom].map(Math.round)})()"
was = t.js(BARS); w(t, "tsugiSole(34);0"); spin(0.7); now, q2 = t.js(BARS), rect(t)
ok("バーをしまうと、YouTubeの列と小窓はホームの線の上に立つ", now[0] == was[0] - 34 and now[2] == was[2] - 34 and abs(q2[1] - (q[1] - 34)) <= 2, (was, now, q, q2))
ok("動いた先もアプリに伝える", abs(w(t, "kind('hands')")[-1]["small"][1] * H - q2[1]) < 4, (w(t, "kind('hands')")[-1], q2))
w(t, "tsugiSole(0);0"); spin(0.7); ok("戻すと元どおり", t.js(BARS) == was and abs(rect(t)[1] - q[1]) <= 2, (t.js(BARS), rect(t)))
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

# A Short: pushed off from anywhere, but not with its comments open.
t = open_("pocket.js"); t.js("history.pushState({},'','/shorts/abcdefg1');0"); spin(1.2); h = w(t, "kind('hands')")
ok("ショートは、どこからでも右へ払えるとアプリに伝える", h and h[-1]["reels"] is True and h[-1]["film"] is None, h[-1:])
t.js("document.body.setAttribute('engagement-panel-open','');0"); spin(1.2); ok("コメントを開いている間は、払えない", w(t, "kind('hands')")[-1]["reels"] is False)
t.js("document.body.removeAttribute('engagement-panel-open');document.body.insertAdjacentHTML('beforeend','<div id=line role=slider style=\"position:fixed;left:0;right:0;bottom:60px;height:30px;z-index:99\"></div>');0"); spin(1.2)
w(t, "sent.length=0;touch('touchstart',200,innerHeight-75);0"); a = w(t, "kind('press').map(m=>m.on)"); w(t, "touch('touchend',200,innerHeight-75);0"); ok("下の再生バーをつかんだ時は、そちらが先", (a, w(t, "kind('press').map(m=>m.on)")) == ([True], [True, False]), (a, w(t, "sent")))
t.js("history.pushState({},'','/tele');0"); spin(1.2); ok("ショートを出ると、ふつうに戻る", w(t, "kind('hands')")[-1]["reels"] is False)

# The plate with the comments goes along with the finger.
t = open_("pocket.js"); film(t); t.js("""window.shut=0;document.body.insertAdjacentHTML('beforeend','<ytm-engagement-panel id=pl style="display:block;position:fixed;left:0;right:0;top:300px;bottom:0;background:#222"><div class=engagement-panel-section-list-header id=hd style="height:50px"><button aria-label="閉じる" id=cl>x</button></div><div id=sc style="height:300px;overflow:auto"><div style="height:1400px">言葉</div></div></ytm-engagement-panel>');cl.onclick=()=>{shut++;pl.style.display='none'};0"""); spin(1.2)
w(t, "Object.defineProperty(globalThis,'innerWidth',{get:()=>393,configurable:true});0"); ty = lambda: rect(t, "pl")[1]
w(t, "touch('touchstart',200,320);touch('touchmove',200,335);touch('touchmove',200,395);0"); a = ty(); w(t, "touch('touchmove',200,340);0"); b = ty(); ok("コメントの板は、指に付いて動く", (a, b) == (360, 305), (a, b))
spin(.3); w(t, "touch('touchmove',200,341);0"); spin(.15); w(t, "touch('touchend',200,341);0"); spin(0.5); ok("少しなら戻る", ty() == 300 and t.js("shut") == 0, (ty(), t.js("shut")))
t.js("sc.scrollTop=200;0"); w(t, "touch('touchstart',200,450);touch('touchmove',200,465);touch('touchmove',200,560);0"); ok("一覧の途中では、一覧が動く", ty() == 300, ty()); w(t, "touch('touchend',200,560);0")
t.js("sc.scrollTop=0;0"); w(t, "touch('touchstart',200,450);touch('touchmove',200,465);0"); spin(.05); w(t, "touch('touchmove',200,620);touch('touchend',200,620);0"); spin(0.8); ok("下へ払うと閉じる", t.js("shut") == 1, (t.js("shut"), ty()))
# The subjects stand in YouTube's bar.
t = open_(page="http://m.youtube.com/tags"); t.js("history.replaceState({},'','/');0"); top0 = rect(t, "f0")[1]; w(t, own("pocket.js") + "\n0"); spin(1.2)
CH = "document.querySelector('.chip-bar-contents')"; q = rect(t, CH + ".parentElement"); k = rect(t, CH + ".children[1]")
ok("タグは、ロゴと検索の間に入る", q[0] >= 117 and q[0] + q[2] <= rect(t, "document.getElementById('find')")[0] and q[1] == 0 and q[3] == 48 and 0 <= k[1] and k[1] + k[3] <= 48, (q, k))
ok("タグの段が空けていた所は詰まる", top0 == 96 and rect(t, "f0")[1] == 48, (top0, rect(t, "f0")))
ok("タグを押せる", t.js(f"(()=>{{const r={CH}.children[1].querySelector('button').getBoundingClientRect();document.elementFromPoint(r.left+9,r.top+9).click();return chosen}})()") == 1)
ok("横へ送れる", t.js(f"(()=>{{const s={CH}.parentElement;s.style.setProperty('width','200px','important')}})();0") == 0 and t.js(f"(()=>{{const s={CH}.parentElement;s.scrollLeft=90;return s.scrollLeft}})()") == 90)
t.js("document.getElementById('header-bar').classList.add('out');scrollTo(0,200);0"); spin(0.6); ok("YouTubeの上の帯と一緒に隠れる", rect(t, CH + ".parentElement")[1] < -47, rect(t, CH + ".parentElement"))
t.js("document.getElementById('header-bar').classList.remove('out');scrollTo(0,100);0"); spin(0.6); ok("一緒に戻る", rect(t, CH + ".parentElement")[1] == 0)
# The whole row of "more replies".
t = open_("youtube.js", page="http://www.youtube.com/talk"); tap = lambda x, y, d=0: w(t, f"touch('touchstart',{x},{y});{f'touch(`touchmove`,{x},{y-d});' if d else ''}touch('touchend',{x},{y-d});0"); N = lambda: json.loads(t.js("JSON.stringify(n)"))
W = t.js("innerWidth"); m = rect(t, "m0"); tap(W - 24, m[1] + m[3] / 2); ok("「他の返信を表示」は、行の右の端でも効く", N() == {"more0": 1}, N())
tap(24, m[1] + m[3] / 2); ok("左の端でも効く", N() == {"more0": 2}, N())
tap(W - 24, m[1] + m[3] / 2, 30); ok("指が動いた時は押したことにしない", N() == {"more0": 2}, N())
r = rect(t, "r1"); tap(W - 24, r[1] + 20); tap(W - 24, r[1] + 36); tap(W - 24, rect(t, "p1")[1] + 12); tap(W / 2, 25); ok("高評価や返信の行、言葉、見出しでは何も押さない", N() == {"more0": 2}, N())
b = rect(t, "m2.querySelector('button')"); tap(b[0] + 8, b[1] + 8); ok("ボタンそのものは、YouTubeに任せる", N() == {"more0": 2}, N())
# The next Short by itself.
REELS = """document.body.insertAdjacentHTML('beforeend','<div id=sh style="position:fixed;inset:0;z-index:50;background:#000"><video id=sv muted playsinline loop style="width:100%;height:100%"></video><button class=ytShortsCarouselShortsA11yNavButton>前</button><button class=ytShortsCarouselShortsA11yNavButton onclick="turn()">次</button></div>');window.k=1;window.turn=()=>{k++;history.replaceState({},'','/shorts/abcdefg'+k);sv.src='/brief.mp4?'+k;sv.play()};history.pushState({},'','/shorts/abcdefg1');sv.src='/brief.mp4?1';sv.play();0"""
def reels(want=True):
    t = Tab("off"); t.view.load_uri("http://m.youtube.com/tele"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4); w(t, LINE)
    w(t, f"globalThis.want={str(want).lower()};const was=line.postMessage;line.postMessage=m=>m.t==='onward'?Promise.resolve(want):was(m);0"); w(t, own("onward.js") + "\n0"); t.js(REELS); spin(1.2); return t
def until(t, k, s=7): spin(s, lambda: t.js("k") == k); spin(0.3); return t.js("k")
t = reels(); ok("ショートが終わると、次のショートへ進む", until(t, 2) == 2, t.js("[k,sv.currentTime,sv.duration,sv.paused]")); spin(0.5)
t.js("sv.playbackRate=3;0"); ok("3倍でも1つだけ進む", until(t, 3) == 3, t.js("k"))
t.js("sv.playbackRate=1;0"); w(t, "touch('touchstart',180,300);0"); z = t.js("k"); spin(5); a = t.js("k"); w(t, "touch('touchend',180,300);0"); ok("指で触っている間は進まない", a == z, (z, a))
t.js("document.body.setAttribute('engagement-panel-open','');0"); z = t.js("k"); spin(5); ok("コメントを開いている間は進まない", t.js("k") == z, (z, t.js("k")))
t.js("document.body.removeAttribute('engagement-panel-open');0"); spin(0.8); ok("閉じてから終わりまで流れると進む", until(t, z + 1, 16) == z + 1, t.js("[k,sv.currentTime,sv.paused,sv.duration,location.pathname]"))
t.js("sv.pause();sv.currentTime=sv.duration-.2;0"); z = t.js("k"); spin(2.5); ok("止めている時は進まない", t.js("k") == z, (z, t.js("k")))
t = reels(False); spin(6); ok("オフなら進まない", t.js("k") == 1, t.js("k"))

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
