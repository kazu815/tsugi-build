"""YouTube handled as its app is (ios/Web/tube.js), on a made-up page built like YouTube's:
python3 tube.py DATA_FOLDER [FOLDER for pictures]."""
import sys
shots = sys.argv[2] if len(sys.argv) > 2 else ""
part = sys.argv[3] if len(sys.argv) > 3 else ""
sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("tube.py", "run.py")).read().split("\ncases, failed")[0])

bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {'' if is_ else shown}", flush=True)
def shot(t, name):
    if not shots: return
    got = []
    t.view.get_snapshot(WebKit.SnapshotRegion.VISIBLE, WebKit.SnapshotOptions.NONE, None, lambda v, r: got.append(v.get_snapshot_finish(r)))
    spin(5, lambda: got); got[0].save_to_png(f"{shots}/{name}.png")
# Its buttons lie in a closed tree and its fingers must be real ones; the bench gets a way in.
code = "\n".join((scripts / f).read_text() for f in ("youtube.js", "tube.js")).replace("e.isTrusted", "(e.isTrusted || e.bench)").replace("mode: 'closed'", "mode: 'open'")
def start(level="off", more=""):
    t = Tab(level); t.view.load_uri("http://www.youtube.com/like" + more); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
    t.js(code + "\n0", WORLD)
    t.js(TOUCH, WORLD)
    return t
TOUCH = '''globalThis.P=()=>document.querySelector('#movie_player');globalThis.R=()=>[...P().children].find(x=>x.shadowRoot)?.shadowRoot;
        globalThis.go=(type,x,y,more=[])=>{let t=document.elementFromPoint(x,y);while(t?.shadowRoot){const i=t.shadowRoot.elementFromPoint(x,y);if(!i||i===t)break;t=i}globalThis.T=type==='touchstart'?t:T;
          const e=new Event(type,{bubbles:true,cancelable:true,composed:true});e.bench=true;const p=[{clientX:x,clientY:y},...more];Object.defineProperty(e,'touches',{value:type==='touchend'?[]:p});T.dispatchEvent(e);return e.defaultPrevented};
        globalThis.tap=(x,y)=>{go('touchstart',x,y);return go('touchend',x,y)};
        globalThis.pullBy=(x,y,dx,dy,n=8)=>{go('touchstart',x,y);let p=false;for(let i=1;i<=n;i++)p=go('touchmove',x+dx*i/n,y+dy*i/n);return p};
        globalThis.hit=label=>{const b=[...R().querySelectorAll('button')].find(b=>b.getAttribute('aria-label')===label);const e=new MouseEvent('click',{bubbles:true,cancelable:true,composed:true});e.bench=true;b.dispatchEvent(e)};
        globalThis.box=()=>R().querySelector('div').className;0'''
def choose(t, which):
    t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true,composed:true}});e.bench=true;document.getElementById('{which}').dispatchEvent(e)}})();0", WORLD)

cover = "[...document.documentElement.children].find(x=>x.shadowRoot&&!x.className)"
rect = lambda q: t.js(f"(r=>[Math.round(r.left),Math.round(r.top),Math.round(r.width),Math.round(r.bottom)])(document.querySelector('{q}').getBoundingClientRect())")
click = lambda b: t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true,composed:true}});e.bench=true;{b}.dispatchEvent(e)}})();0", WORLD)
door = "document.querySelector('.tsugi-door').shadowRoot.querySelector('button')"
shut = "document.querySelector('.tsugi-head').shadowRoot.querySelector('button')"
hits = lambda q: t.js(f"(()=>{{const s=document.querySelector('#secondary').getBoundingClientRect(),q=document.querySelector('{q}');return [.1,.5,.9].map(k=>q.contains(document.elementFromPoint(s.left+s.width/2,48+(innerHeight-48)*k)))}})()")
def beside(name):
    p0 = rect("#movie_player"); click(door); spin(0.5); s, c = rect("#secondary"), rect("#comments")
    ok(f"{name}: 押すと右にコメントが出て、本当に見えている", abs(c[0] - s[0]) < 3 and abs(c[2] - s[2]) < 3 and c[1] == s[1] + 48 and hits("#comments") == [True] * 3 and rect("#movie_player") == p0, [s, c, hits("#comments")])
    ok(f"{name}: コメントが並ぶ", t.js("comments.contains(document.querySelector('ytd-comment-thread-renderer'))"))
def words(name):
    before = rect("#movie_player"); click("document.querySelector('#snip')"); spin(0.6); s, c = rect("#secondary"), rect("#description")
    ok(f"{name}: 概要を押すと右に全文が出る", abs(c[0] - s[0]) < 3 and c[1] == 48 and hits("#description") == [True] * 3 and t.js("whole.style.display") == "" and t.js(f"{shut}.previousSibling.textContent", WORLD).startswith("概要") and rect("#movie_player") == before, [s, c, hits("#description")])

if part in ("", "1"):
    t = start(); choose(t, "a"); spin(0.12); shot(t, "1-rising")
    ok("開く時、新しいページが下から上がってくる", t.js(f"(c=>!!c&&c.shadowRoot.querySelector('.p.up')&&c.shadowRoot.querySelector('h1').textContent)({cover})", WORLD) == "山の朝の映像")
    spin(0.35); shot(t, "2-waiting"); spin(3)
    ok("本物が出たら覆いが消える", t.js(f"!{cover}&&location.search", WORLD) == "?v=aaaaaaaaaaa", t.js(f"[!{cover},location.search]", WORLD))
    spin(0.8)
    ok("YouTubeのボタンの列は隠れる", t.js("[P().getAttribute('data-tsugi-tube'),getComputedStyle(P().querySelector('.ytp-chrome-bottom')).opacity]", WORLD) == ["bare", "0"], t.js("P().getAttribute('data-tsugi-tube')", WORLD))
    t.js("tap(300,200);0", WORLD); spin(0.4); shot(t, "3-buttons")
    ok("押すとボタンが出て、動画は止まらない", [t.js("[box(),v.paused]", WORLD), t.js("log.includes('film')")] == [["on", False], False], t.js("[box(),v.paused]", WORLD))
    where = t.js("""(()=>{const p=P().getBoundingClientRect(),o={};for(const b of R().querySelectorAll('.all button')){const r=b.getBoundingClientRect();if(r.width)o[b.getAttribute('aria-label')]=[+((r.left+r.width/2-p.left)/p.width).toFixed(2),+((r.top+r.height/2-p.top)/p.height).toFixed(2)]}return o})()""", WORLD)
    print("     ", where)
    ok("ボタンの場所", where["一時停止"] == [0.5, 0.5] and where["前の動画"][0] < 0.45 and where["次の動画"][0] > 0.55 and where["小さくする"][0] < 0.1 and where["小さくする"][1] < 0.12 and where["設定"][0] > 0.9 and where["設定"][1] < 0.12 and where["全画面"][0] > 0.9 and where["全画面"][1] > 0.85)
    t.js("hit('字幕');hit('設定');0", WORLD); spin(0.3); ok("YouTubeのボタンを代わりに押す", t.js("log.filter(x=>x!=='go'&&x!=='film').join()") == "subtitles,settings", t.js("log"))
    shot(t, "4-menu"); t.js("tap(300,250);0", WORLD); spin(0.2); ok("設定の外を押すと閉じる", t.js("log.filter(x=>x==='settings').length") == 2)
    t.js("hit('一時停止');0", WORLD); spin(0.3); ok("止める", t.js("v.paused") is True); t.js("hit('再生');0", WORLD); spin(0.4); ok("続ける", t.js("v.paused") is False)
    # YouTube's player listens to every kind of touch by itself; only the button in the middle may stop the film.
    t.js("""globalThis.quiet=new AbortController();for(const n of ['touchend','pointerup','mouseup','click'])for(const at of [movie_player,document])at.addEventListener(n,()=>{log.push('heard '+n);v.paused?v.play():v.pause()},{signal:quiet.signal});0""")
    t.js("""globalThis.finger=(x,y)=>{const mouse=n=>{let q=document.elementFromPoint(x,y);while(q?.shadowRoot){const i=q.shadowRoot.elementFromPoint(x,y);if(!i||i===q)break;q=i}
        const e=new (n.startsWith('pointer')?PointerEvent:MouseEvent)(n,{bubbles:true,cancelable:true,composed:true,clientX:x,clientY:y});e.bench=true;q.dispatchEvent(e)};
        mouse('pointerdown');go('touchstart',x,y);mouse('pointerup');const held=go('touchend',x,y);if(!held){mouse('mousedown');mouse('mouseup');mouse('click')}return held};0""", WORLD)
    p = t.js("(r=>[r.left,r.top,r.width,r.height])(P().getBoundingClientRect())", WORLD)
    for still in (False, True):
        for up in (False, True):
            for name, x, y in (("左", .12, .5), ("右", .88, .5), ("上", .5, .2), ("下", .5, .8), ("真ん中のすぐ左", .4, .5), ("真ん中のすぐ下", .5, .72)):
                t.js(f"{'v.pause()' if still else 'v.play()'};0"); spin(0.45)
                t.js(f"if(box().includes('on')!=={str(up).lower()})tap({p[0] + p[2] * .5},{p[1] + p[3] * .2});0", WORLD); spin(0.4)
                before = t.js("box().includes('on')", WORLD); t.js("log.length=0;0")
                t.js(f"finger({p[0] + p[2] * x},{p[1] + p[3] * y});0", WORLD); spin(0.12)
                got = [t.js("v.paused"), t.js("log.filter(x=>x.startsWith('heard')).length"), t.js("box().includes('on')", WORLD) != before]
                ok(f"{'停止中' if still else '再生中'}、ボタンが{'出ている' if up else '消えている'}時に{name}を押す: ボタンの出し消しだけ", got == [still, 0, True], got)
    t.js("v.play();0"); spin(0.3); t.js("if(!box().includes('on'))tap(300,150);0", WORLD); spin(0.4)
    c = t.js("(r=>[r.left+r.width/2,r.top+r.height/2])([...R().querySelectorAll('button')].find(b=>b.getAttribute('aria-label')==='一時停止').getBoundingClientRect())", WORLD)
    t.js(f"finger({c[0]},{c[1]});0", WORLD); spin(0.3); ok("真ん中のボタンでは止まる", t.js("v.paused") is True, t.js("log"))
    t.js(f"finger({c[0]},{c[1]});0", WORLD); spin(0.4); ok("もう一度押すと続く", t.js("v.paused") is False, t.js("log"))
    t.js("quiet.abort();0")
    t.js("v.currentTime=1;0"); spin(0.3)
    r = t.js("(r=>[r.left,r.bottom,r.width])(P().getBoundingClientRect())", WORLD)
    t.js("if(!box().includes('on'))tap(300,200);0", WORLD); spin(0.1)
    t.js(f"pullBy({r[0] + 20},{r[1] - 8},{r[2] / 2 - 20},-4);0", WORLD); spin(0.1); shot(t, "5-scrubbing")
    t.js(f"go('touchend',0,0);0", WORLD); spin(0.4); ok("赤い線を引くと移る", abs(t.js("v.currentTime/v.duration") - 0.5) < 0.2, t.js("[v.currentTime,v.duration]"))
    t.js("v.pause();v.currentTime=20;0"); spin(0.2); a = t.js("v.currentTime"); t.js("if(box().includes('on'))tap(300,200);0", WORLD); spin(0.4)
    t.js("tap(40,200);tap(40,200);0", WORLD); spin(0.3); b = t.js("v.currentTime"); ok("左を2回押すと戻る", b < a or a == 0, [a, b]); t.js("v.play();0")
    ok("引いた時、ページの読み直しは起こらない", t.js("pullBy(300,150,0,200)", WORLD) is True); spin(0.1); shot(t, "6-pulling")
    t.js("go('touchend',300,350);0", WORLD); spin(1.5); shot(t, "7-small")
    ok("YouTubeの小窓を先に頼む", t.js("log.includes('key i')"))
    d = t.js("(r=>[r.left+r.width<=innerWidth,r.top+r.height<=innerHeight,r.width<420,below.getBoundingClientRect().top<200,v.paused])(P().getBoundingClientRect())", WORLD)
    ok("無ければTsugiが隅に置き、下の内容が上がる", d == [True, True, True, True, False], d)
    s = t.js("(r=>[r.left+r.width/2,r.top+20])(P().getBoundingClientRect())", WORLD); t.js(f"tap({s[0]},{s[1]});0", WORLD); spin(0.5)
    ok("小窓を押すと戻る", t.js("(r=>Math.round(r.width)===560&&Math.round(r.top)===0&&Math.round(r.left)===0)(P().getBoundingClientRect())", WORLD) is True, t.js("JSON.stringify(P().getBoundingClientRect())", WORLD))
    choose(t, "b"); spin(0.15); shot(t, "8-changing")
    ok("別の動画を押すと、前のはすぐ止まり、題名が替わる", t.js(f"[v.paused,{cover}?.shadowRoot.querySelector('h1').textContent,!!{cover}?.shadowRoot.querySelector('.p.now')]", WORLD) == [True, "海の夕方の映像", True], t.js(f"[v.paused,{cover}?.shadowRoot.querySelector('h1')?.textContent]", WORLD))
    spin(2.5); ok("新しい動画が流れ、覆いは消える", t.js(f"[!{cover},v.paused,location.search]", WORLD) == [True, False, "?v=bbbbbbbbbbb"], t.js(f"[!{cover},v.paused,location.search]", WORLD))
    # Two columns
    spin(0.5); p0 = rect("#movie_player")
    high = t.js("innerHeight")
    ok("再生画面では上の段が無く、動画は左上の端から、右の一覧も一番上から", p0[:2] == [0, 0] and rect("#secondary")[1] == 0 and t.js("getComputedStyle(document.querySelector('#masthead-container')).display") == "none", [p0, rect("#secondary")])
    ok("題名は動画のすぐ下に見える", 315 <= rect("#t")[1] < 345 and rect("#under")[1] >= p0[3] - 1, [rect("#t"), rect("#under")])
    t.js("document.querySelector('#secondary').scrollTop=900;document.querySelector('#under').scrollTop=200;0"); spin(0.3)
    ok("右の一覧と左の説明が別々に動き、動画は動かない", rect("#movie_player") == p0 and t.js("[document.querySelector('#secondary').scrollTop,document.querySelector('#under').scrollTop,scrollY,document.documentElement.scrollHeight<=innerHeight+1]") == [900, 200, 0, True], [rect("#movie_player"), p0])
    t.js("document.querySelector('#under').scrollTop=9999;0"); spin(0.3)
    ok("入口に件数と最初のコメント", t.js(f"{door}.textContent", WORLD) == "コメント1,234最初のコメントです", t.js(f"{door}.textContent", WORLD))
    beside("ふつう"); shot(t, "92-talk")
    t.js("comments.scrollTop=700;0"); ok("コメントだけが動く", t.js("[comments.scrollTop,scrollY]") == [700, 0])
    click(shut); spin(0.3)
    ok("閉じると一覧が元の位置で戻る", t.js("[getComputedStyle(comments).visibility,getComputedStyle(document.querySelector('#secondary')).visibility,document.querySelector('#secondary').scrollTop]") == ["hidden", "visible", 900])
    words("ふつう"); shot(t, "93-words")
    click("document.querySelector('#stamp')"); spin(0.2); ok("概要の時間はYouTubeに任せ、概要は開いたまま", t.js("log.includes('stamp')") and rect("#description")[1] == 48)
    click(door); spin(0.4); ok("コメントを押すと入れ替わる", hits("#comments") == [True] * 3 and t.js("[description.hasAttribute('data-tsugi-talk'),whole.style.display]") == [False, "none"], hits("#comments"))
    click("document.querySelector('#snip')"); spin(0.5); t.js("tsugiPaned(true);0", WORLD); spin(0.4)
    ok("分割を始めると、概要は動画の下に戻る", t.js("description.hasAttribute('data-tsugi-talk')") is False and rect("#description")[0] == 16 and t.js("getComputedStyle(document.querySelector('#secondary')).visibility") == "visible", rect("#description"))
    click("document.querySelector('#snip')"); spin(0.4); ok("分割中は下で開く", t.js("description.hasAttribute('data-tsugi-talk')") is False); t.js("tsugiPaned(false);0", WORLD)
    t.js("go('touchstart',300,600);0", WORLD); ok("動画の外はページのもの", t.js("go('touchmove',300,700)", WORLD) is False)
if part in ("", "2"):
    for trap, name in [(1, "枠に切り取られるページ"), (2, "枠の設定を変えられないページ"), (3, "読み込みが始まらない時")]:
        t = start("off", f"?trap={trap}"); choose(t, "a"); spin(3.4)
        if trap == 3: click(door); spin(0.5); ok("待つ間は、読み込み中と出る", t.js("document.querySelector('.tsugi-head').shadowRoot.querySelector('.say').className", WORLD) == "say on"); spin(5); click(shut); spin(0.3)
        beside(name); click(shut); spin(0.3)
        if trap < 3: words(name) if trap == 1 else None
    t = start("off", "?trap=4"); choose(t, "a"); spin(3); click(door); spin(10.8)
    ok("どうしても来ない時は、もう一度読み込むボタンが出る", t.js("document.querySelector('.tsugi-head').shadowRoot.querySelector('.say').className", WORLD) == "say on stuck")
if part in ("", "3"):
    # YouTube's own small player
    def small(slow=0):
        t = Tab("off"); t.view.load_uri(f"http://www.youtube.com/small?slow={slow}"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.6)
        t.js(code + "\n0", WORLD); t.js(TOUCH, WORLD); spin(0.6); return t
    at = lambda t: t.js("(r=>[Math.round(r.left),Math.round(r.top),Math.round(r.right),Math.round(r.bottom)])(document.querySelector('ytd-miniplayer').getBoundingClientRect())")
    m = small(); a = at(m); m.js("log.length=0;0"); wide, high = m.js("[innerWidth,innerHeight]")
    m.js(f"go('touchstart',{a[0] + 200},{a[1] + 100});0", WORLD); one = m.js(f"go('touchmove',{a[0] + 190},{a[1] + 90})", WORLD); b = at(m)
    ok("小窓は最初から指に付いてくる", [b[0] - a[0], b[1] - a[1]] == [-10, -10] and one is True, [a, b, one])
    for i in range(1, 9): m.js(f"go('touchmove',{a[0] + 190 - i * (a[0] - 60) / 8},{a[1] + 90 - i * (a[1] - 120) / 8});0", WORLD); spin(0.03)
    m.js("go('touchend',0,0);0", WORLD); spin(0.6); b = at(m)
    ok("離すと近くの角に寄る", b[0] == 16 and b[1] == 68, b); ok("ページは動かず、YouTubeには何も伝わらない", m.js("[scrollY,log.length]") == [0, 0], m.js("[scrollY,log]"))
    m.js("document.querySelector('ytd-miniplayer').removeAttribute('style');0"); spin(1.3); ok("YouTubeが置き直しても同じ角に戻る", at(m) == b, at(m))
    ok("小窓の外の指はページのもの", m.js("go('touchstart',600,400);go('touchmove',600,300)", WORLD) is False); m.js("go('touchend',600,300);0", WORLD)
    ok("小窓を押しただけなら、YouTubeに任せる", m.js(f"tap({b[0] + 200},{b[1] + 250})", WORLD) is False)
    press = lambda t, i: t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true,composed:true}});e.bench=true;document.getElementById('{i}').dispatchEvent(e)}})();0", WORLD)
    seen = lambda t: t.js("[getComputedStyle(document.querySelector('ytd-miniplayer')).visibility,v.paused]")
    press(m, "short"); spin(0.4); ok("ショートの間は小窓が隠れて止まる", seen(m) == ["hidden", True], seen(m))
    m.js("history.pushState(0,'','/shorts/def');document.dispatchEvent(new CustomEvent('yt-navigate-finish'));0"); spin(0.4); ok("次のショートでも隠れたまま", seen(m) == ["hidden", True], seen(m))
    m.js("history.go(-2);0"); spin(0.8); ok("戻ると同じ角に出て、続きから流れる", seen(m) == ["visible", False] and at(m) == b, [seen(m), at(m)])
    m.js("v.pause();0"); spin(1); press(m, "short"); spin(0.4); m.js("history.back();0"); spin(0.8); ok("止めてあった時は、止まったまま出る", seen(m) == ["visible", True], seen(m))
    m.js("v.play();v.currentTime=20;0"); spin(0.8); m.js("loads=0;0"); press(m, "long"); spin(0.15)
    ok("別の動画を押すと、小窓はすぐ消えて止まる", seen(m) == ["hidden", True], seen(m)); spin(2.6)
    now = lambda t: t.js("(()=>{const r=R(),w=s=>r.querySelector(s);const l=[...r.querySelectorAll('.lb>*')].map(x=>x.textContent);return [l[0],l[1],parseFloat(r.querySelectorAll('.line b')[2].style.width)]})()", WORLD)
    n = now(m); ok("再生バーは新しい動画のもの", n[1] == " / 1:00" and n[2] < 12 and m.js("loads") == 1, [n, m.js("loads")])
    m = small(5000); m.js("v.currentTime=20;loads=0;0"); press(m, "now"); spin(4.6); ok("5秒かかっても、ページを開き直さない", m.js("typeof loads==='number'&&location.pathname") == "/small", m.js("location.href")); spin(3)
    n = now(m); ok("ライブは、いまの所から始まる", m.js("[v.currentTime>44,v.playbackRate,loads]") == [True, 1, 1] and n[:2] == ["ライブ", ""] and n[2] > 90, [m.js("[v.currentTime,v.playbackRate,loads]"), n])
if part in ("", "4"):
    def top(more=""):
        t = Tab("off"); t.view.load_uri("http://www.youtube.com/top" + more); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
        t.js(code + "\n0", WORLD); t.js(TOUCH, WORLD); spin(1.2); return t
    box = lambda q: t.js(f"(r=>[Math.round(r.left),Math.round(r.top),Math.round(r.right),Math.round(r.bottom)])(document.querySelector('{q}').getBoundingClientRect())")
    glass = "document.querySelector('.tsugi-find').shadowRoot.querySelector('button')"
    push = lambda e: t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true,composed:true}});e.bench=true;{e}.dispatchEvent(e)}})();0", WORLD)
    t = top(); shot(t, "94-row"); c, l, b, g = box("#chips-wrapper"), box("#logo"), box("#bell"), box("#contents")
    ok("タグがロゴとボタンの間、同じ段に入る", c[1] == 0 and c[3] == 56 and c[0] > l[2] and c[2] < b[0] and g[1] == 56, [c, l, b, g])
    ok("検索の欄と作成は引っ込み、ボタンは通知、検索、自分の順", t.js("[getComputedStyle(center).display,getComputedStyle(make).display,[...buttons.children].filter(e=>e.offsetWidth).map(e=>e.id||e.className)]") == ["none", "none", ["bell", "tsugi-find", "me"]], t.js("[getComputedStyle(center).display,getComputedStyle(make).display,[...buttons.children].map(e=>e.id||e.className)]"))
    ok("入りきらないタグは横に送れる", t.js("(s=>{s.scrollLeft=300;return s.scrollLeft})(document.querySelector('#scroll-container'))") == 300)
    t.js("document.querySelector('#scroll-container').scrollLeft=0;0"); t.js("document.elementFromPoint(" + str(c[0] + 90) + ",28).click();0"); ok("タグは押せる", t.js("log.length") == 1, t.js("log"))
    push(glass); spin(0.4); shot(t, "95-find"); m = box("#center")
    ok("虫めがねを押すと欄が段いっぱいに出て、すぐ打てる", t.js("document.activeElement.id") == "q" and m[2] - m[0] > 700 and t.js("getComputedStyle(document.querySelector('#chips-wrapper')).visibility") == "hidden", [m, t.js("document.activeElement.id")])
    push(glass); spin(0.3); ok("×で元に戻る", t.js("getComputedStyle(center).display") == "none" and box("#chips-wrapper") == c, box("#chips-wrapper"))
    t.js("me.click();0"); spin(1.3); push("document.querySelector('.tsugi-make').shadowRoot.querySelector('button')"); spin(0.3); ok("作成は自分のメニューの中から押せる", t.js("log.includes('make')"))
    t.js("menu.style.display='none';short();0"); spin(1.4); shot(t, "96-short"); r = t.js("[...document.querySelectorAll('ytd-reel-video-renderer')].map(e=>Math.round(e.getBoundingClientRect().height))"); v = box("ytd-reel-video-renderer video"); h = t.js("innerHeight")
    ok("ショートの間は上の段が無く、動画が上から下まで収まる", t.js("getComputedStyle(document.querySelector('#masthead-container')).display") == "none" and v[1] == 0 and h - 3 <= v[3] <= h + 1, [r, v, h])
    t.js("(s=>{s.scrollTop=9999})(document.querySelector('#shorts-container'));0"); spin(0.5); v = t.js("(r=>[Math.round(r.top),Math.round(r.bottom)])(document.querySelectorAll('ytd-reel-video-renderer video')[4].getBoundingClientRect())")
    ok("次へ送っても、上も下も切れない", abs(v[0]) <= 1 and h - 3 <= v[1] <= h + 1, [v, h])
    t.js("(s=>{s.scrollTop=document.querySelector('#r2').offsetTop})(document.querySelector('#shorts-container'));0"); spin(0.6)
    see = lambda: t.js("[...document.querySelectorAll('ytd-reel-video-renderer')].filter(e=>Math.abs(e.getBoundingClientRect().top)<2).map(e=>e.id)")
    was = see(); got = []
    for high in ("500px", "300px", "900px", "calc(100vh + 60px)"): t.js(f"document.documentElement.style.setProperty('--h','{high}');dispatchEvent(new Event('resize'));0"); spin(0.35); got.append(see())
    spin(1.8); ok("枠の大きさが何度変わっても、見ていたショートのまま", was == ["r2"] and got == [["r2"]] * 4 and see() == ["r2"], [was, got, see()])
    a = box("#r2 #actions"); t.js("tsugiPaned(true, 560);0", WORLD); spin(2); b = box("#r2 #actions"); v = box("#r2 video")
    ok("分割中は、ボタンを元の大きさで見せ、動画は丸ごと収まる", abs((b[2] - b[0]) / (a[2] - a[0]) - 1000 / 560) < 0.12 and v[1] == 0 and h - 3 <= v[3] <= h + 1 and see() == ["r2"], [a, b, v, h, see()])
    t.js("tsugiPaned(false, 0);0", WORLD); spin(1.9); ok("分割をやめると元の大きさに戻る", box("#r2 #actions") == a and see() == ["r2"], [box("#r2 #actions"), a])
    k = box(".tsugi-back"); ok("戻る矢印は動画に重ならない", k[2] <= box("#r2 video")[0], k)
    push("document.querySelector('.tsugi-back').shadowRoot.querySelector('button')"); spin(1.2); ok("戻ると、段とタグが元の所に出る", box("#chips-wrapper") == c and not t.js("!!document.querySelector('.tsugi-back')"), [box("#chips-wrapper"), t.js("location.pathname")])
    t = top("?trap=1"); ok("枠に閉じ込められていても入る", box("#chips-wrapper") == c, box("#chips-wrapper"))
    t = top("?trap=2"); n = box("#chips-wrapper"); ok("どうしても入らないページでは、元の2段のまま", n[1] == 112 and n[2] - n[0] > 900, n)
if part in ("", "1"):
    ok("ページからは見えない", t.js("typeof tsugiOpened+typeof tsugiTube+typeof tsugiStart") == "undefined" * 3)
print(f"\n{bad} failed"); sys.exit(bool(bad))
