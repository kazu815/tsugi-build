"""Speed at the front of a live film, and light and dark on YouTube: python3 live.py DATA_FOLDER."""
import sys
here, __file__ = __file__, __file__.replace("live.py", "tube.py")
exec(open(__file__).read().split("\nt = start(); choose")[0])
code = (scripts / "video.js").read_text() + "\n" + code
t = start(); choose(t, "a"); spin(3.5)
t.js("globalThis.fake=(live,left)=>{Object.defineProperty(v,'duration',{get:()=>live?Infinity:60,configurable:true});Object.defineProperty(v,'seekable',{get:()=>({length:1,end:()=>v.currentTime+left}),configurable:true})};0", WORLD)
rate = lambda: t.js("v.playbackRate")
t.js("fake(false,3);v.currentTime=1;tsugiVideo.rate(5);0", WORLD); spin(0.7); ok("ふつうの動画の終わりでは速いまま", rate() == 5, rate())
t.js("fake(true,60);v.currentTime=1;tsugiVideo.rate(5);0", WORLD); spin(0.7); ok("ライブでも、遅れている間は速い", rate() == 5, rate())
t.js("fake(true,7);0", WORLD); spin(0.6); ok("最前線の手前で1倍に戻る", rate() == 1, rate())
t.js("v.currentTime=1;tsugiVideo.rate(2);0", WORLD); t.js("fake(true,2);0", WORLD); spin(0.6); ok("最前線では速くしても1倍", rate() == 1, rate())
t.js("tsugiVideo.rate(0.5);0", WORLD); spin(0.6); ok("遅くするのは自由", rate() == 0.5, rate())
t.js("fake(true,60);0", WORLD); spin(0.6); ok("勝手に前の速さへ戻らない", rate() == 0.5, rate())
t.js("v.currentTime=1;tsugiVideo.rate(2);0", WORLD); spin(0.6); ok("後ろに戻せば、また速くできる", rate() == 2, rate())
t.js("for(let i=0;i<2;i++)v.dispatchEvent(new Event('waiting'));0", WORLD); spin(0.6); ok("残りが分からない時も、止まるのが続けば1倍に戻る", rate() == 1, rate())
# Light and dark
look = Gtk.Settings.get_default()
def dark(on): look.set_property("gtk-application-prefer-dark-theme", on); spin(0.6); return t.js("[matchMedia('(prefers-color-scheme: dark)').matches,document.documentElement.hasAttribute('dark')]")
now = dark(False); t.js("document.documentElement.toggleAttribute('dark',false);0")
if dark(True)[0]:
    ok("テーマを黒くすると、YouTubeもすぐ黒くなる", dark(True) == [True, True]); ok("白に戻すと白くなる", dark(False) == [False, False])
    t.js("document.cookie='PREF=f6=400';document.documentElement.setAttribute('dark','');0"); dark(True); ok("暗い方に固定なら、白にしても暗いまま", dark(False) == [False, True], dark(False))
else: print("  --  明暗の切り替えはここでは試せない")
print(f"\n{bad} failed"); sys.exit(bool(bad))
