"""Finding and filling the field for a code that came by mail (ios/Web/code.js): python3 code.py DATA_FOLDER."""
import sys
here, __file__ = __file__, __file__.replace("code.py", "tube.py")
exec(open(__file__).read().split("\ndef start(")[0])
t = Tab("off"); t.view.load_uri("http://www.youtube.com/like"); spin(8, lambda: not t.moving and not t.view.is_loading()); spin(0.3)
t.js("globalThis.said=[];0", WORLD)
t.js((scripts / "code.js").read_text().replace("webkit.messageHandlers.tsugi", "({postMessage:async m=>{said.push(m.on)}})") + "\n0", WORLD); spin(0.8)
ok("コードの欄がないページでは黙っている", t.js("said.join()", WORLD) == "")
def form(html): t.js("(()=>{document.querySelector('#fm')?.remove();const d=document.createElement('form');d.id='fm';d.onsubmit=()=>{window.gone=1;return false};d.style.cssText='position:fixed;left:0;top:0;z-index:9999;background:#fff';d.innerHTML=" + json.dumps(html) + ";d.addEventListener('input',e=>window.typed=(window.typed||0)+1);document.body.append(d)})();0"); spin(0.8)
import json
for name, html, code, want in [
    ("autocompleteの印", "<input name=x autocomplete='one-time-code'>", "482913", "482913"), ("日本語の札", "<label>認証コード<input type=text name=a></label>", "482913", "482913"),
    ("数字の欄", "<input type=tel placeholder='6桁の確認番号'>", "482913", "482913"), ("1文字ずつの欄", "".join(f"<input maxlength=1 style='width:20px' aria-label='{i}'>" for i in range(6)), "482913", "482913"),
    ("郵便番号には入れない", "<input name=zip placeholder='郵便番号'>", "482913", ""), ("カードの欄には入れない", "<input name=cvc placeholder='セキュリティコード（カード裏面）'>", "4829", ""), ("パスワードの欄には入れない", "<input type=password name=code>", "482913", ""), ("クーポンには入れない", "<input name=coupon_code>", "482913", "")]:
    form(html); before = t.js("said.at(-1)", WORLD); t.js(f"tsugiCode.fill('{code}')", WORLD); got = t.js("[...document.querySelectorAll('#fm input')].map(e=>e.value).join('')")
    ok(name, got == want and bool(before) == bool(want), [got, before])
form("<input autocomplete=one-time-code>"); t.js("window.typed=0;0"); t.js("tsugiCode.fill('482913')", WORLD); ok("ページに入力が伝わり、勝手には送らない", t.js("[typed,window.gone??0]") == [1, 0], t.js("[typed,window.gone??0]"))
ok("変な文字は入れない", t.js("tsugiCode.fill('<b>1')", WORLD) is False)
print(f"\n{bad} failed"); sys.exit(bool(bad))
