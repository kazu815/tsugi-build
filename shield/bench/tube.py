"""YouTube handled as its app is (ios/Web/tube.js), on a made-up page built like YouTube's:
python3 tube.py DATA_FOLDER [FOLDER for pictures]."""
import sys
shots = sys.argv[2] if len(sys.argv) > 2 else ""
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
def start(level="off"):
    t = Tab(level); t.view.load_uri("http://www.youtube.com/like"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
    t.js(code + "\n0", WORLD)
    t.js('''globalThis.P=()=>document.querySelector('#movie_player');globalThis.R=()=>[...P().children].find(x=>x.shadowRoot)?.shadowRoot;
        globalThis.go=(type,x,y,more=[])=>{let t=document.elementFromPoint(x,y);while(t?.shadowRoot){const i=t.shadowRoot.elementFromPoint(x,y);if(!i||i===t)break;t=i}globalThis.T=type==='touchstart'?t:T;
          const e=new Event(type,{bubbles:true,cancelable:true,composed:true});e.bench=true;const p=[{clientX:x,clientY:y},...more];Object.defineProperty(e,'touches',{value:type==='touchend'?[]:p});T.dispatchEvent(e);return e.defaultPrevented};
        globalThis.tap=(x,y)=>{go('touchstart',x,y);return go('touchend',x,y)};
        globalThis.pullBy=(x,y,dx,dy,n=8)=>{go('touchstart',x,y);let p=false;for(let i=1;i<=n;i++)p=go('touchmove',x+dx*i/n,y+dy*i/n);return p};
        globalThis.hit=label=>{const b=[...R().querySelectorAll('button')].find(b=>b.getAttribute('aria-label')===label);const e=new MouseEvent('click',{bubbles:true,cancelable:true,composed:true});e.bench=true;b.dispatchEvent(e)};
        globalThis.box=()=>R().querySelector('div').className;0''', WORLD)
    return t
def choose(t, which):
    t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true,composed:true}});e.bench=true;document.getElementById('{which}').dispatchEvent(e)}})();0", WORLD)

t = start(); choose(t, "a"); spin(0.12); shot(t, "1-rising")
cover = "[...document.documentElement.children].find(x=>x.shadowRoot&&!x.className)"
ok("開く時、新しいページが下から上がってくる", t.js(f"(c=>!!c&&c.shadowRoot.querySelector('.p.up')&&c.shadowRoot.querySelector('h1').textContent)({cover})", WORLD) == "山の朝の映像")
spin(0.35); shot(t, "2-waiting"); spin(2.2)
ok("本物が出たら覆いが消える", t.js(f"!{cover}&&location.search", WORLD) == "?v=aaaaaaaaaaa", t.js(f"[!{cover},location.search]", WORLD))
spin(0.8)
ok("YouTubeのボタンの列は隠れる", t.js("[P().getAttribute('data-tsugi-tube'),getComputedStyle(P().querySelector('.ytp-chrome-bottom')).opacity]", WORLD) == ["bare", "0"], t.js("P().getAttribute('data-tsugi-tube')", WORLD))
t.js("tap(300,200);0", WORLD); spin(0.4); shot(t, "3-buttons")
ok("押すとボタンが出て、動画は止まらない", [t.js("[box(),v.paused]", WORLD), t.js("log.includes('film')")] == [["on", False], False], t.js("[box(),v.paused]", WORLD))
where = t.js("""(()=>{const p=P().getBoundingClientRect(),o={};for(const b of R().querySelectorAll('.all button')){const r=b.getBoundingClientRect();if(r.width)o[b.getAttribute('aria-label')]=[+((r.left+r.width/2-p.left)/p.width).toFixed(2),+((r.top+r.height/2-p.top)/p.height).toFixed(2)]}return o})()""", WORLD)
print("     ", where)
ok("ボタンの場所", where["一時停止"] == [0.5, 0.5] and where["前の動画"][0] < 0.45 and where["次の動画"][0] > 0.55 and where["小さくする"][0] < 0.1 and where["小さくする"][1] < 0.12 and where["設定"][0] > 0.9 and where["設定"][1] < 0.12 and where["全画面"][0] > 0.9 and where["全画面"][1] > 0.85)
t.js("hit('字幕');hit('設定');0", WORLD); spin(0.3); ok("YouTubeのボタンを代わりに押す", t.js("log.filter(x=>x!=='go'&&x!=='film').join()") == "subtitles,settings", t.js("log"))
shot(t, "4-menu"); t.js("tap(200,330);0", WORLD); spin(0.2); ok("設定の外を押すと閉じる", t.js("log.filter(x=>x==='settings').length") == 2)
t.js("hit('一時停止');0", WORLD); spin(0.3); ok("止める", t.js("v.paused") is True); t.js("hit('再生');0", WORLD); spin(0.4); ok("続ける", t.js("v.paused") is False)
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
ok("小窓を押すと戻る", t.js("(r=>Math.round(r.width)===560&&Math.round(r.top)===80)(P().getBoundingClientRect())", WORLD) is True, t.js("JSON.stringify(P().getBoundingClientRect())", WORLD))
choose(t, "b"); spin(0.15); shot(t, "8-changing")
ok("別の動画を押すと、前のはすぐ止まり、題名が替わる", t.js(f"[v.paused,{cover}?.shadowRoot.querySelector('h1').textContent,!!{cover}?.shadowRoot.querySelector('.p.now')]", WORLD) == [True, "海の夕方の映像", True], t.js(f"[v.paused,{cover}?.shadowRoot.querySelector('h1')?.textContent]", WORLD))
spin(2.5); ok("新しい動画が流れ、覆いは消える", t.js(f"[!{cover},v.paused,location.search]", WORLD) == [True, False, "?v=bbbbbbbbbbb"], t.js(f"[!{cover},v.paused,location.search]", WORLD))
# Two columns
rect = lambda q: t.js(f"(r=>[Math.round(r.left),Math.round(r.top),Math.round(r.width),Math.round(r.bottom)])(document.querySelector('{q}').getBoundingClientRect())")
spin(0.5); p0 = rect("#movie_player")
t.js("document.querySelector('#secondary').scrollTop=900;document.querySelector('#under').scrollTop=200;0"); spin(0.3)
ok("右の一覧と左の説明が別々に動き、動画は動かない", rect("#movie_player") == p0 and t.js("[document.querySelector('#secondary').scrollTop,document.querySelector('#under').scrollTop,scrollY,document.documentElement.scrollHeight<=innerHeight+1]") == [900, 200, 0, True], [rect("#movie_player"), p0, t.js("[document.querySelector('#secondary').scrollTop,document.querySelector('#under').scrollTop,scrollY,document.documentElement.scrollHeight,innerHeight]")])
t.js("document.querySelector('#under').scrollTop=9999;0"); spin(0.3); shot(t, "91-door")
door = "[...document.querySelectorAll('.tsugi-door')][0].shadowRoot.querySelector('button')"
ok("入口に件数と最初のコメント", t.js(f"{door}.textContent", WORLD) == "コメント1,234最初のコメントです", t.js(f"{door}.textContent", WORLD))
click = lambda b: t.js(f"(()=>{{const e=new MouseEvent('click',{{bubbles:true,cancelable:true,composed:true}});e.bench=true;{b}.dispatchEvent(e)}})();0", WORLD)
click(door); spin(0.3); shot(t, "92-talk"); s, c = rect("#secondary"), rect("#comments")
ok("押すと右にコメントが出る", abs(c[0] - s[0]) < 3 and abs(c[2] - s[2]) < 3 and c[1] == s[1] + 48 and t.js("getComputedStyle(comments).visibility") == "visible" and rect("#movie_player") == p0, [s, c])
t.js("comments.scrollTop=700;0"); ok("コメントだけが動く", t.js("[comments.scrollTop,scrollY]") == [700, 0])
click("document.querySelector('.tsugi-head').shadowRoot.querySelector('button')"); spin(0.3)
ok("閉じると一覧が元の位置で戻る", t.js("[getComputedStyle(comments).visibility,getComputedStyle(document.querySelector('#secondary')).visibility,document.querySelector('#secondary').scrollTop]") == ["hidden", "visible", 900])
t.js("go('touchstart',300,600);0", WORLD); ok("動画の外はページのもの", t.js("go('touchmove',300,700)", WORLD) is False)
ok("ページからは見えない", t.js("typeof tsugiOpened+typeof tsugiTube+typeof tsugiStart") == "undefined" * 3)
print(f"\n{bad} failed"); sys.exit(bool(bad))
