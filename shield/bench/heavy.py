"""How much of a large, restless page's time Tsugi's scripts take: python3 heavy.py DATA_FOLDER."""
import sys
here, __file__ = __file__, __file__.replace("heavy.py", "tube.py")
exec(open(__file__).read().split("\nt = start(); choose")[0])
p = json.loads(call("page", shield, "https://www.youtube.com/"))
BIG = """(()=>{const g=document.body.appendChild(document.createElement('div'));let h='';
for(let i=0;i<350;i++)h+=`<ytd-rich-item-renderer class="style-scope ytd-rich-grid-renderer" id="i${i}"><div id="content" class="x"><a href="/watch?v=${i}abcdefghij" class="thumb"><img width=100 height=60><span class="badge"><span>12:3${i%10}</span></span></a><div id="details" class="d"><a href="/@c${i}"><span class="av"></span></a><div class="meta"><h3 class="t"><a href="/watch?v=${i}abcdefghij"><span>ある動画の題名 ${i}</span></a></h3><div class="m"><span>チャンネル ${i}</span><span>${i}万 回視聴</span><span>${i} 日前</span></div></div><button class="b"><span class="ic"></span></button></div></div></ytd-rich-item-renderer>`;
g.innerHTML=h;const bar=document.body.appendChild(document.createElement('div'));bar.innerHTML='<i class=p></i><b>0:00</b>';let n=0;
setInterval(()=>{bar.firstChild.style.width=(n++%100)+'px';bar.firstChild.className='p q'+n%3;bar.lastChild.textContent='0:'+n;},40);
let feed=0;setInterval(()=>{const e=g.children[feed++%300].cloneNode(true);g.append(e);if(g.children.length>420)g.firstChild.remove()},300);
globalThis.lag={sum:0,most:0,at:performance.now(),n:0};const c=new MessageChannel();let last=performance.now();c.port1.onmessage=()=>{const t=performance.now(),d=t-last;last=t;if(d>3){lag.sum+=d;lag.n++}if(d>lag.most)lag.most=d;c.port2.postMessage(0)};c.port2.postMessage(0)})();0"""
def measure(name, level, code):
    t = Tab(level); t.view.load_uri("http://www.youtube.com/like"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.5)
    if code: t.js(code + "\n0", WORLD)
    t.js(BIG); spin(2); t.js("Object.assign(lag,{sum:0,most:0,n:0,at:performance.now()});0"); spin(6)
    print(f"{name:28} {t.js('[Math.round(lag.sum/(performance.now()-lag.at)*1000)/10,Math.round(lag.most),lag.n]')}  (% of the time, longest ms, times)", flush=True)
one = lambda *f: "\n".join((scripts / x).read_text() for x in f)
measure("nothing", "off", "")
measure("youtube.js", "off", one("youtube.js"))
measure("tube.js", "off", one("tube.js"))
measure("video.js+rapid.js", "off", one("video.js", "rapid.js"))
measure("all, with the shield", "strong", "")
