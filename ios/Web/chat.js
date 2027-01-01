// A live film on the whole screen hides what people write beside it. Here it gets a window of its
// own over the film: clear behind the words, to be moved, pulled larger and put away into a small
// round mark. It is YouTube's own chat, opened once more; nothing is sent or read by Tsugi.
(() => {
    'use strict';
    if (!/(^|\.)youtube\.com$/.test(location.hostname) || globalThis.tsugiChat !== undefined) return;
    const NAME = 'tsugi-chat';

    // ---- In the window ----
    if (window !== window.top) {
        globalThis.tsugiChat = null;
        if (window.name !== NAME || !/^\/live_chat/.test(location.pathname)) return;
        const s = new CSSStyleSheet();
        s.replaceSync(`:root{color-scheme:normal!important}
            html,body,yt-live-chat-app,yt-live-chat-renderer,yt-live-chat-app #contents,yt-live-chat-renderer #contents,yt-live-chat-item-list-renderer,yt-live-chat-item-list-renderer #contents,yt-live-chat-message-input-renderer,#panel-pages,#input-panel,#reaction-control-panel-overlay,yt-live-chat-banner-manager{background:transparent!important}
            html{--yt-live-chat-background-color:transparent!important;--yt-live-chat-action-panel-background-color:transparent!important;--yt-live-chat-action-panel-background-color-transparent:transparent!important;--yt-live-chat-header-background-color:transparent!important}
            yt-live-chat-header-renderer{display:none!important}
            yt-live-chat-text-message-renderer,yt-live-chat-message-input-renderer{text-shadow:0 0 3px rgba(0,0,0,.9),0 1px 2px rgba(0,0,0,.9)}
            yt-live-chat-text-message-renderer{padding:3px 10px!important}`);
        document.adoptedStyleSheets = [...document.adoptedStyleSheets, s];
        return;
    }

    const native = webkit.messageHandlers.tsugi;
    const say = m => native.postMessage(m).then(r => r, () => null);
    const real = e => e.isTrusted || e.bench;
    const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
    const LOOK = `
        :host{all:initial;position:absolute;inset:0;z-index:2147483000;pointer-events:none;-webkit-user-select:none;user-select:none}
        .l{position:absolute;inset:0;transform-origin:0 0}
        .b{position:absolute;display:flex;flex-direction:column;pointer-events:auto;border-radius:16px;overflow:hidden;touch-action:none}
        .b::before{content:'';position:absolute;inset:0;background:#0d0f14;opacity:var(--o);pointer-events:none}
        .b[hidden],.m[hidden]{display:none}
        .h{position:relative;flex:none;height:38px;display:flex;align-items:center;gap:8px;padding:0 4px 0 14px;color:#fff;font:600 13px/1 -apple-system,system-ui,sans-serif;text-shadow:0 1px 2px #000;touch-action:none}
        .h span{flex:1;white-space:nowrap;overflow:hidden}
        input{width:86px;height:30px;margin:0;accent-color:#fff;touch-action:none}
        button{all:unset;width:40px;height:38px;display:grid;place-items:center;pointer-events:auto;-webkit-tap-highlight-color:transparent}
        svg{width:19px;height:19px;fill:none;stroke:#fff;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round;filter:drop-shadow(0 1px 1px #000)}
        iframe{position:relative;flex:1;border:0;width:100%;background:transparent;color-scheme:normal}
        .c{position:absolute;right:0;bottom:0;width:38px;height:38px;touch-action:none}
        .c::after{content:'';position:absolute;right:5px;bottom:5px;width:15px;height:15px;border:solid rgba(255,255,255,.8);border-width:0 4px 4px 0;border-radius:0 0 12px 0;box-sizing:border-box}
        .m{position:absolute;width:48px;height:48px;border-radius:50%;background:rgba(13,15,20,.62);pointer-events:auto;touch-action:none}
        .narrow input{display:none}`;
    const svg = d => { const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); s.setAttribute('viewBox', '0 0 24 24'); const p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); p.setAttribute('d', d); s.append(p); return s; };
    const TALK = 'M4 5h16v11H10l-4.5 3.6V16H4z';

    let ui = null, seats = null, told = '';
    const player = () => document.getElementById('movie_player');
    const full = () => { const p = player(); return !!p && (!!document.fullscreenElement || p.hasAttribute('data-tsugi-full')); };
    const id = () => /^\/watch/.test(location.pathname) ? new URLSearchParams(location.search).get('v') ?? '' : location.pathname.match(/^\/live\/([\w-]{6,20})/)?.[1] ?? '';
    // Where the chat is to be had. None: this film has none, or its author switched it off.
    const source = () => {
        const box = document.querySelector('ytd-live-chat-frame');
        if (!box || !/^[\w-]{6,20}$/.test(id())) return null;
        const f = box.querySelector('iframe');
        let u = null;
        try { u = new URL(f?.getAttribute('src') || f?.contentWindow?.location.href || '', location.href); } catch { /* not there yet */ }
        if (u && u.origin === location.origin && /^\/live_chat/.test(u.pathname)) { u.searchParams.set('dark_theme', '1'); return u.href; }
        return globalThis.tsugiLive?.(player()?.querySelector('video')) ? `${location.origin}/live_chat?is_popout=1&v=${id()}&dark_theme=1` : null;
    };

    const size = () => ({ w: ui.layer.offsetWidth || 1, h: ui.layer.offsetHeight || 1 });
    const which = () => size().w < 620 ? 'n' : 'w';
    const FIRST = { w: { x: 0.69, y: 0.1, w: 0.29, h: 0.7, o: 0.45, min: false }, n: { x: 0.44, y: 0.14, w: 0.54, h: 0.66, o: 0.45, min: true } };
    const seat = () => seats[which()];
    const keep = () => { say({ t: 'chat', seats }); };
    const put = () => {
        const { w, h } = size(), s = seat(), bw = clamp(s.w * w, Math.min(200, w), w), bh = clamp(s.h * h, Math.min(150, h), h), x = clamp(s.x * w, 0, w - bw), y = clamp(s.y * h, 0, h - bh);
        Object.assign(ui.box.style, { left: `${x}px`, top: `${y}px`, width: `${bw}px`, height: `${bh}px` });
        ui.box.style.setProperty('--o', s.o);
        ui.box.classList.toggle('narrow', bw < 250);
        ui.box.hidden = s.min; ui.mark.hidden = !s.min;
        // The mark lies where the window's upper right corner is, and never out of reach.
        Object.assign(ui.mark.style, { left: `${clamp(x + bw - 48, 4, w - 52)}px`, top: `${clamp(y, 4, h - 52)}px` });
        if (!s.min && !ui.frame) {
            const f = ui.frame = document.createElement('iframe');
            f.name = NAME; f.src = ui.src;
            ui.box.insertBefore(f, ui.corner);
        }
        where();
    };
    // Where a finger belongs to it and not to the film below.
    const where = () => {
        let at = null;
        if (ui) { const r = (seat().min ? ui.mark : ui.box).getBoundingClientRect(); if (r.width) at = [r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight].map(n => Math.round(n * 1e4) / 1e4); }
        const s = JSON.stringify(at);
        if (s !== told) { told = s; say({ t: 'chat', at }); }
    };
    // One way for all: `move` gets how far the finger is from where it came down, in parts of the film.
    const drag = (e, begin, move, tap) => {
        let d = null;
        e.addEventListener('pointerdown', p => {
            if (!real(p) || d) return;
            d = { x: p.clientX, y: p.clientY, id: p.pointerId, was: begin(), far: false };
            try { e.setPointerCapture(p.pointerId); } catch { /* made up by a test */ }
            say({ t: 'press', on: true });
        });
        e.addEventListener('pointermove', p => {
            if (!d || p.pointerId !== d.id) return;
            const r = ui.layer.getBoundingClientRect(), dx = (p.clientX - d.x) / r.width, dy = (p.clientY - d.y) / r.height;
            if (!d.far && Math.hypot(p.clientX - d.x, p.clientY - d.y) < 6) return;
            d.far = true;
            move(d.was, dx, dy);
            put();
        });
        for (const n of ['pointerup', 'pointercancel']) e.addEventListener(n, p => {
            if (!d || p.pointerId !== d.id) return;
            const far = d.far;
            d = null;
            say({ t: 'press', on: false });
            if (far) keep(); else if (n === 'pointerup') tap?.();
        });
    };
    const low = (x, size) => clamp(x, 0, 1 - size);
    const build = src => {
        const host = document.createElement('div'), root = host.attachShadow({ mode: 'open' }), sheet = new CSSStyleSheet();
        host.setAttribute('data-tsugi-chat', '');
        sheet.replaceSync(LOOK); root.adoptedStyleSheets = [sheet];
        const make = (n, c) => { const e = document.createElement(n); if (c) e.className = c; return e; };
        const layer = make('div', 'l'), box = make('div', 'b'), head = make('div', 'h'), name = make('span'), range = make('input'), shut = make('button'), corner = make('div', 'c'), mark = make('button', 'm');
        name.textContent = 'チャット';
        Object.assign(range, { type: 'range', min: '0', max: '0.95', step: '0.05', value: String(0.45) });
        range.setAttribute('aria-label', '背景の濃さ');
        shut.setAttribute('aria-label', 'チャットを小さくする'); shut.append(svg('M6 12h12'));
        mark.setAttribute('aria-label', 'チャットを出す'); mark.append(svg(TALK));
        head.append(name, range, shut); box.append(head, corner); layer.append(box, mark); root.append(layer);
        ui = { host, layer, box, mark, corner, frame: null, src, range };
        // The film below hears nothing of it, neither YouTube's player nor Tsugi's own buttons.
        for (const n of ['touchstart', 'touchmove', 'touchend', 'touchcancel', 'pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mouseup', 'click', 'dblclick', 'wheel', 'contextmenu', 'keydown', 'keyup', 'keypress']) host.addEventListener(n, e => e.stopPropagation());
        const at = () => ({ ...seat() });
        drag(name, at, (was, dx, dy) => { const s = seat(); s.x = low(was.x + dx, was.w); s.y = low(was.y + dy, was.h); });
        drag(corner, at, (was, dx, dy) => { const s = seat(); s.w = clamp(was.w + dx, 0.12, 1 - was.x); s.h = clamp(was.h + dy, 0.2, 1 - was.y); });
        drag(mark, at, (was, dx, dy) => { const s = seat(); s.x = clamp(was.x + dx, -was.w + 0.05, 1 - was.w); s.y = low(was.y + dy, 0.1); }, () => { const s = seat(); s.min = false; s.x = low(s.x, s.w); s.y = low(s.y, s.h); put(); keep(); });
        shut.addEventListener('click', e => { if (!real(e)) return; seat().min = true; put(); keep(); });
        range.addEventListener('input', () => { seat().o = Number(range.value); put(); });
        range.addEventListener('change', keep);
        for (const n of ['pointerdown', 'pointerup', 'pointercancel']) range.addEventListener(n, e => say({ t: 'press', on: n === 'pointerdown' }));
        player().append(host);
        new ResizeObserver(() => { if (ui?.host === host) { fit(); put(); range.value = String(seat().o); } }).observe(player());
    };
    // Where Tsugi shows the film larger than the page has it, the window keeps its own size.
    const fit = () => {
        const o = player()?.hasAttribute('data-tsugi-full') ? globalThis.tsugiFull : null, s = ui.layer.style;
        if (o) Object.assign(s, { inset: 'auto', left: `${o.x}px`, top: `${o.y}px`, width: `${o.w * o.k}px`, height: `${o.h * o.k}px`, transform: `scale(${1 / o.k})` });
        else Object.assign(s, { inset: '0', left: '', top: '', width: '', height: '', transform: '' });
    };
    const off = () => { ui?.host.remove(); ui = null; where(); };
    let asking = false;
    const look = async () => {
        const src = full() ? source() : null;
        if (!src || ui && (ui.video !== id() || !ui.host.isConnected)) { if (ui) off(); if (!src) return; }
        if (ui || asking) return;
        if (!seats) {
            asking = true;
            const got = await say({ t: 'chat' });
            asking = false;
            const sound = (s, f) => s && ['x', 'y', 'w', 'h', 'o'].every(k => Number.isFinite(s[k]) && s[k] >= -1 && s[k] <= 1) ? { x: s.x, y: s.y, w: s.w, h: s.h, o: s.o, min: !!s.min } : { ...f };
            seats = { w: sound(got?.w, FIRST.w), n: sound(got?.n, FIRST.n) };
            if (!full()) return;
        }
        build(src);
        ui.video = id();
        fit(); put();
        ui.range.value = String(seat().o);
    };
    document.addEventListener('fullscreenchange', () => { look(); setTimeout(look, 600); });
    new MutationObserver(look).observe(document, { subtree: true, attributes: true, attributeFilter: ['data-tsugi-full'] });
    setInterval(() => {
        if (!ui && !document.fullscreenElement && !document.querySelector('[data-tsugi-full]')) return;
        look();
        // What was written during a film that is over comes as the film goes on.
        if (ui?.frame && /live_chat_replay/.test(ui.src)) { const t = player()?.querySelector('video')?.currentTime; if (t >= 0) ui.frame.contentWindow?.postMessage({ 'yt-player-video-progress': t }, location.origin); }
    }, 1000);
    globalThis.tsugiChat = { look, state: () => ui && { ...seat(), frame: !!ui.frame } };
})();
