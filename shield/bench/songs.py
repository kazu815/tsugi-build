"""Whether the opening and ending songs of series are found in what players hand over, and nothing else
is taken for one. Like hands.py: python3 songs.py DATA_FOLDER KIND [KIND …], sounds from $EPISODES."""
import sys
KINDS = sys.argv[2:]; sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("songs.py", "run.py")).read().split("\ncases, failed")[0])
bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {'' if is_ else shown}", flush=True)
def own(name): return (scripts / name).read_text().replace("e.isTrusted", "(e.isTrusted || e.bench)").replace("webkit.messageHandlers.tsugi", "globalThis.line")
# What the app keeps, here in the page.
SHOP = """globalThis.sent=[];globalThis.shop=%s;globalThis.mine=%d;globalThis.line={postMessage(m){sent.push(m.t+(m.done?' done '+m.good:''));let r=null;if(m.t==='songs'){if(m.shut)shop.shut=true;else if(m.film){shop.films=shop.films.filter(f=>f.n!==mine);shop.films.push({n:mine,...m.film})}else if(m.song){shop.songs.push({id:'s'+shop.songs.length,seen:false,...m.song});r='s'}else if(m.again){const s=shop.songs.find(s=>s.id===m.again);s.seen=true;r=true}else if(!m.good)r={shut:shop.shut,songs:shop.songs,films:shop.films.map(f=>({...f,mine:f.n===mine}))}}return Promise.resolve(r===null?null:JSON.parse(JSON.stringify(r)))}};0"""
def episode(kind, n, shop, scout=False, sec=40, host="ok-player.com"):
    t = Tab("off"); t.view.load_uri(f"http://{host}/series/{kind}/{n}?wait=1&v=abcdefghij{n}"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.3)
    t.js(own("hear.js").replace("/*TUNE*/''", "'k'") + "\n0"); t.js(SHOP % (json.dumps(shop), n), WORLD)
    t.js(f"globalThis.tsugiSkips={{key:'k',scout:{'true' if scout else 'false'}}};0", WORLD)
    for f in ("video.js", "skip.js"): t.js(own(f) + "\n0", WORLD)
    t.js("begin();0")
    return t
state = lambda t: t.js("tsugiSkip.state()", WORLD) or {}
def near(p, a, b): return abs(p["from"] - a) < 0.8 and abs(p["to"] - b) < 0.8
TRUTH = {1: ((48.3, 137.8), (601.8, 691.8)), 2: ((0, 89.5), (627.4, 717.4)), 3: ((121.77, 211.27), (588.1, 678.1))}
empty = {"songs": [], "films": [], "shut": False}
for kind in KINDS:
    t0 = time.time(); shop = json.loads(json.dumps(empty))
    for n in (1, 2):
        t = episode(kind, n, shop, True); spin(45, lambda: any(x.startswith("scout done") for x in t.js("sent", WORLD) or []))
        shop = t.js("shop", WORLD); s = state(t)
        print("   ", kind, n, "scouted in", round(time.time() - t0, 1), "s", s.get("now"), t.js("state"), [x for x in t.js("sent", WORLD) if "done" in x])
    if os.environ.get("KEEP"): json.dump(shop, open(os.environ["KEEP"] + kind + ".json", "w"))
    t = episode(kind, 1, shop); spin(25, lambda: len((state(t).get("now") or {}).get("parts", [])) > 1 and t.js("state") == "have 13")
    spin(3); got = (state(t).get("now") or {}).get("parts", []); print("   ", kind, "found", got, round(time.time() - t0, 1), "s")
    if kind != "ep": ok(f"{kind}では、ボタンを出さない", not got, got); continue
    ok("1話目で、OPとEDの両方が分かる", len(got) == 2 and near(got[0], *TRUTH[1][0]) and near(got[1], *TRUTH[1][1]), got)
    t.js("document.getElementById('v').currentTime=70;0"); spin(1.2)
    ok("OPの間だけ、ボタンを出す", state(t)["mode"] == "go" and t.js("tsugiSkip.state().now.parts[0].kind", WORLD) == "op", state(t))
    press = "(()=>{const b=document.querySelector('[data-tsugi-skip]').shadowRoot.querySelectorAll('button')[%d],e=new MouseEvent('click',{bubbles:true,composed:true});e.bench=true;b.dispatchEvent(e)})();0"
    t.js(press % 1, WORLD); spin(0.6); at = t.js("document.getElementById('v').currentTime")
    ok("押すと曲の終わりへ", 137 < at < 139.5, at); ok("戻すボタンに変わる", state(t)["mode"] == "back", state(t))
    t.js(press % 1, WORLD); spin(0.6); ok("押すと元の場所へ", 69 < t.js("document.getElementById('v').currentTime") < 73)
    ok("戻した後は、もう出さない", state(t)["mode"] == "", state(t))
    shop = t.js("shop", WORLD); shop["films"] = []
    t = episode(kind, 3, shop); spin(2); t.js("document.getElementById('v').currentTime=100;0"); spin(20, lambda: (state(t).get("now") or {}).get("parts"))
    got = (state(t).get("now") or {}).get("parts", []); print("    third", got)
    ok("覚えた曲は、次の話ですぐ分かる", got and near(got[0], *TRUTH[3][0]), got)
    t.js("document.getElementById('v').currentTime=130;0"); spin(1.2); t.js(press % 0, WORLD); spin(0.5); ok("消すと、出さないことにするかを聞く", state(t)["mode"] == "never", state(t))
    t.js(press % 1, WORLD); spin(0.6); ok("このサイトでは出さない", t.js("shop.shut", WORLD) is True and state(t)["mode"] == "", state(t))
    ok("次の話を、ページの中のリンクから見つける", str(t.js("tsugiSkip.next()", WORLD)).endswith("/series/ep/2"), t.js("tsugiSkip.next()", WORLD))
print(f"{bad} failed")
