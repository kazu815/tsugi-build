"""Rows of videos on YouTube after an ad was taken out: python3 gaps.py DATA_FOLDER."""
import sys
here, __file__ = __file__, __file__.replace("gaps.py", "tube.py")
exec(open(__file__).read().split("\nt = start(); choose")[0])
t = start(); spin(1)
def grid(text, per, rows=False, g=24):
    items = "".join({"v": f"<ytd-rich-item-renderer id=v{i}><div id=content><a href='/watch?v=v{i}'>v{i}</a></div></ytd-rich-item-renderer>", "a": f"<ytd-rich-item-renderer id=a{i}><div id=content><ytd-ad-slot-renderer style='display:none'>ad</ytd-ad-slot-renderer></div></ytd-rich-item-renderer>",
        "s": f"<ytd-rich-section-renderer id=s{i}>shorts</ytd-rich-section-renderer>", "c": "<ytd-continuation-item-renderer id=c>...</ytd-continuation-item-renderer>"}[k] for i, k in enumerate(text))
    t.js(f"""(()=>{{document.querySelector('ytd-rich-grid-renderer')?.remove();document.body.insertAdjacentHTML('beforeend',`<ytd-rich-grid-renderer style="display:block;width:900px;position:absolute;top:900px;left:0"><style>ytd-rich-grid-renderer>#contents{{display:flex;flex-wrap:wrap}}
      ytd-rich-item-renderer{{display:block;height:80px;background:#345;margin:0 8px 20px;width:calc((100% - {g}px)/{per} - 16.01px)}}ytd-rich-item-renderer[is-in-first-column]{{margin-left:{8+g}px}}ytd-rich-section-renderer,ytd-continuation-item-renderer{{width:100%;height:60px;background:#533}}</style><div id="contents">{items}</div></ytd-rich-grid-renderer>`);
      let n=0;for(const e of document.querySelectorAll('ytd-rich-grid-renderer>#contents>*')){{if(e.localName!=='ytd-rich-item-renderer'){{n=0;continue}}if(n%{per}===0)e.setAttribute('is-in-first-column','');n++}}}})();0"""); spin(1.2)
def look(): return t.js("""(()=>{const r={};for(const e of document.querySelectorAll('ytd-rich-grid-renderer>#contents>*')){const b=e.getBoundingClientRect();if(b.width)(r[Math.round(b.top)]??=[]).push([b.left,e.id])}return Object.keys(r).sort((a,b)=>a-b).map(k=>r[k].sort((a,b)=>a[0]-b[0]).map(x=>x[1]).join(' '))})()""")
grid("vvasvvvvvvc", 3); a = look()
ok("棚の前の空きに、次の動画が上がる", a == ["v0 v1 v4", "s3", "v5 v6 v7", "v8 v9", "c"], a)
grid("vavvvvvvvc", 3); a = look(); ok("段の途中の空きも詰まる", a == ["v0 v2 v3", "v4 v5 v6", "v7 v8", "c"], a)
grid("vvvsvvvc", 3); a = look(); ok("広告がなければ、そのまま", a == ["v0 v1 v2", "s3", "v4 v5 v6", "c"], a)
grid("avvvsvvavvvvsvvvvc", 4); a = look(); ok("4つ並びで、棚が2つでも", a == ["v1 v2 v3 v5", "s4", "v6 v8 v9 v10", "v11 v13 v14 v15", "s12", "v16", "c"], a)
ok("左の端がそろう", len({x for x in t.js("[...document.querySelectorAll('ytd-rich-grid-renderer>#contents>ytd-rich-item-renderer')].filter(e=>e.offsetWidth).map(e=>Math.round(e.getBoundingClientRect().left))")}) == 4)
t.js("for(let i=20;i<26;i++)document.querySelector('ytd-rich-grid-renderer>#contents').lastElementChild.insertAdjacentHTML('beforebegin',`<ytd-rich-item-renderer id=v${i}><div>v</div></ytd-rich-item-renderer>`);0"); spin(1.2); a = look()
ok("続きが読み込まれても順に並ぶ", a[5:] == ["v16 v20 v21 v22", "v23 v24 v25", "c"], a)
t.js("document.querySelector('ytd-rich-grid-renderer').style.width='500px';document.querySelector('ytd-rich-grid-renderer style').textContent+='ytd-rich-item-renderer{width:calc((100% - 24px)/2 - 16.01px)!important}';0"); spin(1.2); a = look()
ok("幅が変わっても空きが出ない", all(len(x.split()) == 2 or x[0] in "sc" for x in a[:-2]), a)
print(f"\n{bad} failed"); sys.exit(bool(bad))
