"""Made-up sites with every kind of ad Tsugi has to deal with, and ordinary pages it must leave
alone. Works as an HTTP proxy, so that any address can be made up: python3 server.py PORT."""
import http.server, json, os, re, socketserver, struct, sys, zlib
from urllib.parse import urlsplit

def png(w, h, rgb):
    row = b"\0" + bytes(rgb) * w
    def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(row * h)) + chunk(b"IEND", b"")

AD_PNG, PIC_PNG = png(300, 250, (230, 60, 60)), png(320, 180, (60, 120, 200))
HERE = os.path.dirname(os.path.abspath(__file__))
def video(): return open(os.path.join(HERE, "film.mp4"), "rb").read()

STYLE = "<style>body{font:17px sans-serif;margin:0;padding:20px;background:#fff;color:#111}p{line-height:1.7}#go{position:absolute;left:200px;top:220px;width:200px;height:60px}</style>"
# A QR code for http://ok-player.com/head, row by row.
QR = ["1111111001000011001111111","1000001011110001001000001","1011101001110001001011101","1011101000101010001011101","1011101010010111101011101","1000001000001011001000001","1111111010101010101111111","0000000001011110000000000","1010101000001100000010010","1101010111010000111100001","0000101000101000010100111","1000100010000111100110010","0110101111011110111001011","0101100001010000101001001","1001011000101100001100111","0100110101010111010011010","1001111000101101111111000","0000000010110000100011111","1111111000101011101010011","1000001001111100100011000","1011101011001100111110000","1011101000101100000110100","1011101010100000100111001","1000001001010111101011010","1111111011101101101100011"]
TEXT = "<p>" + "これは記事の本文です。山の天気は変わりやすく、朝は晴れていても昼には雲が出ます。" * 6 + "</p>"
def page(body, head="", title="見本"):
    return f"<!doctype html><html lang=ja><meta charset=utf-8><meta name=viewport content='width=device-width'><title>{title}</title>{STYLE}{head}<body>{body}</body></html>"
def article(extra="", head=""):
    # The button in the middle is what the person means to press.
    return page(f"<h1>見出し</h1>{TEXT}<button id=go onclick=\"document.title='押せた'\">つづき</button><div style='height:120px'></div>{TEXT * 3}{extra}", head)

OUT = "http://casino-offer.com/win"
FULL = "position:fixed;left:0;top:0;width:100%;height:100%;z-index:2147483647"

PAGES = {
    # ---- sheets
    "sheet-link.com": article(f"<a id=x href='{OUT}' target=_blank style='{FULL};display:block'></a>"),
    "sheet-same-tab.com": article(f"<a id=x href='{OUT}' style='{FULL};opacity:0;background:red'>x</a>"),
    "sheet-gif.com": article(f"<a id=x href='{OUT}' target=_blank style='{FULL}'><img src='data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7' style='width:100%;height:100%'></a>"),
    "sheet-script.com": article(f"<div id=x style='{FULL}'></div><script>x.onclick=()=>window.open('{OUT}')</script>"),
    "sheet-low.com": article(f"<div id=x style='position:absolute;left:0;top:0;width:100%;height:900px;z-index:50'></div><script>x.onclick=()=>window.open('{OUT}')</script>"),
    "sheet-frame.com": article(f"<iframe id=x src='http://unknown-widgets.com/frame' style='{FULL};opacity:0;border:0'></iframe>"),
    "sheet-late.com": article(f"<script>setTimeout(()=>{{const a=document.createElement('a');a.id='x';a.href='{OUT}';a.target='_blank';a.style.cssText='{FULL}';document.documentElement.append(a)}},1200)</script>"),
    "sheet-again.com": article(f"<script>setInterval(()=>{{if(window.x&&x.isConnected)return;const a=document.createElement('a');a.id='x';a.href='{OUT}';a.target='_blank';a.style.cssText='{FULL}';document.body.append(a)}},700)</script>"),
    "sheet-shadow.com": article(f"<div id=host></div><script>const r=host.attachShadow({{mode:'closed'}});r.innerHTML=`<a id=x href='{OUT}' target=_blank style='{FULL}'></a>`;window.shut=host.shadowRoot===null</script>"),
    "sheet-inframe.com": page("<iframe id=f src='/inner' style='position:absolute;left:0;top:0;width:100%;height:700px;border:0'></iframe>"),
    "sheet-inframe.com/inner": article(f"<a id=x href='{OUT}' target=_blank style='{FULL}'></a>"),
    "sheet-player.com": page(f"<div style='position:relative;width:640px;height:360px'><video id=v src='http://cdn.sheet-player.com/v.mp4' style='width:640px;height:360px' controls></video><a id=x href='{OUT}' target=_blank style='position:absolute;inset:0;z-index:5'></a></div>{TEXT}"),
    # ---- windows and moves
    "pop-any.com": article(f"<script>document.addEventListener('click',()=>{{window.w=window.open('{OUT}')}})</script>"),
    "pop-blank.com": article(f"<script>document.addEventListener('click',()=>{{const w=window.open('about:blank');w.location='{OUT}'}})</script>"),
    "pop-press.com": article(f"<script>document.addEventListener('click',e=>{{if(!e.isTrusted)return;const a=document.createElement('a');a.href='{OUT}';a.target='_blank';document.body.append(a);a.click();a.remove()}})</script>"),
    "pop-clean.com": article(f"<iframe id=clean style='display:none'></iframe><script>document.addEventListener('click',()=>{{clean.contentWindow.open('{OUT}')}})</script>"),
    "pop-form.com": article(f"<form id=f action='{OUT}' target=_blank></form><script>document.addEventListener('mousedown',()=>f.submit())</script>"),
    "pop-early.com": article(f"<script>for(const t of ['pointerdown','mousedown','touchend'])document.addEventListener(t,()=>window.open('{OUT}'),true)</script>"),
    "tab-under.com": article(f"<script>document.addEventListener('click',()=>{{window.open(location.href+'#n');location.href='{OUT}'}})</script>"),
    "force-timer.com": article(f"<script>setTimeout(()=>location.href='{OUT}',900)</script>"),
    "force-meta.com": article("", f"<meta http-equiv=refresh content='1;url={OUT}'>"),
    "force-frame.com": article("<iframe id=x src='http://unknown-widgets.com/jump' style='width:300px;height:250px'></iframe>"),
    "force-app.com": article("<script>setTimeout(()=>location.href='itms-apps://apps.apple.com/app/id1',700)</script>"),
    # ---- covers
    "cover-full.com": article(f"<div id=x style='{FULL};background:#000c'><div style='margin:120px auto;width:300px'><a href='{OUT}' target=_blank><img src='http://unknown-widgets.com/ad.png' width=300 height=250></a><div>広告を閉じる</div></div></div><script>document.body.style.overflow='hidden'</script>"),
    "cover-strip.com": article(f"<div id=x style='position:fixed;left:0;right:0;bottom:0;height:100px;z-index:9999;background:#eee;text-align:center'><a href='{OUT}'><img src='http://unknown-widgets.com/ad.png' height=100></a><b>×</b></div>"),
    "trick-notify.com": article(f"<div id=x style='position:fixed;left:200px;top:100px;width:400px;height:180px;z-index:9999;background:#fff;border:1px solid'>動画を見るには「許可」をクリックしてください<br><button onclick=\"window.open('{OUT}')\">許可</button></div>"),
    "trick-virus.com": article(f"<div id=x style='{FULL};background:#fff'><h2>お使いのiPadはウイルスに感染しています</h2><a href='{OUT}'>今すぐ削除</a></div>"),
    # ---- banners and the room they leave
    "banner-script.com": page(f"<div id=x class=ad-room style='width:300px;min-height:250px;background:#eee'><small>スポンサーリンク</small><script src='http://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js'></script><ins class=adsbygoogle style='display:block;width:300px;height:250px' data-ad-slot=1></ins></div>{TEXT}"),
    "banner-frame.com": page(f"<div id=x style='padding:10px;height:270px'><iframe src='http://ad.doubleclick.net/adi/x' width=300 height=250></iframe></div>{TEXT}"),
    "banner-image.com": page(f"<div id=x style='height:260px'><a href='{OUT}'><img src='http://ad.doubleclick.net/ad.png' width=300 height=250></a></div>{TEXT}"),
    # ---- ads between articles
    "native-feed.com": page("<ul id=feed>" + "".join(f"<li class=card style='height:90px'><a href='/a{i}'><img src='/pic.png' width=80>記事その{i}</a></li>" for i in range(4))
                            + f"<li class=card id=x style='height:90px'><a href='{OUT}'><img src='/pic.png' width=80>これで人生が変わる<span class=lab>PR</span></a></li>"
                            + "".join(f"<li class=card style='height:90px'><a href='/b{i}'><img src='/pic.png' width=80>記事のPR活動について{i}</a></li>" for i in range(3)) + "</ul><footer><a id=legal href='/ads'>広告</a></footer>"),
    "native-sponsored.com": page("".join(f"<div class=item id=i{i} style='height:80px'><a href='/a{i}'>記事その{i}</a></div>" for i in range(4)) + "<div class=item id=x style='height:80px'><span>スポンサード</span><a href='/redirect?u=1'>特別なお知らせ</a></div>" + TEXT),
    # ---- video ads
    "video-ima.com": page("<video id=v src='http://cdn.video-ima.com/v.mp4' width=640 height=360 muted></video><div id=slot></div><script src='http://imasdk.googleapis.com/js/sdkloader/ima3.js'></script><script>"
                          "function content(){v.play();document.title='本編'}"
                          "addEventListener('load',()=>{try{const c=new google.ima.AdDisplayContainer(slot,v);const l=new google.ima.AdsLoader(c);"
                          "l.addEventListener(google.ima.AdErrorEvent.Type.AD_ERROR,content);l.addEventListener(google.ima.AdsManagerLoadedEvent.Type.ADS_MANAGER_LOADED,e=>{const m=e.getAdsManager(v);m.addEventListener(google.ima.AdEvent.Type.CONTENT_RESUME_REQUESTED,content);m.addEventListener(google.ima.AdErrorEvent.Type.AD_ERROR,content);m.init(640,360,'normal');m.start()});"
                          "const r=new google.ima.AdsRequest();r.adTagUrl='http://pubads.g.doubleclick.net/gampad/ads?x';l.requestAds(r)}catch(e){document.title='止まった '+e.message}})</script>"),
    "www.youtube.com/watch": page("<ytd-app><div id=movie_player class=html5-video-player><video id=v></video></div><ytd-ad-slot-renderer id=x style='display:block;height:200px'>スポンサー</ytd-ad-slot-renderer></ytd-app><script>"
                                  "var ytInitialPlayerResponse={videoDetails:{videoId:'a'},adPlacements:[{a:1}],playerAds:[{b:1}],adSlots:[{c:1}],streamingData:{ok:1}};</script><script>"
                                  "window.first=JSON.stringify(ytInitialPlayerResponse);"
                                  "fetch('/youtubei/v1/player?x=1',{method:'POST',body:'{}'}).then(r=>r.json()).then(j=>window.next=JSON.stringify(j))</script>"),
    "www.youtube.com/leak": page("<div id=movie_player class='html5-video-player ad-showing ad-interrupting' style='width:640px;height:360px'><video id=v src='http://cdn.video-ima.com/v.mp4' width=640 height=360 muted autoplay></video><button class='ytp-ad-skip-button-modern' onclick=\"movie_player.classList.remove('ad-showing','ad-interrupting');document.title='飛ばした'\" style='width:90px;height:40px'>スキップ</button></div>"),
    # YouTube asking for its app: a bar with names of its own on top, and the button in the header.
    "www.youtube.com/app": page("<style>body{margin:0;padding-top:112px}.q7{position:fixed;top:0;left:0;right:0;height:56px;background:#eee;display:flex}.m{position:fixed;top:56px;left:0;right:0;height:56px;background:#fff}</style>"
                                "<div id=x class=q7><span>YouTube アプリで見ると、もっと快適です</span><button>開く</button><button>後で</button></div>"
                                "<div id=head class=m><a href=/>YouTube</a><input placeholder=検索><button id=b>アプリで開く</button><button id=user>ログイン</button></div>"
                                "<h1 id=title style='height:30px'><a href='/watch?v=1'>YouTubeアプリで開く方法を解説</a></h1><button id=talk style='height:30px'>返信</button><p id=say style='height:40px'>YouTube アプリで見るほうが好き</p>" + TEXT),
    # Built like YouTube's page for telephones: a bar above, a row below, a list, and a player that stands outside of the page that changes.
    "m.youtube.com/tele": page("""<meta name=viewport content="width=device-width,initial-scale=1"><style>body{margin:0;padding:0;background:#0f0f0f;color:#eee}#player-container-id{position:fixed;top:48px;left:0;right:0;z-index:5;background:#000}#player-container-id[hidden]{display:none}#player{width:100%;height:221px;position:relative}#movie_player,#movie_player video{position:absolute;left:0;top:0;width:100%;height:221px}#player-control-container{position:absolute;inset:0}#player-control-overlay{position:absolute;inset:0}#player-control-overlay .player-controls-content{opacity:0;position:absolute;inset:0}#player-control-overlay.fadein .player-controls-content{opacity:1}.fullscreen-icon{position:absolute;right:0;bottom:0;width:48px;height:48px}ytm-app{display:block;padding-top:48px}#header-bar{position:fixed;top:0;left:0;right:0;height:48px;background:#222;z-index:6;display:block}ytm-pivot-bar-renderer{position:fixed;left:0;right:0;bottom:0;height:57px;background:#222c;display:block}ytm-watch,ytm-browse{display:block}.player-size{height:221px}.c{display:block;height:230px;background:#357;margin:0 0 12px}ytm-shorts-lockup-view-model{display:inline-block;width:180px}ytm-shorts-lockup-view-model img{display:block;width:180px;height:300px;background:#753}</style>
<div id=player-container-id hidden><div id=player><div id=movie_player class=html5-video-player><video id=v playsinline muted loop></video></div></div><div id=player-control-container><ytm-custom-control><div id=player-control-overlay><div class=player-controls-content><div class=player-controls-background style="position:absolute;inset:0"></div><button class=fullscreen-icon aria-label="全画面表示にする"></button></div></div></ytm-custom-control></div></div>
<ytm-app id=app><ytm-mobile-topbar-renderer id=header-bar><ytm-home-logo><button id=logo>YouTube</button></ytm-home-logo></ytm-mobile-topbar-renderer><div id=page></div><ytm-pivot-bar-renderer><div class=pivot-w2w>ホーム</div></ytm-pivot-bar-renderer></ytm-app>
<script>const B=document.getElementById('player-container-id'),P=document.getElementById('movie_player'),O=document.getElementById('player-control-overlay');window.stops=0;window.loads=[];window.full=0;window.toggles=0;
P.getPlayerState=()=>v.paused?2:1;P.stopVideo=()=>{stops++;v.pause();v.removeAttribute('src');v.load()};P.pauseVideo=()=>{stops++;v.pause()};P.playVideo=()=>v.play();P.loadVideoById=id=>{loads.push(id);v.src='/v.mp4?'+id;v.play()};
O.addEventListener('click',()=>{toggles++;O.classList.toggle('fadein')});document.querySelector('.fullscreen-icon').addEventListener('click',e=>{e.stopPropagation();full++});
const show=()=>{const w=location.pathname==='/watch';document.querySelector('ytm-pivot-bar-renderer').style.display=w?'none':'';if(w){page.innerHTML='<ytm-watch><div class="player-size player-placeholder"></div><div id=below style="height:1400px">題</div></ytm-watch>';B.hidden=false;P.loadVideoById(new URLSearchParams(location.search).get('v'))}else{page.innerHTML='<ytm-browse>'+[1,2,3,4,5,6,7,8].map(n=>'<a class=c id=f'+n+' href="/watch?v=film0000'+n+'">動画'+n+'</a>').join('')+'<ytm-shorts-lockup-view-model><a href="/shorts/abcdefg1"><img></a><div class=shortsLockupViewModelHostOutsideMetadata><h3>題名</h3></div></ytm-shorts-lockup-view-model></ytm-browse>';if(!B.hidden){P.stopVideo();B.hidden=true}window.scrollTo(0,window.was||0)}};
addEventListener('click',e=>{const a=e.target.closest('a[href^="/watch"]');if(!a)return;e.preventDefault();window.was=scrollY;history.pushState({},'',a.getAttribute('href'));scrollTo(0,0);show()});addEventListener('popstate',show);logo.onclick=()=>{history.pushState({},'','/tele');show()};show()</script>"""),
    "m.youtube.com/app": page("<ytm-mealbar-promo-renderer id=x style='display:block;height:120px'>YouTube アプリをお試しください<button>試す</button></ytm-mealbar-promo-renderer>"
                              "<div id=later></div><script>setTimeout(()=>{later.innerHTML='<div id=b role=button style=\"height:40px\"><span>Open App</span></div>'},900)</script><a id=title href='/watch?v=2' style='display:block;height:40px'>Open app の動画</a>" + TEXT),
    # YouTube's word about interruptions, in the box that also says other things. `seen` is what a frame ever showed.
    "www.youtube.com/late": page("<div id=box></div><h1 id=title>再生が中断される理由</h1><script>seen=[];const watch=()=>{for(const t of document.querySelectorAll('tp-yt-paper-toast'))if(t.offsetHeight&&!seen.includes(t.textContent.trim()))seen.push(t.textContent.trim());requestAnimationFrame(watch)};watch();"
                                 "setTimeout(()=>box.innerHTML='<yt-notification-action-renderer><tp-yt-paper-toast id=x style=display:block;height:50px>再生が中断されてますか？<a href=/help>詳細</a></tp-yt-paper-toast></yt-notification-action-renderer>',400);"
                                 "setTimeout(()=>x.textContent='「後で見る」に保存しました',900);setTimeout(()=>x.textContent='Experiencing interruptions?',1300);"
                                 "setTimeout(()=>{const n=document.createElement('q-new');n.id='y';n.style.cssText='position:fixed;left:20px;bottom:20px;display:block;width:300px;height:60px';n.innerHTML='<span>再生が中断されていますか？</span><button>詳細</button>';document.body.append(n);if(n.offsetHeight&&getComputedStyle(n).display==='none')seen.push('no')},700);"
                                 "setTimeout(()=>{const p=document.createElement('p');p.id='talk';p.textContent='再生が中断される時の直し方を教えて';document.body.append(p)},800)</script>"),
    # A film behind a picture that shows a button when it is pointed at.
    "www.youtube.com/home": page("<style>#c{display:block;width:400px;height:225px;background:#69c}</style><a id=c href='/watch?v=1'><span id=s>動画</span></a><script>hovers=0;clicks=0;for(const t of ['mousemove','mouseenter','mouseover'])c.addEventListener(t,()=>hovers++);c.addEventListener('click',e=>{e.preventDefault();clicks++})</script>"),
    "www.youtube.com/still": page("<div id=movie_player class=html5-video-player style='width:640px;height:360px'><video id=v src='http://cdn.video-ima.com/v.mp4' width=640 height=360 preload=auto></video></div>"),
    # Built like YouTube's: a list, a player with its row of buttons, and pages that change without loading.
    "www.youtube.com/like": page("""<style>body{margin:0;padding:0;background:#0f0f0f;color:#eee}#masthead-container{position:fixed;top:0;left:0;right:0;height:56px;background:#222;z-index:2020}#list{padding:80px 24px}ytd-page-manager{display:block;margin-top:56px;position:relative}.c{display:inline-block;width:300px;height:170px;background:#356}#primary{width:560px;margin-left:24px;padding:24px 24px 0 0}#movie_player{position:relative;width:560px;height:315px;background:#000;overflow:hidden}#movie_player video{width:100%;height:100%}.ytp-chrome-bottom{position:absolute;left:0;right:0;bottom:0;height:40px;background:#0008}.ytp-settings-menu{position:absolute;right:12px;bottom:49px;width:200px;height:120px;background:#333}#secondary{position:absolute;left:610px;top:0;padding:24px 0;width:340px;background:#1a1a1a}ytd-watch-flexy{display:block}</style>
<div id=masthead-container></div><div id=list><a class=c id=a href="/watch?v=aaaaaaaaaaa"><h3 title="山の朝の映像">山の朝</h3></a></div>
<ytd-page-manager><ytd-watch-flexy id=w style="display:none"><div id=primary><div id=primary-inner><div id=player><ytd-player style="display:block"><div id=movie_player class="html5-video-player"><video id=v muted preload=auto></video><div class=ytp-chrome-bottom><button class=ytp-play-button>P</button><button class=ytp-next-button>N</button><button class=ytp-subtitles-button aria-pressed=false>C</button><button class=ytp-settings-button>S</button><button class=ytp-fullscreen-button>F</button></div><div class=ytp-settings-menu style="display:none">menu</div></div></ytd-player></div><div id=under><ytd-watch-metadata style="display:block"><div id=title><h1><yt-formatted-string id=t style="font-size:20px"></yt-formatted-string></h1></div><div id=top-row><div id=owner style="display:flex"><ytd-video-owner-renderer style="display:flex"><span id=avatar><img width=40 height=40></span><div id=upload-info><ytd-channel-name>見本のチャンネル</ytd-channel-name><span id=owner-sub-count>1.2万人</span></div></ytd-video-owner-renderer><button id=subscribe-button>登録</button></div><div id=actions><div id=actions-inner><div id=menu><ytd-menu-renderer style="display:flex"><button aria-label="高評価">12</button><button aria-label="共有">↗</button><button aria-label="再生リストに保存">+</button><button aria-label="その他の操作">…</button></ytd-menu-renderer></div></div></div></div><p id=below>説明</p><div id=description style="background:#ddd;padding:12px"><b>34万回視聴 6日前</b><div id=snip>短い説明</div><div id=expand role=button>もっと見る</div><div id=whole style="display:none"><p>全部の説明</p><a id=stamp href="/watch?v=aaaaaaaaaaa&t=20s">0:20</a><div style="height:1500px"></div><div id=collapse role=button>一部を表示</div></div></div><div style="height:500px;background:linear-gradient(#223,#446)"></div></ytd-watch-metadata><ytd-comments id=comments style="display:block"><ytd-comments-header-renderer style="display:block"><div id=title><span id=count>コメント 1,234 件</span></div><div id=sort-menu><tp-yt-paper-listbox><a class=iron-selected onclick="log.push('top')"><div class=item>評価順</div></a><a onclick="log.push('newest')"><div class=item>新しい順</div></a></tp-yt-paper-listbox></div></ytd-comments-header-renderer><div id=there><ytd-continuation-item-renderer id=more style="display:block;height:60px">…</ytd-continuation-item-renderer></div></ytd-comments></div></div></div><div id=secondary><a class=c id=b href="/watch?v=bbbbbbbbbbb" style="width:320px"><h3 title="海の夕方の映像">海</h3></a><div id=list2 style="height:2600px;background:linear-gradient(#353,#533)"></div></div></ytd-watch-flexy></ytd-page-manager>
<script>log=[];const movie_player=document.getElementById('movie_player');
const trap=new URLSearchParams(location.search).get('trap')|0;if(trap===1)under.style.cssText='container-type:inline-size;contain:layout paint;position:relative;z-index:0';if(trap===2)under.style.setProperty('contain','layout paint','important');
let asked=0;const veil=trap===5?'visibility:hidden':trap===6?'content-visibility:hidden':'';new IntersectionObserver(l=>{if(!l.some(e=>e.isIntersecting)||trap===3&&!asked++||trap===4)return;there.innerHTML=Array.from({length:30},(_,i)=>'<ytd-comment-thread-renderer style="display:block;min-height:80px;'+veil+'"><div id=content-text>'+(i?i+'番目のコメント':'最初のコメントです')+'</div></ytd-comment-thread-renderer>').join('')}).observe(more);
description.addEventListener('click',e=>{const a=e.target.closest('a');if(a){e.preventDefault();log.push('stamp');return}const c=e.target.closest('#collapse');whole.style.display=c?'none':'';snip.style.display=expand.style.display=c?'':'none'});for(const n of ['next','subtitles','settings','fullscreen'])document.querySelector('.ytp-'+n+'-button').onclick=()=>{log.push(n);if(n==='settings'){const m=document.querySelector('.ytp-settings-menu');m.style.display=m.style.display?'':'none';if(globalThis.gears)gears(m)}if(n==='subtitles'){const b=document.querySelector('.ytp-subtitles-button');b.setAttribute('aria-pressed',b.getAttribute('aria-pressed')==='true'?'false':'true')}};
movie_player.addEventListener('click',()=>log.push('film'));document.addEventListener('keydown',e=>log.push('key '+e.key));
if(new URLSearchParams(location.search).get('gears')){globalThis.set={stable:true,boost:false,light:true,cc:'オフ',sleep:'オフ',speed:'標準',q:'自動 (720p60)'};
globalThis.gears=m=>{const row=(role,name,value,yes,f)=>{const i=document.createElement('div');i.className='ytp-menuitem';i.setAttribute('role',role);if(yes!==undefined)i.setAttribute('aria-checked',yes);i.innerHTML='<div class=ytp-menuitem-icon><svg viewBox="0 0 24 24"><path d="M4 4h16v16H4z"/></svg></div><div class=ytp-menuitem-label>'+name+'</div><div class=ytp-menuitem-content>'+(value??'')+'</div>';i.onclick=e=>{e.stopPropagation();f(i)};return i};
const flip=k=>i=>{set[k]=!set[k];i.setAttribute('aria-checked',set[k]);log.push(k+' '+set[k])};
const main=()=>{m.innerHTML='<div class=ytp-panel><div class=ytp-panel-menu></div></div>';const p=m.querySelector('.ytp-panel-menu');p.append(row('menuitemcheckbox','一定音量','',set.stable,flip('stable')),row('menuitemcheckbox','音声ブースト','',set.boost,flip('boost')),row('menuitemcheckbox','シネマティック ライティング','',set.light,flip('light')),row('menuitem','字幕',set.cc,undefined,()=>sub('字幕','cc',['オフ','日本語'])),row('menuitem','スリープ タイマー',set.sleep,undefined,()=>sub('スリープ タイマー','sleep',['オフ','10分'])),row('menuitem','再生速度',set.speed,undefined,()=>sub('再生速度','speed',['0.5','標準','2'])),row('menuitem','画質',set.q,undefined,()=>sub('画質','q',['1080p','720p','自動 (720p60)'])))};
const sub=(name,k,all)=>{const old=m.querySelector('.ytp-panel');old.classList.add('ytp-panel-animate-back');const n=document.createElement('div');n.className='ytp-panel';n.innerHTML='<div class=ytp-panel-header><button class=ytp-panel-back-button></button></div><div class=ytp-panel-menu></div>';n.querySelector('button').onclick=e=>{e.stopPropagation();setTimeout(main,120)};n.querySelector('.ytp-panel-menu').append(...all.map(a=>row('menuitemradio',a,'',set[k]===a,()=>{set[k]=a;log.push(k+' '+a);setTimeout(main,120)})));m.append(n);setTimeout(()=>old.remove(),200)};
main()}}

document.addEventListener('click',e=>{const a=e.target.closest('a[href^="/watch"]');if(!a)return;e.preventDefault();log.push('go');setTimeout(()=>{history.pushState(0,'',a.href);list.style.display='none';w.style.display='';t.textContent=a.querySelector('h3').title;v.src='http://cdn.video-ima.com/v.mp4?'+a.id;v.play()},700)})</script>"""),
    # Its own small player on the pages around, which plays on while another film is looked for.
    "www.youtube.com/small": page("""<style>body{margin:0;padding:0;background:#fff}#masthead-container{position:fixed;top:0;left:0;right:0;height:56px;background:#ddd;z-index:2020}ytd-miniplayer{position:fixed;right:16px;bottom:16px;width:400px;height:300px;z-index:2021;background:#fff;box-shadow:0 2px 12px #0006}#movie_player{width:400px;height:225px;background:#000}#movie_player video{width:100%;height:100%}#w #movie_player{width:640px;height:360px}#list{padding:80px 24px;height:4000px}ytd-rich-item-renderer{display:inline-block;width:240px;height:200px;margin:8px;background:#9bd;vertical-align:top}</style>
<div id=masthead-container></div><div id=list><ytd-rich-item-renderer><a id=long href="/watch?v=longlonglon"><h3 title="長い動画">長い</h3><span class="yt-badge-shape__text">1:02:03</span></a></ytd-rich-item-renderer><ytd-rich-item-renderer><a id=now href="/watch?v=nownownowno"><h3 title="いまの放送">放送</h3><span class="yt-badge-shape__text">ライブ</span></a></ytd-rich-item-renderer><ytd-rich-item-renderer><a id=short href="/shorts/abc">ショート</a></ytd-rich-item-renderer></div>
<ytd-watch-flexy id=w style="display:none"><div id=primary><div id=primary-inner><div id=player style="padding:80px 24px 0"></div><ytd-watch-metadata style="display:block"><h1 id=t></h1></ytd-watch-metadata></div></div></ytd-watch-flexy>
<ytd-miniplayer active><div id=movie_player class="html5-video-player"><video id=v muted preload=auto src="http://cdn.video-ima.com/v.mp4"></video><div class=ytp-chrome-bottom><button class=ytp-play-button>P</button></div></div><button id=x>閉じる</button></ytd-miniplayer>
<script>log=[];loads=0;assigned=0;const slow=()=>new URLSearchParams(location.search).get('slow')|0;let wait=slow();v.play();const mini=document.querySelector('ytd-miniplayer');v.addEventListener('loadstart',()=>loads++);
for(const n of ['pointerdown','pointermove','touchstart','touchmove','click'])mini.addEventListener(n,()=>log.push(n));
document.addEventListener('click',e=>{const a=e.target.closest('a');if(!a)return;e.preventDefault();log.push('go');document.dispatchEvent(new CustomEvent('yt-navigate-start',{bubbles:true}));if(a.id==='short'){history.pushState(0,'',a.href);list.style.display='none';document.dispatchEvent(new CustomEvent('yt-navigate-finish',{bubbles:true}));return}
setTimeout(()=>{history.pushState(0,'',a.href);list.style.display='none';w.style.display='';mini.style.display='none';player.append(movie_player);t.textContent=a.querySelector('h3').title;setTimeout(()=>{v.src='http://cdn.video-ima.com/v.mp4?'+a.id;v.play();if(a.id==='now')Object.defineProperty(v,'seekable',{configurable:true,value:{length:1,start:()=>0,end:()=>50}})},300);document.dispatchEvent(new CustomEvent('yt-navigate-finish',{bubbles:true}))},wait||500)});
addEventListener('popstate',()=>{list.style.display='';w.style.display='none';document.dispatchEvent(new CustomEvent('yt-navigate-finish',{bubbles:true}))})</script>"""),
    # The row at the top, the subjects below it, and Shorts.
    "www.youtube.com/top": page("""<style>body{margin:0;padding:0;background:#fff}ytd-app,ytd-masthead,ytd-page-manager,ytd-browse,ytd-rich-grid-renderer,ytd-feed-filter-chip-bar-renderer,yt-chip-cloud-renderer,ytd-shorts{display:block}#masthead-container{position:fixed;top:0;left:0;right:0;height:56px;z-index:2020}ytd-masthead{height:56px;background:#fff}[hidden]{display:none!important}#container.m{display:flex;justify-content:space-between;height:56px;align-items:center;padding:0 16px}#start,#end,#buttons{display:flex;align-items:center}#center{display:flex;flex:0 1 732px;margin:0 auto}#center input{flex:1;height:36px}#logo{width:120px;height:20px;background:#f03;display:block}#guide-button{width:40px;height:40px;background:#ccc}#buttons>*{display:block;height:40px;width:40px;margin-left:8px;background:#cde}ytd-page-manager{margin-top:56px}ytd-feed-filter-chip-bar-renderer{height:56px}#chips-wrapper{position:fixed;top:56px;left:0;right:0;height:56px;background:#fff;z-index:2000}#scroll-container{overflow:hidden}#chips{white-space:nowrap;transform:translateX(0)}yt-chip-cloud-chip-renderer{display:inline-block;margin:12px 12px 12px 0;height:32px;background:#eee}yt-chip-cloud-chip-renderer button{border:0;background:none;height:32px;padding:0 12px;font-size:14px}#contents{padding-top:24px;height:3000px}#frosted-glass{position:fixed;top:0;left:0;right:0;height:112px;background:#fffc;z-index:1999}#shorts-container{height:calc(100vh + 60px);overflow-y:scroll;scroll-snap-type:y mandatory}ytd-reel-video-renderer{display:block;position:relative;height:var(--h,calc(100vh + 60px));scroll-snap-align:start}ytd-reel-video-renderer video{display:block;height:100%;aspect-ratio:9/16;margin:0 auto;background:#246}</style>
<ytd-app><div id=frosted-glass></div><div id=masthead-container><ytd-masthead><div id=container class=m><div id=start><div id=guide-button></div><a id=logo></a></div><div id=center><yt-searchbox style="flex:1;display:flex"><input id=q></yt-searchbox><div id=voice-search-button>mic</div></div><div id=end><div id=buttons><yt-button-view-model id=make>作成</yt-button-view-model><ytd-notification-topbar-button-renderer id=bell></ytd-notification-topbar-button-renderer><ytd-topbar-menu-button-renderer id=me></ytd-topbar-menu-button-renderer></div></div></div></ytd-masthead></div>
<ytd-page-manager><ytd-browse id=browse><ytd-rich-grid-renderer id=grid><div id=header><ytd-feed-filter-chip-bar-renderer><div id=chips-wrapper><div id=chips-content><div id=scroll-container><div id=chips></div></div></div></div></ytd-feed-filter-chip-bar-renderer></div><div id=contents>films</div></ytd-rich-grid-renderer></ytd-browse><ytd-shorts id=sh hidden><div id=shorts-container><ytd-reel-video-renderer id=r0><video></video><div id=actions style='position:absolute;right:20px;bottom:10px;width:48px;height:300px;background:#a53'></div></ytd-reel-video-renderer><ytd-reel-video-renderer id=r1><video></video><div id=actions style='position:absolute;right:20px;bottom:10px;width:48px;height:300px;background:#a53'></div></ytd-reel-video-renderer><ytd-reel-video-renderer id=r2><video></video><div id=actions style='position:absolute;right:20px;bottom:10px;width:48px;height:300px;background:#a53'></div></ytd-reel-video-renderer><ytd-reel-video-renderer id=r3><video></video><div id=actions style='position:absolute;right:20px;bottom:10px;width:48px;height:300px;background:#a53'></div></ytd-reel-video-renderer><ytd-reel-video-renderer id=r4><video></video><div id=actions style='position:absolute;right:20px;bottom:10px;width:48px;height:300px;background:#a53'></div></ytd-reel-video-renderer></div></ytd-shorts></ytd-page-manager>
<ytd-popup-container><ytd-multi-page-menu-renderer id=menu style="display:none;position:fixed;right:10px;top:50px;width:300px;height:300px;background:#eee;z-index:3000"><div id=header2><ytd-active-account-header-renderer>me</ytd-active-account-header-renderer></div></ytd-multi-page-menu-renderer></ytd-popup-container></ytd-app>
<script>log=[];const trap=new URLSearchParams(location.search).get('trap')|0;for(const n of ['すべて','ゲーム','ライブ','音楽','ポッドキャスト','ミックス','MinecraftのMOD導入','アクション&アドベンチャー ゲーム','料理','アニメーション','テクノロジー','最近アップロード'].slice(0,trap===3?0:99)){const c=document.createElement('yt-chip-cloud-chip-renderer');c.innerHTML='<button>'+n+'</button>';c.onclick=()=>log.push(n);chips.append(c)}
if(trap===1)grid.style.transform='translateZ(0)';if(trap===2){browse.style.setProperty('contain','paint','important');browse.style.setProperty('position','relative','important')}
make.onclick=()=>log.push('make');me.onclick=()=>menu.style.display='';q.oninput=()=>log.push('typed');
short=()=>{history.pushState(0,'','/shorts/a');browse.hidden=true;sh.hidden=false;document.dispatchEvent(new CustomEvent('yt-navigate-finish'))};addEventListener('popstate',()=>{browse.hidden=false;sh.hidden=true;document.dispatchEvent(new CustomEvent('yt-navigate-finish'))})</script>"""),
    # Shorts that belong to whichever one the column stands at. way=1: once it rests, 2: as soon as
    # half of another one is seen, 3: as 2, and their height is set by the page itself, a bit later.
    # 4 and 5: as 2 and 3, but the column doesn't snap to a Short by itself. The film has a sound: a
    # silent one that is out of sight for a moment is put to rest by WebKitGTK and not woken again.
    "www.youtube.com/reels": page("""<style>body{margin:0;padding:0;background:#fff}ytd-app,ytd-masthead,ytd-page-manager,ytd-shorts{display:block}#masthead-container{position:fixed;top:0;left:0;right:0;height:56px;z-index:9}ytd-masthead{height:56px;background:#eee}ytd-page-manager{margin-top:56px}#shorts-container{height:calc(100vh - 56px);overflow-y:scroll;scroll-snap-type:y mandatory}[data-tsugi-film] #shorts-container{height:100vh}ytd-reel-video-renderer,ytd-reel-video-renderer-cow{display:block;position:relative;height:var(--h,100%);scroll-snap-align:start;background:#222;box-shadow:inset 0 0 0 4px #fff}#actions{position:absolute;right:10px;bottom:10px;width:40px;height:200px;background:#a53}#shorts-player{position:absolute;inset:0}#shorts-player video{display:block;height:100%;margin:0 auto}</style>
<ytd-app><div id=masthead-container><ytd-masthead></ytd-masthead></div><ytd-page-manager><ytd-shorts id=sh><div id=shorts-container></div></ytd-shorts></ytd-page-manager></ytd-app>
<script>const way=new URLSearchParams(location.search).get('way')|0,box=document.querySelector('#shorts-container');log=[];sent=0;at=-1;
for(let i=0;i<9;i++){const r=document.createElement(way%2?'ytd-reel-video-renderer':'ytd-reel-video-renderer-cow');r.id='r'+i;r.innerHTML='<div id=actions></div>';box.append(r)}
const player=document.createElement('div');player.id='shorts-player';player.className='html5-video-player';player.innerHTML='<video id=v loop playsinline></video>';
go=i=>{if(i===at||!box.children[i])return;at=i;sent++;log.push(i);box.children[i].append(player);v.src='http://cdn.video-ima.com/v.mp4?'+i;v.play().catch(()=>{});history.replaceState(0,'','/shorts/s'+i);document.dispatchEvent(new CustomEvent('yt-navigate-finish'))};
high=()=>box.children[0].getBoundingClientRect().height;
if(way>3)box.style.scrollSnapType='none';const size=()=>{if(way===3||way===5)box.style.setProperty('--h',box.clientHeight+'px')};let t;size();addEventListener('resize',()=>{clearTimeout(t);t=setTimeout(size,200)});
if(way===1){let w;box.addEventListener('scroll',()=>{clearTimeout(w);w=setTimeout(()=>go(Math.round(box.scrollTop/box.children[0].offsetHeight)),120)})}
else{const io=new IntersectionObserver(l=>{for(const e of l)if(e.isIntersecting&&e.intersectionRatio>=.5)go([...box.children].indexOf(e.target))},{root:box,threshold:[.5]});for(const c of box.children)io.observe(c)}
box.scrollTop=box.children[3].offsetTop;go(3)</script>"""),
    # Built like YouTube's: all in one part that lies over the whole window, its first ones not shown.
    "ok-hidden-first.com": page(f"<div id=body9 style='position:absolute;inset:0'><div style='display:none'>{'<svg width=9 height=9></svg>' * 90}</div><h1>本文</h1><p>{TEXT}</p><a href='{OUT}'>外へ</a></div>", "<style>body{margin:0}</style>"),
    "ok-talk.com": page(f"<div id=app style='position:absolute;inset:0;z-index:2000'><h1>広告ブロックを解除する方法</h1><p>adblock をオフにして、広告ブロッカーを無効にします。</p>{TEXT * 5}</div>"),
    # ---- pages that look for a blocker
    "detect-bait.com": article("<script>addEventListener('load',()=>setTimeout(()=>{const b=document.createElement('div');b.className='pub_300x250 pub_300x250m pub_728x90 text-ad textAd text_ad text_ads text-ads text-ad-links adsbox ad-banner';b.style.cssText='width:1px;height:1px;position:absolute;left:-9999px';b.innerHTML='&nbsp;';document.body.append(b);setTimeout(()=>{window.found=b.offsetHeight===0||b.offsetParent===null||getComputedStyle(b).display==='none'||b.clientHeight===0||b.getBoundingClientRect().height===0;document.title=found?'見つかった':'気づかない'},400)},200))</script>"),
    "detect-script.com": article("<script>window.bad=[]</script><script src='http://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js' onerror=\"bad.push('attr')\"></script><script>const s=document.createElement('script');s.src='http://static.doubleclick.net/instream/ad_status.js';s.onerror=()=>bad.push('error');s.onload=()=>window.fine=true;document.head.append(s);setTimeout(()=>{if(!window.adsbygoogle||!adsbygoogle.loaded)bad.push('object');document.title=bad.length?'見つかった '+bad:'気づかない'},1200)</script>"),
    "detect-fetch.com": article("<script>window.bad=[];Promise.all([fetch('http://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js',{method:'HEAD',mode:'no-cors'}).catch(()=>bad.push('fetch')),new Promise(r=>{const x=new XMLHttpRequest;x.open('GET','http://pagead2.googlesyndication.com/pagead/show_ads.js');x.onerror=()=>{bad.push('xhr');r()};x.onload=()=>{if(x.status!==200)bad.push('status '+x.status);r()};x.send()})]).then(()=>document.title=bad.length?'見つかった '+bad:'気づかない')</script>"),
    "detect-native.com": article("<script>const n=f=>/\\[native code\\]/.test(Function.prototype.toString.call(f));window.ok=n(window.open)&&n(fetch)&&n(Element.prototype.attachShadow)&&n(HTMLElement.prototype.click)&&n(getComputedStyle);document.title=ok?'気づかない':'見つかった'</script>"),
    "wall-ja.com": article(f"<div style='{FULL.replace('2147483647', '900')};background:#0009'></div><div id=x style='position:fixed;left:150px;top:100px;width:500px;height:300px;z-index:1000;background:#fff'><h2>広告ブロッカーを使用していませんか？</h2><p>当サイトは広告で運営しています。広告ブロックを解除してください。</p><button>解除しました</button></div><script>document.body.style.overflow='hidden'</script>"),
    "wall-en.com": article(f"<div id=x style='{FULL};background:#fff'><h2>Ad blocker detected</h2><p>Please disable your ad blocker to continue.</p></div>"),
    "wall-whole.com": page("<h1>広告ブロックが検出されました</h1><p>解除してから読み込み直してください。</p>"),
    # ---- what must stay as it is
    "ok-link.com": page(f"{TEXT}<a id=go href='http://friend-site.com/' style='position:absolute;left:200px;top:220px;width:200px;height:60px;background:#fff'>友だちのサイト</a>"),
    "ok-newtab.com": page(f"{TEXT}<a id=go target=_blank href='http://friend-site.com/' style='position:absolute;left:200px;top:220px;width:200px;height:60px;background:#fff'>友だちのサイト</a>"),
    "ok-login.com": article("<script>go.onclick=()=>window.open('https://accounts.google.com/o/oauth2/auth?x')</script>"),
    "ok-own-window.com": article("<script>go.onclick=()=>window.open('http://www.ok-own-window.com/more')</script>"),
    "ok-card.com": page("".join(f"<div class=card style='position:relative;height:120px;width:400px;border:1px solid #999;margin:8px'><h3>おすすめ{i}</h3><a id=c{i} href='http://friend-site.com/{i}' style='position:absolute;inset:0;z-index:1'></a></div>" for i in range(4)) + TEXT),
    "ok-menu.com": article("<div id=back style='position:fixed;inset:0;z-index:999999'></div><div id=menu style='position:fixed;left:300px;top:60px;width:200px;height:120px;z-index:1000000;background:#fff;border:1px solid'>メニュー</div><script>back.onclick=()=>{menu.remove();back.remove();document.title='閉じた'}</script>"),
    "ok-paid.com": article("<div id=x style='position:fixed;left:0;right:0;bottom:0;height:400px;z-index:1000;background:#fff'><h2>この記事は会員限定です</h2><p>続きを読むには会員登録が必要です。</p><a href='/join'>登録</a></div>"),
    "ok-sign-in.com": article("<div id=x style='position:fixed;left:200px;top:80px;width:400px;height:300px;z-index:1000;background:#fff;border:1px solid'><h2>ログイン</h2><form><input type=email><input type=password><button>送信</button></form></div>"),
    "ok-player.com": page("<div style='position:relative;width:640px;height:360px'><video id=v src='http://cdn.sheet-player.com/v.mp4' width=640 height=360 muted></video><div id=x style='position:absolute;inset:0;z-index:20'></div></div><script>x.onclick=()=>{v.play();document.title='再生'}</script>" + TEXT),
    "ok-short.com": page(f"<script>setTimeout(()=>location.href='http://friend-site.com/',300)</script>移動しています"),
    "ok-chat.com": article("<div id=x style='position:fixed;right:20px;bottom:20px;width:360px;height:420px;z-index:2147483000'><iframe src='http://unknown-widgets.com/talk' style='width:100%;height:100%;border:0;background:#fff'></iframe></div>"),
    "ok-bank.com": article(f"<div id=x style='{FULL};background:#0008'><iframe src='http://unknown-widgets.com/acs' style='position:absolute;left:200px;top:100px;width:500px;height:500px;background:#fff'></iframe></div>"),
    "ok-header.com": article("<div id=x style='position:fixed;left:0;right:0;top:0;height:64px;z-index:1000;background:#fff;border-bottom:1px solid'><a href='http://friend-site.com/'><img src='/pic.png' height=30></a> <a href='/a'>トップ</a> <button>メニュー</button> お知らせと記事をお届けします</div>"),
    "ok-map.com": article("<div id=x style='position:absolute;left:0;top:300px;width:700px;height:400px;background:url(/pic.png)'><div id=pane style='position:absolute;inset:0;z-index:400'></div></div>"),
}
LONG = "".join(f"<p id=p{i}>{i}番目の段落。" + "山の天気は変わりやすく、朝は晴れていても昼には雲が出ます。" * 4 + "</p>" for i in range(60))
PAGES.update({
    # ---- pages for the split screen
    "fit-fixed.com": page(f"<div id=head style='width:1000px;height:70px;background:#246'></div><div id=main style='width:1000px'><div style='float:left;width:700px'>{LONG}</div><div style='float:right;width:260px;height:900px;background:#eee'></div></div>"),
    "fit-hides.com": page(f"<div id=main style='min-width:920px'>{LONG}<div style='position:absolute;right:0;top:0'>端</div></div>", "<style>html,body{overflow-x:hidden}</style>"),
    "fit-good.com": page(f"<nav style='position:fixed;left:-300px;top:0;width:280px;height:100vh;background:#ccc'></nav><header style='position:sticky;top:0;height:50px;background:#fc8'></header><main>{TEXT * 3}<table style='width:1500px'><tr><td>広い表</table>{LONG}</main>"),
    "fit-app.com": page("<div style='position:fixed;inset:0;display:flex'><div id=side style='flex:0 0 240px;background:#ddd'></div><div style='flex:1;min-width:0;overflow:auto'>" + LONG + "</div></div>"),
    # ---- games to tap in. The first counts like the well-known cookie: few clicks a second without a finger, up to 50 with one.
    "game-cookie.com": page("<button id=c style='position:absolute;left:150px;top:150px;width:300px;height:300px;border-radius:50%'>クッキー</button><script>n=0;last=0;c.onclick=e=>{const t=Date.now();if(t-last<1000/(e.detail===0?3:50))return;last=t;n++}</script>"),
    "game-touch.com": page("<div id=c style='position:absolute;left:100px;top:100px;width:400px;height:400px;background:#c93'></div><script>n=0;c.addEventListener('touchstart',e=>{e.preventDefault();n++},{passive:false});c.addEventListener('click',()=>n++)</script>"),
    "game-canvas.com": page("<canvas id=c width=600 height=500 style='position:absolute;left:0;top:0'></canvas><script>n=0;c.onpointerdown=e=>{if(Math.hypot(e.offsetX-300,e.offsetY-250)<60)n++}</script>"),
    "game-frame.com": page("<iframe id=f src='/inner' style='position:absolute;left:50px;top:50px;width:600px;height:500px;border:0'></iframe>"),
    "game-frame.com/inner": page("<button id=c style='position:absolute;left:50px;top:50px;width:400px;height:300px'>押す</button><script>n=0;c.onclick=()=>{n++;document.title=n;parent.postMessage(n,'*')}</script>"),
})
PAGES["friend-site.com/"] = page(f"<h1 id=friend>友だちのサイト</h1>{TEXT}")
PAGES["casino-offer.com/win"] = page("<h1 id=casino>当たり！</h1>")
PAGES["unknown-widgets.com/frame"] = page("<a href='http://casino-offer.com/win' target=_blank style='position:fixed;inset:0'>x</a>")
PAGES["unknown-widgets.com/jump"] = page("<a id=j href='#'>広告</a><script>setTimeout(()=>{try{top.location.href='http://casino-offer.com/win'}catch(e){}},700)</script>")

# Ordinary pages for the pictures of the app: made up, so that they show nobody else's site.
def own(title, lead, parts, style="", extra=""):
    return page(f"<header><b>{title}</b></header><main><h1>{title}</h1><p class=lead>{lead}</p>{extra}" + "".join(f"<h2>{h}</h2><p>{t}</p>" for h, t in parts) + "</main>",
                "<style>body{padding:0}header{padding:14px 28px;border-bottom:1px solid #0002;color:#555}main{max-width:820px;margin:auto;padding:12px 28px 80px}h1{font-size:34px}.lead{font-size:20px;color:#444}a{color:#0b62c4}.cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(210px,1fr));gap:16px}.card{border-radius:12px;padding:70px 16px 16px;color:#fff;font-weight:700}" + style + "</style>", title)
CARDS = lambda names: "<div class=cards>" + "".join(f"<div class=card style='background:hsl({i * 47 + 200} 45% 38%)'>{n}</div>" for i, n in enumerate(names)) + "</div>"
OWN = {
    "/stone": own("黒曜石", "溶岩がすばやく冷えてできる、天然のガラスです。", [
        ("でき方", "ねばりの強い溶岩が、結晶になる前に固まるとガラスのままの石になります。もとは<a href='/rock'>火山岩</a>の仲間です。"),
        ("割れ方", "割ると貝がらのような曲面が出ます。ふちはとても薄く、昔は刃物に使われました。"),
        ("色", "黒が多く、混ざった物によって茶色や金色の光り方をするものもあります。"), ("見分け方", "重さのわりに光をよく返し、薄いところは向こうが透けて見えます。")] * 2),
    "/rock": own("火山岩", "溶岩が地表の近くで固まった石の総称です。", [("種類", "玄武岩、安山岩、流紋岩などがあります。"), ("つくり", "細かい粒の中に、大きめの結晶が点々と入ります。")]),
    "/news": own("見本ニュース", "今日の見出し", [("山の道が開通", "春を前に、山あいの道の雪かきが終わりました。"), ("図書館の夜間開館", "来月から金曜だけ、夜九時まで開きます。")] * 3,
        extra="<script src='https://securepubads.g.doubleclick.net/tag/js/gpt.js'></script><script src='https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js'></script><script src='https://www.google-analytics.com/analytics.js'></script><ins class=adsbygoogle style='display:block;height:120px'></ins>" + CARDS(["天気", "交通", "くらし", "スポーツ"])),
    "/shop": own("見本の道具店", "手になじむ道具をそろえています。", [("送料", "どこへでも同じです。")], extra=CARDS(["砥石", "木べら", "鉄のやかん", "竹のざる", "真ちゅうの匙", "麻の布"])),
}

class Proxy(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    log = []
    def log_message(self, *a): pass
    def do_CONNECT(self):
        # iOS tunnels plain requests, too; what comes through is then read as usual.
        self.send_response(200, "OK"); self.end_headers()
        self.close_connection = False
    # The app and the finger that taps for it talk through this when they run in the simulator.
    bench = {"at": "", "tap": "", "tapped": "", "result": ""}
    def do_POST(self):
        text = self.rfile.read(int(self.headers.get("content-length") or 0)).decode("utf-8", "replace")
        what = self.path.removeprefix("/bench/")
        if what in Proxy.bench:
            if what == "result": print(text, flush=True); text = Proxy.bench[what] + text + "\n"
            Proxy.bench[what] = text
        self.do_GET()
    do_HEAD = lambda self: self.do_GET()
    def do_GET(self):
        u = urlsplit(self.path); host = u.hostname or (self.headers.get("host") or "").split(":")[0]; path = u.path or "/"
        Proxy.log.append(host + path)
        kind, code = "text/html; charset=utf-8", 200
        if path == "/bench/cases":
            only = re.compile(os.environ.get("ONLY", ""))
            # iOS itself turns http://www.youtube.com into https, which these made-up sites don't speak.
            body, kind = json.dumps([c for c in json.load(open(os.path.join(HERE, "cases.json"), encoding="utf-8")) if not c.get("linux") and only.search(c["kind"] + c["name"] + c["at"])]).encode(), "application/json"
        elif path == "/game": body = PAGES["game-cookie.com"].replace("n++}", "n++;c.textContent=n}").encode()
        elif path == "/upload": body = page("<title>写真を送る</title><h1>写真を送る</h1><p><input type=file id=f onchange='o.textContent=\"届いた：\"+f.files[0].name+\" \"+f.files[0].size' style='font-size:30px'></p><h2 id=o></h2>").encode()
        elif path in OWN: body = OWN[path].encode()
        elif path == "/mast": body = page("""<title>上の列</title><ytd-masthead><div id="container"><div id="start"><a href="/">見本の動画</a></div><div id="center"><div style="flex:1;min-width:0"><input name="search_query" placeholder="検索"></div><div><button style="width:64px">探す</button></div><div><button style="width:40px;border-radius:20px">声</button></div></div><div id="end"><div><button style="width:96px">＋ 作成</button></div><div><button style="width:40px">鐘</button></div><div><button style="width:40px">私</button></div></div></div></ytd-masthead><main>""" + "<div class=c>動画</div>" * 24 + "</main>", "<style>body{margin:0;background:#0f0f0f;color:#eee}ytd-masthead{position:fixed;top:0;left:0;right:0;height:56px;background:#222;display:block}#container{display:flex;height:56px;align-items:center;justify-content:space-between;padding:0 16px}#start{flex:none;width:330px}#center{flex:0 1 640px;display:flex;min-width:0}#center input{width:100%;box-sizing:border-box;height:36px}#end{flex:none;display:flex;gap:8px;width:225px}button{height:36px}main{padding:72px 16px;display:flex;flex-wrap:wrap;gap:16px}.c{width:calc(33.3% - 11px);aspect-ratio:16/9;background:#345}</style>").encode()
        elif path == "/foot": body = page("<title>下の列</title><style>body{margin:0;background:#123;color:#fff;font:17px system-ui}p{margin:0;padding:30px 20px;border-bottom:1px solid #456}nav{position:fixed;left:0;right:0;bottom:0;height:56px;padding-bottom:env(safe-area-inset-bottom);background:#a33c;display:flex;justify-content:space-around;align-items:center}</style>" + "".join(f"<p>{i} 行目</p>" for i in range(60)) + "<nav><b>ホーム</b><b>ショート</b><b>マイページ</b></nav>")
        elif path == "/tele-page": body = PAGES["m.youtube.com/tele"].encode()
        elif path == "/reels-page": body = PAGES["www.youtube.com/reels"].encode()
        elif path == "/head": body = page("<title>緑の段</title><header>見本の段</header><main><h1>段のあるページ</h1>" + TEXT * 6 + "</main>", "<style>body{margin:0;background:#fff;color:#222;font:17px/1.8 sans-serif}header{position:sticky;top:0;height:52px;line-height:52px;padding:0 20px;background:#0b6b4f;color:#fff}main{padding:20px 40px}</style>").encode()
        elif path == "/broad": body = page("<title>幅の広いページ</title><header><b>左のはし</b><b id=r>右のはし</b></header><main><p id=small>" + TEXT + "</main>", "<style>#small{font-size:11px;line-height:13px}body{margin:0;background:#101319;color:#eee;min-width:1240px;width:1240px}header{display:flex;justify-content:space-between;background:#345;height:60px;align-items:center}main{height:2600px}</style>").encode()
        # Says only after a while that it fits any width, as YouTube does while it loads.
        elif path == "/late" and "youtube" not in host: body = page("<title>あとから合う</title><h1>あとから幅が決まるページ</h1><p id=small>" + TEXT + "</p>", "<script>setTimeout(()=>{const m=document.querySelector('meta[name=viewport]')||document.createElement('meta');m.name='viewport';m.content='width=device-width';document.head.append(m)},7000)</script>").replace('name="viewport"','name="later"').replace("name=viewport ","name=later ").encode()
        elif path.startswith("/live_chat"): body = page("<yt-live-chat-app style='display:block;background:#fff'><div id=contents style='font-size:15px'>" + "".join(f"<yt-live-chat-text-message-renderer style='display:block;color:#fff'>見本の人{i}　きれいな山ですね</yt-live-chat-text-message-renderer>" for i in range(30)) + "</div></yt-live-chat-app>", "<title>チャット</title><style>body{margin:0;background:#fff}</style>").encode()
        elif path.startswith("/live/"): body = page("<title>山のライブ</title><div id=movie_player class=html5-video-player style='position:relative;width:100%;aspect-ratio:16/9;background:#000'><video id=v src='/v.mp4' loop playsinline autoplay muted style='width:100%;height:100%'></video></div><ytd-live-chat-frame id=chat><iframe style='width:1px;height:1px'></iframe></ytd-live-chat-frame>", "<style>body{margin:0;background:#101319}</style>").encode()
        # A player that asks for the full screen in both ways, as sites do on an iPhone.
        elif path == "/box": body = page("<title>全画面の見本</title><header id=h>上の帯</header><div id=box><video id=v src='/v.mp4' loop playsinline autoplay muted></video><div id=row><button id=a onclick='document.fullscreenElement?document.exitFullscreen():box.requestFullscreen()'>箱を全画面</button><button id=b onclick='v.webkitEnterFullscreen()'>動画を全画面</button></div></div>" + TEXT, "<style>body{margin:0;background:#fff;color:#222;font:17px/1.8 sans-serif}header{position:sticky;top:0;background:#0b6b4f;color:#fff;padding:6px 16px;z-index:5}#box{position:relative;background:#000}#box video{width:100%;aspect-ratio:16/9;display:block}#row{position:absolute;left:0;right:0;bottom:0;display:flex;gap:8px;padding:6px}button{font-size:16px;padding:8px 12px}</style>").encode()
        elif path == "/links": body = page("<title>リンクの見本</title><h1>リンクの見本</h1><p><a id=one href='/head'>緑の段のページへ</a></p><p><a id=two href='/broad'>幅の広いページへ</a></p><p><a id=soft href='/late' onclick='event.preventDefault();window.turns=(window.turns||0)+1;o.textContent=\"中で変わった \"+turns'>中で変わるリンク</a></p><p id=o></p><div id=code></div>" + TEXT * 3, "<style>body{font:22px/2 sans-serif;margin:30px;background:#fff;color:#222}a{display:inline-block;padding:10px 30px;background:#dfe9ff;border-radius:10px}</style><script>addEventListener('DOMContentLoaded',()=>{const QR=" + json.dumps(QR) + ";const c=document.createElement('canvas');const n=QR.length,k=8;c.width=c.height=(n+8)*k;const g=c.getContext('2d');g.fillStyle='#fff';g.fillRect(0,0,c.width,c.height);g.fillStyle='#000';QR.forEach((r,y)=>[...r].forEach((b,x)=>{if(b==='1')g.fillRect((x+4)*k,(y+4)*k,k,k)}));c.id='qr';c.style.display='block';document.getElementById('code').append(c)})</script>").encode()
        elif path == "/locked": body = page("<title>コピーできないページ</title><div id=all><h1>コピーできないページ</h1><article id=text>" + TEXT + "</article><button id=b>押す</button></div>", "<style>body{font:19px/1.9 sans-serif;margin:30px;background:#fff;color:#222}*{-webkit-user-select:none;user-select:none}</style><script>for(const n of ['copy','selectstart','contextmenu'])document.addEventListener(n,e=>{window.said=(window.said||0)+1;e.preventDefault()})</script>").encode()
        elif path.startswith("/series/"):
            # An episode as such players show it: in pieces, and never more than a minute ahead.
            what, n = path.split("/")[2:4]; n = int(n)
            body = page(f"<title>見本の物語 第{n}話 山の朝 | 見本</title><video id=v playsinline muted style='width:100%;aspect-ratio:16/9;background:#246;border-radius:10px'></video><h1>見本の物語 第{n}話</h1><p>" + "".join(f"<a href='/series/{what}/{k}'>第{k}話</a>　" for k in (1, 2, 3)) + "</p>" + TEXT,
                """<style>body{background:#101319;color:#eee;font:17px/1.8 sans-serif}a{color:#9cf}</style><script>const AHEAD=%d;window.begin=async()=>{const M=window.MediaSource||ManagedMediaSource,m=new M(),v=document.getElementById('v');window.state='';if(M!==window.MediaSource)v.disableRemotePlayback=true;v.src=URL.createObjectURL(m);await new Promise(r=>m.addEventListener('sourceopen',r,{once:true}));
const d=new Uint8Array(await(await fetch('/episode/%s%d.mp4')).arrayBuffer()),u=i=>(d[i]<<24|d[i+1]<<16|d[i+2]<<8|d[i+3])>>>0,n=i=>String.fromCharCode(...d.slice(i+4,i+8)),parts=[];let i=0,at=0;while(i+8<d.length){const k=n(i),s=u(i);if(k==='moof'){parts.push([at,i]);at=i}i+=s}parts.push([at,d.length]);
m.duration=720;const b=m.addSourceBuffer('audio/mp4; codecs="mp4a.40.2"'),put=async k=>{b.appendBuffer(d.slice(...parts[k]));await new Promise(r=>b.addEventListener('updateend',r,{once:true}))};await put(0);window.state='ready';const have=new Set();
const fill=async()=>{for(;;){const t=v.currentTime,k=[...Array(parts.length-1).keys()].find(k=>k*5+5>t-1&&k*5<t+AHEAD&&!have.has(k));if(k!==undefined){have.add(k);try{await put(k+1)}catch(e){window.state=String(e);return}window.state='have '+have.size}else await new Promise(r=>setTimeout(r,200))}};fill();if(!/noplay/.test(location.hash))v.play().catch(()=>0)};if(!/wait/.test(location.search))addEventListener('load',()=>begin())</script>""" % (60, what, n)).encode()
        elif path.startswith("/episode/"):
            f = os.path.join(os.environ.get("EPISODES", os.path.join(HERE, "episodes")), os.path.basename(path)); body, kind = (open(f, "rb").read(), "video/mp4") if os.path.exists(f) else (b"", "video/mp4")
        elif path == "/hum": body = page("<title>音の出るゲーム</title><h1>音の出るゲーム</h1><canvas id=c width=600 height=300 style='background:#135'></canvas><p id=o>押すと鳴る</p>", "<script>let ctx,osc,meter;const start=()=>{if(ctx)return;ctx=new AudioContext();osc=ctx.createOscillator();osc.frequency.value=330;const g=ctx.createGain();g.gain.value=.2;osc.connect(g);window.back=g.connect(ctx.destination)===ctx.destination;osc.start();setInterval(()=>{o.textContent='鳴っている '+ctx.state},300)};addEventListener('pointerdown',start)</script>").encode()
        elif path == "/tempo": body = page("""<title>速さの見本</title><div id=c></div><div id=w></div><canvas id=g width=320 height=200></canvas><p id=o></p><iframe src='/tempo-in' width=10 height=10></iframe>""", """<style>@keyframes go{to{transform:translateX(1000px)}}#c,#w{width:10px;height:10px;background:#39f}#c{animation:go 100s linear}</style>
<script>addEventListener('DOMContentLoaded',()=>{
window.n={frames:0,idle:0,short:0,long:0,chain:0,worker:0,date0:Date.now(),perf0:performance.now(),back:0};let last=Date.now(),seen=performance.now();
// One that counts by the clock, and one that counts by the frame.
setInterval(()=>{const t=Date.now();n.idle+=(t-last)/1000;last=t},100);
const g=document.getElementById('g').getContext('2d');const draw=t=>{n.frames++;if(t<seen)n.back++;seen=t;g.fillStyle='#123';g.fillRect(0,0,320,200);g.fillStyle='#fc4';g.fillRect(n.frames*2%320,90,20,20);requestAnimationFrame(draw)};requestAnimationFrame(draw);
setInterval(()=>n.short++,10);setInterval(()=>n.long++,200);const chain=()=>{n.chain++;setTimeout(chain,50)};chain();
window.a=document.getElementById('w').animate([{transform:'none'},{transform:'translateX(1000px)'}],{duration:100000});
try{const k=new Worker('/tempo.js');k.onmessage=e=>n.worker=e.data;k.onerror=()=>n.worker=-1}catch{n.worker=-2}
window.state=()=>JSON.stringify({...n,date:Date.now()-n.date0,perf:performance.now()-n.perf0,css:document.getAnimations().find(x=>x!==a)?.currentTime,waapi:a.currentTime,frame:document.querySelector('iframe').contentWindow.count??-1,ahead:new Date()-n.date0})})</script>""").replace("<head>", "").encode()
        elif path == "/tempo-in": body = page("<p>中</p>", "<script>window.count=0;setInterval(()=>count++,100)</script>").encode()
        elif path == "/tempo.js": body, kind = b"importScripts('/tempo-2.js');let k=0;setInterval(()=>postMessage(step(++k)),100)", "text/javascript"
        elif path == "/tempo-2.js": body, kind = b"const step=k=>location.pathname==='/tempo.js'?k:-3", "text/javascript"
        elif path == "/drift": body = page("<title>流れるページ</title><video id=v src='/v.mp4' loop playsinline autoplay muted style='width:100%;max-height:50vh;position:sticky;top:0'></video><h1>流れるページ</h1>" + TEXT * 120, "<style>body{background:#fff;color:#222;margin:0;font:18px/1.9 sans-serif}</style><script>if(location.search)setInterval(()=>scrollBy(0,2),16)</script>").encode()
        elif path == "/film": body = page("<title>山の映像</title><video id=v src='/v.mp4' loop playsinline autoplay muted style='width:100%;border-radius:10px'></video><h1>山の朝</h1>" + TEXT, "<style>body{background:#101319;color:#eee}</style>").encode()
        elif path.startswith("/bench/"): body, kind = Proxy.bench.get(path[7:], "").encode(), "text/plain; charset=utf-8"
        elif path == "/log": body, kind = json.dumps(Proxy.log).encode(), "application/json"
        elif path.endswith(".mp4"): return self.media(video())
        elif path.endswith("pic.png"): body, kind = PIC_PNG, "image/png"
        elif path.endswith(".png"): body, kind = AD_PNG, "image/png"
        elif path.startswith("/youtubei/"): body, kind = json.dumps({"videoDetails": {"videoId": "b"}, "adPlacements": [{"a": 1}], "playerAds": [1], "adSlots": [1], "streamingData": {"ok": 1}}).encode(), "application/json"
        elif path.endswith(".js"): body, kind = b"window.adRan=(window.adRan||0)+1;document.title='ad ran';", "text/javascript"
        else:
            text = PAGES.get(host + path) or (PAGES.get(host) if path == "/" else None) or PAGES.get(host.removeprefix("www.") if path == "/" else "")
            if text is None: text = page(f"<h1>{host}{path}</h1>")
            body = text.encode()
        self.send_response(code); self.send_header("content-type", kind); self.send_header("content-length", str(len(body)))
        self.send_header("access-control-allow-origin", "*"); self.send_header("cache-control", "no-store"); self.end_headers()
        if self.command != "HEAD": self.wfile.write(body)
    def media(self, body):
        m = re.match(r"bytes=(\d+)-(\d*)", self.headers.get("range") or "")
        a, b = (int(m[1]), int(m[2] or len(body) - 1)) if m else (0, len(body) - 1)
        b = min(b, len(body) - 1)
        self.send_response(206 if m else 200); self.send_header("content-type", "video/mp4"); self.send_header("accept-ranges", "bytes")
        if m: self.send_header("content-range", f"bytes {a}-{b}/{len(body)}")
        self.send_header("content-length", str(b - a + 1)); self.end_headers()
        try: self.wfile.write(body[a:b + 1])
        except (BrokenPipeError, ConnectionResetError): pass

class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

if __name__ == "__main__":
    Server(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8099), Proxy).serve_forever()
