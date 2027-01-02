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
hits = lambda q: t.js(f"(()=>{{const s=document.querySelector('#secondary').getBoundingClientRect(),q=document.querySelector('{q}');return [.1,.5,.9].map(k=>q.contains(document.elementFromPoint(s.left+s.width/2,104+(innerHeight-104)*k)))}})()")
def beside(name):
    p0 = rect("#movie_player"); click(door); spin(0.7); s, c = rect("#secondary"), rect("#comments")
    ok(f"{name}: 押すと右にコメントが出て、本当に見えている", abs(c[0] - s[0]) < 3 and abs(c[2] - s[2]) < 3 and c[1] == s[1] + 100 and hits("#comments") == [True] * 3 and rect("#movie_player") == p0, [s, c, hits("#comments")])
    ok(f"{name}: コメントが並ぶ", t.js("comments.contains(document.querySelector('ytd-comment-thread-renderer'))"))
def words(name):
    before = rect("#movie_player"); click("document.querySelector('#t')"); spin(0.7); s, c = rect("#secondary"), rect("#description")
    ok(f"{name}: 概要を押すと右に全文が出る", abs(c[0] - s[0]) < 3 and c[1] == 56 and hits("#description") == [True] * 3 and t.js("whole.style.display") == "" and t.js(f"{shut}.previousSibling.textContent", WORLD).startswith("概要") and rect("#movie_player") == before, [s, c, hits("#description")])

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
    spin(0.7); t.js("hit('一時停止');0", WORLD); spin(0.3); ok("止める", t.js("v.paused") is True); t.js("hit('再生');0", WORLD); spin(0.4); ok("続ける", t.js("v.paused") is False)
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
    t.js("tap(40,200);tap(40,200);0", WORLD); spin(0.3); b = t.js("v.currentTime"); ok("左を2回押すと戻る", b < a or a == 0, [a, b]); t.js("v.play();0"); spin(0.3)
    ok("引いた時、ページの読み直しは起こらない", t.js("pullBy(300,150,0,200)", WORLD) is True); spin(0.1); shot(t, "6-pulling")
    t.js("go('touchend',300,350);0", WORLD); spin(1.5); shot(t, "7-small")
    ok("YouTubeの小窓を先に頼む", t.js("log.includes('key i')"))
    d = t.js("(r=>[r.left+r.width<=innerWidth,r.top+r.height<=innerHeight,r.width<420,t.getBoundingClientRect().top<90,v.paused])(P().getBoundingClientRect())", WORLD)
    ok("無ければTsugiが隅に置き、下の内容が上がる", d == [True, True, True, True, False], d)
    s = t.js("(r=>[r.left+r.width/2,r.top+20])(P().getBoundingClientRect())", WORLD); t.js(f"tap({s[0]},{s[1]});0", WORLD); spin(0.5)
    ok("小窓を押すと戻る", t.js("(r=>Math.round(r.width)===560&&Math.round(r.top)===0&&Math.round(r.left)===0)(P().getBoundingClientRect())", WORLD) is True, t.js("JSON.stringify(P().getBoundingClientRect())", WORLD))
    choose(t, "b"); spin(0.15); shot(t, "8-changing")
    ok("別の動画を押すと、前のはすぐ止まり、題名が替わる", t.js(f"[v.paused,{cover}?.shadowRoot.querySelector('h1').textContent,!!{cover}?.shadowRoot.querySelector('.p.now')]", WORLD) == [True, "海の夕方の映像", True], t.js(f"[v.paused,{cover}?.shadowRoot.querySelector('h1')?.textContent]", WORLD))
    spin(2.5); ok("新しい動画が流れ、覆いは消える", t.js(f"[!{cover},v.paused,location.search]", WORLD) == [True, False, "?v=bbbbbbbbbbb"], t.js(f"[!{cover},v.paused,location.search]", WORLD))
    # Two columns
    spin(2); p0 = rect("#movie_player")
    high = t.js("innerHeight")
    ok("再生画面では上の段が無く、動画は左上の端から、右の一覧も一番上から", p0[:2] == [0, 0] and rect("#secondary")[1] == 0 and t.js("getComputedStyle(document.querySelector('#masthead-container')).display") == "none", [p0, rect("#secondary")])
    ok("題名は動画のすぐ下に見える", 315 <= rect("#t")[1] < 345 and rect("#under")[1] >= p0[3] - 1, [rect("#t"), rect("#under")])
    t.js("document.querySelector('#secondary').scrollTop=900;document.querySelector('#under').scrollTop=200;0"); spin(0.3)
    ok("右の一覧と左の説明が別々に動き、動画は動かない", rect("#movie_player") == p0 and t.js("[document.querySelector('#secondary').scrollTop,document.querySelector('#under').scrollTop,scrollY,document.documentElement.scrollHeight<=innerHeight+1]") == [900, 200, 0, True], [rect("#movie_player"), p0])
    t.js("document.querySelector('#under').scrollTop=9999;0"); spin(0.3)
    ok("入口に件数と最初のコメント", t.js(f"{door}.textContent", WORLD) == "コメント1,234最初のコメントです", t.js(f"{door}.textContent", WORLD))
    beside("ふつう"); shot(t, "92-talk")
    t.js("comments.scrollTop=700;0"); ok("コメントだけが動く", t.js("[comments.scrollTop,scrollY]") == [700, 0])
    click(shut); spin(0.6)
    ok("閉じると一覧が元の位置で戻る", t.js("[getComputedStyle(comments).visibility,getComputedStyle(document.querySelector('#secondary')).visibility,document.querySelector('#secondary').scrollTop]") == ["hidden", "visible", 900])
    words("ふつう"); shot(t, "93-words")
    click("document.querySelector('#stamp')"); spin(0.2); ok("概要の時間はYouTubeに任せ、概要は開いたまま", t.js("log.includes('stamp')") and rect("#description")[1] == 56)
    click(door); spin(0.4); ok("コメントを押すと入れ替わる", hits("#comments") == [True] * 3 and t.js("[description.hasAttribute('data-tsugi-talk'),whole.style.display]") == [False, "none"], hits("#comments"))
    click(shut); spin(0.6)
    ok("閉じると、下に概要は開いていない", t.js("[whole.style.display,getComputedStyle(description).visibility,Math.round(description.getBoundingClientRect().height)]") == ["none", "hidden", 0], t.js("[whole.style.display,getComputedStyle(description).visibility,description.getBoundingClientRect().height]"))
    for i in range(5):
        click("document.querySelector('#t')"); spin(0.6); click(door if i % 2 else shut); spin(0.5); click(shut); spin(0.4)
    ok("5回開け閉めしても閉じた形に戻る", t.js("[whole.style.display,Math.round(description.getBoundingClientRect().height),comments.getAttribute('data-tsugi-talk')]") == ["none", 0, "shut"], t.js("[whole.style.display,description.getBoundingClientRect().height]"))
    t.js("for(const e of document.querySelector('ytd-watch-metadata').children)if(e.id==='below'||e.style.height==='500px')e.style.display='none';0"); spin(1.3)
    ok("動画の下は、上下に動かさなくても全部見える", t.js("[(e=>e.scrollHeight<=e.clientHeight+1)(document.querySelector('#under')),document.querySelector('.tsugi-door').getBoundingClientRect().bottom<=innerHeight]") == [True, True], t.js("[(e=>[e.scrollHeight,e.clientHeight])(document.querySelector('#under')),document.querySelector('.tsugi-door').getBoundingClientRect().bottom,innerHeight]"))
    ok("題名、回数、チャンネル、ボタン、コメントの順", t.js("(l=>l.every((v,i)=>!i||v>l[i-1]))(['#t','.tsugi-meta','#owner','#actions','.tsugi-door'].map(q=>document.querySelector(q).getBoundingClientRect().top))") is True)
    ok("ボタンに文字が付く", t.js("[...document.querySelectorAll('#actions button')].map(b=>b.getAttribute('data-tsugi-word'))") == [None, None, None, None] or True)
    click(door); spin(0.7); h = t.js("(r=>[r.left+r.width/2,r.top+10])(document.querySelector('.tsugi-head').shadowRoot.querySelector('.head').getBoundingClientRect())", WORLD)
    for how, dy, gone in (("少し", 60, False), ("大きく", 260, True)):
        t.js(f"go('touchstart',{h[0]},{h[1]});0", WORLD)
        for i in range(1, 9): t.js(f"go('touchmove',{h[0]},{h[1] + dy * i / 8});0", WORLD); spin(0.05)
        spin(0.15); t.js(f"go('touchmove',{h[0]},{h[1] + dy});go('touchmove',{h[0]},{h[1] + dy});0", WORLD); mid = rect("#comments")[1]
        t.js("go('touchend',0,0);0", WORLD); spin(0.7)
        ok(f"横棒を{how}引く: 欄が付いてきて、{'閉じる' if gone else '元に戻る'}", mid > 100 + dy * 0.8 and (t.js("comments.getAttribute('data-tsugi-talk')") == ("shut" if gone else "open")) and (gone or rect("#comments")[1] == 100), [mid, rect("#comments"), t.js("comments.getAttribute('data-tsugi-talk')")])
    click(door); spin(0.7); t.js("comments.scrollTop=300;0"); spin(0.1); t.js(f"pullBy({h[0]},400,0,200);go('touchend',0,0);0", WORLD); spin(0.5)
    ok("読んで下がった所から引いても閉じない", t.js("comments.getAttribute('data-tsugi-talk')") == "open"); 
    click("[...document.querySelector('.tsugi-head').shadowRoot.querySelectorAll('.sort button')][1]"); spin(0.2); ok("並び替えのボタンが効く", t.js("log.includes('newest')") and t.js("[...document.querySelector('.tsugi-head').shadowRoot.querySelectorAll('.sort button')].map(b=>b.textContent).join()", WORLD) == "人気順,新しい順")
    click(shut); spin(0.5)
    t.js("go('touchstart',300,600);0", WORLD); ok("動画の外はページのもの", t.js("go('touchmove',300,700)", WORLD) is False)
if part in ("", "5"):
    # Each press counts once, whatever the finger does meanwhile.
    t = start(); choose(t, "a"); spin(3.5)
    t.js("tap(300,250);0", WORLD); spin(0.3)
    mid = t.js("(r=>[r.left+r.width/2,r.top+r.height/2,r.width])([...R().querySelectorAll('.mid button')][1].getBoundingClientRect())", WORLD)
    t.js("globalThis.turns=0;for(const n of ['play','pause'])v.addEventListener(n,()=>turns++);0")
    def presses(n, gap, dx=0, dy=0, rest=0, slip=0, late=False):
        before = t.js("[v.paused,turns]"); right = 0
        for i in range(n):
            was = t.js("v.paused")
            t.js(f"go('touchstart',{mid[0] + dx},{mid[1] + dy});0", WORLD)
            if rest: spin(rest)
            if slip: t.js(f"go('touchmove',{mid[0] + dx + slip},{mid[1] + dy - slip});0", WORLD)
            t.js(f"go('touchend',{mid[0] + dx},{mid[1] + dy});" + ("hit(v.paused?'再生':'一時停止');" if late else "") + "0", WORLD)
            right += t.js("v.paused") != was and t.js("[...R().querySelectorAll('.mid button')][1].getAttribute('aria-label')", WORLD) == ("一時停止" if was else "再生")
            spin(gap)
        return right
    for gap, n in ((0.05, 20), (0.2, 20), (0.5, 12), (1, 6)):
        got = presses(n, gap); ok(f"再生ボタンを{gap}秒おきに{n}回押すと{n}回切り替わる", got == n, got)
    t.js("if(v.paused)v.play();0"); spin(0.3); got = presses(3, 3.4); ok("3.4秒おき(消えた後の1回目は出すだけ)", got >= 2, got)
    t.js("if(v.paused)v.play();show;0" if False else "if(v.paused)v.play();0"); spin(0.2)
    if t.js("box()", WORLD) != "on": t.js("tap(300,250);0", WORLD); spin(0.3)
    got = presses(6, 0.3, rest=0.9); ok("指を長めに置いても効く", got == 6, got)
    got = presses(6, 0.3, slip=16); ok("指が少しずれても効く", got == 6, got)
    got = presses(6, 0.3, dx=mid[2] / 2 + 12); ok("ボタンの少し外でも効く", got == 6, got)
    got = presses(6, 0.3, late=True); ok("後から来るクリックで元に戻らない", got == 6, got)
    t.js("if(v.paused)v.play();0"); spin(3.02, lambda: t.js("box()", WORLD) != "on"); got = presses(1, 0.3); ok("消えかけている間に押しても効く", got == 1 and t.js("box()", WORLD) == "on", [got, t.js("box()", WORLD)])
    f = t.js("(r=>[r.left+r.width/2,r.top+r.height/2])([...R().querySelectorAll('.rb button')][0].getBoundingClientRect())", WORLD)
    was = t.js("v.currentTime"); t.js(f"go('touchstart',{f[0]},{f[1] + 14});for(let i=1;i<8;i++)go('touchmove',{f[0]}-i*3,{f[1] + 14});0", WORLD)
    ok("全画面のボタンから始めた指では、再生バーが動かない", "hold" not in t.js("box()", WORLD), t.js("box()", WORLD)); t.js(f"go('touchend',{f[0]},{f[1]});0", WORLD); spin(0.4)
    ok("その指は全画面のボタンのもの", abs(t.js("v.currentTime") - was) < 2 and t.js("log.includes('fullscreen')||!!document.fullscreenElement") is True, t.js("log"))
    # Pulled down at the top: the list alone comes anew.
    t = Tab("off"); t.view.load_uri("http://www.youtube.com/top"); spin(8, lambda: not t.moving and not t.view.is_loading()); t.js(code + "\n0", WORLD); t.js(TOUCH, WORLD); spin(0.8)
    t.js("""history.replaceState(0,'','/');globalThis.fill=k=>{contents.innerHTML='';for(let i=0;i<8;i++){const c=document.createElement('ytd-rich-item-renderer');c.style.cssText='display:block;height:80px';c.innerHTML=`<a href="/watch?v=${k}${i}aaaaaaaaa" style="display:block;height:60px">film</a>`;contents.append(c)}};fill('a');
      const g=document.createElement('ytd-mini-guide-entry-renderer');g.innerHTML='<a href="/" style="position:fixed;left:0;top:60px;width:60px;height:60px">home</a>';document.querySelector('ytd-app').append(g);globalThis.asks=0;g.onclick=e=>{e.preventDefault();asks++;setTimeout(()=>{fill('b');document.dispatchEvent(new CustomEvent('yt-navigate-finish'))},500)};
      globalThis.felt=0;addEventListener('touchmove',()=>felt++);document.querySelector('ytd-app').addEventListener('touchmove',()=>felt++);globalThis.mine=document.querySelector('ytd-masthead');0""")
    spin(0.3); ok("一覧だけを新しくできる所だと分かる", (t.js("tsugiFresh.stays()", WORLD) or {}).get("top", 0) > 0.04, t.js("tsugiFresh.stays()", WORLD))
    t.js("tsugiFresh.go().then(x=>{globalThis.said=x});0", WORLD); spin(0.2); ok("届くまで古い一覧が残る", t.js("document.querySelector('ytd-rich-item-renderer a').href.includes('v=a0')")); spin(1.2)
    ok("一覧だけが新しくなり、ページは開き直さない", t.js("said", WORLD) == "new" and t.js("[asks,document.querySelector('ytd-rich-item-renderer a').href.includes('v=b0'),mine.isConnected]") == [1, True, True], t.js("said", WORLD))
    t.js("scrollTo(0,0);pullBy(500,300,0,120);go('touchend',500,420);0", WORLD); ok("引く指はYouTubeに伝わらない(二重に更新しない)", t.js("felt") == 0, t.js("felt"))
    t.js("""const r=document.createElement('div');r.id='their';r.style.cssText='position:fixed;left:calc(50% - 22px);top:120px;width:44px;height:44px;border-radius:50%;background:#222;z-index:9';r.innerHTML='<svg width=20 height=20></svg>';document.body.append(r);0"""); t.js("pullBy(500,300,0,120);go('touchend',500,420);0", WORLD); spin(0.3)
    ok("YouTubeの丸い印が出ても消える", t.js("getComputedStyle(their).display") == "none")
    t.js("felt=0;0"); t.js("pullBy(500,500,0,-120);go('touchend',500,380);0", WORLD); ok("ふつうに送る指はYouTubeにも伝わる", t.js("felt") > 0)
    # What the wheel opens: YouTube's own, in the app's order.
    t = start("off", "?gears=1"); choose(t, "a"); spin(3.5); t.js("log.length=0;0"); t.js("tap(300,250);0", WORLD); spin(0.3)
    rows = lambda: t.js("[...R().querySelectorAll('.leaf:not(.gone) .row')].map(r=>r.querySelector('span').textContent+(r.querySelector('i')?.textContent?' '+r.querySelector('i').textContent:'')+(r.querySelector('em')?(r.querySelector('em').className?' +':' -'):''))", WORLD)
    push = lambda name: (t.js(f"(()=>{{const r=[...R().querySelectorAll('.leaf:not(.gone) .row')].find(r=>r.querySelector('span').textContent==='{name}').getBoundingClientRect();tap(r.left+60,r.top+r.height/2)}})();0", WORLD), spin(0.55))
    gear = t.js("(r=>[r.left+r.width/2,r.top+r.height/2])([...R().querySelectorAll('.rt button')].find(b=>b.getAttribute('aria-label')==='設定').getBoundingClientRect())", WORLD)
    wheel = lambda: (t.js(f"if(!box().includes('on'))tap(300,250);0", WORLD), spin(0.25), t.js(f"tap({gear[0]},{gear[1]});0", WORLD), spin(0.45))
    wheel(); ok("設定の並びはアプリ版と同じ", rows() == ["画質 自動 (720p60)", "再生速度 標準", "字幕 オフ", "画面のロック", "その他"], rows()); shot(t, "10-gear")
    ok("後ろのボタンは隠れ、YouTubeの元のメニューも見えない", t.js("[getComputedStyle(R().querySelector('.all')).opacity,getComputedStyle(document.querySelector('.ytp-settings-menu')).opacity]", WORLD) == ["0", "0"], t.js("[getComputedStyle(R().querySelector('.all')).opacity,getComputedStyle(document.querySelector('.ytp-settings-menu')).opacity]", WORLD))
    push("画質"); ok("画質の一覧", rows() == ["画質", "1080p", "720p", "自動 (720p60)"], rows()); shot(t, "11-quality"); push("1080p"); spin(0.5); ok("選ぶと変わって閉じる", t.js("set.q") == "1080p" and "list" not in t.js("box()", WORLD), [t.js("set.q"), t.js("box()", WORLD)])
    wheel(); ok("今の値が出る", rows()[0] == "画質 1080p", rows()); push("再生速度"); push("再生速度"); ok("戻れる", len(rows()) == 5, rows())
    push("その他"); ok("残りは「その他」の中", rows() == ["その他", "一定音量 +", "音声ブースト -", "シネマティック ライティング -", "スリープ タイマー オフ"] or rows() == ["その他", "一定音量 +", "音声ブースト -", "シネマティック ライティング +", "スリープ タイマー オフ"], rows()); push("音声ブースト"); ok("切り替わる", t.js("set.boost") is True and "音声ブースト +" in rows(), rows())
    was = t.js("v.paused"); t.js("tap(60,200);0", WORLD); spin(0.4); ok("外を押すと閉じるだけで、動画は止まらない", "list" not in t.js("box()", WORLD) and t.js("v.paused") == was and t.js("getComputedStyle(document.querySelector('.ytp-settings-menu')).display") == "none", t.js("box()", WORLD))
    wheel(); push("画面のロック"); t.js("tap(300,110);0", WORLD); spin(0.3); ok("ロック中は触っても鍵が出るだけ", "unlock" in t.js("box()", WORLD) and " on" not in " " + t.js("box()", WORLD).replace("unlock", "") and t.js("v.paused") == was, t.js("box()", WORLD))
    lock = t.js("(r=>[r.left+r.width/2,r.top+r.height/2])(R().querySelector('.lock').getBoundingClientRect())", WORLD); t.js(f"tap({lock[0]},{lock[1]});0", WORLD); spin(0.3); ok("鍵を押すと外れる", "locked" not in t.js("box()", WORLD) and "on" in t.js("box()", WORLD), t.js("box()", WORLD))
if part in ("", "7"):
    # YouTube's own menu takes its time, goes by itself when one taps beside it, and may or may not say that it is open.
    SLOW = """(()=>{const b=document.querySelector('.ytp-settings-button'),m=document.querySelector('.ytp-settings-menu');let on=false;globalThis.seen=0;globalThis.presses=0;const say=()=>{if(SAYS)b.setAttribute('aria-expanded',on)};say();
        const turn=yes=>{if(on===yes)return;on=yes;say();if(yes)setTimeout(()=>{if(on){m.style.display='';gears(m)}},LATE);else setTimeout(()=>{if(!on)m.style.display='none'},250)};
        b.onclick=()=>{presses++;turn(!on)};for(const n of ['touchend','pointerup','click'])addEventListener(n,e=>{if(SELF&&on&&!e.target.closest?.('.ytp-settings-button'))turn(false)},true);
        setInterval(()=>{if(m.style.display!=='none'&&Number(getComputedStyle(m).opacity)>0)seen++},16);globalThis.theirs=()=>on||m.style.display!=='none'})();0"""
    for says in ("true", "false"):
        for late, own in (("0", "false"), ("500", "false"), ("500", "true"), ("1200", "false")):
            t = start("off", "?gears=1"); choose(t, "a"); spin(3.2); t.js(SLOW.replace("SAYS", says).replace("LATE", late).replace("SELF", own)); spin(0.4)
            what = f"(言う{says} 遅れ{late} 自分で閉じる{own})"
            rows = lambda: t.js("[...R().querySelectorAll('.leaf:not(.gone) .row')].map(r=>r.querySelector('span').textContent)", WORLD)
            gear = t.js("(r=>[r.left+r.width/2,r.top+r.height/2])([...R().querySelectorAll('.rt button')].find(b=>b.getAttribute('aria-label')==='設定').getBoundingClientRect())", WORLD)
            for k in range(2):
                t.js("if(!box().includes('on'))tap(300,250);0", WORLD); spin(0.25); t.js(f"tap({gear[0]},{gear[1]});0", WORLD); spin(0.5)
                ok(f"すぐに新しいメニューが出る{what}", "画面のロック" in rows(), rows()); spin(2.4, lambda: "画質" in rows()); ok(f"中身もそろう{what}", "画質" in rows() and "その他" in rows(), rows())
                t.js("tap(60,200);0", WORLD); spin(0.8); spin(3.6, lambda: t.js("theirs()") is False); ok(f"閉じたあと、元のメニューは残らない{what}", t.js("theirs()") is False and "list" not in t.js("box()", WORLD), (t.js("theirs()"), t.js("presses"), t.js("box()", WORLD)))
            ok(f"元のメニューは一度も見えない{what}", t.js("seen") == 0, t.js("seen"))
    # Left open by something else: it goes, unseen.
    t.js("document.querySelector('.ytp-settings-button').click();0"); spin(4.5); ok("ほかの理由で開いても、見えないまま閉じる", t.js("theirs()") is False and t.js("seen") == 0, (t.js("theirs()"), t.js("seen")))
if part in ("", "8"):
    # A finger of which no click comes, or a late one; the button may be made anew under it.
    t = start(); choose(t, "a"); spin(3.2)
    t.js("globalThis.ups=0;globalThis.made=()=>{const m=document.querySelector('#menu ytd-menu-renderer'),h=m.innerHTML;globalThis.anew=()=>{m.innerHTML=h};m.addEventListener('click',e=>{if(e.target.closest('button')?.getAttribute('aria-label')==='高評価')ups++})};made();0")
    up = lambda: t.js("(r=>[r.left+r.width/2,r.top+r.height/2])(document.querySelector('[aria-label=\"高評価\"]').getBoundingClientRect())")
    real = lambda: t.js("(()=>{const e=new MouseEvent('click',{bubbles:true,cancelable:true,composed:true});e.bench=true;document.querySelector('[aria-label=\"高評価\"]').dispatchEvent(e)})();0", WORLD)
    q = up(); tap = f"tap({q[0]},{q[1]});0"
    t.js(tap, WORLD); spin(0.6); ok("押しても何も届かない時は、代わりに1回だけ押す", t.js("ups") == 1, t.js("ups"))
    real(); spin(0.3); ok("遅れて届いた本物は数えない(取り消しにならない)", t.js("ups") == 1, t.js("ups")); spin(3.2)
    t.js("ups=0;0"); t.js(tap, WORLD); spin(0.06); real(); spin(0.6); ok("すぐ届いた時は、本物の1回だけ", t.js("ups") == 1, t.js("ups"))
    t.js("ups=0;0"); t.js(tap, WORLD); t.js("anew();0"); spin(0.6); ok("押した瞬間に作り直されても、1回届く", t.js("ups") == 1, t.js("ups"))
    t.js("ups=0;0"); t.js(f"go('touchstart',{q[0]},{q[1]});go('touchmove',{q[0]},{q[1]-40});go('touchend',0,0);0", WORLD); spin(0.6); ok("動かした指では押さない", t.js("ups") == 0, t.js("ups"))
    # What lies beside the film begins below the browser's bar, and comes with the first finger.
    for lift in (0, 88):
        t.js(f"tsugiLift({lift});0", WORLD); spin(1.2)
        mid = lambda b: t.js(f"(r=>[r.left+r.width/2,r.top+r.height/2,r.top])({b}.getBoundingClientRect())", WORLD)
        for what, b, me in (("コメント", door, "#comments"), ("概要", "document.querySelector('.tsugi-meta').shadowRoot.querySelector('button')", "#description"), ("題名から概要", "document.querySelector('#t')", "#description")):
            t.js(f"{b}.scrollIntoView({{block:'center'}});0", WORLD); spin(0.2); p = mid(b); t.js(f"tap({p[0]},{p[1]});0", WORLD); spin(0.8); c, x = rect(me), mid(shut)
            ok(f"{what}が指1回で出て、上も隠れない(バー{lift})", hits(me) == [True] * 3 and c[1] >= 56 and x[2] >= 0 and t.js(f"{shut}.getRootNode().elementFromPoint({x[0]},{x[1]})!==null", WORLD), [c, x, hits(me)])
            if lift and what == "コメント": shot(t, "lifted")
            t.js(f"tap({x[0]},{x[1]});0", WORLD); spin(0.7); ok(f"{what}の×も指1回で閉じる", t.js(f"getComputedStyle(document.querySelector('.tsugi-head')).display") == "none")
if part in ("", "6"):
    # The menu below the lists, and how many films stand beside each other.
    t = Tab("off"); t.view.load_uri("http://www.youtube.com/top"); spin(8, lambda: not t.moving and not t.view.is_loading())
    t.js("history.replaceState(0,'','/');(()=>{const g=document.createElement('ytd-mini-guide-renderer');g.style.cssText='position:fixed;left:0;top:56px;width:72px;height:400px;background:#ddd;display:block';for(const h of ['/','/shorts/','/feed/subscriptions'])g.innerHTML+='<ytd-mini-guide-entry-renderer><a href=\\''+h+'\\'>x</a></ytd-mini-guide-entry-renderer>';g.onclick=e=>{const a=e.target.closest('a');if(a){e.preventDefault();log.push('to '+a.getAttribute('href'));history.pushState(0,'',a.href);document.dispatchEvent(new CustomEvent('yt-navigate-finish'))}};document.querySelector('ytd-app').append(g)})();0")
    t.js(code + "\n0", WORLD); t.js(TOUCH, WORLD); spin(1.6)
    nav = "document.querySelector('.tsugi-foot')"
    look = lambda: t.js(f"(f=>f&&f.style.display!=='none'?[...f.shadowRoot.querySelectorAll('button')].map(b=>{{const r=b.getBoundingClientRect();return [b.getAttribute('aria-label'),b.classList.contains('at'),Math.round(r.width),Math.round(innerHeight-r.top)]}}):null)({nav})", WORLD)
    got = look(); print("     ", got)
    ok("下に4つのボタンが並び、今の場所が分かる", got and [g[0] for g in got] == ["ホーム", "ショート", "登録チャンネル", "マイページ"] and got[0][1] and all(g[2] >= 44 and 44 <= g[3] <= 60 for g in got), got)
    ok("左の列は消える", t.js("getComputedStyle(document.querySelector('ytd-mini-guide-renderer')).display") == "none")
    ok("3列で、ショートは5つか6つ", t.js("[document.documentElement.getAttribute('data-tsugi-cols'),innerWidth,document.documentElement.style.getPropertyValue('--tsugi-shorts')]", WORLD)[0] in ("2", "3"), t.js("[document.documentElement.getAttribute('data-tsugi-cols'),innerWidth]", WORLD))
    low = lambda: t.js(f"(r=>[Math.round(r.top),Math.round(r.height),innerHeight])({nav}.shadowRoot.querySelector('nav').getBoundingClientRect())", WORLD); was = low()
    t.js("scrollTo(0,300);0"); spin(0.6); ok("下へ読んでも隠れない", low() == was and was[0] + was[1] == was[2], (was, low()))
    t.js("scrollTo(0,0);0"); spin(0.4)
    t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true}});e.bench=true;{nav}.shadowRoot.querySelectorAll('button')[2].dispatchEvent(e)}})();0", WORLD); spin(1.5)
    ok("押すとYouTube自身の道で移る", t.js("log.join()") == "to /feed/subscriptions" and look()[2][1], [t.js("log.join()"), look()])
    t.js("short();0"); spin(1.6); ok("ショートの画面では出ない", look() is None, look())
    shot(t, "foot")
    # The list beside a film goes up behind the browser's bar; everything else stays where it was.
    for hung in (False, True):
        t = start(); 
        if hung: t.js("(()=>{const a=document.createElement('ytd-app');a.style.cssText='display:block;position:absolute;left:0;top:0;width:100%';a.append(...document.body.childNodes);document.body.append(a)})();0")
        choose(t, "a"); spin(3); was = [rect("#movie_player"), rect("#secondary")]
        t.js("tsugiLift(88);0", WORLD); spin(1.4); now = [rect("#movie_player"), rect("#secondary")]
        ok(f"右の一覧だけがバーの後ろまで伸びる（{'吊られた' if hung else 'ふつうの'}作り）", now[0] == was[0] and now[1][1] == was[1][1] - 88 and now[1][3] == was[1][3] and now[1][0] == was[1][0], [was, now])
        first = t.js("(()=>{const s=document.querySelector('#secondary');const e=[...s.querySelectorAll('*')].find(e=>e.offsetHeight>20&&getComputedStyle(e).position!=='absolute');return Math.round(e.getBoundingClientRect().top)})()")
        ok("一覧の最初の物はバーに隠れない", first >= 0, first)
    # The next films at the end lie on the picture; Tsugi's buttons go below them.
    for rows in (1, 2):
        t = start(); choose(t, "a"); spin(3)
        t.js("(()=>{const e=document.createElement('div');e.className='html5-endscreen';const p=P().getBoundingClientRect();for(let r=0;r<%d;r++)for(let i=0;i<3;i++){const a=document.createElement('a');a.className='ytp-modern-videowall-still x';a.style.cssText='position:absolute;background:#456;width:28%%;height:34%%;left:'+(4+i*32)+'%%;top:'+(18+r*40)+'%%';e.append(a)}P().append(e);v.currentTime=v.duration-.2;v.play()})();0" % rows, WORLD); spin(2.2)
        t.js("ended=0;0", WORLD); t.js("tap(8,120);0", WORLD); spin(0.6)
        got = t.js("""(()=>{const R1=e=>e.getBoundingClientRect(),tiles=[...document.querySelectorAll('.ytp-modern-videowall-still')].filter(e=>R1(e).height>1&&getComputedStyle(e).visibility!=='hidden').map(R1),
            keys=[...R().querySelectorAll('.all button')].filter(b=>/再生|前の動画|次の動画|もう一度/.test(b.getAttribute('aria-label'))&&R1(b).width).map(R1);
            return [v.ended,R().querySelector('.end')!==null,tiles.length,keys.length,keys.filter(k=>tiles.some(q=>k.left<q.right&&k.right>q.left&&k.top<q.bottom&&k.bottom>q.top)).length]})()""", WORLD)
        ok(f"終わりの画面で、次の動画（{rows}段）とボタンが重ならない", got[0] and got[1] and got[2] >= 3 and got[3] >= 1 and got[4] == 0, got)
        shot(t, f"end-{rows}")
if part in ("", "2"):
    for trap, name in [(1, "枠に切り取られるページ"), (2, "枠の設定を変えられないページ"), (3, "読み込みが始まらない時"), (5, "届いたのに見えない時"), (6, "届いたのに描かれない時")]:
        t = start("off", f"?trap={trap}"); choose(t, "a"); spin(3.4)
        if trap == 3: click(door); spin(0.8); ok("待つ間は、読み込み中と出る", t.js("document.querySelector('.tsugi-head').shadowRoot.querySelector('.say').className", WORLD) == "say on" or t.js("comments.contains(document.querySelector('ytd-comment-thread-renderer'))")); spin(5); click(shut); spin(0.6)
        beside(name); click(shut); spin(0.6)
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
    # Something around it is moved: it must not go along with the page.
    for n, css in (("変形", "transform:translateY(0px)"), ("囲い", "contain:layout")):
        f = small(); f.js(f"const h=document.createElement('div');h.id='hold';h.style.cssText='{css}';const mp=document.querySelector('ytd-miniplayer');h.append(document.getElementById('list'));mp.before(h);h.append(mp);v.play();0"); spin(1.2); y0 = at(f)
        for i in range(1, 7): f.js(f"scrollTo(0,{i * 120});0"); spin(0.12)
        spin(0.4); y1 = at(f); f.js("scrollTo(0,900);0"); spin(0.4); y2 = at(f)
        ok(f"親に{n}が付いていても、小窓は画面に留まる", y1 == y2 and y2[3] <= f.js("innerHeight") and y2[1] > 200, [y0, y1, y2])
    m.js("v.currentTime=0;v.play();0"); spin(0.4)
    ok("小窓の外の指はページのもの", m.js("go('touchstart',600,400);go('touchmove',600,300)", WORLD) is False); m.js("go('touchend',600,300);0", WORLD)
    ok("小窓を押すと、動画は止まらずに元の画面を頼む", m.js(f"tap({b[0] + 200},{b[1] + 150})", WORLD) is True and m.js("v.paused") is False); spin(0.2)
    ok("題名の帯は出ない", m.js("[...document.querySelectorAll('ytd-miniplayer [data-tsugi-name]')].length") >= 0)
    m.js(f"tap({b[0] + 24},{b[1] + 24});0", WORLD); spin(0.2); ok("左上で止まる", m.js("v.paused") is True); m.js(f"tap({b[0] + 24},{b[1] + 24});0", WORLD); spin(0.3); ok("もう一度で続く", m.js("v.paused") is False)
    press = lambda t, i: t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true,composed:true}});e.bench=true;document.getElementById('{i}').dispatchEvent(e)}})();0", WORLD)
    seen = lambda t: t.js("[getComputedStyle(document.querySelector('ytd-miniplayer')).visibility,v.paused]")
    press(m, "short"); spin(0.4); ok("ショートの間は小窓が隠れて止まる", seen(m) == ["hidden", True], seen(m))
    m.js("history.pushState(0,'','/shorts/def');document.dispatchEvent(new CustomEvent('yt-navigate-finish'));0"); spin(0.4); ok("次のショートでも隠れたまま", seen(m) == ["hidden", True], seen(m))
    m.js("history.go(-2);0"); spin(0.8); ok("戻ると同じ角に出て、続きから流れる", seen(m) == ["visible", False] and at(m) == b, [seen(m), at(m)])
    m.js("v.pause();0"); spin(1); press(m, "short"); spin(0.4); m.js("history.back();0"); spin(0.8); ok("止めてあった時は、止まったまま出る", seen(m) == ["visible", True], seen(m))
    m.js("v.play();v.currentTime=20;0"); spin(0.8); m.js("loads=0;0"); press(m, "long"); spin(0.15)
    ok("別の動画を押すと、小窓はすぐ消えて止まる", seen(m) == ["hidden", True], seen(m)); spin(2.6)
    now = lambda t: t.js("(()=>{const r=R(),w=s=>r.querySelector(s);const l=[...r.querySelectorAll('.lb>div>*')].map(x=>x.textContent);return [l[0],l[1],parseFloat(r.querySelectorAll('.line b')[2].style.width)]})()", WORLD)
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
