"""What a finger rests on or taps twice, a film that goes faster under it, the sound a page makes by
itself and words that a page won't let be marked. Like tools.py: python3 hands.py DATA_FOLDER."""
import sys
sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("hands.py", "run.py")).read().split("\ncases, failed")[0])

bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {'' if is_ else shown}", flush=True)
# A finger's events can't be made up as trusted, so those of the bench carry a mark; what goes to the app is kept.
def own(name, line=True):
    s = (scripts / name).read_text().replace("e.isTrusted", "(e.isTrusted || e.bench)")
    return s.replace("webkit.messageHandlers.tsugi", "globalThis.line") if line else s
FINGER = """globalThis.sent=[];globalThis.line={postMessage(m){sent.push(m);return Promise.resolve()}};
globalThis.touch=(type,sel,at={})=>{const t=typeof sel==='string'?document.querySelector(sel):sel,r=t.getBoundingClientRect(),x=r.left+(at.x??r.width/2)+(at.dx||0),y=r.top+(at.y??Math.min(r.height/2,200))+(at.dy||0);
const e=new Event(type,{bubbles:true,cancelable:true,composed:true});e.bench=true;const p={clientX:x,clientY:y};Object.defineProperty(e,'touches',{value:/start|move/.test(type)?[p]:[]});Object.defineProperty(e,'changedTouches',{value:[p]});t.dispatchEvent(e);return e.defaultPrevented};
globalThis.press=(sel)=>{const t=document.querySelector(sel),r=t.getBoundingClientRect(),e=new MouseEvent('click',{bubbles:true,cancelable:true,composed:true,clientX:r.left+5,clientY:r.top+5,detail:1});e.bench=true;return t.dispatchEvent(e)};
globalThis.kind=t=>sent.filter(m=>m.t===t);0"""
def open_(at, *files, before="0"):
    t = Tab("off"); t.view.load_uri(f"http://{at}"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
    t.js(FINGER, WORLD); t.js(before, WORLD)
    for f in files:
        r = t.js(own(f) + "\n0", WORLD)
        if r != 0: print("   ", f, r)
    return t
w = lambda t, c: t.js(c, WORLD)

# ---- Links ----
t = open_("ok-player.com/links", "hold.js")
t.js("window.went=0;addEventListener('click',e=>{const a=e.target.closest('a');if(a&&!e.defaultPrevented){went++;e.preventDefault()}});0")
w(t, "touch('touchstart','#one');0"); g = w(t, "kind('grip')")
ok("指を置いた時に、リンクの行き先を伝える", g and g[0]["href"] == "http://ok-player.com/head" and "緑の段" in g[0]["words"], g)
w(t, "touch('touchend','#one');press('#one');0"); spin(0.05)
ok("1回押しは待たずに開く", t.js("went") == 1, t.js("went"))
spin(0.5)
t = open_("ok-player.com/links", "hold.js"); t.js("window.went=0;document.getElementById('one').addEventListener('click',e=>{went++});addEventListener('click',e=>e.target.closest('#one')&&!e.defaultPrevented&&0);0")
w(t, "touch('touchstart','#one');touch('touchend','#one');touch('touchstart','#one');globalThis.stopped=touch('touchend','#one');0"); spin(0.1)
ok("2回押しを伝える", [m["href"] for m in w(t, "kind('twice')")] == ["http://ok-player.com/head"] and w(t, "stopped") is True, w(t, "sent"))
w(t, "press('#one');0"); ok("2回目の押しはページに届かない", t.js("went") == 0, t.js("went"))
t = open_("ok-player.com/links", "hold.js")
w(t, "touch('touchstart','#soft');touch('touchend','#soft');press('#soft');0"); spin(0.3); ok("中で変わるリンクも1回目は開く", t.js("window.turns") == 1, t.js("window.turns"))
spin(0.5); w(t, "touch('touchstart','#soft');touch('touchend','#soft');press('#soft');0"); spin(0.08); a = t.js("window.turns"); spin(0.35)
ok("次からは2回目を少しだけ待ってから開く", (a, t.js("window.turns")) == (1, 2), (a, t.js("window.turns")))
spin(0.5); w(t, "touch('touchstart','#soft');touch('touchend','#soft');press('#soft');0"); spin(0.1); w(t, "touch('touchstart','#soft');0"); spin(0.15); w(t, "touch('touchend','#soft');press('#soft');0"); spin(0.5)
ok("そこでの2回押しは、いまのページを変えない", t.js("window.turns") == 2 and len(w(t, "kind('twice')")) == 1, (t.js("window.turns"), w(t, "sent")))
# More than two, and a link that is made anew while the tap waits.
t = open_("ok-player.com/links", "hold.js"); tap = "touch('touchstart','#soft');touch('touchend','#soft');press('#soft');"
w(t, tap + "0"); spin(0.9); w(t, "sent.length=0;0"); n = t.js("window.turns")
for _ in range(3): w(t, tap + "0"); spin(0.12)
spin(0.5); ok("3回続けて押すと、ここで開く", t.js("window.turns") > n and len(w(t, "kind('more')")) == 1, (n, t.js("window.turns"), w(t, "sent")))
w(t, tap + "0"); spin(0.3); ok("そのあとの押しも届く", t.js("window.turns") > n + 1, t.js("window.turns"))
spin(1.3); n = t.js("window.turns"); w(t, "sent.length=0;" + tap + "0"); spin(0.27); w(t, tap + "0"); spin(0.5)
ok("少し間の空いた2回は、2回とも1回押し", t.js("window.turns") == n + 2 and not w(t, "kind('twice')"), (n, t.js("window.turns"), w(t, "sent")))
spin(0.9); n = t.js("window.turns"); w(t, tap + "0"); spin(0.05)
t.js("const a=document.querySelector('#soft'),b=a.cloneNode(true);b.onclick=a.onclick;a.replaceWith(b);b.addEventListener('click',e=>{e.preventDefault();window.fresh=(window.fresh||0)+1});0"); spin(0.4)
ok("待つ間に作り直されたリンクも、1回で開く", t.js("window.fresh") == 1, t.js("window.fresh"))
w(t, "touch('touchstart','#two');touch('touchmove','#two',{dy:30});touch('touchend','#two',{dy:30});touch('touchstart','#two');touch('touchend','#two');0"); ok("動いた指は押しに数えない", len(w(t, "kind('twice')")) == 0, w(t, "sent"))
t = open_("ok-player.com/links", "hold.js")
w(t, "touch('touchstart','#qr');0"); g = w(t, "kind('grip')"); ok("絵の上の指は、絵のどこかも伝える", g and g[0]["href"] is None and g[0]["pic"][2] > 200, g)
t = open_("ok-player.com/links", "hold.js", before="globalThis.tsugiHands={twice:false};0")
w(t, "touch('touchstart','#one');touch('touchend','#one');touch('touchstart','#one');touch('touchend','#one');0"); ok("切っておけば2回押しは何もしない", not w(t, "kind('twice')"))

# ---- Words ----
t = open_("ok-player.com/locked", "hold.js")
see = lambda s: t.js(f"getComputedStyle(document.querySelector('{s}')).webkitUserSelect")
was = see("#text p"); w(t, "touch('touchstart','#text p');0")
ok("選べない文章が選べるようになる", (was, see("#text p")) == ("none", "text"), (was, see("#text p")))
ok("ボタンはそのまま", see("#b") == "none", see("#b"))
t.js("getSelection().selectAllChildren(document.querySelector('#text p'));window.said=0;0")
w(t, "globalThis.fire=(n)=>{const e=new Event(n,{bubbles:true,cancelable:true,composed:true});e.bench=true;document.querySelector('#text p').dispatchEvent(e);return e.defaultPrevented};0")
r = [w(t, f"fire('{n}')") for n in ("selectstart", "copy")]; ok("コピーを止める仕掛けは呼ばれない", r == [False, False] and t.js("said") == 0, (r, t.js("said")))
t = open_("ok-player.com/locked", "hold.js"); w(t, "touch('touchstart','h1');0"); ok("短い言葉も、初めから選べる", see("h1") == "text", see("h1"))
w(t, "touch('touchstart','#b');0"); ok("ボタンの言葉は選べないまま", see("#b") == "none", see("#b"))
t = open_("ok-player.com/locked", "hold.js"); t.js("document.querySelector('#text').style.touchAction='none';document.querySelectorAll('#text p').forEach(p=>p.style.touchAction='none');0"); w(t, "touch('touchstart','#text p');0"); ok("指の動きを自分で使う所では、選ばない", see("#text p") == "none", see("#text p"))
t = open_("ok-player.com/locked", "hold.js"); t.js("document.body.insertAdjacentHTML('beforeend','<canvas width=900 height=900 style=\"position:fixed;left:0;top:0;z-index:-1\"></canvas>');0"); w(t, "touch('touchstart','#text p');0"); ok("ゲームの絵の上の言葉は、選ばない", see("#text p") == "none", see("#text p"))
t = open_("ok-player.com/locked", "hold.js", before="globalThis.tsugiHands={copy:false};0")
w(t, "touch('touchstart','#text p');0"); ok("切ってあればページのまま", see("#text p") == "none")
w(t, "tsugiHold.open(true);0"); ok("このサイトだけ全部を選べるようにする", see("h1") == "text", see("h1"))

# ---- Faster under the finger ----
t = open_("ok-player.com/", "rapid.js", "video.js", before="globalThis.tsugiRush=2;0")
t.js("v.play();0"); spin(1.5); rate = lambda: t.js("v.playbackRate")
w(t, "tsugiVideo.rate(3);0"); spin(0.2); w(t, "touch('touchstart','video');0"); spin(0.25); a = rate(); spin(0.35); b = rate()
ok("押している間だけ2倍", (a, b) == (3, 2), (a, b))
ok("速度の印が出る", w(t, "document.querySelector('[data-tsugi-rush]')?.shadowRoot.querySelector('b').textContent") == "2倍")
spin(1.3); ok("押している間は保たれる", rate() == 2, rate())
m = w(t, "sent.filter(m=>m.t==='video'&&m.state).at(-1).state.rate"); ok("メーターは選んだ速さのまま", m == 3, m)
w(t, "touch('touchmove','video',{dy:60});0"); ok("指がずれても続く", rate() == 2)
p = w(t, "touch('touchend','video')"); spin(0.3); ok("離すと前の速さに戻る", rate() == 3 and p is True, (rate(), p)); spin(1.2); ok("そのまま", rate() == 3, rate())
ok("選んだ速さは書き換えない", [m["set"] for m in w(t, "kind('pace')") if "set" in m] == [3], w(t, "kind('pace')"))
ok("印も消える", w(t, "!document.querySelector('[data-tsugi-rush]')") is True)
w(t, "touch('touchstart','video');0"); spin(0.1); w(t, "touch('touchmove','video',{dy:30});0"); spin(0.6); ok("動いた指では速くならない", rate() == 3, rate()); w(t, "touch('touchend','video');0")
t.js("v.pause();0"); w(t, "touch('touchstart','video');0"); spin(0.6); ok("止まっている動画では何もしない", rate() == 3); w(t, "touch('touchend','video');0")

# ---- The sound a page makes ----
t = Tab("off"); t.view.load_uri("http://ok-player.com/links"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.3)
t.js(FINGER + ";globalThis.tsugiTune='kz1';0", WORLD); t.js((scripts / "sound.js").read_text().replace("/*TUNE*/''", "'kz1'") + "\n0"); t.js(own("video.js") + "\n0", WORLD)
r = t.js("""window.c=new AudioContext();window.o=c.createOscillator();window.g=c.createGain();o.connect(g);window.same=g.connect(c.destination)===c.destination;window.an=null;
window.off=new OfflineAudioContext(1,4410,44100);const x=off.createOscillator();x.connect(off.destination);x.start();window.peak=-1;off.startRendering().then(b=>{peak=Math.max(...b.getChannelData(0))});o.start();c.resume();0""")
if r != 0: print("   ", r)
spin(1.2)
ok("connectの返事はページから見て同じ", t.js("same") is True)
ok("計算だけの音には触らない", (t.js("peak") or 0) > 0.9, t.js("peak"))
s = w(t, "kind('sound')"); ok("音が出ていることを伝える", t.js("c.state") != "running" or s and s[-1]["on"] is True, (t.js("c.state"), s))
t.js("window.seen=[];{const d=Object.getOwnPropertyDescriptor(AudioParam.prototype,'value');Object.defineProperty(AudioParam.prototype,'value',{...d,set(x){seen.push(x);d.set.call(this,x)}})};0")
w(t, "tsugiVideo.level(0.5);0"); w(t, "tsugiVideo.mute(true);0"); w(t, "tsugiVideo.mute(false);0")
ok("音量と消音がゲームの音にも届く", t.js("seen") == [0.25, 0, 0.25], t.js("seen"))
r = t.js("(()=>{try{g.disconnect(c.destination);return 'ok'}catch(e){return String(e)}})()"); ok("つなぎを外せる", r == "ok", r)
r = t.js("(()=>{const e=Object.getOwnPropertyNames(window).filter(n=>/tsugi|kz1/i.test(n));return e})()"); ok("ページには名前が見えない", r == [], r)
# ---- The chat over a live film ----
t = open_("www.youtube.com/live/abcdef1234", "chat.js", before="globalThis.tsugiLive=()=>true;line.postMessage=m=>{sent.push(m);return Promise.resolve(m.t==='chat'&&!m.seats&&!('at' in m)?null:null)};0")
spin(0.3); q = lambda c: w(t, "(()=>{const h=document.querySelector('[data-tsugi-chat]');if(!h)return null;const r=h.shadowRoot,$=s=>r.querySelector(s);return " + c + "})()")
ok("ふだんは何も出さない", q("1") is None)
w(t, "globalThis.tsugiFull={k:1,x:0,y:0,w:innerWidth,h:innerWidth*9/16};document.getElementById('movie_player').setAttribute('data-tsugi-full','');0"); spin(0.9)
b = q("[$('.b').offsetWidth/innerWidth,!$('.b').hidden,$('iframe')?.src]")
ok("全画面でチャットの窓が出る", b and abs(b[0] - 0.29) < 0.02 and b[1] and "/live_chat?is_popout=1&v=abcdef1234" in b[2], b)
ok("指の場所をアプリに伝える", any(m.get("at") for m in w(t, "kind('chat')")))
w(t, """globalThis.pull=(s,x,y)=>{const e=document.querySelector('[data-tsugi-chat]').shadowRoot.querySelector(s),r=e.getBoundingClientRect(),X=r.left+r.width/2,Y=r.top+r.height/2;const f=(n,a,b)=>{const p=new PointerEvent(n,{bubbles:true,composed:true,clientX:a,clientY:b,pointerId:7});p.bench=true;e.dispatchEvent(p)};f('pointerdown',X,Y);if(x||y){f('pointermove',X+x/2,Y+y/2);f('pointermove',X+x,Y+y)}f('pointerup',X+x,Y+y)};0""")
a = q("[$('.b').offsetLeft,$('.b').offsetTop]"); w(t, "pull('.h span',-200,40);0"); b = q("[$('.b').offsetLeft,$('.b').offsetTop]"); ok("動かせる", abs(a[0] - 200 - b[0]) < 3 and abs(a[1] + 40 - b[1]) < 3, (a, b))
a = q("[$('.b').offsetWidth,$('.b').offsetHeight]"); w(t, "pull('.c',80,-60);0"); b = q("[$('.b').offsetWidth,$('.b').offsetHeight]"); ok("大きさを変えられる", abs(a[0] + 80 - b[0]) < 3 and abs(a[1] - 60 - b[1]) < 3, (a, b))
ok("場所と大きさを覚えるように頼む", bool([m for m in w(t, "kind('chat')") if m.get("seats")]))
q("(()=>{const e=new MouseEvent('click',{bubbles:true});e.bench=true;$('.h button').dispatchEvent(e)})()"); ok("小さくできる", q("[$('.b').hidden,$('.m').hidden]") == [True, False], q("[$('.b').hidden,$('.m').hidden]"))
w(t, "pull('.m',0,0);0"); ok("押すと戻る", q("[$('.b').hidden,$('.m').hidden]") == [False, True])
w(t, "document.getElementById('movie_player').removeAttribute('data-tsugi-full');0"); spin(1.2); ok("全画面を出ると消える", q("1") is None)
print("  all good" if not bad else f"  {bad} failed")
