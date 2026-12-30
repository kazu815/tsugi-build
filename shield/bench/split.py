"""Pages in panes of every width, and the tapping: python3 split.py DATA_FOLDER."""
__file__ = __file__.replace("split.py", "tools.py")
exec(open(__file__).read().split("\nt = open_(")[0])

# ---- What the app does when a pane gets a new width (Tab.settle in Swift), step by step.
box = Gtk.Fixed(); window.set_child(box)
def pane(at, w, h=700):
    t = Tab(); window.set_child(None); window.set_child(box)
    t.view.set_size_request(w, h); box.put(t.view, 0, 0)
    t.view.load_uri(f"http://{at}/"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.4); load(t, "tools.js"); return t
def width(t, w, base=1.0):
    t.js("tsugiTools.keep()", WORLD)
    t.view.set_zoom_level(base); t.view.set_size_request(w, 700); spin(0.35)
    z = base
    for _ in range(3):
        m = t.js("tsugiTools.fit()", WORLD)
        if m["need"] <= m["have"] * 1.02 or z <= 0.5: break
        z = max(0.5, z * m["have"] / m["need"]); t.view.set_zoom_level(z); spin(0.25)
    t.js("tsugiTools.settle()", WORLD); spin(0.1); return z

for at, name, least in (("fit-fixed.com", "幅が決まったサイト", 1), ("fit-hides.com", "はみ出しを隠すサイト", 1), ("fit-good.com", "幅に合わせるサイト", 0), ("fit-app.com", "アプリのような画面", 0)):
    t = pane(at, 1180); bad_at, zooms = [], []
    for w in (584, 389, 779, 300, 584, 1180):
        z = width(t, w); m = t.js("tsugiTools.fit()", WORLD); zooms.append(round(z, 2))
        if m["need"] > m["have"] * 1.03 and z > 0.5: bad_at.append((w, m))
        if not least and z < 1: bad_at.append((w, "小さくした", z))
    if zooms[-1] != 1: bad_at.append("元に戻らない")
    ok(f"{name}：どの幅でも収まる（倍率 {zooms}）", not bad_at, bad_at); box.remove(t.view)

t = pane("fit-good.com", 1180); t.js("p30.scrollIntoView();scrollBy(0,-120);window.sizes=0;addEventListener('resize',()=>sizes++);0"); spin(0.3)
where = "[...document.querySelectorAll('p[id]')].findIndex(p=>p.getBoundingClientRect().bottom>130)"
a = t.js(where); width(t, 584); b = t.js(where); width(t, 389); c = t.js(where); width(t, 1180); d = t.js(where)
ok(f"幅を変えても読んでいた所が残る（{a}, {b}, {c}, {d}番目）", a > 20 and max(abs(x - a) for x in (b, c, d)) <= 1)
n = t.js("sizes"); ok(f"大きさの知らせは1回の変更に1回（3回で{n}）", n == 3); box.remove(t.view)

# ---- Tapping
def tapping(at, x, y, count="n", rate=20):
    t = open_(at, 0.6); before = time.time(); t.js(f"tsugiRapid.go({x},{y},{rate})", WORLD); spin(2); n = t.js(count); real = n / (time.time() - before); t.js("tsugiRapid.stop()", WORLD); spin(0.3)
    m = t.js(count); spin(0.4); return t, real, m == t.js(count)
for at, x, y, rate, name in (("game-cookie.com", 300, 300, 20, "クッキーの形のゲーム"), ("game-cookie.com", 300, 300, 40, "クッキーの形のゲーム、速く"), ("game-touch.com", 300, 300, 20, "指だけを数えるゲーム"), ("game-canvas.com", 300, 250, 20, "絵の上で遊ぶゲーム")):
    t, real, still = tapping(at, x, y, rate=rate)
    ok(f"{name}：毎秒{rate}回の指定で{real:.1f}回、止めると止まる", abs(real - rate) < rate * 0.2 and still, real)
    ok("　数がゲームと合う", abs(t.hits - t.js("n")) <= rate * 0.15 + 1, (t.hits, t.js("n")))
t = open_("game-canvas.com", 0.6); t.js("tsugiRapid.aim(true)", WORLD); tap(300, 250); spin(0.3)
ok("場所を選ぶタップはゲームに届かない", t.js("n") == 0 and t.aimed and abs(t.aimed[0] - 300) < 3, (t.js("n"), t.aimed))
t = open_("game-cookie.com", 0.6); t.js("tsugiRapid.hold(true,20)", WORLD)
xid = window.get_surface().get_xid(); subprocess.run(["xdotool", "mousemove", "--window", str(xid), "300", "300", "mousedown", "1"]); spin(1.5); subprocess.run(["xdotool", "mouseup", "1"]); spin(0.3)
n = t.js("n"); spin(0.6); ok(f"押している間だけ連打（1.5秒で{n}回）", 22 <= n <= 36 and t.js("n") == n, (n, t.js("n")))
# The finger wanders: each tap lands under it, and the game hears of the move first.
t.js("window.log=[];for(const k of ['mousemove','click'])document.addEventListener(k,e=>log.push([k,e.clientX,e.clientY,e.isTrusted]),true);window.b2=document.body.appendChild(Object.assign(document.createElement('button'),{textContent:'x'}));b2.style.cssText='position:fixed;left:480px;top:280px;width:120px;height:60px;z-index:9999';window.m2=0;b2.onclick=()=>m2++;0")
do = lambda *a: subprocess.run(["xdotool", *map(str, a)])
do("mousemove", "--window", xid, 300, 300, "mousedown", 1); spin(0.5)
for x in range(300, 541, 12): do("mousemove", "--window", xid, x, 306); spin(0.05)
spin(0.6); at_, log = t.js("log.at(-1)"), t.js("log"); do("mousemove", "--window", xid, 300, 300); spin(0.4); do("mouseup", 1); spin(0.3)
clicks = [e for e in log if e[0] == "click"]; now, right = None, True
for k, x, y, real in log:
    if k == "mousemove": now = (x, y)
    elif now != (x, y): right = False
ok(f"動かすと連打が付いてくる（{len({e[1] for e in clicks})}か所、最後は{at_[1]:.0f}）", len({e[1] for e in clicks}) > 8 and abs(at_[1] - 540) < 4, at_)
ok("クリックの前に、必ずその場所への移動が届く", right); ok("動かした先のボタンも押せる", t.js("m2") > 5, t.js("m2"))
ok("動かしても速さは落ちない", len(clicks) > 28, len(clicks)); first = next(i for i, e in enumerate(log) if e[0] == "click"); ok("本物の動きは混ざらない", not any(e[3] for e in log[first:]), [e for e in log if e[3]][:3])
t.js("tsugiRapid.hold(false)", WORLD); n = t.js("n"); tap(300, 300); ok("切ったあとはふつうのタップ", t.js("n") == n + 1)
ok("ページから連打の仕組みは見えない", t.js("typeof tsugiRapid") == "undefined")
print(f"\n{bad} failed"); sys.exit(bool(bad))
