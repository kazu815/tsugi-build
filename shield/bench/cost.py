"""Which of Tsugi's scripts takes how much of a restless page's time, by kind of work:
python3 cost.py DATA_FOLDER list|film [another folder with the scripts, to compare]."""
import sys
here, __file__ = __file__, __file__.replace("cost.py", "tube.py")
scene = sys.argv[2]; old = sys.argv[3] if len(sys.argv) > 3 else ""; sys.argv = sys.argv[:2]
exec(open(__file__).read().split("\ncover = ")[0])
if old: scripts = pathlib.Path(old)
BIG = open(__file__.replace("tube.py", "heavy.py")).read().split('BIG = """')[1].split('"""')[0]
# Each script gets clocks of its own: whatever it is called back for is timed, layout it forces included.
CLOCK = """globalThis.tsugiCost??={};const $t=(n,f)=>typeof f!=='function'?f:function(...a){const s=performance.now();try{return f.apply(this,a)}finally{const c=tsugiCost[n]??=[0,0,0],d=performance.now()-s;c[0]+=d;c[1]++;c[2]=Math.max(c[2],d)}};
const $w=(k,C)=>class extends C{constructor(f,...r){super($t(k,f),...r)}};
const $line=()=>{const l=(new Error).stack.split('\\n').slice(2,3).join('').match(/:(\\d+):\\d+$/);return l?l[1]:'?'};
"""
def wrap(name, code):
    n = name.split(".")[0]
    return f"""(()=>{{{CLOCK}
const setInterval=(f,ms,...a)=>window.setInterval($t('{n} every '+ms+' #'+$line(),f),ms,...a),setTimeout=(f,ms,...a)=>window.setTimeout($t('{n} after '+(ms??0)+' #'+$line(),f),ms,...a),
MutationObserver=$w('{n} changes',window.MutationObserver),ResizeObserver=$w('{n} sizes',window.ResizeObserver),requestAnimationFrame=f=>window.requestAnimationFrame($t('{n} frame',f)),
addEventListener=(t,f,o)=>window.addEventListener(t,$t('{n} on '+t,f),o);
{code}
}})()"""
equip = Tab.equip
def equipped(self, url):
    self.ucm.remove_all_scripts()
    conf = {"key": self.key, "level": "strong", "allowed": [], "site": call("site", url)}
    at = (WebKit.UserContentInjectedFrames.TOP_FRAME, WebKit.UserScriptInjectionTime.START)
    if scene != "none":
        for f in ("shield.js", "youtube.js", "tube.js", "video.js", "rapid.js", "hold.js", "chat.js", "sound.js", "hear.js", "skip.js", "watch.js"):
            if not (scripts / f).exists(): continue
            text = wrap(f, (scripts / f).read_text()).replace("/*CONF*/{}", json.dumps(conf)).replace("/*DOUBLES*/[]", call("doubles", shield)).replace("e.isTrusted", "(e.isTrusted || e.bench)")
            self.ucm.add_script(WebKit.UserScript.new_for_world(text, *at, WORLD, None, None))
Tab.equip = equipped
t = Tab("strong"); t.view.load_uri("http://www.youtube.com/like"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4)
if scene == "film":
    choose(t, "a"); spin(2)
    t.js(BIG.replace("document.body.appendChild(document.createElement('div'));let h", "document.querySelector('#secondary').appendChild(document.createElement('div'));let h")
         .replace("document.body.appendChild(document.createElement('div'));bar", "document.querySelector('.ytp-chrome-bottom').appendChild(document.createElement('div'));bar"))
else: t.js(BIG)
# A finger that scrolls, all the time.
t.js("""(()=>{let n=0;const s=document.scrollingElement;setInterval(()=>{const m=s.scrollHeight-innerHeight;s.scrollTop=Math.abs((n+=14)%(2*Math.min(m,9000))-Math.min(m,9000));const x=[...document.querySelectorAll('[data-tsugi-right],[data-tsugi-left]')];for(const e of x)e.scrollTop=n%3000},16)})();0""")
spin(3); t.js("globalThis.tsugiCost={};0", WORLD); t.js("Object.assign(lag,{sum:0,most:0,n:0,at:performance.now()});0"); spin(8)
c = t.js("tsugiCost", WORLD) or {}
print(scene, old or "now", "all:", round(sum(v[0] for v in c.values()) / 80, 1), "% of the time;", t.js("'busy '+Math.round(lag.sum/(performance.now()-lag.at)*1000)/10+' %, longest '+Math.round(lag.most)+' ms, elements '+document.getElementsByTagName('*').length"))
for k, v in sorted(c.items(), key=lambda x: -x[1][0])[:14]: print(f"  {v[0] / 80:6.2f} %  {v[1]:5} times  most {v[2]:5.1f} ms  {k}")
