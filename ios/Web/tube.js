// YouTube's page, handled the way its app is: the buttons where the app has them, a pull down that
// makes the film small, a page that slides up when a film is opened and changes at once when
// another one is chosen. All of it only leans on YouTube's own player: Tsugi's buttons press the
// ones YouTube has, and where one isn't there Tsugi's doesn't show. If the player itself isn't
// found, YouTube's stays as it is.
(() => {
    'use strict';
    if (window !== window.top || location.hostname !== 'www.youtube.com' || globalThis.tsugiTube) return;
    globalThis.tsugiTube = true;
    const NS = 'http://www.w3.org/2000/svg';
    const el = (name, cls, ...inside) => { const e = document.createElement(name); if (cls) e.className = cls; e.append(...inside); return e; };
    const icon = (...paths) => {
        const s = document.createElementNS(NS, 'svg');
        s.setAttribute('viewBox', '0 0 24 24');
        for (const d of paths) { const p = document.createElementNS(NS, 'path'); p.setAttribute('d', d); s.append(p); }
        return s;
    };
    const PATHS = {
        play: 'M8 5.2v13.6L19 12z', pause: 'M7 5h3.6v14H7zM13.4 5H17v14h-3.6z', again: 'M12 5V1.5L7 6l5 4.5V7a5.5 5.5 0 1 1-5.5 5.5h-2A7.5 7.5 0 1 0 12 5z',
        prev: 'M6 6h2v12H6zM9.5 12 18 6v12z', next: 'M16 6h2v12h-2zM6 6l8.5 6L6 18z', down: 'M5.3 8.3 12 15l6.7-6.7 1.4 1.4L12 17.8 3.9 9.7z',
        gear: 'M13.9 2l.5 2.6c.6.2 1.1.5 1.6.9l2.5-.9 1.9 3.3-2 1.7a7 7 0 0 1 0 1.8l2 1.7-1.9 3.3-2.5-.9c-.5.4-1 .7-1.6.9l-.5 2.6h-3.8l-.5-2.6c-.6-.2-1.1-.5-1.6-.9l-2.5.9-1.9-3.3 2-1.7a7 7 0 0 1 0-1.8l-2-1.7 1.9-3.3 2.5.9c.5-.4 1-.7 1.6-.9L10.1 2zM12 7.8a2.7 2.7 0 1 0 0 5.4 2.7 2.7 0 0 0 0-5.4z',
        words: 'M4 5h16a1.5 1.5 0 0 1 1.5 1.5v11A1.5 1.5 0 0 1 20 19H4a1.5 1.5 0 0 1-1.5-1.5v-11A1.5 1.5 0 0 1 4 5zm2 4.2v5.6h4.6v-2H9.4v.4H7.6v-2.4h1.8v.4h1.2v-2zm7.4 0v5.6H18v-2h-1.2v.4H15v-2.4h1.8v.4H18v-2z',
        pip: 'M4 4h16a1.5 1.5 0 0 1 1.5 1.5V11h-2V6h-15v12H11v2H4a1.5 1.5 0 0 1-1.5-1.5v-13A1.5 1.5 0 0 1 4 4zm9.5 9h7a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1v-5a1 1 0 0 1 1-1z',
        air: 'M12 14.5 18 21H6zM4 4h16a1.5 1.5 0 0 1 1.5 1.5v10A1.5 1.5 0 0 1 20 17h-1.6l-1.8-2h2.9V6h-15v9h2.9l-1.8 2H4a1.5 1.5 0 0 1-1.5-1.5v-10A1.5 1.5 0 0 1 4 4z',
        full: 'M4 4h6v2H6v4H4zM14 4h6v6h-2V6h-4zM4 14h2v4h4v2H4zM18 14h2v6h-6v-2h4z', less: 'M8 4h2v6H4V8h4zM14 4h2v4h4v2h-6zM4 14h6v6H8v-4H4zM14 14h6v2h-4v4h-2z', close: 'M6.4 5 12 10.6 17.6 5 19 6.4 13.4 12l5.6 5.6-1.4 1.4-5.6-5.6L6.4 19 5 17.6l5.6-5.6L5 6.4z',
    };
    const on = path => /^\/watch/.test(path ?? location.pathname);
    const clock = s => {
        s = Math.max(0, Math.floor(s || 0));
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, two = n => String(n).padStart(2, '0');
        return h ? `${h}:${two(m)}:${two(s % 60)}` : `${m}:${two(s % 60)}`;
    };
    const first = (root, ...names) => { for (const n of names) for (const e of root.querySelectorAll(n)) if (getComputedStyle(e).display !== 'none') return e; return null; };

    // ---- What of YouTube's own is put aside while Tsugi's buttons are there ----

    const HERE = 'data-tsugi-tube';
    const sheet = new CSSStyleSheet();
    sheet.replaceSync(`
        [${HERE}] .ytp-chrome-bottom,[${HERE}] .ytp-chrome-top,[${HERE}] .ytp-gradient-bottom,[${HERE}] .ytp-gradient-top,[${HERE}] .ytp-bezel,[${HERE}] .ytp-bezel-text-wrapper,[${HERE}] .ytp-doubletap-ui-legacy,[${HERE}] .ytp-cued-thumbnail-overlay .ytp-large-play-button{opacity:0!important;pointer-events:none!important}
        [${HERE}] .ytp-settings-menu{top:56px!important;bottom:auto!important;right:12px!important;max-height:calc(100% - 70px)!important;z-index:80!important}
        [${HERE}="bare"] .caption-window.ytp-caption-window-bottom{margin-bottom:12px!important}
        [data-tsugi-split]{overflow:hidden!important}
        [data-tsugi-split]>body{overflow:hidden!important;height:100vh!important;min-height:0!important;position:relative!important}
        [data-tsugi-left]{display:flex!important;flex-direction:column!important;height:var(--tsugi-high)!important;min-height:0!important;overflow:hidden!important}
        [data-tsugi-left]>*{flex:none}
        [data-tsugi-below]{flex:1 1 0!important;min-height:0!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding-bottom:28px!important}
        [data-tsugi-right]{height:var(--tsugi-high)!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding-bottom:28px!important;box-sizing:border-box!important}
        [data-tsugi-talk]{position:fixed!important;box-sizing:border-box!important;margin:0!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding:0 12px 28px!important;background:var(--tsugi-bg)!important;z-index:2005!important}
        [data-tsugi-talk="shut"]{visibility:hidden!important;opacity:0!important;pointer-events:none!important}
        [data-tsugi-split="talk"] [data-tsugi-right]{visibility:hidden!important}
        [data-tsugi-docked]{position:fixed!important;z-index:2100!important;margin:0!important;border-radius:28px!important;overflow:hidden!important;box-shadow:0 12px 40px #000a!important}`);
    const dress = () => { if (!document.adoptedStyleSheets.includes(sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet]; };

    // ---- The buttons ----

    let player = null, video = null, ui = null, shown = false, hiding = 0, scrub = null, dock = null;
    const LOOK = `
        :host{all:initial;position:absolute;inset:0;z-index:70;pointer-events:none;font:500 14px -apple-system,system-ui,sans-serif;color:#fff;-webkit-user-select:none;-webkit-tap-highlight-color:transparent}
        *{box-sizing:border-box}
        .dim{position:absolute;inset:0;background:#0007;opacity:0;transition:opacity .18s}
        .all{position:absolute;inset:0;opacity:0;transition:opacity .18s}
        .on .dim,.on .all{opacity:1}
        button{all:unset;position:relative;display:grid;place-items:center;width:44px;height:44px;border-radius:50%;pointer-events:none;cursor:pointer}
        .on button{pointer-events:auto}
        button:active{background:#fff3}
        button[hidden]{display:none}
        svg{width:26px;height:26px;fill:#fff;pointer-events:none}
        .mid{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;gap:min(9%,64px)}
        .mid button{background:#0006;width:52px;height:52px}
        .mid .big{width:68px;height:68px}.mid .big svg{width:42px;height:42px}
        .lt{position:absolute;left:8px;top:8px}
        .rt{position:absolute;right:8px;top:8px;display:flex;gap:6px}
        .lb{position:absolute;left:14px;bottom:20px;background:#0007;border-radius:16px;padding:7px 12px;font-variant-numeric:tabular-nums}
        .lb i{font-style:normal;opacity:.7}
        .rb{position:absolute;right:10px;bottom:14px}.rb button{background:#0007;width:40px;height:40px}
        .auto{width:40px;height:22px;border-radius:11px;background:#fff6;position:relative;pointer-events:none}
        .auto::after{content:'';position:absolute;left:2px;top:2px;width:18px;height:18px;border-radius:50%;background:#fff;transition:transform .18s}
        .auto.yes{background:#fffc}.auto.yes::after{transform:translateX(18px);background:#111}
        .off svg{opacity:.55}
        .line{position:absolute;left:0;right:0;bottom:0;height:26px;pointer-events:none}
        .on .line{pointer-events:auto}
        .line b{position:absolute;left:0;bottom:0;height:3px;background:#fff5;width:100%;transition:height .12s}
        .line b+b{background:#fff6;width:0}.line b+b+b{background:#f03;width:0}
        .hold .line b{height:6px}
        .knob{position:absolute;bottom:-5px;width:14px;height:14px;margin-left:-7px;border-radius:50%;background:#f03;opacity:0;transform:scale(.4);transition:opacity .15s,transform .15s}
        .on .knob{opacity:1;transform:none}.hold .knob{transform:scale(1.4)}
        .at{position:absolute;bottom:40px;transform:translateX(-50%);background:#000b;border-radius:10px;padding:6px 10px;font-weight:600;opacity:0;font-variant-numeric:tabular-nums}
        .hold .at{opacity:1}.hold .mid,.hold .lt,.hold .rt{visibility:hidden}
        .leap{position:absolute;top:0;bottom:0;width:38%;display:grid;place-items:center;font-size:15px;font-weight:600;opacity:0;background:#fff2}
        .leap.l{left:0;border-radius:0 50% 50% 0}.leap.r{right:0;border-radius:50% 0 0 50%}
        .leap.go{animation:go .6s ease-out}@keyframes go{0%{opacity:0}20%{opacity:1}100%{opacity:0}}
        .small .mid,.small .rt,.small .lb,.small .rb,.small .lt,.small .line .knob{display:none}
        .mini{display:none}.small .mini{display:flex;position:absolute;inset:0;align-items:center;justify-content:center;gap:18%;background:#0004}
        .small .mini button{pointer-events:auto;width:calc(56px*var(--k,1));height:calc(56px*var(--k,1));background:#0007}
        .small .mini svg{width:calc(30px*var(--k,1));height:calc(30px*var(--k,1))}
        @media (prefers-reduced-motion:reduce){*{transition:none!important;animation:none!important}}`;

    const press = (...names) => { const b = player && first(player, ...names); if (b) b.click(); return !!b; };
    const build = () => {
        const host = el('div');
        const root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
        look.replaceSync(LOOK);
        root.adoptedStyleSheets = [look];
        const button = (label, paths, f, cls) => {
            const b = el('button', cls, ...paths.map(p => icon(p)));
            b.setAttribute('aria-label', label);
            // Only a person's finger; the page can't press these.
            b.addEventListener('click', e => { if (!e.isTrusted && !e.bench) return; e.stopPropagation(); e.preventDefault(); f(); });
            return b;
        };
        const u = { host };
        u.play = button('再生', [PATHS.pause], () => { toggle(); stay(); }, 'big');
        u.prev = button('前の動画', [PATHS.prev], () => { if (!press('.ytp-prev-button')) history.back(); });
        u.next = button('次の動画', [PATHS.next], () => press('.ytp-next-button'));
        u.down = button('小さくする', [PATHS.down], () => shrink());
        u.auto = button('自動再生', [], () => { press('[data-tooltip-target-id="ytp-autonav-toggle-button"]', '.ytp-autonav-toggle', '.ytp-autonav-toggle-button'); setTimeout(state, 200); stay(); });
        u.knobs = el('span', 'auto'); u.auto.append(u.knobs);
        u.air = button('AirPlay', [PATHS.air], () => { press('.ytp-airplay-button', '.ytp-remote-button') || video?.webkitShowPlaybackTargetPicker?.(); });
        u.pip = button('小窓にする', [PATHS.pip], () => { globalThis.tsugiVideo?.small(); });
        u.pip.hidden = globalThis.tsugiPip === false || !globalThis.tsugiVideo;
        u.words = button('字幕', [PATHS.words], () => { press('.ytp-subtitles-button'); setTimeout(state, 200); stay(); });
        u.gear = button('設定', [PATHS.gear], () => { press('.ytp-settings-button'); stay(8000); });
        u.full = button('全画面', [PATHS.full], () => { press('.ytp-fullscreen-button') || (document.fullscreenElement ? document.exitFullscreen() : player?.requestFullscreen?.()); });
        u.time = el('span'); u.length = el('i');
        u.loaded = el('b'); u.done = el('b'); u.knob = el('span', 'knob'); u.at = el('span', 'at');
        u.line = el('div', 'line', el('b'), u.loaded, u.done, u.knob);
        u.left = el('div', 'leap l', '10秒戻る'); u.right = el('div', 'leap r', '10秒進む');
        u.again = button('元の大きさに戻す', [PATHS.full], () => grow());
        u.stop = button('閉じる', [PATHS.close], () => { video?.pause(); grow(); });
        u.playSmall = button('再生', [PATHS.pause], () => toggle());
        u.box = el('div', '', el('div', 'dim'), u.left, u.right, el('div', 'all',
            el('div', 'lt', u.down), el('div', 'rt', u.auto, u.pip, u.air, u.words, u.gear), el('div', 'mid', u.prev, u.play, u.next),
            el('div', 'lb', u.time, u.length), el('div', 'rb', u.full)), u.line, u.at, el('div', 'mini', u.again, u.playSmall, u.stop));
        root.append(u.box);
        return u;
    };

    const toggle = () => { if (!video) return; if (video.ended) { video.currentTime = 0; video.play(); } else if (video.paused) video.play().catch(() => press('.ytp-play-button')); else video.pause(); };
    const live = () => !!player?.querySelector('.ytp-time-display.ytp-live') || video && video.duration === Infinity;
    const state = () => {
        if (!ui || !video) return;
        const p = video.ended ? PATHS.again : video.paused ? PATHS.play : PATHS.pause;
        for (const b of [ui.play, ui.playSmall]) { b.firstChild.firstChild.setAttribute('d', p); b.setAttribute('aria-label', video.paused ? '再生' : '一時停止'); }
        ui.full.firstChild.firstChild.setAttribute('d', document.fullscreenElement ? PATHS.less : PATHS.full);
        const sub = first(player, '.ytp-subtitles-button'), auto = first(player, '[data-tooltip-target-id="ytp-autonav-toggle-button"]', '.ytp-autonav-toggle', '.ytp-autonav-toggle-button');
        ui.words.hidden = !sub; ui.words.classList.toggle('off', sub?.getAttribute('aria-pressed') !== 'true');
        ui.auto.hidden = !auto;
        ui.knobs.classList.toggle('yes', !!(auto?.matches('[aria-checked="true"]') || auto?.querySelector('[aria-checked="true"]')));
        ui.next.hidden = !player.querySelector('.ytp-next-button');
        ui.gear.hidden = !player.querySelector('.ytp-settings-button');
        ui.air.hidden = !first(player, '.ytp-airplay-button', '.ytp-remote-button') && !video.webkitShowPlaybackTargetPicker;
    };
    const tick = () => {
        if (!ui || !video) return;
        const d = live() ? (video.seekable.length ? video.seekable.end(video.seekable.length - 1) : 0) : video.duration || 0;
        const t = scrub ? scrub.to : video.currentTime, part = d ? Math.min(1, t / d) : 0;
        ui.time.textContent = live() ? 'ライブ' : clock(t);
        ui.length.textContent = live() ? '' : ` / ${clock(d)}`;
        ui.done.style.width = ui.knob.style.left = `${part * 100}%`;
        const b = video.buffered;
        let end = 0;
        for (let i = 0; i < b.length; i++) if (b.start(i) <= t + 1) end = Math.max(end, b.end(i));
        ui.loaded.style.width = `${d ? Math.min(100, end / d * 100) : 0}%`;
    };
    const show = yes => {
        shown = yes;
        ui?.box.classList.toggle('on', yes);
        player?.setAttribute(HERE, yes ? 'on' : 'bare');
        clearTimeout(hiding);
        if (yes) { state(); tick(); stay(); }
    };
    // Gone by themselves after a while, but not while the film stands still or a menu is open.
    function stay(ms = 3000) {
        clearTimeout(hiding);
        hiding = setTimeout(() => { if (video?.paused || scrub || open()) stay(1500); else show(false); }, ms);
    }
    const open = () => { const m = player?.querySelector('.ytp-settings-menu,.ytp-popup'); return !!m && getComputedStyle(m).display !== 'none' && m.offsetHeight > 0; };

    const settle = () => {
        const p = on() ? document.querySelector('#movie_player') : null, v = p?.querySelector('video');
        const box = p?.getBoundingClientRect();
        // Only a player that is known well enough to be replaced.
        const good = !!v && (dock || box.width > 240) && !!p.querySelector('.ytp-chrome-bottom') && !p.classList.contains('ad-showing');
        if (!good) {
            if (ui?.host.isConnected && !dock) { ui.host.remove(); player?.removeAttribute(HERE); }
            if (p?.classList.contains('ad-showing')) p.removeAttribute(HERE);
            return;
        }
        dress();
        ui ??= build();
        if (player !== p || !ui.host.isConnected) { player = p; p.append(ui.host); show(shown); }
        if (video !== v) {
            video = v;
            for (const e of ['play', 'pause', 'ended', 'loadedmetadata', 'seeked']) v.addEventListener(e, () => { state(); tick(); if (e === 'play' && shown) stay(); });
            for (const e of ['timeupdate', 'progress']) v.addEventListener(e, () => { if (shown || dock || e === 'timeupdate') tick(); });
        }
        if (!player.hasAttribute(HERE)) player.setAttribute(HERE, shown ? 'on' : 'bare');
    };

    // ---- Fingers on the film ----

    let finger = null, tap = null, calmed = false;
    // Pulled down at the top, the app would load the page anew. Not with a finger on the film.
    const calm = yes => { if (yes !== calmed) { calmed = yes; webkit.messageHandlers.tsugi.postMessage({ t: 'calm', on: yes }).catch(() => {}); } };
    // Things of YouTube's that lie on the film and are meant to be tapped.
    const THEIRS = '.ytp-ce-element,.ytp-cards-teaser,.ytp-cards-button,.ytp-settings-menu,.ytp-popup,.ytp-panel,.ytp-suggestion-set,.ytp-error,.ytp-autonav-endscreen-countdown-container,.ytp-ad-skip-button,.ytp-ad-skip-button-modern,.ytp-skip-ad-button,.ytp-paid-content-overlay-link,.iv-branding,.html5-endscreen a,.ytp-fullscreen-grid,a[href],button';
    const onFilm = e => {
        if (!player || !ui?.host.isConnected || !e.composedPath().includes(player)) return false;
        const t = e.composedPath()[0];
        return e.composedPath().includes(ui.host) ? 'ours' : !(t instanceof Element && t.closest(THEIRS));
    };
    const line = (x, y) => { const r = player.getBoundingClientRect(); return shown && !dock && y > r.bottom - 30 && y < r.bottom + 14 && x > r.left && x < r.right; };
    const real = e => e.isTrusted || e.bench;

    addEventListener('touchstart', e => {
        if (!real(e)) return;
        const p = e.touches[0], film = onFilm(e);
        finger = null;
        if (!film || e.touches.length !== 1) return;
        calm(true);
        finger = { x: p.clientX, y: p.clientY, at: performance.now(), way: '', ours: film === 'ours' };
        if (line(p.clientX, p.clientY)) { finger.way = 'scrub'; scrub = { to: video.currentTime, was: video.currentTime }; ui.box.classList.add('hold'); slide(p.clientX); e.preventDefault(); }
    }, { capture: true, passive: false });
    addEventListener('touchmove', e => {
        if (!finger || !real(e)) return;
        const p = e.touches[0], dx = p.clientX - finger.x, dy = p.clientY - finger.y;
        if (e.touches.length > 1) { if (finger.way === 'pull') drop(0); finger = null; return; }
        if (!finger.way && Math.hypot(dx, dy) > 9) {
            finger.way = dy > 0 && dy > Math.abs(dx) * 1.2 && !dock ? 'pull' : dock ? 'carry' : 'scroll';
            // YouTube keeps the page behind a full screen where it was; pulling then only leaves it.
            if (finger.way === 'pull' && !document.fullscreenElement && scrollY > 4) finger.way = 'scroll';
        }
        // From the first bit on: once iOS has begun to pull the page it can't be told otherwise.
        if (!finger.way && dy > 0 && dy > Math.abs(dx) && (scrollY < 5 || document.fullscreenElement)) e.preventDefault();
        if (finger.way === 'scrub') { slide(p.clientX); e.preventDefault(); }
        if (finger.way === 'pull') { e.preventDefault(); finger.v = dy - (finger.dy ?? 0); finger.dy = dy; if (!document.fullscreenElement) pull(dx, dy); }
        if (finger.way === 'carry') { e.preventDefault(); [finger.dx, finger.dy] = [dx, dy]; carry(dx, dy); }
    }, { capture: true, passive: false });
    const end = e => {
        const f = finger;
        finger = null;
        calm(false);
        if (!f || !real(e)) return;
        if (f.way === 'scrub') {
            if (e.type === 'touchend' && video) video.currentTime = scrub.to;
            scrub = null; ui.box.classList.remove('hold'); tick(); stay(); e.preventDefault();
        } else if (f.way === 'pull') {
            const go = e.type === 'touchend' && (f.dy > 110 || f.v > 9 && f.dy > 40);
            if (document.fullscreenElement) { if (go) press('.ytp-fullscreen-button') || document.exitFullscreen(); } else if (go) shrink(); else drop(180);
        } else if (f.way === 'carry') leave(f.dx, f.dy);
        else if (!f.way && !f.ours && e.type === 'touchend' && performance.now() - f.at < 450) {
            // Without this the browser would make a mouse click of it, and YouTube would stop the film.
            e.preventDefault();
            touched(f.x);
        }
    };
    addEventListener('touchend', end, { capture: true, passive: false });
    addEventListener('touchcancel', end, { capture: true, passive: false });
    // With a mouse or a trackpad the buttons come when it moves.
    addEventListener('pointermove', e => { if (e.isTrusted && e.pointerType === 'mouse' && onFilm(e)) { if (!shown) show(true); else stay(); } }, { capture: true, passive: true });

    const touched = x => {
        if (open()) { press('.ytp-settings-button'); return; }
        if (dock) return grow();
        const r = player.getBoundingClientRect(), part = (x - r.left) / r.width, side = part < 0.36 ? -1 : part > 0.64 ? 1 : 0, now = performance.now();
        // The second of two taps on one side leaps, as does each one after it.
        if (tap && side && tap.side === side && now - tap.at < 320 && video && !live()) {
            clearTimeout(tap.wait);
            tap = { side, at: now, n: (tap.n || 0) + 1 };
            video.currentTime = Math.max(0, Math.min(video.duration || 1e9, video.currentTime + side * 10));
            const b = side < 0 ? ui.left : ui.right;
            b.textContent = `${tap.n * 10}秒${side < 0 ? '戻る' : '進む'}`;
            b.classList.remove('go'); void b.offsetWidth; b.classList.add('go');
            show(false);
            return;
        }
        tap = { side, at: now };
        show(!shown);
    };
    const slide = x => {
        const r = player.getBoundingClientRect(), part = Math.max(0, Math.min(1, (x - r.left) / r.width));
        const d = live() ? (video.seekable.length ? video.seekable.end(video.seekable.length - 1) : 0) : video.duration || 0;
        scrub.to = part * d;
        ui.at.textContent = clock(scrub.to);
        ui.at.style.left = `${Math.max(40, Math.min(r.width - 40, part * r.width))}px`;
        tick();
    };

    // ---- Small ----

    // What moves: YouTube's own frame around the player, the room it takes is given up with it.
    const frame = () => player?.closest('ytd-player') ?? player?.parentElement ?? null;
    const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
    const pull = (dx, dy) => {
        const f = frame(); if (!f) return;
        const k = Math.max(0.5, 1 - dy / (innerHeight * 1.5));
        show(false);
        f.style.transition = 'none'; f.style.transformOrigin = '50% 0'; f.style.zIndex = '2100'; f.style.position ||= 'relative';
        f.style.transform = `translate(${dx * 0.35}px,${dy * 0.8}px) scale(${k})`;
    };
    const clean = f => { for (const s of ['transition', 'transform', 'transformOrigin', 'zIndex', 'position', 'left', 'top', 'width', 'height']) f.style[s] = ''; };
    const drop = ms => {
        const f = frame(); if (!f) return;
        f.style.transition = ms && !still() ? `transform ${ms}ms cubic-bezier(.2,.8,.3,1)` : 'none';
        f.style.transform = 'none';
        setTimeout(() => clean(f), ms + 20);
    };
    // YouTube has a small player of its own that stays while one goes on looking around, just like
    // the app's. Only where it doesn't answer does Tsugi lay the film in the corner itself.
    const shrink = async () => {
        const f = frame(); if (!f) return;
        if (document.fullscreenElement) await document.exitFullscreen().catch(() => {});
        const from = location.href;
        drop(0);
        const key = { key: 'i', code: 'KeyI', keyCode: 73, which: 73, bubbles: true, cancelable: true, composed: true };
        document.body.dispatchEvent(new KeyboardEvent('keydown', key));
        for (let i = 0; i < 14; i++) {
            await new Promise(r => setTimeout(r, 50));
            if (location.href !== from || document.querySelector('ytd-miniplayer[active],ytd-app[miniplayer-is-active],ytd-miniplayer[enabled] video')) return;
        }
        lay(f);
    };
    const lay = f => {
        const r = f.getBoundingClientRect(), w = Math.min(400, innerWidth * 0.36), k = w / r.width;
        // The page below moves up into the room.
        const room = f.closest('#player') ?? f.parentElement;
        dock = { f, k, w: r.width, h: r.height, room, high: room.style.cssText, x: innerWidth - w - 20, y: innerHeight - r.height * k - 24 };
        f.setAttribute('data-tsugi-docked', '');
        Object.assign(f.style, { width: `${r.width}px`, height: `${r.height}px`, left: '0', top: '0', transformOrigin: '0 0', transition: 'none', transform: `translate(${r.left}px,${r.top}px)` });
        // A box around it may shift what is fixed; what is measured counts.
        const s = f.getBoundingClientRect();
        dock.ox = s.left - r.left; dock.oy = s.top - r.top;
        room.style.setProperty('height', '0', 'important'); room.style.setProperty('min-height', '0', 'important'); room.style.setProperty('padding', '0', 'important');
        ui.host.style.setProperty('--k', String(1 / k));
        ui.box.style.setProperty('--k', String(1 / k));
        ui.box.classList.add('small');
        show(false); state();
        requestAnimationFrame(() => { f.style.transition = still() ? 'none' : 'transform .28s cubic-bezier(.2,.8,.3,1)'; place(0, 0); });
    };
    const place = (dx, dy) => { dock.f.style.transform = `translate(${dock.x - dock.ox + dx}px,${dock.y - dock.oy + dy}px) scale(${dock.k})`; };
    const carry = (dx, dy) => { dock.f.style.transition = 'none'; place(dx, dy); };
    const leave = (dx = 0, dy = 0) => {
        if (!dock) return;
        dock.f.style.transition = still() ? 'none' : 'transform .25s cubic-bezier(.2,.8,.3,1)';
        // Pushed out below it is put away, as in the app.
        if (dy > dock.h * dock.k * 0.45) { video?.pause(); return grow(); }
        const w = dock.w * dock.k;
        dock.x = dock.x + dx + w / 2 < innerWidth / 2 ? 20 : innerWidth - w - 20;
        if (dy < -innerHeight * 0.3) return grow();
        place(0, 0);
    };
    const grow = () => {
        if (!dock) return;
        const { f, room, high } = dock;
        dock = null;
        f.removeAttribute('data-tsugi-docked');
        clean(f);
        room.style.cssText = high;
        ui.box.classList.remove('small');
        scrollTo(0, 0);
        show(true);
    };

    // ---- The next page before it is there ----

    const COVER = `
        :host{all:initial;position:fixed;left:0;right:0;bottom:0;z-index:2010;pointer-events:none;overflow:hidden}
        .p{position:absolute;inset:0;background:var(--bg);transform:translateY(100%);will-change:transform}
        .p.now{transform:none}.p.up{animation:up .26s cubic-bezier(.2,.8,.25,1) forwards}@keyframes up{to{transform:none}}
        .p.away{opacity:0;transition:opacity .16s}
        .p>*{position:absolute}
        .v{background:#000 center/cover no-repeat;border-radius:12px;overflow:hidden}
        h1{margin:0;font:700 20px/28px -apple-system,system-ui,sans-serif;color:var(--fg);display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
        .g{background:var(--g);border-radius:8px}`;
    let cover = null, usual = null;
    const measure = () => {
        const p = document.querySelector('#movie_player')?.getBoundingClientRect(), h = document.querySelector('ytd-watch-metadata h1')?.getBoundingClientRect(), s = document.querySelector('#secondary')?.getBoundingClientRect();
        if (!dock && p?.width > 300 && h?.width > 100 && !document.fullscreenElement) usual = { wide: innerWidth, v: [p.left, p.top + scrollY, p.width, p.height], h: [h.left, h.top + scrollY, h.width], s: s?.width > 100 && s.left > p.right - 20 ? [s.left, s.top + scrollY, s.width] : null };
    };
    const named = a => {
        const card = a.closest('ytd-rich-item-renderer,ytd-video-renderer,ytd-compact-video-renderer,yt-lockup-view-model,ytd-grid-video-renderer,ytd-playlist-video-renderer,ytd-playlist-panel-video-renderer') ?? a;
        const t = card.querySelector('#video-title,h3,.yt-lockup-metadata-view-model__title,.yt-lockup-metadata-view-model-wiz__title');
        return (t?.getAttribute('title') || t?.textContent || a.getAttribute('title') || '').replace(/\s+/g, ' ').trim().slice(0, 200);
    };
    const uncover = () => {
        if (!cover) return;
        const c = cover;
        cover = null;
        clearInterval(c.watch);
        c.page.classList.add('away');
        setTimeout(() => c.host.remove(), 180);
    };
    globalThis.tsugiOpened = (a, id) => {
        if (!/^[\w-]{6,20}$/.test(id) || !document.body) return;
        measure();
        uncover();
        const again = on(), title = named(a), old = again ? video : null;
        const head = document.querySelector('#masthead-container,ytd-masthead')?.getBoundingClientRect(), top = Math.max(0, head?.height ?? 56);
        const u = usual?.wide === innerWidth ? usual : (() => {
            const two = innerWidth >= 1000, w = innerWidth - (two ? 24 * 3 + 402 : 48);
            return { v: [24, top + 24, w, w * 9 / 16], h: [24, top + 24 + w * 9 / 16 + 12, w], s: two ? [24 * 2 + w, top + 24, 402] : null };
        })();
        const dark = paints();
        const host = el('div'), root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
        look.replaceSync(COVER); root.adoptedStyleSheets = [look];
        host.style.top = `${top}px`;
        const page = el('div', `p ${again || still() ? 'now' : 'up'}`);
        page.style.setProperty('--bg', dark ? '#0f0f0f' : '#fff'); page.style.setProperty('--fg', dark ? '#f1f1f1' : '#0f0f0f'); page.style.setProperty('--g', dark ? '#272727' : '#e9e9e9');
        const put = (e, x, y, w, h) => { Object.assign(e.style, { left: `${x}px`, top: `${y - top}px`, width: `${w}px`, height: h ? `${h}px` : '' }); page.append(e); return e; };
        const v = put(el('div', 'v'), ...u.v);
        // The picture the person has just tapped, already there. Only for the change within the page:
        // where a page slides in, the app begins with black.
        if (again) v.style.backgroundImage = `url("https://i.ytimg.com/vi/${id}/hqdefault.jpg")`;
        if (title) put(el('h1', '', title), ...u.h);
        const y = u.h[1] + (title ? 40 : 8);
        put(el('div', 'g'), u.h[0], y, 40, 40).style.borderRadius = '50%';
        put(el('div', 'g'), u.h[0] + 52, y + 6, 160, 12); put(el('div', 'g'), u.h[0] + 52, y + 26, 100, 10);
        put(el('div', 'g'), u.h[0], y + 60, u.h[2], 90);
        if (u.s) for (let i = 0; i < 8; i++) { const t = u.s[1] + i * 110; put(el('div', 'g'), u.s[0], t, 168, 94); put(el('div', 'g'), u.s[0] + 178, t + 4, u.s[2] - 190, 14); put(el('div', 'g'), u.s[0] + 178, t + 28, (u.s[2] - 190) * 0.6, 12); }
        root.append(page);
        document.documentElement.append(host);
        // What played stops at once, as in the app.
        const was = old && !old.paused;
        if (was) old.pause();
        if (dock) grow();
        const from = location.href, since = performance.now();
        let there = 0;
        const c = cover = { host, page, watch: setInterval(() => {
            const now = performance.now(), moved = location.href !== from, v = document.querySelector('#movie_player video');
            if (moved && document.querySelector('ytd-watch-metadata h1,#title h1')) there ||= now;
            const playing = v && !v.paused && v.readyState > 2 && (v.currentSrc || v.srcObject) && (!again || moved);
            // Not longer than it helps: once the page is there it may be seen even without a picture.
            if (there && playing && now - since > 260 || there && now - there > 2500 || now - since > 8000) { if (cover === c) uncover(); else clearInterval(c.watch); }
            else if (!moved && now - since > 4000) { if (was) old.play().catch(() => {}); if (cover === c) uncover(); }
        }, 80) };
    };

    // ---- Two columns that move by themselves, and the comments beside the film ----
    // The film stands still. Below it the title and the words about it move, on the right the list;
    // the comments come over that list. YouTube's elements stay where they are in the page, so that
    // everything in them goes on working: only their place on the screen is another.

    const TALK = `
        :host{all:initial;display:block;font:14px/20px -apple-system,system-ui,sans-serif;color:var(--fg)}
        button{all:unset;box-sizing:border-box;cursor:pointer;-webkit-tap-highlight-color:transparent}
        .door{display:block;width:100%;background:var(--g);border-radius:12px;padding:11px 14px;margin:12px 0}
        .door:active,.head button:active{opacity:.6}
        b{font-weight:700}.n{opacity:.65;margin-left:8px}
        p{margin:5px 0 0;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
        .head{position:fixed;display:flex;align-items:center;height:48px;box-sizing:border-box;padding:0 4px 0 14px;background:var(--bg);z-index:2006;font-size:17px}
        .head span{flex:1}
        .head button{width:44px;height:44px;display:grid;place-items:center}
        svg{width:22px;height:22px;fill:var(--fg)}`;
    let split = null, tried = false;
    const paints = () => {
        const c = [document.querySelector('ytd-app'), document.body, document.documentElement].map(x => x && getComputedStyle(x).backgroundColor.match(/[\d.]+/g)?.map(Number)).find(c => c && c[3] !== 0);
        return document.documentElement.hasAttribute('dark') || !!c && c[0] + c[1] + c[2] < 380;
    };
    const tint = e => { const d = paints(); for (const [k, v] of [['--bg', d ? '#0f0f0f' : '#fff'], ['--fg', d ? '#f1f1f1' : '#0f0f0f'], ['--g', d ? '#272727' : '#f2f2f2']]) e.style.setProperty(k, v); return d; };
    const childWith = (parent, inside) => [...parent.children].find(c => c === inside || c.contains(inside)) ?? null;
    const unsplit = () => {
        if (!split) return;
        for (const n of ['left', 'below', 'right', 'talk']) for (const e of document.querySelectorAll(`[data-tsugi-${n}]`)) e.removeAttribute(`data-tsugi-${n}`);
        document.documentElement.removeAttribute('data-tsugi-split');
        for (const s of ['left', 'top', 'width', 'height']) if (split.talk) split.talk.style[s] = '';
        split.door.remove(); split.head.remove();
        split = null;
    };
    const divide = () => {
        const flexy = document.querySelector('ytd-watch-flexy'), title = flexy?.querySelector('ytd-watch-metadata'), film = flexy?.querySelector('#movie_player');
        if (!on() || !film || !title || !title.offsetHeight || document.fullscreenElement) return unsplit();
        if (flexy.hasAttribute('theater') && !tried) { tried = true; press('.ytp-size-button'); return; }
        const left = title.closest('#primary-inner') ?? title.closest('#primary');
        const below = left && childWith(left, title), top = left && childWith(left, film);
        // Built in another way than it's known: then the page stays one piece.
        if (!below || !top || below === top || flexy.hasAttribute('theater')) return unsplit();
        const right = [...flexy.querySelectorAll('#secondary')].find(e => e.offsetWidth > 100 && !left.contains(e)) ?? null;
        const talk = flexy.querySelector('ytd-comments#comments,ytd-comments');
        if (!split) {
            const make = cls => { const host = el('div'), root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet(); look.replaceSync(TALK); root.adoptedStyleSheets = [look]; host.className = cls; return [host, root]; };
            const [door, dr] = make('tsugi-door'), [head, hr] = make('tsugi-head');
            const tapped = f => e => { if (e.isTrusted || e.bench) { e.preventDefault(); e.stopPropagation(); f(); } };
            const b = el('button', 'door', el('b', '', 'コメント'), el('span', 'n'), el('p'));
            b.setAttribute('aria-label', 'コメントを横に開く'); b.addEventListener('click', tapped(() => talkTo(true)));
            const x = el('button', '', icon(PATHS.close)); x.setAttribute('aria-label', 'コメントを閉じる'); x.addEventListener('click', tapped(() => talkTo(false)));
            const h = el('div', 'head', el('span', '', el('b', '', 'コメント'), el('span', 'n')), x);
            dr.append(b); hr.append(h);
            split = { door, head, b, h, open: false, id: '' };
            document.documentElement.append(head);
            scrollTo(0, 0);
        }
        Object.assign(split, { left, below, right, talk });
        const mark = (e, n, v = '') => { if (e && e.getAttribute(`data-tsugi-${n}`) !== v) e.setAttribute(`data-tsugi-${n}`, v); };
        mark(document.documentElement, 'split', split.open ? 'talk' : 'on');
        mark(left, 'left'); mark(below, 'below'); mark(right, 'right');
        const high = Math.max(200, innerHeight - Math.max(0, left.getBoundingClientRect().top + scrollY));
        document.documentElement.style.setProperty('--tsugi-high', `${Math.round(high)}px`);
        const dark = tint(split.door); tint(split.head);
        document.documentElement.style.setProperty('--tsugi-bg', dark ? '#0f0f0f' : '#fff');
        const after = childWith(below, title);
        if (split.door.previousSibling !== after) after.after(split.door);
        split.door.style.display = talk ? 'block' : 'none';
        const id = new URLSearchParams(location.search).get('v') ?? '';
        if (id !== split.id) { split.id = id; split.open = false; below.scrollTop = 0; if (right) right.scrollTop = 0; if (talk) talk.scrollTop = 0; }
        lie();
        tell();
    };
    // Where the comments lie: over the list, or, with one column, over everything below the film.
    const lie = () => {
        const { talk, head, h, open, right, below } = split, r = (right ?? below).getBoundingClientRect();
        head.style.display = open ? 'block' : 'none';
        if (!talk) return;
        const v = open ? 'open' : 'shut';
        if (talk.getAttribute('data-tsugi-talk') !== v) talk.setAttribute('data-tsugi-talk', v);
        const want = { left: r.left, top: r.top + (open ? 48 : 0), width: r.width, height: Math.max(80, innerHeight - r.top - (open ? 48 : 0)) };
        Object.assign(h.style, { left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px` });
        const set = (x, y) => { const s = { left: `${Math.round(x)}px`, top: `${Math.round(y)}px`, width: `${Math.round(want.width)}px`, height: `${Math.round(want.height)}px` }; for (const k in s) if (talk.style[k] !== s[k]) talk.style[k] = s[k]; };
        set(want.left + (split.ox ?? 0), want.top + (split.oy ?? 0));
        // A box around it may shift what is fixed; what is measured counts.
        const got = talk.getBoundingClientRect();
        if (Math.abs(got.left - want.left) > 1.5 || Math.abs(got.top - want.top) > 1.5) { split.ox = (split.ox ?? 0) + want.left - got.left; split.oy = (split.oy ?? 0) + want.top - got.top; set(want.left + split.ox, want.top + split.oy); }
    };
    const tell = () => {
        const { talk, b, h } = split;
        const n = (talk?.querySelector('#count')?.textContent.match(/[\d,.]+\s*[万億KMk]?/) ?? [''])[0].trim();
        const one = talk?.querySelector('#content-text')?.textContent.replace(/\s+/g, ' ').trim().slice(0, 160) ?? '';
        for (const e of [b.querySelector('.n'), h.querySelector('.n')]) if (e.textContent !== n) e.textContent = n;
        const p = b.querySelector('p');
        if (p.textContent !== one) { p.textContent = one; p.style.display = one ? '' : 'none'; }
    };
    const talkTo = open => { if (!split) return; split.open = open; divide(); };

    // What stands beside the film, for the app to show, and going there.
    globalThis.tsugiNear = {
        list() {
            const seen = new Set([new URLSearchParams(location.search).get('v')]), out = [];
            for (const a of document.querySelectorAll('ytd-watch-flexy #related a[href*="/watch?v="],ytd-watch-flexy #secondary a[href*="/watch?v="]')) {
                const id = new URL(a.href).searchParams.get('v') ?? '', title = named(a);
                if (!/^[\w-]{6,20}$/.test(id) || seen.has(id) || !title) continue;
                seen.add(id);
                const card = a.closest('ytd-compact-video-renderer,yt-lockup-view-model,ytd-playlist-panel-video-renderer') ?? a;
                out.push({ id, title, length: card.textContent.match(/(?:\d{1,2}:)?\d{1,2}:\d\d/)?.[0] ?? '' });
                if (out.length === 6) break;
            }
            return out;
        },
        go(id) {
            const a = [...document.querySelectorAll('ytd-watch-flexy a[href*="/watch?v="]')].find(a => new URL(a.href).searchParams.get('v') === id);
            if (a) a.click(); else if (/^[\w-]{6,20}$/.test(id)) location.assign(`/watch?v=${id}`);
        },
    };

    let due = 0;
    const soon = () => { due ||= setInterval(() => { clearInterval(due); due = 0; settle(); divide(); }, 200); };
    new MutationObserver(soon).observe(document, { subtree: true, childList: true, attributes: true, attributeFilter: ['class'] });
    document.addEventListener('fullscreenchange', () => { state(); tick(); divide(); });
    addEventListener('resize', () => { if (dock) grow(); if (split) { split.ox = split.oy = 0; } divide(); });
    addEventListener('popstate', () => { if (dock) grow(); uncover(); });
    document.addEventListener('yt-navigate-finish', () => { if (dock) grow(); settle(); setTimeout(measure, 1500); });
    setInterval(() => { if (!document.hidden) { settle(); divide(); if (dock && !on()) grow(); } }, 1000);
    settle();
})();
