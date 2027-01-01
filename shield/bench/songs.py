"""Whether the opening and ending songs of series are found in what players hand over, and nothing else
is taken for one. Like hands.py: python3 songs.py DATA_FOLDER KIND [KIND …], sounds from $EPISODES."""
import os, sys
KINDS = sys.argv[2:]; sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("songs.py", "run.py")).read().split("\ncases, failed")[0])
bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {'' if is_ else shown}", flush=True)
# TRIM=530: a decoder that swallows that many samples at the beginning of each piece and ends with silence, as others may.
TRIM = int(os.environ.get("TRIM", "0"))
def own(name): return (scripts / name).read_text().replace("const d = got.getChannelData(c);", f"const d = new Float32Array(got.length); d.set(got.getChannelData(c).subarray({TRIM}));" if TRIM else "const d = got.getChannelData(c);").replace("e.isTrusted", "(e.isTrusted || e.bench)").replace("webkit.messageHandlers.tsugi", "globalThis.line")
# What the app keeps, here in the page.
SHOP = """globalThis.sent=[];globalThis.shop=%s;globalThis.mine=%d;globalThis.line={postMessage(m){sent.push(m.t+(m.done?' done '+m.good:''));let r=null;if(m.t==='songs'){if(m.shut)shop.shut=true;else if(m.film){shop.films=shop.films.filter(f=>f.n!==mine);shop.films.push({n:mine,...m.film})}else if(m.song){shop.songs.push({id:'s'+shop.songs.length,seen:false,by:[mine,'x'],...m.song});r='s'}else if(m.again){const s=shop.songs.find(s=>s.id===m.again);if(!s.by.includes(mine))s.by.push(mine);r=s.seen=s.by.length>2}else if(!m.good)r={shut:shop.shut,songs:shop.songs,films:shop.films.map(f=>({...f,mine:f.n===mine}))}}return Promise.resolve(r===null?null:JSON.parse(JSON.stringify(r)))}};0"""
def episode(kind, n, shop, scout=False, sec=40, host="ok-player.com"):
    t = Tab("off"); t.view.load_uri(f"http://{host}/series/{kind}/{n}?wait=1&v=abcdefghij{n}"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.3)
    t.js("document.body.insertAdjacentHTML('beforeend','<div id=owner><a href=/@yama>山の人</a></div>');0")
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
    if kind == "marks":
        t = Tab("off"); t.view.load_uri("http://www.youtube.com/still"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.5)
        t.js("history.pushState(0,'','/watch?v=aaaaaaaaaaa');0"); t.js("globalThis.sent=[];globalThis.line={postMessage(m){sent.push(m);return Promise.resolve(m.t==='parts'?[{kind:'ad',from:5,to:30,long:60},{kind:'op',from:33,to:37,long:60},{kind:'ad',from:45,to:50,long:300}]:null)}};globalThis.tsugiSkips={key:'k'};0", WORLD)
        for f in ("video.js", "skip.js"): t.js(own(f) + "\n0", WORLD)
        go = lambda at: (t.js(f"document.querySelector('video').currentTime={at};0"), spin(1.1))
        mode = lambda: state(t)["mode"]
        press = "(()=>{const b=document.querySelector('[data-tsugi-skip]').shadowRoot.querySelectorAll('button')[%d],e=new MouseEvent('click',{bubbles:true,composed:true});e.bench=true;b.dispatchEvent(e)})();0"
        t.js("document.querySelector('video').play();0"); go(1); ok("案件の前は、出さない", mode() == "", state(t))
        ok("番号を1回だけ聞く", [m["id"] for m in t.js("sent", WORLD) if m["t"] == "parts"] == ["aaaaaaaaaaa"])
        go(8); ok("案件に入ると出す", mode() == "go" and t.js("document.querySelector('[data-tsugi-skip]').shadowRoot.querySelector('button:last-child').textContent", WORLD) == "案件を飛ばす", state(t))
        r = t.js("(()=>{const a=document.querySelector('[data-tsugi-skip]').getBoundingClientRect(),b=document.querySelector('video').getBoundingClientRect();return [a.right-b.left,a.bottom-b.top,b.width,b.height,a.top-b.top]})()", WORLD)
        ok("動画の右下に出る", r[0] <= r[2] and r[1] < r[3] - 30 and r[4] > r[3] * 0.5, r)
        t.js(press % 1, WORLD); spin(0.4); ok("押すと案件の終わりへ", 29.5 < t.js("document.querySelector('video').currentTime") < 32, t.js("document.querySelector('video').currentTime"))
        spin(6.5); go(34); ok("数秒のオープニングでは出さない", mode() == "", state(t))
        go(47); ok("長さの違う動画の区間は使わない", mode() == "", state(t))
        t.js("document.querySelector('.html5-video-player').classList.add('ad-showing');0"); go(20); ok("YouTubeの広告の間は出さない", mode() == "", state(t))
        continue
    if kind == "tube":
        # What two films have in common is not enough there; the third one shows that it is a series.
        for n in (1, 2, 3):
            t = episode("ep", n, shop, host="www.youtube.com"); at = (40, 1, 110)[n - 1]; spin(1); t.js(f"document.getElementById('v').currentTime={at};0"); spin(6)
            t.js(f"document.getElementById('v').currentTime={at + 50};0"); spin(5); t.js(f"document.getElementById('v').currentTime={at + 120};0"); spin(9, lambda: (state(t).get("now") or {}).get("parts")); shop = t.js("shop", WORLD); got = (state(t).get("now") or {}).get("parts")
            print("    film", n, got, "kept", [x["n"] for x in shop["films"]], t.js("sent.join(' ')", WORLD), "songs", [(x["kind"], len(x["by"])) for x in shop["songs"]], state(t)["now"]["count"])
            if os.environ.get("KEEP"): json.dump(shop, open(os.environ["KEEP"] + str(n) + ".json", "w"))
            ok(f"YouTubeの{n}話目では、{'出す' if n == 3 else '出さない'}", bool(got) == (n == 3), got)
        continue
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
