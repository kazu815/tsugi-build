"""Shorts beside other pages while the line between the pages is moved, on a made-up page:
python3 reels.py DATA_FOLDER WAY [another folder with youtube.js and tube.js, to compare]."""
import sys
way = int(sys.argv[2]); old = sys.argv[3] if len(sys.argv) > 3 else ""
sys.argv = sys.argv[:2] + ["\0"]
exec(open(__file__.replace("reels.py", "run.py")).read().split("\ncases, failed")[0].replace("network_session=net,", "network_session=net, website_policies=WebKit.WebsitePolicies(autoplay=WebKit.AutoplayPolicy.ALLOW),"))
bad = 0
def ok(what, is_, shown=""):
    global bad; bad += not is_; print(f"  {'OK' if is_ else 'NG'}  {what} {shown}", flush=True)
src = pathlib.Path(old) if old else scripts
code = "\n".join((src / f).read_text() for f in ("youtube.js", "tube.js", "video.js") if (src / f).exists())
fixed = Gtk.Fixed()
def start():
    t = Tab("off"); window.set_child(None); fixed.put(t.view, 0, 0); window.set_child(fixed); t.view.set_size_request(600, 400)
    t.view.load_uri(f"http://www.youtube.com/reels?way={way}"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.3)
    t.js(code + "\n0", WORLD); spin(1.5)
    return t
def pane(t, room, high=400):
    """As the app does it: the page's sheet stays wide, the whole is shown smaller."""
    t.js(f"globalThis.tsugiPaned?.(true, {room});0", WORLD); t.view.set_size_request(600, round(high * 600 / room))
seen = "[...document.querySelectorAll('ytd-reel-video-renderer,ytd-reel-video-renderer-cow')].filter(e=>Math.abs(e.getBoundingClientRect().top-box.getBoundingClientRect().top)<4).map(e=>e.id).join()"
def look(t): return t.js(f"[{seen},location.pathname,sent,+v.currentTime.toFixed(1),v.paused,innerWidth,innerHeight]")
rooms = [300, 380, 260, 420, 320, 240, 400, 280, 360, 250] * 2
for name, wait in (("速く", 0.16), ("ゆっくり", 1.1)):
    t = start(); a = look(t)
    for r in rooms if wait < 1 else rooms[:12]: pane(t, r); spin(wait)
    spin(2.6); b = look(t)
    ok(f"{way} {name}動かしても、同じショートが続く", b[:3] == a[:3] and not b[4] and b[3] > a[3] + 1, [a, b, t.js("log.join()")])
    # With nothing pressing on it any more another one can be chosen, and that one stays, too.
    t.js("box.scrollTop=box.children[5].offsetTop;0"); spin(1.2); pane(t, 330); spin(2.4); c = look(t)
    ok(f"{way} そのあと次へ送れて、そこでも続く", c[:2] == ["r5", "/shorts/s5"] and c[2] == b[2] + 1, [c, t.js("log.join()")])
    fixed.remove(t.view)
print(f"\n{bad} failed"); sys.exit(bool(bad))
