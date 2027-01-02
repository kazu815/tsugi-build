// YouTube's page for telephones, as it is in the app: the film lies at the very top and stands still, it is
// made small by pulling it down or by the arrow on it, and goes on in a corner while one looks for the next
// one; pulled up, it fills the telephone held sideways. Everything in the page stays YouTube's; where
// something of it isn't found, that part simply stays as YouTube has it.
(() => {
    if (window !== window.top || location.hostname !== 'm.youtube.com' || globalThis.tsugiPocket) return;
    globalThis.tsugiPocket = true;
    const native = webkit.messageHandlers.tsugi, root = document.documentElement, NS = 'http://www.w3.org/2000/svg';
    const say = m => native.postMessage(m).catch(() => null);
    const real = e => e.isTrusted;
    const el = (name, cls, ...inside) => { const e = document.createElement(name); if (cls) e.className = cls; e.append(...inside); return e; };
    const icon = d => { const s = document.createElementNS(NS, 'svg'), p = document.createElementNS(NS, 'path'); s.setAttribute('viewBox', '0 0 24 24'); p.setAttribute('d', d); s.append(p); return s; };
    const DOWN = 'M5.3 8.3 12 15l6.7-6.7 1.4 1.4L12 17.8 3.9 9.7z', PLAY = 'M8 5.2v13.6L19 12z', PAUSE = 'M7 5h3.6v14H7zM13.4 5H17v14h-3.6z', AGAIN = 'M12 5V1.5L7 6l5 4.5V7a5.5 5.5 0 1 1-5.5 5.5h-2A7.5 7.5 0 1 0 12 5z', CLOSE = 'M6.4 5 12 10.6 17.6 5 19 6.4 13.4 12l5.6 5.6-1.4 1.4L12 13.4 6.4 19 5 17.6 10.6 12 5 6.4z';
    const sleep = ms => new Promise(r => setTimeout(r, ms));

    const BOX = '#player-container-id', BAR = 'ytm-pivot-bar-renderer', PANEL = '#player-control-overlay';
    const box = () => document.querySelector(BOX), film = () => box()?.querySelector('video') ?? null;
    const on = () => location.pathname === '/watch', idOf = u => { try { return new URL(u, location.href).searchParams.get('v'); } catch { return null; } };
    const whole = () => !!document.fullscreenElement || box()?.hasAttribute('data-tsugi-in');

    const sheet = new CSSStyleSheet();
    sheet.replaceSync(`
        html[data-tsugi-pocket] :is(#header-bar,.mobile-topbar-header-background){display:none!important}
        html[data-tsugi-pocket] ${BOX}:not([data-tsugi-in]){top:0!important}
        html[data-tsugi-pocket] ytm-app{margin-top:var(--tsugi-up,0px)!important}
        @media (max-width:549px) and (orientation:portrait){html[data-tsugi-pocket] ytm-engagement-panel:not(.topbar-hidden){top:56.25vw!important}}
        html[data-tsugi-pocket]{scroll-padding-top:56.25vw!important}
        html[data-tsugi-sole] ${BAR}{box-sizing:content-box!important;padding-bottom:max(var(--tsugi-sole),env(safe-area-inset-bottom))!important}
        [data-tsugi-folded]{position:fixed!important;display:block!important;visibility:visible!important;opacity:1!important;left:0!important;top:0!important;right:auto!important;bottom:auto!important;margin:0!important;width:var(--tsugi-w)!important;height:var(--tsugi-h)!important;min-height:0!important;max-width:none!important;overflow:hidden!important;transform-origin:0 0!important;z-index:2000!important;background:#000!important;box-shadow:0 10px 50px #000b!important}
        [data-tsugi-fold-way]{display:block!important;visibility:visible!important;opacity:1!important}
        [data-tsugi-folded] #player-control-container,[data-tsugi-folded] #player-endscreen-container{display:none!important}
        [data-tsugi-tags]{position:fixed!important;margin:0!important;padding:0!important;height:48px!important;min-width:0!important;max-width:none!important;background:none!important;border:0!important;box-shadow:none!important;z-index:5!important;display:flex!important;align-items:center!important;box-sizing:border-box!important;overflow-x:auto!important;overflow-y:hidden!important;overscroll-behavior-x:contain!important;scrollbar-width:none!important;transform:none!important;transition:top .2s!important;-webkit-mask-image:linear-gradient(90deg,#000 calc(100% - 22px),#0000)!important;mask-image:linear-gradient(90deg,#000 calc(100% - 22px),#0000)!important}
        [data-tsugi-tags]::-webkit-scrollbar{display:none!important}
        [data-tsugi-tags][data-tsugi-off]{visibility:hidden!important;pointer-events:none!important}
        [data-tsugi-tags] .chip-bar-contents{margin:0!important;padding:0 22px 0 0!important;white-space:nowrap!important;width:max-content!important;max-width:none!important;overflow:visible!important;flex:none!important}
        [data-tsugi-tags] .chip-bar-contents>:first-child{margin-left:0!important}
        [data-tsugi-tagrow]{height:0!important;min-height:0!important;padding:0!important;margin:0!important;border:0!important;overflow:visible!important;background:none!important;box-shadow:none!important;z-index:5!important}
        ytm-shorts-lockup-view-model{position:relative!important;display:block!important}
        [data-tsugi-paned] :is(#header-bar,.ytTopBarViewModelHost) :is(ytm-home-logo,[class*="omeLogo"]){opacity:0!important;pointer-events:none!important}
        html:not([data-tsugi-pocket]) ${BAR}{transform:none!important}
        @media (prefers-reduced-motion:no-preference){
        @keyframes tsugi-rise{from{transform:translateY(60%)}}
        @media (max-width:549px) and (orientation:portrait){ytm-engagement-panel{animation:tsugi-rise .26s cubic-bezier(.2,.8,.25,1)}}
        .pivot-bar-item-tab>*{transition:transform .22s cubic-bezier(.3,1.6,.5,1)}.pivot-bar-item-tab:active>*{transform:scale(.88);transition-duration:.07s}
        :is(ytm-video-with-context-renderer,ytm-compact-video-renderer,ytm-rich-item-renderer,ytm-shorts-lockup-view-model,ytm-media-item){transition:opacity .2s}:is(ytm-video-with-context-renderer,ytm-compact-video-renderer,ytm-rich-item-renderer,ytm-shorts-lockup-view-model,ytm-media-item):active{opacity:.7;transition:opacity .06s .05s}}
        ytm-shorts-lockup-view-model [data-tsugi-told]{position:absolute!important;left:0!important;right:0!important;bottom:0!important;padding:38px 30px 9px 10px!important;margin:0!important;box-sizing:border-box!important;background:linear-gradient(#0000,#000c)!important;border-radius:0 0 12px 12px!important;pointer-events:none!important}
        ytm-shorts-lockup-view-model [data-tsugi-told] *{color:#fff!important}
        ytm-shorts-lockup-view-model [data-tsugi-told] :is(a,button){pointer-events:auto!important}`);
    const dress = () => { if (!document.adoptedStyleSheets.includes(sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet]; };

    // ---- The film's page ----
    // YouTube keeps the height of its bar free above everything on the page. Without the bar that much
    // is taken away again, whatever it is.
    let up = null;
    const settle = () => {
        dress();
        const is = on() && !fold && !!document.querySelector('ytm-watch');
        if (root.hasAttribute('data-tsugi-pocket') !== is) { root.toggleAttribute('data-tsugi-pocket', is); up = null; root.style.removeProperty('--tsugi-up'); }
        if (!is) return;
        const place = document.querySelector('ytm-watch')?.firstElementChild, r = place?.getBoundingClientRect();
        if (up === null && r?.height > 60) { const t = Math.round(r.top + scrollY); up = t > 0 && t < 90 ? t : 0; if (up) root.style.setProperty('--tsugi-up', `${-up}px`); }
    };

    // The arrow that puts the film away stands on the film with YouTube's own buttons, and goes with them.
    let arrow = null;
    const key = () => {
        const b = box(), o = b?.querySelector(PANEL);
        if (!on() || fold || !b) { if (arrow) { arrow.host.remove(); arrow = null; } return; }
        if (!arrow) {
            const host = el('div', 'tsugi-away'), tree = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet(), k = el('button', '', icon(DOWN));
            look.replaceSync(':host{all:initial;position:absolute;left:2px;top:2px;width:48px;height:48px;z-index:60;transition:opacity .2s;-webkit-tap-highlight-color:#0000}:host([off]){opacity:0;pointer-events:none}button{all:unset;display:grid;place-items:center;width:48px;height:48px;cursor:pointer}button:active{opacity:.6}svg{width:28px;height:28px;fill:#fff;filter:drop-shadow(0 0 3px #0009)}');
            tree.adoptedStyleSheets = [look];
            k.setAttribute('aria-label', '小さくして戻る');
            k.addEventListener('click', e => { if (!real(e)) return; e.preventDefault(); e.stopPropagation(); say({ t: 'stage', go: 'small' }); });
            tree.append(k);
            arrow = { host, seen: null, watch: new MutationObserver(() => lights()) };
        }
        if (arrow.host.parentNode !== b) b.append(arrow.host);
        if (arrow.seen !== o) { arrow.watch.disconnect(); arrow.seen = o; if (o) arrow.watch.observe(o, { attributes: true, attributeFilter: ['class'] }); }
        lights();
    };
    const lights = () => arrow?.host.toggleAttribute('off', whole() || !arrow.seen?.classList.contains('fadein'));

    // ---- Small, in the corner ----
    // YouTube's page goes back to where the film was chosen, and its player stays as it is: only its
    // place is another, and YouTube's wish to end the film waits (the app sees to that).
    let fold = null, corner = [true, true];
    // With Tsugi's bars away the page goes on under the home line. YouTube's row and the small film keep off it.
    let sole = 0;
    const foot = () => { const r = document.querySelector(BAR)?.getBoundingClientRect(); return Math.max(sole, r && r.height > 20 && r.top < innerHeight - 10 ? innerHeight - r.top : 0); };
    const roof = () => { const r = document.querySelector('#header-bar')?.getBoundingClientRect(); return r && r.height > 20 && r.bottom > 0 && r.top > -5 ? r.bottom : 0; };
    const shift = (x, y, ms) => { const b = fold.b; fold.x = x; fold.y = y; b.style.transition = ms ? `transform ${ms}ms cubic-bezier(.2,.8,.25,1)` : 'none'; b.style.transform = `translate3d(${x}px,${y}px,0) scale(${fold.k})`; };
    const keep = ms => { if (!fold || fold.grab) return; const w = fold.w * fold.k, h = fold.h * fold.k; shift(corner[0] ? innerWidth - w - 10 : 10, corner[1] ? innerHeight - foot() - h - 10 : roof() + 10, ms); };
    globalThis.tsugiSole = n => {
        n = Math.max(0, Math.min(60, Number(n) || 0));
        if (n === sole) return;
        sole = n;
        document.documentElement.style.setProperty('--tsugi-sole', n + 'px');
        document.documentElement.toggleAttribute('data-tsugi-sole', n > 0);
        keep(220);
    };
    native.postMessage({ t: 'sole' }).then(globalThis.tsugiSole).catch(() => {});
    const beat = () => {
        const { play, bar, v } = fold.keys, d = v.duration;
        play.firstChild.firstChild.setAttribute('d', v.ended ? AGAIN : v.paused ? PLAY : PAUSE);
        play.setAttribute('aria-label', v.paused ? '再生' : '一時停止');
        bar.style.transform = `scaleX(${d > 0 && d < 1e8 ? Math.min(1, v.currentTime / d) : 1})`;
    };
    const NAMES = ['play', 'pause', 'timeupdate', 'ended', 'loadedmetadata'];
    const show = (b, v, f) => {
        const host = el('div', 'tsugi-knobs'), tree = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
        // All of it is drawn as much larger as the film is smaller.
        look.replaceSync(`:host{all:initial;position:absolute;left:0;top:0;width:${f.w * f.k}px;height:${f.h * f.k}px;transform:scale(${1 / f.k});transform-origin:0 0;z-index:90;cursor:pointer;-webkit-user-select:none;-webkit-tap-highlight-color:#0000}i{position:absolute;inset:0;background:linear-gradient(#0007,#0000 50%)}button{all:unset;position:absolute;top:0;width:44px;height:44px;display:grid;place-items:center;cursor:pointer}button:active{opacity:.6}.p{left:0}.x{right:0}svg{width:24px;height:24px;fill:#fff;filter:drop-shadow(0 0 3px #000c)}b{position:absolute;left:0;right:0;bottom:0;height:3px;background:#f03;transform-origin:0 0}`);
        tree.adoptedStyleSheets = [look];
        const play = el('button', 'p', icon(PAUSE)), x = el('button', 'x', icon(CLOSE)), bar = el('b');
        x.setAttribute('aria-label', '閉じる');
        tree.append(el('i'), play, x, bar);
        b.append(host);
        f.keys = { host, play, x, bar, v };
        for (const n of NAMES) v.addEventListener(n, beat);
    };
    // Every step of the way between the player's box and the film is to be seen, whatever YouTube says.
    const mark = (b, v) => { for (let e = v; e && e !== b; e = e.parentElement) if (!e.hasAttribute('data-tsugi-fold-way')) e.setAttribute('data-tsugi-fold-way', ''); if (!b.hasAttribute('data-tsugi-folded')) b.setAttribute('data-tsugi-folded', ''); };
    const undo = stop => {
        const f = fold;
        if (!f) return;
        fold = null;
        clearInterval(f.watch);
        say({ t: 'fold', on: false, stop: !!stop });
        if (stop) f.v.pause();
        for (const n of NAMES) f.v.removeEventListener(n, beat);
        f.keys.host.remove();
        f.b.removeAttribute('data-tsugi-folded');
        for (const e of document.querySelectorAll('[data-tsugi-fold-way]')) e.removeAttribute('data-tsugi-fold-way');
        for (const s of ['transform', 'transition', '--tsugi-w', '--tsugi-h']) f.b.style.removeProperty(s);
        settle(); key(); areas();
    };
    // How many films were opened one from the other since the list, all without the page being loaded anew.
    let steps = 0, last = location.href, long = history.length;
    const known = new Map();
    const count = gone => {
        if (location.href === last) return;
        const was = steps, more = history.length !== long;
        [last, long] = [location.href, history.length];
        steps = !/^\/(watch|shorts)/.test(location.pathname) ? 0 : gone ? known.get(last) ?? -1e9 : was === 0 || more ? was + 1 : was;
        known.set(last, steps);
    };
    const small = async () => {
        const b = box(), v = film(), r = b?.getBoundingClientRect();
        globalThis.tsugiWhy = [!!fold, on(), whole(), Math.round(r?.width ?? 0), v?.readyState ?? -1, steps].join();
        if (fold || !on() || whole() || !v || !(r?.width > 200 && r.height > 90) || v.readyState < 1) return null;
        const go = !v.paused, from = location.href, w = Math.round(Math.min(innerWidth * .52, 260));
        const may = await say({ t: 'fold', on: true });
        globalThis.tsugiWhy += ' ' + String(may);
        if (may !== true) return null;
        fold = { b, v, w: r.width, h: r.height, k: w / r.width, x: 0, y: 0, id: idOf(from), from, go, steps, list: null, astray: false, since: performance.now(), grab: null };
        corner = [true, true];
        b.style.setProperty('--tsugi-w', `${r.width}px`); b.style.setProperty('--tsugi-h', `${r.height}px`);
        show(b, v, fold); mark(b, v); settle(); key(); keep(0);
        const home = () => (document.querySelector('ytm-home-logo button,ytm-home-logo a') ?? document.querySelector(`${BAR} .pivot-w2w`))?.click();
        if (steps > 0) history.go(-steps); else home();
        const mine = fold;
        mine.watch = setInterval(() => {
            if (fold !== mine) return;
            // A film chosen from the list: that one is to be seen, large. Shorts have a player of their own.
            if (location.href !== mine.from && mine.left && (on() || location.pathname.startsWith('/shorts'))) return undo(!on());
            if (location.href !== mine.from && !mine.left) { mine.left = true; mine.list = location.href; } else if (mine.left && location.href !== mine.list) mine.astray = true;
            const now = film();
            if (!now || !mine.b.isConnected || now !== mine.v) return undo();
            mark(mine.b, now);
            // YouTube has ended it after all, or never left: then there is nothing to show small.
            const young = performance.now() - mine.since < 2500;
            if (young && mine.go && now.paused && !now.ended && now.readyState > 1 && !mine.mine) now.play().catch(() => {});
            if (!young && (now.readyState < 1 || !now.currentSrc && !now.srcObject || !mine.left)) return undo();
            keep(mine.moving ? 0 : 200);
        }, 120);
        for (let i = 0; i < 60; i++) {
            await sleep(40);
            if (fold !== mine) { globalThis.tsugiWhy += ' undone ' + i; return null; }
            if (mine.left && i > 4) break;
            // The way back led nowhere: then to the first page.
            if (!mine.left && i === 20 && mine.steps > 0) { globalThis.tsugiWhy += ' no way back ' + history.length; mine.steps = 0; home(); }
        }
        globalThis.tsugiWhy += ' ' + (mine.left ? 'left' : 'stays') + ' ' + location.pathname;
        if (!mine.left) { undo(); return null; }
        await sleep(160); keep(0); areas();
        const q = mine.b.getBoundingClientRect();
        return [q.left / innerWidth, q.top / innerHeight, q.width / innerWidth, q.height / innerHeight];
    };
    // And back to its own page. It may have to be opened anew there, and then it goes on where it was.
    let back = null;
    const grow = async () => {
        const f = fold;
        if (!f) return null;
        back = { id: f.id, at: f.v.currentTime, go: !f.v.paused, until: performance.now() + 9000 };
        undo();
        if (f.steps > 0 && !f.astray && location.href === f.list) history.go(f.steps); else location.assign(`/watch?v=${encodeURIComponent(f.id)}&t=${Math.floor(back.at)}s`);
        for (let i = 0; i < 60; i++) {
            await sleep(40);
            settle(); key();
            const r = on() && box()?.getBoundingClientRect();
            if (r && r.width > innerWidth * .9 && r.height > 90) { areas(); return [r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight]; }
        }
        return null;
    };
    const resume = () => {
        if (!back) return;
        const v = film();
        if (performance.now() > back.until || on() && idOf(location.href) !== back.id) { back = null; return; }
        if (!on() || !v || v.readyState < 1 || box().querySelector('.ad-showing')) return;
        if (v.currentTime < back.at - 3 && back.at < v.duration - 5) v.currentTime = back.at;
        if (back.go && v.paused) v.play().catch(() => {});
        back = null;
    };

    // ---- Fingers on the small film ----
    const spot = (x, y) => { const r = fold.b.getBoundingClientRect(); return y - r.top < 46 ? x - r.left < 48 ? 'play' : r.right - x < 48 ? 'close' : 'open' : 'open'; };
    const work = what => {
        const f = fold, v = f.v;
        f.mine = true;
        if (what === 'play') { if (v.paused) v.play().catch(() => {}); else v.pause(); }
        else if (what === 'close') undo(true);
        else say({ t: 'stage', go: 'grow' });
    };
    let dropped = -1e9;
    const hand = e => {
        if (!fold && performance.now() - dropped < 500 && /click|mouse|pointer/.test(e.type) && e.composedPath().includes(box())) { e.stopImmediatePropagation(); if (e.cancelable) e.preventDefault(); return; }
        if (!fold || !real(e)) return;
        const f = fold, inside = e.composedPath().includes(f.b);
        if (e.type === 'touchstart') { const p = e.touches[0]; f.grab = inside && e.touches.length === 1 ? { x: p.clientX, y: p.clientY, from: [f.x, f.y], moved: false, v: [0, 0], last: [p.clientX, p.clientY, performance.now()] } : null; if (inside) e.stopImmediatePropagation(); return; }
        if (!f.grab) { if (inside && /click|mouse|pointer/.test(e.type)) { e.stopImmediatePropagation(); if (e.cancelable) e.preventDefault(); } return; }
        const g = f.grab;
        e.stopImmediatePropagation();
        if (e.type === 'touchmove') {
            if (e.cancelable) e.preventDefault();
            const p = e.touches[0], dx = p.clientX - g.x, dy = p.clientY - g.y, now = performance.now(), dt = Math.max(1, now - g.last[2]);
            if (!g.moved && Math.hypot(dx, dy) < 9) return;
            g.moved = true;
            g.v = [0, 1].map(i => .6 * g.v[i] + .4 * ([p.clientX, p.clientY][i] - g.last[i]) / dt); g.last = [p.clientX, p.clientY, now];
            shift(g.from[0] + dx, g.from[1] + dy, 0);
        } else if (e.type === 'touchend' || e.type === 'touchcancel') {
            f.grab = null; dropped = performance.now();
            if (e.cancelable) e.preventDefault();
            if (!g.moved) { if (e.type === 'touchend') work(spot(g.x, g.y)); return; }
            const r = f.b.getBoundingClientRect(), x = r.left + r.width / 2 + g.v[0] * 160, y = r.top + r.height / 2 + g.v[1] * 160;
            // Thrown out below: it is put away, as in the app.
            if (g.v[1] > .9 && corner[1] && r.bottom > innerHeight - foot()) { undo(true); return; }
            // And out at the side it was at.
            if (Math.abs(g.v[0]) > 1.1 && (g.v[0] > 0 ? r.right > innerWidth + 24 : r.left < -24)) { undo(true); return; }
            corner = [x > innerWidth / 2, y > innerHeight / 2];
            keep(280); setTimeout(areas, 320);
        }
    };
    for (const n of ['touchstart', 'touchmove', 'touchend', 'touchcancel', 'pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mouseup', 'click']) addEventListener(n, hand, { capture: true, passive: false });

    // ---- Fingers on the film on its page ----
    // Down is the app's: it takes the film along. Up, or YouTube's own button for it, and the film fills
    // the telephone held sideways. YouTube has a way of its own for a finger going up; only one may answer.
    let pull = null, leant = null;
    const lean = p => {
        const t = p ? box() : leant;
        if (!t || !p && !leant) return;
        leant = p ? t : null;
        t.style.setProperty('transition', p ? 'none' : 'transform .22s cubic-bezier(.2,.8,.25,1)', 'important');
        if (p) t.style.setProperty('transform', `scale(${(1 + p * .07).toFixed(4)})`, 'important'); else { t.style.removeProperty('transform'); setTimeout(() => { if (!leant) t.style.removeProperty('transition'); }, 240); }
    };
    const wide = () => { const v = film(); return !!v && v.videoWidth > v.videoHeight * 1.05; };
    addEventListener('touchstart', e => {
        const b = box(), p = e.touches[0];
        pull = null;
        if (!real(e) || fold || !on() || e.touches.length !== 1 || !b || !e.composedPath().includes(b) || e.composedPath().some(x => x instanceof Element && x.matches('input,[role="slider"],[class*="rogress-bar"],[class*="rogressBar"],[class*="crubber"]'))) return;
        pull = { x: p.clientX, y: p.clientY, at: performance.now(), way: null };
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => {
        const p = e.touches[0];
        if (!pull || !p) return;
        const dx = p.clientX - pull.x, dy = p.clientY - pull.y;
        pull.way ??= Math.hypot(dx, dy) < 9 ? null : Math.abs(dy) > Math.abs(dx) * 1.2 ? 'upright' : 'other';
        pull.dy = dy;
        if (pull.way !== 'upright' || whole()) return;
        e.stopImmediatePropagation();
        // What the page refuses, the app doesn't get either: so a finger going down is only kept from YouTube.
        if (dy > 0) return;
        if (e.cancelable) e.preventDefault();
        // It grows a little with the finger, as a sign of where that leads.
        if (wide()) lean(Math.min(1, Math.max(0, -dy / 160)));
    }, { capture: true, passive: false });
    addEventListener('touchcancel', () => { pull = null; lean(0); }, { capture: true, passive: true });
    addEventListener('touchend', () => { const p = pull; pull = null; lean(0); if (p?.way === 'upright' && p.dy < -46 && !whole() && wide()) say({ t: 'turn' }); }, { capture: true, passive: true });
    let through = false;
    addEventListener('click', e => {
        if (through || fold || !on() || whole() || !wide() || !(real(e) || e.made) || !e.composedPath().includes(box())) return;
        const k = e.composedPath().find(x => x instanceof Element && x.matches('button,[role="button"],c3-icon'));
        if (!k || !/full-?screen|全画面/i.test(`${k.getAttribute('aria-label') ?? ''} ${typeof k.className === 'string' ? k.className : ''}`)) return;
        e.preventDefault(); e.stopImmediatePropagation();
        // Beside another page, or where the telephone can't be turned: YouTube's own way.
        say({ t: 'turn' }).then(yes => { if (yes === true) return; through = true; try { k.click(); } finally { through = false; } });
    }, true);

    // ---- What the app has to know ----
    let told = '';
    const part = r => [r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight].map(n => Math.round(n * 1e5) / 1e5);
    // A Short, which is pushed off to the right from wherever a finger is, unless its comments are open.
    const reel = () => location.pathname.startsWith('/shorts/') && !document.body?.hasAttribute('engagement-panel-open') && !document.querySelector('bottom-sheet-container:not([hidden])>*,dialog[open]');
    const areas = () => {
        const b = box(), v = film(), r = b?.getBoundingClientRect(), good = r && r.width > 60 && r.height > 40, out = [], reels = !fold && reel();
        let f = null, s = null;
        if (reels) out.push([0, 0, 0, 1, 1]);
        else if (fold && good) { out.push([1, ...part(r)]); s = part(r); }
        else if (good && on()) { out.push([0, ...part(r)]); if (v && v.readyState > 0 && !whole()) f = [...part(r), Math.round((v.videoWidth && v.videoHeight ? v.videoWidth / v.videoHeight : r.width / r.height) * 1000) / 1000]; }
        const m = JSON.stringify([out, f, s, reels]);
        if (m !== told) { told = m; say({ t: 'hands', at: out, film: f, reels, small: s }); }
    };
    addEventListener('pointerdown', e => { if (real(e) && !on() && e.composedPath().some(x => x instanceof HTMLAnchorElement && /\/(watch\?|shorts\/)/.test(x.href))) say({ t: 'list' }); }, { capture: true, passive: true });
    globalThis.tsugiFilm = { small, grow, async real() { return false; }, full() {}, quiet() { for (const v of document.querySelectorAll('video')) v.pause(); } };
    // Whoever holds the line at the lower edge moves the film in time, not the page.
    let held = false;
    addEventListener('touchstart', e => { if (real(e) && e.composedPath().some(x => x instanceof Element && x.matches('input[type="range"],[role="slider"],[class*="rogress-bar"],[class*="rogressBar"],[class*="crubber"]'))) { held = true; say({ t: 'press', on: true }); } }, { capture: true, passive: true });
    for (const n of ['touchend', 'touchcancel']) addEventListener(n, () => { if (held) { held = false; say({ t: 'press', on: false }); } }, { capture: true, passive: true });

    // ---- Comments and the description ----
    // They lie on a plate of their own below the film. Pulled down by its head, or by its list where that
    // is at its beginning, it goes along with the finger and is put away by YouTube's own key for it.
    const shutter = p => { const all = [...p.querySelectorAll('[class*="section-list-header"] button')].filter(b => b.offsetWidth); return all.find(b => /閉じる|close/i.test(b.getAttribute('aria-label') ?? '')) ?? null; };
    const plate = p => {
        if (p.tsugiPlate) return;
        p.tsugiPlate = true;
        let g = null;
        const drop = () => { for (const n of ['transform', 'transition', 'animation']) p.style.removeProperty(n); };
        p.addEventListener('touchstart', e => {
            const t = e.touches[0], path = e.composedPath();
            g = null;
            if (!real(e) || e.touches.length !== 1 || innerWidth > 549 || p.querySelector('.draggable') || p.matches('.draggable,.draggable *') || !shutter(p)) return;
            const head = path.some(x => x instanceof Element && p.contains(x) && /section-list-header/.test(typeof x.className === 'string' ? x.className : ''));
            if (!head && path.slice(0, path.indexOf(p) + 1).some(x => x instanceof Element && (x.scrollTop > 1 || x.matches('input,textarea,[contenteditable="true"]')))) return;
            g = { x: t.clientX, y: t.clientY, on: false, dy: 0, v: 0, at: performance.now() };
        }, { passive: true });
        p.addEventListener('touchmove', e => {
            const t = e.touches[0]; if (!g || !t) return;
            const dx = t.clientX - g.x, dy = t.clientY - g.y, now = performance.now();
            if (!g.on) {
                if (Math.hypot(dx, dy) < 7) return;
                if (dy < Math.abs(dx) * 1.2) { g = null; return; }
                g.on = true; g.y = t.clientY; g.last = t.clientY; g.at = now;
                p.style.setProperty('animation', 'none', 'important'); p.style.setProperty('transition', 'none', 'important');
            }
            if (e.cancelable) e.preventDefault();
            const old = now - g.at > 70 ? 0 : .6; g.v = old * g.v + (1 - old) * (t.clientY - g.last) / Math.max(1, now - g.at); g.last = t.clientY; g.at = now;
            g.dy = Math.max(0, t.clientY - g.y);
            p.style.setProperty('transform', `translateY(${g.dy}px)`, 'important');
        }, { passive: false });
        for (const n of ['touchend', 'touchcancel']) p.addEventListener(n, e => {
            const s = g; g = null;
            if (!s?.on) return;
            if (e.cancelable) e.preventDefault();
            if (performance.now() - s.at > 90) s.v = 0;
            const high = p.offsetHeight, out = n === 'touchend' && (s.v > .5 || s.dy > high * .32 && s.v > -.2), ms = out ? Math.max(110, Math.min(220, (high - s.dy) / Math.max(1.6, s.v))) : 220;
            p.style.setProperty('transition', `transform ${ms}ms cubic-bezier(.2,.8,.25,1)`, 'important');
            p.style.setProperty('transform', out ? 'translateY(100%)' : 'none', 'important');
            setTimeout(() => { if (out) shutter(p)?.click(); setTimeout(drop, out ? 380 : 20); }, ms + 10);
        }, { passive: false });
    };
    // From one of the pages in the lower row to another: the new one comes up softly.
    let stood = '';
    const PLACES = /^\/($|feed\/(subscriptions|library|you|explore|trending)$|shorts$)/;
    const arrive = () => {
        const now = location.pathname, was = stood; stood = now;
        if (now === was || !PLACES.test(now) || !PLACES.test(was) || fold || matchMedia('(prefers-reduced-motion:reduce)').matches) return;
        document.querySelector('.page-container')?.animate([{ opacity: .25 }, { opacity: 1 }], { duration: 170, easing: 'ease-out' });
    };

    // ---- From the tap to the film ----
    // YouTube's page shows nothing of a tap until the film's page has come over the net, and begins
    // anew with every tap in between; so several taps only made it later. The film's page comes up at
    // once, with what the list knows of it, and lies over the list until YouTube has its own.
    let cover = null;
    const uncover = () => { const c = cover; if (!c) return; cover = null; clearInterval(c.watch); for (const e of [c.rest, c.v]) e.classList.add('away'); setTimeout(() => c.host.remove(), 150); };
    // The app sees nothing but one colour where the page should be.
    globalThis.tsugiMend = () => {
        const at = [[0.3, 0.2], [0.5, 0.6], [0.3, 0.85]].map(([x, y]) => { const e = document.elementFromPoint(innerWidth * x, innerHeight * y); return e ? e.localName + (e.id ? '#' + e.id.slice(0, 20) : '') : '-'; }).join('/');
        const how = `${location.pathname.split('/')[1].slice(0, 12)}、巻${Math.round(scrollY)}、印${[...root.attributes].map(a => a.name).filter(n => n.startsWith('data-tsugi-')).map(n => n.slice(11)).join('+')}、点${at}、覆${cover ? 1 : 0}畳${fold ? 1 : 0}`;
        uncover();
        dispatchEvent(new Event('resize'));
        setTimeout(all);
        return how.slice(0, 400);
    };
    globalThis.tsugiOpened = (a, id) => {
        if (!/^[\w-]{6,20}$/.test(id) || !document.body) return;
        uncover();
        const card = a.closest('ytm-video-with-context-renderer,ytm-compact-video-renderer,ytm-rich-item-renderer,yt-lockup-view-model,ytm-playlist-video-renderer,ytm-media-item') ?? a;
        const title = (card.querySelector('.media-item-headline,h3,h4,[class*="etadataViewModelTitle"]')?.textContent || a.getAttribute('aria-label') || '').replace(/\s+/g, ' ').trim().slice(0, 200);
        const light = (getComputedStyle(document.documentElement).backgroundColor + getComputedStyle(document.body).backgroundColor).match(/[\d.]+/g)?.map(Number) ?? [], dark = root.hasAttribute('dark') ? root.getAttribute('dark') !== 'false' : light.length > 2 && light[0] + light[1] + light[2] < 380;
        const host = el('div', 'tsugi-cover'), tree = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet(), again = on() && !fold;
        look.replaceSync(`:host{all:initial;position:fixed;inset:0;z-index:2050;overflow:hidden;touch-action:none}
            .p{position:absolute;inset:0;transform:translateY(100%)}.r{position:absolute;left:0;right:0;top:calc(100vw*9/16);bottom:0;overflow:hidden;background:${dark ? '#0f0f0f' : '#fff'};color:${dark ? '#f1f1f1' : '#0f0f0f'}}.p.now{transform:none;animation:n .1s linear}@keyframes n{from{opacity:0}}.p.up{animation:u .24s cubic-bezier(.2,.8,.25,1) forwards}@keyframes u{to{transform:none}}
            .away{opacity:0;transition:opacity .14s}
            .v{position:absolute;left:0;right:0;top:0;aspect-ratio:16/9;background:#000}h1{margin:12px 16px 8px;font:600 18px/24px -apple-system,system-ui,sans-serif;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
            i{display:block;background:${dark ? '#272727' : '#ececec'};border-radius:8px;margin:0 16px 12px}
            .s{display:flex;gap:8px;margin:0 16px 14px}.s i{margin:0;height:34px;border-radius:17px;flex:0 0 76px}.s i:first-child{flex-basis:120px}.f{display:flex;gap:12px;align-items:center;margin:0 16px 14px}.f i{margin:0}.f i:first-child{width:36px;height:36px;border-radius:50%}.f i+i{width:140px;height:12px}.f i:last-child{width:96px;height:36px;border-radius:18px;margin-left:auto}.c{width:auto;aspect-ratio:16/9;margin:0 0 12px;border-radius:0}`);
        tree.adoptedStyleSheets = [look];
        // As in the app: the film's place black at once, the new title, all else in outline; no picture of it.
        const v = el('div', 'v'), rest = el('div', 'r'), page = el('div', `p ${again || matchMedia('(prefers-reduced-motion:reduce)').matches ? 'now' : 'up'}`, rest, v);
        const box = (w, h, cls = '') => { const i = el('i', cls); if (w) i.style.width = `${w}px`; if (h) i.style.height = `${h}px`; return i; };
        if (title) rest.append(el('h1', '', title)); else rest.append(box(220, 18));
        rest.append(box(170, 12), el('div', 'f', el('i'), el('i'), el('i')), el('div', 's', el('i'), el('i'), el('i'), el('i')), box(0, 84), box(0, 0, 'c'), el('div', 'f', el('i'), el('i')), box(0, 0, 'c'));
        tree.append(page);
        // The way back stays open, and a tap on it isn't one on the list below.
        for (const n of ['click', 'touchstart', 'touchmove', 'touchend', 'pointerdown', 'pointerup', 'mousedown', 'mouseup']) host.addEventListener(n, e => { e.stopPropagation(); if (e.cancelable && n !== 'touchstart') e.preventDefault(); }, { passive: false });
        root.append(host);
        const old = again ? film() : null, was = !!old && !old.paused, from = location.href, since = performance.now();
        if (was) old.pause();
        const heading = () => document.querySelector('ytm-slim-video-metadata-section-renderer,ytm-slim-video-information-renderer,.slim-video-information-title')?.textContent.replace(/\s+/g, ' ').trim() ?? '', before = again ? heading() : '';
        let there = 0, shown = 0;
        const c = cover = { host, page, v, rest, watch: setInterval(() => {
            if (cover !== c) return clearInterval(c.watch);
            const now = performance.now(), moved = location.href !== from, v = film();
            const h = moved && idOf(location.href) === id && document.querySelector('ytm-watch') ? heading() : '';
            const plays = moved && v && !v.paused && v.readyState > 2 && (!again || v.currentTime < 30 || now - since > 1500);
            if (h && (title ? h.includes(title.slice(0, 40)) : h !== before) || h && now - since > 3000) there ||= now;
            if (!h && plays && now - since > 900) there ||= now;
            // First the film, as soon as it moves; then, once, all the rest.
            if (!shown && now - since > 220 && (plays || there && now - there > 1500)) { shown = now; c.v.classList.add('away'); native.postMessage({ t: 'opened', what: 'film', ms: Math.round(now - since) }).catch(() => {}); }
            if (there && !c.told && now - there > 60) { c.told = true; c.rest.classList.add('away'); native.postMessage({ t: 'opened', what: 'page', ms: Math.round(now - since) }).catch(() => {}); }
            if (shown && c.told || now - since > 9000) uncover();
            else if (moved && !on()) uncover();
            else if (!moved && now - since > 8000) { if (was) old.play().catch(() => {}); uncover(); }
        }, 60) };
    };

    // ---- The subjects above the first page ----
    // They stand in YouTube's bar, between its name and the search, as on an iPad; their own row goes. Where
    // that can't be seen to have worked, the row is given back.
    let tags = null, failed = 0;
    const loose = () => { if (!tags) return; const { strip, row, next } = tags; tags = null; for (const a of ['data-tsugi-tags', 'data-tsugi-off']) strip.removeAttribute(a); for (const n of ['left', 'top', 'width']) strip.style.removeProperty(n); row.removeAttribute('data-tsugi-tagrow'); next?.style.removeProperty('margin-top'); };
    // Beside another page there is no room for YouTube's name: the subjects begin there.
    let paned = false;
    globalThis.tsugiPaned = on => { if (paned === on) return; paned = on; document.documentElement.toggleAttribute('data-tsugi-paned', on); subjects(); };
    const subjects = () => {
        const head = document.querySelector('#header-bar,.ytTopBarViewModelHost'), logo = head?.querySelector('ytm-home-logo,[class*="omeLogo"],[id*="logo"]'), find = head && [...head.querySelectorAll('button')].filter(b => b.offsetWidth && !logo?.contains(b))[0];
        const list = location.pathname === '/' ? [...document.querySelectorAll('.page-container .chip-bar-contents,ytm-browse .chip-bar-contents')].find(e => e.children.length > 1 && (tags?.strip.contains(e) || e.getBoundingClientRect().height)) : null;
        if (tags && (!list || !tags.strip.isConnected || !tags.strip.contains(list))) loose();
        if (!list || failed > 2 || !head || !logo?.offsetWidth) { if (tags) tags.strip.toggleAttribute('data-tsugi-off', !logo?.offsetWidth); return; }
        const h = head.getBoundingClientRect(), a = logo.getBoundingClientRect(), b = find?.getBoundingClientRect(), from = paned ? h.left + 12 : a.right + 2, to = (b ? b.left : h.right) - 2;
        if (to - from < 90 || h.height < 30 || h.height > 70) return loose();
        const fresh = !tags;
        if (fresh) {
            // What scrolls sideways, and the whole row that holds nothing else.
            let strip = list.parentElement, row = strip;
            while (row.parentElement && row.parentElement.getBoundingClientRect().height <= 76 && !row.parentElement.matches('ytm-browse,.page-container,body')) row = row.parentElement;
            if (row === strip) { strip = list; if (strip === row) return; }
            tags = { strip, row, next: null };
            dress(); row.setAttribute('data-tsugi-tagrow', ''); strip.setAttribute('data-tsugi-tags', '');
        }
        const { strip } = tags, put = (n, v) => { v = `${Math.round(v)}px`; if (strip.style.getPropertyValue(n) !== v) strip.style.setProperty(n, v, 'important'); };
        strip.removeAttribute('data-tsugi-off');
        put('left', from); put('width', to - from); put('top', h.top + (h.height - 48) / 2);
        if (!fresh) return;
        // A parent may have a frame of its own for what is fixed; or lie under the bar.
        const r = strip.getBoundingClientRect();
        if (Math.abs(r.left - from) > 1 || Math.abs(r.top - h.top - (h.height - 48) / 2) > 1 && scrollY < 2) { failed++; return loose(); }
        const seen = document.elementFromPoint(from + 30, h.top + h.height / 2);
        if (seen && !strip.contains(seen) && head.contains(seen)) { failed++; return loose(); }
        // Whatever YouTube still keeps free for the row.
        const next = tags.row.nextElementSibling, gap = next ? next.getBoundingClientRect().top + scrollY - h.height : 0;
        if (next && gap > 16 && gap < 80) { next.style.setProperty('margin-top', `${-Math.round(gap)}px`, 'important'); tags.next = next; }
    };
    // YouTube's bar goes up while one scrolls down; they go with it.
    addEventListener('scroll', () => { if (!tags) return; const head = document.querySelector('#header-bar,.ytTopBarViewModelHost'); if (!head) return; const gone = head.classList.contains('out') || head.getBoundingClientRect().top < -4; tags.strip.style.setProperty('top', gone ? '-56px' : '0px', 'important'); }, { capture: true, passive: true });

    // ---- Shorts in a list: what they are called stands in the picture ----
    const cards = () => {
        for (const c of document.querySelectorAll('ytm-shorts-lockup-view-model')) {
            if (c.tsugiSeen) continue;
            const t = c.querySelector('[class*="utsideMetadata"]:not([class*="utsideMetadata"] *)'), p = c.querySelector('img');
            if (!t || !p) continue;
            c.tsugiSeen = true;
            t.setAttribute('data-tsugi-told', '');
        }
    };

    const all = () => { count(); settle(); key(); resume(); areas(); if (!on()) cards(); subjects(); arrive(); for (const p of document.querySelectorAll('ytm-engagement-panel')) plate(p); };
    let due = 0, moved = -1e9;
    addEventListener('scroll', () => { moved = performance.now(); }, { capture: true, passive: true });
    new MutationObserver(() => { due ||= setInterval(() => { if (performance.now() - moved < 160 && !on()) return; clearInterval(due); due = 0; all(); }, 180); }).observe(document, { subtree: true, childList: true });
    for (const n of ['fullscreenchange', 'loadedmetadata']) document.addEventListener(n, () => { all(); setTimeout(all, 350); }, true);
    addEventListener('popstate', () => { count(true); uncover(); setTimeout(all); }); addEventListener('resize', () => { up = null; keep(0); all(); });
    setInterval(() => { if (!document.hidden) all(); }, 900);
    if (document.documentElement) all();
})();
