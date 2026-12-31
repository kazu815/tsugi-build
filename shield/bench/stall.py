"""Films that stand still, pictures that never come, and YouTube's row at the top: python3 stall.py DATA_FOLDER."""
import sys
here, __file__ = __file__, __file__.replace("stall.py", "tube.py")
exec(open(__file__).read().split("\ncover = ")[0])
code = (scripts / "video.js").read_text() + "\n" + code
def stuck(after):  # Plays again once it was sent on `after` times.
    t = start(); choose(t, "a"); spin(3)
    t.js("""((after)=>{const v=document.querySelector('#movie_player video');let at=v.currentTime,run=0;globalThis.leaps=[];
      const now=()=>run?at+(performance.now()-run)/1000:at;
      for(const [k,f] of Object.entries({paused:()=>false,ended:()=>false,seeking:()=>false,duration:()=>300,readyState:()=>run?4:1}))Object.defineProperty(v,k,{get:f,configurable:true});
      Object.defineProperty(v,'currentTime',{get:now,set:x=>{leaps.push(+(x-now()).toFixed(1));at=x;if(run)run=performance.now();if(leaps.length>=after&&!run)setTimeout(()=>{run=performance.now()},300)},configurable:true})})(%d);0""" % after, WORLD)
    return t
steps = lambda t: [m.get("step") for m in t.log if m.get("step")]
if part in ("", "1"):
    t = stuck(1); spin(4.8); t.log[:] = [m for m in t.log if m.get("t") == "film"]
    ok("止まったら、ほんの少し送って動く", t.js("leaps", WORLD) == [0.1] and steps(t) == ["leap"] and t.log[-1].get("went"), (t.js("leaps", WORLD), t.log))
    m = next(m for m in t.log if m.get("step")); ok("その時の様子を数字だけで伝え、アドレスは入れない", {"ready", "net", "ahead", "err", "rate", "live", "ad", "built", "sent", "status", "touched"} <= set(m) and "http" not in str(m), m)
    spin(4); ok("動いている間は何もしない", t.js("leaps.length", WORLD) == 1 and len(steps(t)) == 1, t.js("leaps", WORLD))
if part in ("", "2"):
    t = stuck(99); t.js("globalThis.loads=0;(v=>{const l=v.load;v.load=function(){loads++}})(document.querySelector('#movie_player video'));0", WORLD); spin(24)
    ok("だめなら、プレーヤーを開き直し、次に通信をつなぎ直し、1回ずつでやめる", steps(t) == ["leap", "leap", "open", "line"] and t.js("[leaps.length,loads]", WORLD) == [2, 1] and any(m.get("gave") for m in t.log), (steps(t), t.js("[leaps,loads]", WORLD), t.log[-1]))
    ok("待たされている間だけ、原因の表示を頼む", any(m.get("wait") is True for m in t.log), [m for m in t.log if "wait" in m])
if part in ("", "2"):
    import socket
    hole = socket.socket(); hole.bind(("127.0.0.1", 0)); hole.listen(50); where = f"http://127.0.0.1:{hole.getsockname()[1]}"
    n = Tab("off"); n.view.load_uri("http://www.youtube.com/like"); spin(8, lambda: not n.moving and not n.view.is_loading()); n.js((scripts / "watch.js").read_text() + "\n0", WORLD)
    n.js(f"for(let i=0;i<2;i++)document.body.insertAdjacentHTML('afterbegin',`<img style='width:{{0}}px;height:200px;position:relative;z-index:99' src='{where}/q${{i}}.jpg'>`.replace('{{0}}',i?500:60));0"); spin(18)
    ok("画像が2枚だけのページで、どちらも出ない時も知らせる", len(n.log) == 1 and n.log[0]["n"] == 2, n.log)
if part in ("", "3"):
    # A film that was refused its start: one picture, the ring turning, and it counts as paused.
    t = start(); choose(t, "a"); spin(3); t.log.clear()
    t.js("""(v=>{v.pause();Object.defineProperty(v,'paused',{get:()=>true,configurable:true});Object.defineProperty(v,'currentTime',{get:()=>2,set:()=>{},configurable:true});v.play=()=>Promise.reject();v.load=()=>{};v.closest('.html5-video-player').classList.add('buffering-mode')})(document.querySelector('#movie_player video'));0""", WORLD); spin(8)
    m = [m for m in t.log if m.get("wait")]; ok("丸が回ったまま始まらない動画も、5秒で必ず知らせる", m and m[0]["paused"] and m[0]["ring"], t.log)
    ok("アプリに始めてもらう", t.starts > 0, t.starts); spin(16)
    ok("それでもだめなら、開き直しとつなぎ直しへ進む", steps(t)[-2:] == ["open", "line"], [(m.get("t"), m.get("n"), m.get("step"), m.get("wait"), m.get("gave"), m.get("went")) for m in t.log])
    t.js("(v=>{delete v.paused;delete v.play;delete v.currentTime;v.closest('.html5-video-player').classList.remove('buffering-mode');v.play()})(document.querySelector('#movie_player video'));0", WORLD); spin(3)
    ok("動き出したら、表示を消す", [m for m in t.log if "wait" in m][-1]["wait"] is False, t.log[-3:])
    t.log.clear(); t.js("document.body.insertAdjacentHTML('beforeend','<yt-page-navigation-progress style=\"position:fixed;top:0;left:0;right:0;height:3px;display:block\" aria-valuenow=40></yt-page-navigation-progress>');document.querySelector('#movie_player video').pause();0"); spin(6.5)
    ok("ページの中の移動が終わらない時も知らせる", any(m.get("wait") and m.get("what") == "page" for m in t.log), t.log)
if part in ("", "1"):
    t = start(); choose(t, "a"); spin(3); t.js("globalThis.leaps=0;document.querySelector('#movie_player video').addEventListener('seeking',()=>leaps++);document.querySelector('#movie_player video').pause();0", WORLD); spin(5)
    ok("人が止めた動画には触らない", t.js("leaps", WORLD) == 0 and not t.log)
    # Pictures. The last port answers nobody, as a line that is stuck does.
    import socket
    hole = socket.socket(); hole.bind(("127.0.0.1", 0)); hole.listen(50); where = f"http://127.0.0.1:{hole.getsockname()[1]}"
    t = Tab("off"); t.view.load_uri("http://www.youtube.com/like"); spin(8, lambda: not t.moving and not t.view.is_loading())
    t.js((scripts / "watch.js").read_text() + "\n0", WORLD)
    t.js(f"for(let i=0;i<6;i++)document.body.insertAdjacentHTML('afterbegin',`<img style='width:120px;height:68px;position:relative;z-index:99' src='{where}/p${{i}}.jpg'>`);0"); spin(20)
    ok("届かない画像を、アプリに知らせる", len(t.log) == 1 and t.log[0]["n"] == 6 and t.log[0]["one"].startswith(where), t.log)
    good = "data:image/gif;base64,R0lGODlhAQABAAAAACw="; t.js(f"for(const i of document.images)i.src='{'data:image/svg+xml,' + '%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 width=%2290%22 height=%2250%22/%3E'}';0"); spin(3)
    ok("届いたら、それも知らせる", t.log[-1]["n"] == 0, t.log)
    # YouTube's row at the top
    tools = (scripts / "tools.js").read_text()
    t.js(f"""document.body.insertAdjacentHTML('afterbegin',`<ytd-masthead style="position:fixed;top:0;left:0;right:0;height:56px;z-index:9999;background:#111"><div id="container" style="display:flex;height:56px;justify-content:space-between"><div id="start" style="width:170px"><a href="/" style="display:block;width:120px;height:30px">YouTube</a></div>
  <div id="center" style="flex:0 1 600px;display:flex;min-width:0"><div style="flex:1;min-width:0"><input name="search_query" style="width:100%"></div><div style="flex:none"><button style="width:64px;height:40px">s</button></div><div style="flex:none"><button style="width:40px;height:40px">m</button></div></div>
  <div id="end" style="flex:none;width:225px;display:flex"><div><button style="width:90px;height:36px">+ 作成</button></div><div><button style="width:40px;height:40px">b</button></div></div></div></ytd-masthead>`);0""")
    t.js(tools + "\n0", WORLD); a = t.js("tsugiTools.fit().tight", WORLD); t.js("document.querySelector('ytd-masthead').style.width='560px';0"); b = t.js("tsugiTools.fit().tight", WORLD)
    ok("検索の欄が細くなりすぎたら分かる", [a, b] == [False, True], (a, b))
    t.js("document.querySelector('ytd-masthead').style.width='';document.querySelector('ytd-masthead #end').style.marginLeft='-60px';document.querySelector('ytd-masthead #center').style.flex='0 0 600px';0")
    ok("ボタンが重なったら分かる", t.js("tsugiTools.fit().tight", WORLD) is True)
print(f"\n{bad} failed"); sys.exit(bool(bad))
