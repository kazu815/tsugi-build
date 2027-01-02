"""The full screen of a page beside another one (full.js). Like tools.py: python3 full.py DATA_FOLDER."""
import sys
sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("full.py", "run.py")).read().split("\ncases, failed")[0])

bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {'' if is_ else shown}", flush=True)
BODY = """document.adoptedStyleSheets=[];document.body.innerHTML=`<style>#out{transform:translateX(0);position:relative;z-index:0;overflow:hidden;width:300px;height:170px;margin:90px 40px}#box{width:300px;height:170px;position:relative}#in{width:300px;height:170px}#box:fullscreen .bar{color:rgb(1,2,3)}#box video{width:300px;height:170px}</style><header id=h style='position:fixed;top:0;height:40px;width:100%;background:red;z-index:99'>上</header><div id=out><div id=box><div id=in><video id=v src='http://cdn.video-ima.com/v.mp4' muted></video></div><div class=bar>帯</div></div></div><p id=p>文</p>`;window.heard=[];for(const n of ['fullscreenchange','webkitfullscreenchange'])document.addEventListener(n,()=>heard.push(n+(document.fullscreenElement?.id||'-')));for(const n of ['webkitbeginfullscreen','webkitendfullscreen'])v.addEventListener(n,()=>heard.push(n));window.said=[];document.addEventListener('KEYf',e=>said.push(JSON.parse(e.detail)));
const V=HTMLVideoElement.prototype;window.asked=0;for(const n of ['webkitEnterFullscreen','webkitExitFullscreen'])Object.defineProperty(V,n,{value:function(){asked++},writable:true,configurable:true});0"""
def open_(on=True):
    t = Tab("off"); t.view.load_uri("http://ok-player.com/links"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
    t.js(BODY); t.js((scripts / "full.js").read_text().replace("/*FULL*/{}", json.dumps({"key": "KEY", "on": on})) + "\n0"); spin(0.2); return t
rect = lambda t, s: t.js(f"(()=>{{const r=document.querySelector('{s}').getBoundingClientRect();return [Math.round(r.left),Math.round(r.top),Math.round(r.width-innerWidth),Math.round(r.height-innerHeight)]}})()")
say = lambda t, m: t.js(f"document.dispatchEvent(new CustomEvent('KEYi',{{detail:{json.dumps(json.dumps(m))}}}));0", WORLD)

t = open_(); was = t.js("JSON.stringify([...document.querySelectorAll('#out,#box,#v,#h')].map(e=>{const r=e.getBoundingClientRect();return [r.left,r.top,r.width,r.height]}))")
t.js("box.requestFullscreen().then(()=>heard.push('then'));0"); spin(0.7)
ok("箱が枠いっぱいになる", rect(t, "#box") == [0, 0, 0, 0], rect(t, "#box"))
ok("中の動画も広がる", rect(t, "#v") == [0, 0, 0, 0], rect(t, "#v"))
ok("ページは全画面になったと聞く", "fullscreenchangebox" in t.js("heard") and t.js("document.fullscreenElement.id") == "box" and t.js("document.webkitIsFullScreen") is True, t.js("heard"))
ok("全画面の時の見た目も効く", t.js("getComputedStyle(document.querySelector('.bar')).color") == "rgb(1, 2, 3)", t.js("getComputedStyle(document.querySelector('.bar')).color"))
ok("ほかの物は隠れる", t.js("getComputedStyle(h).visibility") == "hidden" and t.js("document.elementFromPoint(20,20).closest('#box')!==null") is True)
ok("アプリに伝える", t.js("said")[0]["on"] is True, t.js("said"))
t.js("document.exitFullscreen();0"); spin(0.4)
ok("出ると、元のとおりになる", t.js("JSON.stringify([...document.querySelectorAll('#out,#box,#v,#h')].map(e=>{const r=e.getBoundingClientRect();return [r.left,r.top,r.width,r.height]}))") == was and t.js("document.fullscreenElement") is None and t.js("document.querySelectorAll('[data-tsugi-in],[data-tsugi-in-way],[data-tsugi-in-film]').length") == 0, t.js("heard"))
ok("出たことも伝わる", t.js("said").__len__() == 2 and t.js("heard").count("fullscreenchange-") == 1, (t.js("said"), t.js("heard")))
t.js("heard.length=0;v.webkitEnterFullscreen();0"); spin(0.5)
ok("動画だけを頼むサイトでも、iOSの画面に渡さない", t.js("asked") == 0 and rect(t, "#v") == [0, 0, 0, 0] and "webkitbeginfullscreen" in t.js("heard") and t.js("v.controls") is True, (t.js("asked"), rect(t, "#v"), t.js("heard")))
ok("戻るボタンが上に出る", t.js("document.elementFromPoint(30,30).localName") == "div" and t.js("document.elementFromPoint(30,30).id") == "", t.js("document.elementFromPoint(30,30).outerHTML.slice(0,80)"))
t.js("document.elementFromPoint(30,30).click();0"); spin(0.4); ok("それで元に戻る", t.js("v.controls") is False and "webkitendfullscreen" in t.js("heard") and t.js("v.getBoundingClientRect().width") == 300, t.js("heard"))
t.js("box.requestFullscreen();0"); spin(0.3); say(t, {"on": False}); spin(0.3); ok("分割をやめると、全画面も終わる", t.js("document.querySelectorAll('[data-tsugi-in]').length") == 0)
t.js("v.webkitEnterFullscreen();0"); spin(0.2); ok("分割していない時は、いつものとおりiOSに任せる", t.js("asked") == 1 and t.js("document.querySelectorAll('[data-tsugi-in]').length") == 0, t.js("asked"))
say(t, {"on": True}); t.js("box.webkitRequestFullscreen();0"); spin(0.3); say(t, {"out": True}); spin(0.2); ok("アプリの「戻る」でも終わる", t.js("document.querySelectorAll('[data-tsugi-in]').length") == 0)
t.js("document.body.insertAdjacentHTML('beforeend','<iframe id=f width=320 height=180 style=\"border:0\"></iframe>');0"); spin(0.3); say(t, {"frame": [320, 180]}); spin(0.2)
ok("動画が埋め込みの中にある時は、埋め込みごと広がる", rect(t, "#f") == [0, 0, 0, 0] and t.js("said.at(-1).far") is True, rect(t, "#f")); say(t, {"free": True}); spin(0.2); ok("終わると戻る", t.js("f.getBoundingClientRect().width") == 320)
t = open_(False); ok("分割していなければ、何も変えない", t.js("document.fullscreenElement") is None and t.js("(()=>{try{box.requestFullscreen()?.catch?.(()=>{})}catch{};return document.querySelectorAll('[data-tsugi-in]').length})()") == 0)
print(f"  {bad} failed")
