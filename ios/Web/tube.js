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
        [data-tsugi-film] #masthead-container,[data-tsugi-film] ytd-masthead{display:none!important}
        [data-tsugi-film],[data-tsugi-film] ytd-app,[data-tsugi-film] ytd-watch-flexy,[data-tsugi-film] ytd-shorts{--ytd-toolbar-height:0px!important;--ytd-masthead-height:0px!important;--ytd-watch-flexy-masthead-height:0px!important}
        [data-tsugi-film] ytd-page-manager{margin-top:0!important}
        [data-tsugi-beside] ytd-shorts .navigation-container,[data-tsugi-beside] ytd-shorts #navigation-button-up,[data-tsugi-beside] ytd-shorts #navigation-button-down{display:none!important}
        [data-tsugi-beside] ytd-shorts reel-action-bar-view-model,[data-tsugi-beside] ytd-shorts #actions:not(:has(reel-action-bar-view-model)),[data-tsugi-beside] ytd-shorts yt-reel-metapanel-view-model{zoom:var(--tsugi-zoom)!important}
        [data-tsugi-beside] ytd-shorts yt-reel-metapanel-view-model{max-width:100%!important;box-sizing:border-box!important}
        [data-tsugi-pin]{scroll-snap-type:none!important;scroll-behavior:auto!important;overflow-y:hidden!important}
        [data-tsugi-fill]{min-height:var(--tsugi-fill)!important}
        [data-tsugi-film="short"],[data-tsugi-film="short"]>body{overflow:hidden!important}
        [data-tsugi-row] ytd-masthead #center{display:none!important}
        [data-tsugi-row="find"] ytd-masthead #center{display:flex!important;flex:1 1 auto!important;max-width:none!important;margin:0 8px!important}
        [data-tsugi-row="find"] ytd-masthead #center>*{max-width:none!important}[data-tsugi-row="find"] ytd-masthead #center>yt-searchbox,[data-tsugi-row="find"] ytd-masthead #center>ytd-searchbox{flex:1!important;margin:0!important}
        [data-tsugi-row="find"] ytd-masthead #start #logo,[data-tsugi-row="find"] ytd-masthead #buttons>:not(.tsugi-find){display:none!important}
        [data-tsugi-row="find"] ytd-masthead #start,[data-tsugi-row="find"] ytd-masthead #end{min-width:0!important;flex:none!important}
        [data-tsugi-row] ytd-masthead #end{margin-left:auto!important}
        [data-tsugi-row] [data-tsugi-make]{display:none!important}[data-tsugi-row="make"] [data-tsugi-make]{display:flex!important}
        [data-tsugi-narrow] ytd-masthead #logo{width:34px!important;overflow:hidden!important;padding-right:0!important}
        [data-tsugi-narrow] ytd-masthead #country-code{display:none!important}
        [data-tsugi-chips]{position:fixed!important;margin:0!important;padding:0!important;height:56px!important;min-width:0!important;max-width:none!important;background:none!important;border:0!important;z-index:2021!important;display:flex!important;align-items:center!important;box-sizing:border-box!important}
        [data-tsugi-chips] *{min-width:0}
        [data-tsugi-chips] #chips-content,[data-tsugi-chips] #scroll-container{width:100%!important;max-width:none!important;margin:0!important;padding:0!important;background:none!important}
        [data-tsugi-chips] #scroll-container{overflow-x:auto!important;overflow-y:hidden!important;scrollbar-width:none!important;overscroll-behavior-x:contain!important;-webkit-mask-image:linear-gradient(90deg,#000 calc(100% - 30px),#0000)!important;mask-image:linear-gradient(90deg,#000 calc(100% - 30px),#0000)!important}
        [data-tsugi-chips] #chips{transform:none!important;white-space:nowrap!important;padding:0 26px 0 0!important;margin:0!important;width:max-content!important}
        [data-tsugi-chips] yt-chip-cloud-chip-renderer{margin:0 6px 0 0!important;padding:0!important}
        [data-tsugi-chips] yt-chip-cloud-chip-renderer button,[data-tsugi-chips] yt-chip-cloud-chip-renderer [class*="hipShapeChip"]{padding-left:10px!important;padding-right:10px!important}
        [data-tsugi-chips] #left-arrow,[data-tsugi-chips] #right-arrow{display:none!important}
        [data-tsugi-row="find"] [data-tsugi-chips]{visibility:hidden!important;pointer-events:none!important}
        [data-tsugi-chiprow]{height:0!important;min-height:0!important;margin:0!important;padding:0!important;border:0!important}
        [data-tsugi-onerow] #frosted-glass{height:56px!important}[data-tsugi-onerow] ytd-rich-grid-renderer>#contents{padding-top:14px!important}
        [data-tsugi-side]{padding:0!important;margin:0!important}[data-tsugi-side] [data-tsugi-left]{padding:0!important;margin:0!important}
        [data-tsugi-side] ytd-player,[data-tsugi-side] #movie_player,[data-tsugi-side] #movie_player video{border-radius:0!important}
        [data-tsugi-clear]{contain:none!important;container-type:normal!important;content-visibility:visible!important;transform:none!important;translate:none!important;scale:none!important;rotate:none!important;filter:none!important;backdrop-filter:none!important;perspective:none!important;will-change:auto!important;clip-path:none!important;clip:auto!important;mask:none!important;isolation:auto!important;opacity:1!important;z-index:auto!important;mix-blend-mode:normal!important}
        [data-tsugi-below]{flex:1 1 0!important;min-height:0!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding:0 16px 28px!important;box-sizing:border-box!important}
        [data-tsugi-right]{height:var(--tsugi-high)!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding:12px 16px 28px!important;margin-top:0!important;box-sizing:border-box!important}
        [data-tsugi-talk]{position:fixed!important;box-sizing:border-box!important;margin:0!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding:0 12px 28px!important;background:var(--tsugi-bg)!important;z-index:2005!important}
        [data-tsugi-talk="open"]{display:block!important;visibility:visible!important;opacity:1!important;max-height:none!important;max-width:none!important;min-width:0!important;min-height:0!important;transform:none!important;content-visibility:visible!important;border-radius:0!important}
        [data-tsugi-talk="shut"]{visibility:hidden!important;opacity:0!important;pointer-events:none!important}
        [data-tsugi-split="talk"] [data-tsugi-right]{visibility:hidden!important}
        [data-tsugi-going] ytd-miniplayer,[data-tsugi-going] ytd-miniplayer *{visibility:hidden!important}
        [data-tsugi-shorts] ytd-miniplayer{visibility:hidden!important;pointer-events:none!important}[data-tsugi-shorts] ytd-miniplayer *{visibility:hidden!important}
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

    // YouTube's player takes its size anew when the window's changes.
    let refitting = false;
    const refit = () => { refitting = true; try { dispatchEvent(new Event('resize')); } finally { refitting = false; } };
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
        // Nor does the player hear of the buttons that lie on it.
        for (const n of TOUCHES) host.addEventListener(n, e => e.stopPropagation());
        return u;
    };

    const toggle = () => { if (!video) return; if (video.ended) { video.currentTime = 0; video.play(); } else if (video.paused) video.play().catch(() => press('.ytp-play-button')); else video.pause(); };
    // Whether a film is live. YouTube's own sign for it is brought up to date only while its buttons
    // show, so after a change it may still speak of the film before. What the picture that was tapped
    // said about it counts more.
    const kinds = new Map(), vid = () => new URLSearchParams(location.search).get('v') ?? '';
    const live = () => {
        const k = on() ? kinds.get(vid()) : undefined;
        return k ?? (!!video && video.duration > 1e8 || !!player?.querySelector('.ytp-time-display.ytp-live'));
    };
    globalThis.tsugiLive = v => v && v === video && on() ? live() : null;
    // With another film everything that was known about the one before is dropped, the bar included.
    let film = '', stale = 0, begun = 0, loads = -1e9, leapt = -1e9;
    const fresh = () => {
        const id = on() ? vid() : '';
        if (id === film) return;
        film = id;
        [scrub, tap, stale, begun] = [null, null, id && (video ?? document.querySelector('#movie_player video'))?.currentSrc && performance.now() - loads > 1500 ? performance.now() : 0, 0];
        ui?.box.classList.remove('hold');
        tick();
    };
    // A live film starts at what is happening now, unless the address names a moment.
    const front = () => {
        if (!film || !video || video.paused || begun === -1 || stale || !live()) return;
        begun ||= performance.now();
        if (performance.now() - begun > 12000 || /[?&](t|start)=/.test(location.search)) { begun = -1; return; }
        if (video.readyState < 3) return;
        const s = video.seekable, end = s.length ? s.end(s.length - 1) : 0;
        if (!Number.isFinite(end) || end > 1e8 || end <= 0) return;
        if (end - video.currentTime < 25) { begun = -1; return; }
        // One leap may get lost while the film is only just beginning.
        if (performance.now() - leapt < 1200) return;
        leapt = performance.now();
        const b = player.querySelector('.ytp-live-badge');
        if (b && !b.disabled && b.offsetParent !== null) b.click(); else video.currentTime = end - 3;
    };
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
    // From where to where the bar goes: a live film's goes back as far as one may.
    const span = () => {
        if (!live()) return [0, video.duration < 1e8 ? video.duration : 0];
        const s = video.readyState > 1 ? video.seekable : [], n = s.length;
        return n && s.end(n - 1) < 1e8 ? [s.start(0), s.end(n - 1)] : [0, video.currentTime || 0];
    };
    const tick = () => {
        if (!ui || !video) return;
        if (stale && performance.now() - stale > 2500) stale = 0;
        const [low, high] = span(), d = stale ? 0 : high - low;
        const t = stale ? 0 : scrub ? scrub.to : video.currentTime, part = d ? Math.max(0, Math.min(1, (t - low) / d)) : 0;
        ui.time.textContent = live() ? 'ライブ' : clock(t);
        ui.length.textContent = live() || stale ? '' : ` / ${clock(d)}`;
        ui.done.style.width = ui.knob.style.left = `${part * 100}%`;
        const b = video.buffered;
        let end = 0;
        for (let i = 0; i < b.length; i++) if (b.start(i) <= t + 1) end = Math.max(end, b.end(i));
        ui.loaded.style.width = `${d ? Math.max(0, Math.min(100, (end - low) / d * 100)) : 0}%`;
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
        fresh();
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
            for (const e of ['emptied', 'loadstart', 'loadedmetadata', 'durationchange']) v.addEventListener(e, () => { if (v === video) { if (e === 'emptied' || e === 'loadstart') loads = performance.now(); stale = 0; setTimeout(tick, 60); } });
            v.addEventListener('timeupdate', () => { if (v === video) front(); });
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

    let touchedAt = -1e9, fingerAt = -1e9;
    addEventListener('touchstart', e => { if (real(e)) fingerAt = performance.now(); }, { capture: true, passive: true });
    addEventListener('touchstart', e => {
        if (!real(e)) return;
        touchedAt = performance.now();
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
        touchedAt = performance.now();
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
    // Only the button in the middle stops the film or lets it go on. YouTube's own player listens to
    // touches, pointers and clicks on all of it, each by itself, so none of them gets that far.
    let sealed = false;
    const seal = e => {
        if (!real(e)) return;
        // What began on the film ends there, wherever the finger is by then.
        const starts = /start|down/.test(e.type), film = on() && player && onFilm(e) === true;
        if (starts) sealed = film;
        if (!film && !(sealed && /end|up|cancel/.test(e.type))) return;
        e.stopPropagation();
        if (/click|mouse/.test(e.type) && e.cancelable) e.preventDefault();
        if (e.type === 'click' && !(performance.now() - touchedAt < 700)) touched(e.clientX);
    };
    const TOUCHES = ['touchstart', 'touchmove', 'touchend', 'touchcancel', 'pointerdown', 'pointerup', 'mousedown', 'mouseup', 'click', 'dblclick', 'contextmenu'];
    for (const n of TOUCHES) addEventListener(n, seal, { capture: true, passive: false });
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
        const [low, high] = span();
        scrub.to = low + part * (high - low);
        ui.at.textContent = live() ? (high - scrub.to < 5 ? 'ライブ' : `-${clock(high - scrub.to)}`) : clock(scrub.to);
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
        setTimeout(areas, 330);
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
        bare();
        scrollTo(0, 0);
        show(true);
    };

    // ---- YouTube's own small player, on the pages around ----
    // It follows the finger from the first bit on, wherever it is held, and comes to rest in the
    // corner it was let go near. The page behind it doesn't hear of that finger.

    const mini = () => {
        if (dock || on()) return null;
        const e = document.querySelector('ytd-miniplayer'), film = e?.querySelector('video');
        if (!film || film.getBoundingClientRect().width < 60) return null;
        let box = null;
        for (let x = film; x; x = x.parentElement) {
            const r = x.getBoundingClientRect();
            if (r.width > innerWidth * 0.75 || r.height > innerHeight * 0.85) break;
            if (r.width) box = x;
            if (x === e) break;
        }
        return box;
    };
    let grab = null, corner = null, dropped = -1e9;
    const offset = e => { const n = getComputedStyle(e).translate.split(' ').map(parseFloat); return [n[0] || 0, n[1] || 0]; };
    const shift = (e, x, y, ms) => {
        e.style.setProperty('transition', ms && !still() ? `translate ${ms}ms cubic-bezier(.2,.8,.3,1)` : 'none', 'important');
        e.style.setProperty('translate', `${Math.round(x)}px ${Math.round(y)}px`, 'important');
    };
    const roofOf = () => Math.max(0, document.querySelector('#masthead-container,ytd-masthead')?.getBoundingClientRect().bottom ?? 56);
    // On a film's page YouTube's own bar with the search goes, as in its app. With the film in the
    // corner, and on all other pages, it's there.
    const bare = () => {
        const root = document.documentElement, short = /^\/shorts(\/|$)/.test(location.pathname), now = short ? 'short' : on() && !dock ? '' : null;
        if (short) { watched(); fit(); }
        if (now === root.getAttribute('data-tsugi-film')) return;
        dress();
        if (short) pin(500);
        if (now === null) root.removeAttribute('data-tsugi-film'); else root.setAttribute('data-tsugi-film', now);
        if (!short) { back?.remove(); back = null; const s = document.querySelector('ytd-shorts'); if (s) { s.style.scale = s.style.transformOrigin = ''; } reel = null; }
        setTimeout(() => { refit(); if (short) fit(); });
    };
    // A Short is as high as the window without anything lying over it. YouTube counts with a window
    // that is higher than what can be seen of it; then the whole of it is made that much smaller.
    let back = null;
    const fit = () => {
        const s = document.querySelector('ytd-shorts'); if (!s || !s.offsetHeight) return;
        if (scrollY) scrollTo(0, 0);
        // Beside other pages the app shows the whole page smaller, because YouTube's pages are wide.
        // A Short needs no such width: its buttons and words are made as large as they are elsewhere.
        // Only those: were the whole Short made larger, YouTube would lay it out for a room it hasn't.
        const small = wide ? innerWidth / wide : 1;
        let z = small > 1.08 ? Math.min(3, small) : 1;
        const root = document.documentElement, was = parseFloat(s.style.scale) || 1, has = root.hasAttribute('data-tsugi-beside') && parseFloat(root.style.getPropertyValue('--tsugi-zoom')) || 1;
        const acts = [...s.querySelectorAll('reel-action-bar-view-model,ytd-reel-video-renderer #actions')].find(e => e.offsetHeight > 40);
        if (acts && z > 1) z = Math.max(1, Math.min(z, innerHeight * 0.78 / (acts.getBoundingClientRect().height / has / was)));
        if (Math.abs(z - has) > 0.03) { if (z === 1) root.style.removeProperty('--tsugi-zoom'); else root.style.setProperty('--tsugi-zoom', z.toFixed(3)); }
        root.toggleAttribute('data-tsugi-beside', z > 1);
        const high = Math.max(...[s, ...s.querySelectorAll('#shorts-container,ytd-reel-video-renderer,ytd-reel-video-renderer-cow,.reel-video-in-sequence-new')].map(e => e.offsetHeight ? e.getBoundingClientRect().height : 0)) / was;
        const k = high > innerHeight + 1 ? Math.max(0.6, innerHeight / high) : 1;
        if (Math.abs(k - was) > 0.004) Object.assign(s.style, { scale: k === 1 ? '' : String(k), transformOrigin: '50% 0' });
        // The way back, beside the film and never on it.
        const film = [...s.querySelectorAll('video')].map(v => v.getBoundingClientRect()).find(r => r.height > 100 && r.top < innerHeight / 2 && r.bottom > innerHeight / 2);
        const rail = document.querySelector('ytd-mini-guide-renderer')?.getBoundingClientRect(), left = (rail?.width && rail.left > -5 && rail.width < 120 ? rail.right : 0) + 10;
        if (!back) {
            back = el('div', 'tsugi-back');
            const root = back.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
            look.replaceSync(':host{all:initial;position:fixed;top:10px;z-index:2100}button{all:unset;display:grid;place-items:center;width:44px;height:44px;border-radius:50%;background:var(--g);cursor:pointer;-webkit-tap-highlight-color:transparent}button:active{opacity:.6}svg{width:24px;height:24px;fill:var(--fg)}');
            root.adoptedStyleSheets = [look];
            const b = el('button', '', icon('M20 11H7.8l5.6-5.6L12 4l-8 8 8 8 1.4-1.4L7.8 13H20z'));
            b.setAttribute('aria-label', '戻る');
            b.addEventListener('click', e => {
                if (!real(e)) return;
                e.preventDefault(); e.stopPropagation();
                const from = location.href;
                if (history.length > 1) history.back();
                setTimeout(() => { if (location.href === from) location.assign('/'); }, 900);
            });
            root.append(b);
        }
        if (!back.isConnected) document.documentElement.append(back);
        tint(back);
        back.style.left = `${left}px`;
        back.style.display = film && film.left < left + 50 ? 'none' : '';
    };

    // The Short that is being watched stays the one, whatever happens to the size of the page. All of
    // them stand in one long column: with another height the old place in it belongs to another one.
    let wide = 0, reel = null, pinned = 0;
    const scroller = e => { for (let x = e.parentElement; x; x = x.parentElement) if (/auto|scroll/.test(getComputedStyle(x).overflowY) || x.hasAttribute('data-tsugi-pin')) return x; return null; };
    // The one that takes up most of the window. Its upper edge needn't be at the window's: the height
    // may just have changed.
    const watched = () => {
        if (pinned || !/^\/shorts(\/|$)/.test(location.pathname)) return;
        let most = innerHeight * 0.5;
        for (const e of document.querySelectorAll('ytd-shorts ytd-reel-video-renderer,ytd-shorts ytd-reel-video-renderer-cow,ytd-shorts .reel-video-in-sequence-new')) {
            const r = e.getBoundingClientRect(), seen = Math.min(r.bottom, innerHeight) - Math.max(r.top, 0);
            if (r.height > 100 && seen > most) { most = seen; reel = e; }
        }
    };
    let free = null;
    const pin = (ms = 1600) => {
        if (!reel?.isConnected) return;
        const box = scroller(reel); if (!box) return;
        const first = !pinned, me = reel;
        pinned = Math.max(pinned, performance.now() + ms);
        const put = () => {
            if (!me.isConnected) return;
            // While the heights don't fit each other yet it fills the window alone: of no other one
            // is ever so much seen that YouTube would take it for the one that is watched.
            const high = `${Math.ceil(box.clientHeight)}px`;
            if (me.style.getPropertyValue('--tsugi-fill') !== high) me.style.setProperty('--tsugi-fill', high);
            const s = me.closest('ytd-shorts')?.style, off = (me.getBoundingClientRect().top - box.getBoundingClientRect().top) / ((parseFloat(s?.scale) || 1) * (parseFloat(s?.zoom) || 1));
            if (Math.abs(off) > 0.8) box.scrollTop += off;
        };
        if (!first) return put();
        put();
        box.setAttribute('data-tsugi-pin', '');
        me.setAttribute('data-tsugi-fill', '');
        // Told of a new height before anybody looks which one is on the screen now. A picture later
        // YouTube would already have gone on to the one that stands at the old place.
        const eye = new ResizeObserver(put);
        for (const e of [box, ...me.parentElement.children]) eye.observe(e);
        box.addEventListener('scroll', put);
        let wait = 0;
        const go = () => {
            put();
            const left = pinned - performance.now();
            if (left > 0 && me.isConnected) return wait = setTimeout(go, Math.min(left + 5, 250));
            pinned = 0;
            free = null;
            eye.disconnect();
            box.removeEventListener('scroll', put);
            me.removeAttribute('data-tsugi-fill');
            me.style.removeProperty('--tsugi-fill');
            box.removeAttribute('data-tsugi-pin');
        };
        free = () => { clearTimeout(wait); pinned = 1; go(); };
        go();
    };
    // Whoever wants to go on to the next one isn't held back.
    for (const n of ['touchstart', 'wheel', 'keydown']) addEventListener(n, e => { if (e.isTrusted) free?.(); }, { capture: true, passive: true });
    document.addEventListener('scrollend', watched, true);

    // ---- One row at the top ----
    // The mark, the subjects ("all", "games"), and the buttons in one row, which leaves more room
    // for the films. What is YouTube's stays YouTube's and is only shown at another place; where that
    // doesn't work out, the page stays as it was.

    let find = null, gaveUp = '';
    const row = () => {
        const root = document.documentElement, head = document.querySelector('ytd-masthead'), start = head?.querySelector('#start'), end = head?.querySelector('#end'), center = head?.querySelector('#center');
        const chips = first(document, 'ytd-page-manager>:not([hidden]) ytd-feed-filter-chip-bar-renderer #chips-wrapper', 'ytd-page-manager>:not([hidden]) ytd-search-header-renderer yt-chip-cloud-renderer', 'ytd-page-manager>:not([hidden]) ytd-search yt-chip-cloud-renderer');
        const off = () => { for (const e of document.querySelectorAll('[data-tsugi-chips],[data-tsugi-chiprow]')) { e.removeAttribute('data-tsugi-chips'); e.removeAttribute('data-tsugi-chiprow'); for (const s of ['left', 'top', 'width']) e.style[s] = ''; } root.removeAttribute('data-tsugi-onerow'); };
        if (root.hasAttribute('data-tsugi-film') || !start || !end || !center || head.getBoundingClientRect().height < 40) { if (root.hasAttribute('data-tsugi-row')) { root.removeAttribute('data-tsugi-row'); off(); } return; }
        dress();
        if (!root.hasAttribute('data-tsugi-row')) root.setAttribute('data-tsugi-row', 'on');
        const buttons = end.querySelector('#buttons') ?? end;
        for (const e of buttons.children) {
            const make = !e.matches('.tsugi-find') && /^(作成|Create)$/i.test((e.textContent || e.querySelector('[aria-label]')?.getAttribute('aria-label') || '').trim());
            if (make !== e.hasAttribute('data-tsugi-make')) e.toggleAttribute('data-tsugi-make', make);
        }
        if (!find) {
            const host = el('div', 'tsugi-find'), r = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
            look.replaceSync(':host{all:initial;display:inline-block;flex:none}button{all:unset;display:flex;align-items:center;gap:8px;height:40px;min-width:40px;justify-content:center;border-radius:20px;cursor:pointer;color:var(--fg);font:15px -apple-system,system-ui,sans-serif;-webkit-tap-highlight-color:transparent}button.said{background:var(--g);padding:0 14px 0 10px;max-width:220px;box-sizing:border-box;justify-content:flex-start;margin-right:6px}button:active{opacity:.6}span{overflow:hidden;white-space:nowrap;text-overflow:ellipsis}span:empty{display:none}svg{width:24px;height:24px;fill:var(--fg);flex:none}');
            r.adoptedStyleSheets = [look];
            const b = el('button', '', icon('M10.5 3a7.5 7.5 0 0 1 5.9 12.1l4.6 4.6-1.4 1.4-4.6-4.6A7.5 7.5 0 1 1 10.5 3zm0 2a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11z'), el('span'));
            b.addEventListener('click', e => { if (!real(e)) return; e.preventDefault(); e.stopPropagation(); seek(root.getAttribute('data-tsugi-row') !== 'find'); });
            r.append(b);
            find = { host, b, glass: b.querySelector('path').getAttribute('d') };
        }
        const me = [...buttons.children].reverse().find(e => e.matches('ytd-topbar-menu-button-renderer') || e.querySelector('#avatar-btn')) ?? null;
        if (find.host.parentElement !== buttons || (me && find.host.nextElementSibling !== me)) buttons.insertBefore(find.host, me);
        const finding = root.getAttribute('data-tsugi-row') === 'find', words = finding || !location.pathname.startsWith('/results') ? '' : (new URLSearchParams(location.search).get('search_query') ?? '');
        find.b.className = words ? 'said' : '';
        if (find.b.lastChild.textContent !== words) find.b.lastChild.textContent = words;
        find.b.querySelector('path').setAttribute('d', finding ? PATHS.close : find.glass);
        find.b.setAttribute('aria-label', finding ? '検索を閉じる' : '検索');
        tint(find.host);
        const at = location.pathname + innerWidth;
        if (gaveUp && gaveUp !== at) gaveUp = '';
        if (!chips || gaveUp) { if (root.hasAttribute('data-tsugi-onerow')) off(); return; }
        for (const e of document.querySelectorAll('[data-tsugi-chips]')) if (e !== chips) { e.removeAttribute('data-tsugi-chips'); for (const s of ['left', 'top', 'width']) e.style[s] = ''; }
        const last = start.querySelector('#logo') ?? start.lastElementChild ?? start;
        const place = () => {
            const l = Math.max(last.getBoundingClientRect().right, start.querySelector('#guide-button')?.getBoundingClientRect().right ?? 0) + 14, r = Math.min(...[...buttons.children].filter(e => e.offsetWidth).map(e => e.getBoundingClientRect().left), innerWidth) - 10;
            return [l, r - l];
        };
        let [x, w] = place();
        const narrow = root.hasAttribute('data-tsugi-narrow');
        if (!finding && (narrow ? w > 420 : w < 300)) { root.toggleAttribute('data-tsugi-narrow', !narrow); [x, w] = place(); }
        if (finding) return;
        chips.setAttribute('data-tsugi-chips', '');
        const bar = chips.closest('ytd-feed-filter-chip-bar-renderer') ?? chips.parentElement;
        if (bar !== chips) bar.setAttribute('data-tsugi-chiprow', '');
        root.setAttribute('data-tsugi-onerow', '');
        const y = head.getBoundingClientRect().top;
        const set = (a, b) => { const s = { left: `${Math.round(a)}px`, top: `${Math.round(b)}px`, width: `${Math.round(Math.max(60, w))}px` }; for (const k in s) if (chips.style[k] !== s[k]) chips.style[k] = s[k]; };
        const old = [parseFloat(chips.style.left) || x, parseFloat(chips.style.top) || y];
        set(...old);
        const got = chips.getBoundingClientRect();
        if (Math.abs(got.left - x) > 1.5 || Math.abs(got.top - y) > 1.5) set(old[0] + x - got.left, old[1] + y - got.top);
        // Is it really to be seen and pressed there?
        if (document.querySelector('ytd-popup-container tp-yt-iron-dropdown:not([aria-hidden="true"]),tp-yt-app-drawer[opened],tp-yt-paper-dialog[opened]') || cover) return;
        const hit = document.elementFromPoint(x + Math.min(40, w / 2), y + 28);
        if (hit && !chips.contains(hit)) {
            if (!chips.closest('[data-tsugi-clear]')) { for (let e = chips.parentElement; e; e = e.parentElement) e.setAttribute('data-tsugi-clear', ''); set(x, y); if (chips.contains(document.elementFromPoint(x + Math.min(40, w / 2), y + 28))) return; }
            gaveUp = at; off();
        }
    };
    const seek = open => {
        const root = document.documentElement;
        root.setAttribute('data-tsugi-row', open ? 'find' : 'on');
        const input = document.querySelector('ytd-masthead #center input');
        if (open) { input?.focus(); input?.select?.(); } else input?.blur();
        row();
    };
    addEventListener('pointerdown', e => {
        const row = document.documentElement.getAttribute('data-tsugi-row');
        if (!real(e) || row !== 'find' && row !== 'make') return;
        if (e.composedPath().some(x => x instanceof Element && x.matches('ytd-masthead,.tsugi-find,ytd-popup-container,tp-yt-iron-dropdown,[class*="earchboxComponentSuggestions"],.sbdd_a,[role="listbox"]'))) return;
        seek(false);
    }, true);
    // Uploading stands in the person's own menu.
    const maker = () => {
        const own = document.querySelector('ytd-popup-container ytd-multi-page-menu-renderer ytd-active-account-header-renderer'), menu = own?.closest('ytd-multi-page-menu-renderer'), make = document.querySelector('[data-tsugi-make]');
        if (!menu || !make || !menu.offsetHeight || menu.querySelector('.tsugi-make')) return;
        const host = el('div', 'tsugi-make'), r = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
        look.replaceSync(':host{all:initial;display:block}button{all:unset;display:flex;align-items:center;gap:16px;width:100%;height:40px;padding:0 16px;box-sizing:border-box;cursor:pointer;color:var(--fg);font:14px -apple-system,system-ui,sans-serif}button:active{background:var(--g)}svg{width:24px;height:24px;fill:var(--fg)}');
        r.adoptedStyleSheets = [look];
        const b = el('button', '', icon('M11 4h2v7h7v2h-7v7h-2v-7H4v-2h7z'), '作成');
        b.addEventListener('click', e => {
            if (!real(e)) return;
            document.documentElement.setAttribute('data-tsugi-row', 'make');
            setTimeout(() => (make.querySelector('button,a,yt-icon-button') ?? make).click(), 60);
        });
        r.append(b); tint(host);
        (own.closest('#header') ?? own).after(host);
    };
    // The corner stays the same one when YouTube lays the small player out anew.
    const keep = ms => {
        const m = corner && !grab && mini();
        if (!m) return;
        const r = m.getBoundingClientRect(), [x, y] = offset(m), left = r.left - x, top = r.top - y;
        const to = [(corner[0] ? innerWidth - 16 - r.width : 16) - left, (corner[1] ? innerHeight - 16 - r.height : roofOf() + 12) - top];
        if (Math.abs(to[0] - x) > 1 || Math.abs(to[1] - y) > 1) shift(m, ...to, ms);
    };
    const hold = e => {
        if (!real(e)) return;
        const type = e.type;
        if (type === 'touchstart') {
            const p = e.touches[0], m = e.touches.length === 1 ? mini() : null;
            grab = m && e.composedPath().includes(m) ? { m, x: p.clientX, y: p.clientY, from: offset(m), moved: false, v: [0, 0], last: [p.clientX, p.clientY, performance.now()] } : null;
            if (grab) e.stopPropagation();
            return;
        }
        if (!grab) {
            if (performance.now() - dropped < 500 && /click|pointer|mouse/.test(type) && mini()?.contains(e.target)) { e.stopPropagation(); if (e.cancelable) e.preventDefault(); }
            return;
        }
        // Clicks that come of a mere tap are YouTube's; everything else about this finger isn't.
        if (!/click|mouse/.test(type)) e.stopPropagation();
        if (type === 'touchmove') {
            if (e.cancelable) e.preventDefault();
            const p = e.touches[0], dx = p.clientX - grab.x, dy = p.clientY - grab.y, now = performance.now(), dt = Math.max(1, now - grab.last[2]);
            if (!grab.moved && Math.hypot(dx, dy) < 5) return;
            grab.moved = true;
            grab.v = [0, 1].map(i => 0.6 * grab.v[i] + 0.4 * ([p.clientX, p.clientY][i] - grab.last[i]) / dt);
            grab.last = [p.clientX, p.clientY, now];
            shift(grab.m, grab.from[0] + dx, grab.from[1] + dy, 0);
        } else if (type === 'touchend' || type === 'touchcancel') {
            const g = grab;
            grab = null;
            if (!g.moved) return;
            if (e.cancelable) e.preventDefault();
            dropped = performance.now();
            const r = g.m.getBoundingClientRect();
            corner = [r.left + r.width / 2 + g.v[0] * 160 > innerWidth / 2, r.top + r.height / 2 + g.v[1] * 160 > innerHeight / 2];
            keep(280);
            setTimeout(areas, 320);
        }
    };
    for (const n of ['touchstart', 'touchmove', 'touchend', 'touchcancel', 'pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mouseup', 'click']) addEventListener(n, hold, { capture: true, passive: false });

    // While a Short is watched the small player is out of sight and its film waits; back on the other
    // pages it is there again, at the same place, and goes on if it was playing.
    let waiting = null, played = -1e9;
    document.addEventListener('timeupdate', e => { if (e.target.closest?.('ytd-miniplayer') && !e.target.paused) played = performance.now(); }, true);
    const shorts = () => {
        const now = /^\/shorts(\/|$)/.test(location.pathname), root = document.documentElement;
        if (now !== root.hasAttribute('data-tsugi-shorts')) { dress(); root.toggleAttribute('data-tsugi-shorts', now); areas(); }
        if (now) {
            const v = document.querySelector('ytd-miniplayer video');
            if (v && waiting?.v !== v) waiting = { v, go: !v.paused || performance.now() - played < 700 };
            if (v && !v.paused) v.pause();
        } else if (waiting) {
            const { v, go } = waiting;
            waiting = null;
            if (go && v.isConnected && v.closest('ytd-miniplayer')) v.play().catch(() => {});
            keep(0);
        }
    };

    // Tsugi itself is told where a finger belongs to a film, so that pulling the page to load it anew
    // is out of the question from the first moment on, and, on the small one, moving the page as well.
    let told = '[]';
    const areas = () => {
        const out = [], add = (e, whole) => { const r = e?.getBoundingClientRect(); if (r && r.width > 60 && r.height > 40) out.push([whole, r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight].map(n => Math.round(n * 1000) / 1000)); };
        if (dock) add(dock.f, 1); else if (on()) { if (player?.isConnected) add(player, 0); } else if (!document.documentElement.hasAttribute('data-tsugi-shorts')) add(mini(), 1);
        // Where a page has columns or films that move by themselves, pulling down is never meant for all of it.
        if (split || document.documentElement.getAttribute('data-tsugi-film') === 'short') out.push([0, 0, 0, 1, 1]);
        const s = JSON.stringify(out);
        if (s !== told) { told = s; webkit.messageHandlers.tsugi.postMessage({ t: 'hands', at: out }).catch(() => {}); }
    };
    let rolling = 0;
    addEventListener('scroll', () => { rolling ||= setTimeout(() => { rolling = 0; areas(); }, 90); }, { capture: true, passive: true });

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
        document.documentElement.removeAttribute('data-tsugi-going');
        c.page.classList.add('away');
        setTimeout(() => c.host.remove(), 180);
    };
    globalThis.tsugiOpened = (a, id) => {
        if (!/^[\w-]{6,20}$/.test(id) || !document.body) return;
        measure();
        uncover();
        // What the picture says: its length, or that it is live now.
        const card = a.closest('ytd-rich-item-renderer,ytd-video-renderer,ytd-compact-video-renderer,yt-lockup-view-model,ytd-grid-video-renderer,ytd-playlist-panel-video-renderer') ?? a;
        const signs = [...card.querySelectorAll('.badge-style-type-live-now,.badge-style-type-live-now-alternate,ytd-thumbnail-overlay-time-status-renderer,yt-thumbnail-badge-view-model,.yt-badge-shape--thumbnail-live,.ytBadgeShapeThumbnailLive,.badge-shape-wiz__text,.ytBadgeShapeText,.yt-badge-shape__text')];
        if (signs.some(e => /badge.*live/i.test(e.className) || e.getAttribute('overlay-style') === 'LIVE' || /^\s*(ライブ(配信中)?|LIVE( NOW)?)\s*$/i.test(e.textContent))) kinds.set(id, true);
        else if (signs.some(e => /^\s*(\d+:)?\d{1,2}:\d\d\s*$/.test(e.textContent))) kinds.set(id, false);
        else kinds.delete(id);
        const again = on(), title = named(a), old = again ? video : document.querySelector('ytd-miniplayer video');
        const top = 0;
        const u = usual?.wide === innerWidth ? usual : (() => {
            const two = innerWidth >= 1000, w = innerWidth - (two ? 402 : 0);
            return { v: [0, 0, w, w * 9 / 16], h: [16, w * 9 / 16 + 12, w - 32], s: two ? [w + 16, 12, 402] : null };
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
        document.documentElement.setAttribute('data-tsugi-going', '');
        dress();
        // What played stops at once, as in the app.
        const was = old && !old.paused;
        if (was) old.pause();
        if (dock) grow();
        const from = location.href, since = performance.now();
        let there = 0;
        const c = cover = { host, page, watch: setInterval(() => {
            const now = performance.now(), moved = location.href !== from, v = document.querySelector('#movie_player video');
            if (moved && document.querySelector('ytd-watch-metadata h1,#title h1')) there ||= now;
            const playing = v && !v.paused && v.readyState > 2 && (v.currentSrc || v.srcObject) && moved && !stale;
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
        .say{position:fixed;display:none;flex-direction:column;align-items:center;gap:14px;padding:28px 20px;box-sizing:border-box;text-align:center;z-index:2006}
        .say.on{display:flex}.say button{background:var(--g);border-radius:18px;padding:8px 18px;font-weight:600;display:none}.say.stuck button{display:block}
        .say i{width:26px;height:26px;border-radius:50%;border:3px solid var(--g);border-top-color:var(--fg);animation:s .9s linear infinite}.say.stuck i{display:none}@keyframes s{to{transform:rotate(1turn)}}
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
        home();
        for (const n of ['left', 'below', 'right', 'talk', 'side', 'clear']) for (const e of document.querySelectorAll(`[data-tsugi-${n}]`)) e.removeAttribute(`data-tsugi-${n}`);
        document.documentElement.removeAttribute('data-tsugi-split');
        for (const e of [split.talk, split.about]) if (e) for (const s of ['left', 'top', 'width', 'height']) e.style[s] = '';
        if (split.top) split.top.style.minHeight = '';
        split.door.remove(); split.head.remove(); split.stub.remove();
        split = null;
        setTimeout(() => refit());
    };
    // Where the comments were before they had to be taken out of their place.
    const home = () => { if (split?.home) { split.home.replaceWith(split.talk); split.home = null; } };
    const divide = () => {
        const flexy = document.querySelector('ytd-watch-flexy'), title = flexy?.querySelector('ytd-watch-metadata'), film = flexy?.querySelector('#movie_player');
        if (!on() || !film || !title || !title.offsetHeight || document.fullscreenElement) return unsplit();
        if (flexy.hasAttribute('theater') && !tried) { tried = true; press('.ytp-size-button'); return; }
        const left = title.closest('#primary-inner') ?? title.closest('#primary');
        const below = left && childWith(left, title), top = left && childWith(left, film);
        // Built in another way than it's known: then the page stays one piece.
        if (!below || !top || below === top || flexy.hasAttribute('theater')) return unsplit();
        const right = [...flexy.querySelectorAll('#secondary')].find(e => e.offsetWidth > 100 && !left.contains(e)) ?? null;
        const talk = split?.home ? split.talk : flexy.querySelector('ytd-comments#comments,ytd-comments');
        const about = right && !paned ? title.querySelector('#description') : null, was = !split;
        if (!split) {
            const make = cls => { const host = el('div'), root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet(); look.replaceSync(TALK); root.adoptedStyleSheets = [look]; host.className = cls; return [host, root]; };
            const [door, dr] = make('tsugi-door'), [head, hr] = make('tsugi-head');
            const tapped = f => e => { if (e.isTrusted || e.bench) { e.preventDefault(); e.stopPropagation(); f(); } };
            const b = el('button', 'door', el('b', '', 'コメント'), el('span', 'n'), el('p'));
            b.setAttribute('aria-label', 'コメントを横に開く'); b.addEventListener('click', tapped(() => talkTo(true)));
            const x = el('button', '', icon(PATHS.close)); x.setAttribute('aria-label', 'コメントを閉じる'); x.addEventListener('click', tapped(() => talkTo(false)));
            const h = el('div', 'head', el('span', '', el('b', '', 'コメント'), el('span', 'n')), x);
            const again = el('button', '', 'もう一度読み込む'), say = el('div', 'say', el('i'), el('span'), again);
            again.addEventListener('click', tapped(() => { split.since = performance.now(); if (split.tries++) location.assign(`/watch?v=${vid()}&t=${Math.floor(video?.currentTime || 0)}s`); else { kick(); lie(); } }));
            // What stands where the description was, while that is on the right.
            const [stub, sr] = make('tsugi-stub'), s = el('button', 'door', el('b', '', '概要'), el('p', '', '右に出しています'));
            s.addEventListener('click', tapped(() => talkTo(false)));
            dr.append(b); hr.append(h, say); sr.append(s);
            split = { door, head, stub, b, h, say, open: '', id: '', tries: 0, since: 0 };
            document.documentElement.append(head);
            scrollTo(0, 0);
        }
        Object.assign(split, { left, below, right, talk, about, top });
        if (split.open === 'about' && !about) split.open = '';
        const mark = (e, n, v = '') => { if (e && e.getAttribute(`data-tsugi-${n}`) !== v) e.setAttribute(`data-tsugi-${n}`, v); };
        mark(document.documentElement, 'split', split.open ? 'talk' : 'on');
        mark(left, 'left'); mark(below, 'below'); mark(right, 'right'); mark(left.closest('#primary') ?? left, 'side');
        const high = Math.max(200, innerHeight - Math.max(0, left.getBoundingClientRect().top + scrollY));
        document.documentElement.style.setProperty('--tsugi-high', `${Math.round(high)}px`);
        const dark = tint(split.door); tint(split.head);
        document.documentElement.style.setProperty('--tsugi-bg', dark ? '#0f0f0f' : '#fff');
        tint(split.stub);
        // The room kept for the film may be smaller than the film: the title then lay behind it.
        if (!dock) {
            const f = film.getBoundingClientRect().height, r = top.getBoundingClientRect();
            if (f > 100 && (film.getBoundingClientRect().bottom > r.bottom + 1 || split.top?.style.minHeight)) { const v = `${Math.round(f)}px`; if (top.style.minHeight !== v) top.style.minHeight = v; }
        } else if (top.style.minHeight) top.style.minHeight = '';
        const after = childWith(below, title);
        if (split.door.previousSibling !== after) after.after(split.door);
        split.door.style.display = talk ? 'block' : 'none';
        const id = new URLSearchParams(location.search).get('v') ?? '';
        if (id !== split.id) { split.id = id; split.open = ''; split.from = performance.now(); split.tries = 0; split.told = false; if (right) right.scrollTop = 0; if (talk) talk.scrollTop = 0; }
        // It opens at the title, whatever YouTube scrolls to while it is being put together.
        if (performance.now() - split.from < 4000 && !(fingerAt > split.from) && below.scrollTop) below.scrollTop = 0;
        lie();
        tell();
        if (was) setTimeout(() => refit());
    };
    // Where the comments lie: over the list, or, with one column, over everything below the film.
    const lie = () => {
        const { head, h, open, right, below, about, stub, say } = split, r = (right ?? below).getBoundingClientRect();
        head.style.display = open ? 'block' : 'none';
        h.querySelector('b').textContent = open === 'about' ? '概要' : 'コメント';
        h.querySelector('.n').style.display = open === 'about' ? 'none' : '';
        const mark = (e, v) => { if (e && e.getAttribute('data-tsugi-talk') !== v) { if (v) e.setAttribute('data-tsugi-talk', v); else if (e.hasAttribute('data-tsugi-talk')) { e.removeAttribute('data-tsugi-talk'); for (const s of ['left', 'top', 'width', 'height']) e.style[s] = ''; } } };
        mark(split.talk, open === 'talk' ? 'open' : 'shut'); mark(about, open === 'about' ? 'open' : null);
        if (open === 'about') { if (stub.previousSibling !== about) about.after(stub); } else stub.remove();
        const talk = open === 'about' ? about : split.talk;
        if (!open) { say.className = 'say'; for (const e of document.querySelectorAll('[data-tsugi-clear]')) e.removeAttribute('data-tsugi-clear'); split.ox = split.oy = 0; }
        if (!talk) return;
        const want = { left: r.left, top: r.top + (open ? 48 : 0), width: r.width, height: Math.max(80, innerHeight - r.top - (open ? 48 : 0)) };
        Object.assign(h.style, { left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px` });
        const set = (x, y) => { const s = { left: `${Math.round(x)}px`, top: `${Math.round(y)}px`, width: `${Math.round(want.width)}px`, height: `${Math.round(want.height)}px` }; for (const k in s) if (talk.style[k] !== s[k]) talk.style[k] = s[k]; };
        set(want.left + (split.ox ?? 0), want.top + (split.oy ?? 0));
        // A box around it may shift what is fixed; what is measured counts.
        const got = talk.getBoundingClientRect();
        if (Math.abs(got.left - want.left) > 1.5 || Math.abs(got.top - want.top) > 1.5) { split.ox = (split.ox ?? 0) + want.left - got.left; split.oy = (split.oy ?? 0) + want.top - got.top; set(want.left + split.ox, want.top + split.oy); }
        if (!open || cover) return;
        // A box around it may also cut it off, or lie over it: then it's there and nobody sees it.
        // First those boxes are kept from doing so; if that doesn't help, it is taken out of them.
        const seen = () => [0.1, 0.5, 0.9].some(k => { const e = document.elementFromPoint(want.left + want.width / 2, want.top + want.height * k); return e && (talk.contains(e) || e === head); });
        if (!seen()) {
            split.way = 1;
            for (let e = talk.parentElement; e; e = e.parentElement) e.setAttribute('data-tsugi-clear', '');
            split.ox = split.oy = 0; set(want.left, want.top);
        }
        if (!seen() && open === 'talk' && !split.home) {
            split.way = 2;
            split.home = document.createComment('');
            talk.before(split.home);
            (document.querySelector('ytd-app') ?? document.body).append(talk);
            if (!seen()) document.documentElement.append(talk);
        }
        if (open !== 'talk') { say.className = 'say'; return; }
        // Something is always said: that they are on their way, or that they don't come.
        const n = talk.querySelectorAll('ytd-comment-thread-renderer,#content-text').length, now = performance.now();
        const words = [...talk.querySelectorAll('ytd-message-renderer,#message')].some(e => e.offsetHeight && e.textContent.trim());
        const late = now - split.since;
        if (!n && !words && late > 3500 && !split.kicked) { split.kicked = true; kick(); }
        const stuck = late > 10000;
        say.className = n || words ? 'say' : stuck ? 'say on stuck' : 'say on';
        say.querySelector('span').textContent = stuck ? 'コメントが届きません' : 'コメントを読み込んでいます';
        Object.assign(say.style, { left: `${want.left}px`, top: `${want.top}px`, width: `${want.width}px` });
        if (!split.told && (n || words || stuck)) { split.told = true; native.postMessage({ t: 'talk', way: split.way ?? 0, n: words && !n ? -1 : n, late: Math.round(late / 1000), again: !!split.kicked }).catch(() => {}); }
    };
    // YouTube fetches the comments when their place comes into sight. That is told to it anew.
    const kick = () => {
        const talk = split?.talk; if (!talk) return;
        for (const c of talk.querySelectorAll('ytd-continuation-item-renderer')) { c.style.setProperty('display', 'none', 'important'); setTimeout(() => c.style.removeProperty('display'), 80); }
        talk.scrollTop = 1;
        setTimeout(() => { talk.scrollTop = 0; for (const e of [window, document, talk]) e.dispatchEvent(new Event('scroll')); refit(); }, 160);
    };
    const tell = () => {
        const { talk, b, h } = split;
        if (split.open === 'about' && [...document.querySelectorAll('ytd-watch-flexy #secondary ytd-engagement-panel-section-list-renderer')].some(e => /EXPANDED/.test(e.getAttribute('visibility') ?? '') && !split.panels?.has(e))) talkTo('');
        const n = (talk?.querySelector('#count')?.textContent.match(/[\d,.]+\s*[万億KMk]?/) ?? [''])[0].trim();
        const one = talk?.querySelector('#content-text')?.textContent.replace(/\s+/g, ' ').trim().slice(0, 160) ?? '';
        for (const e of [b.querySelector('.n'), h.querySelector('.n')]) if (e.textContent !== n) e.textContent = n;
        const p = b.querySelector('p');
        if (p.textContent !== one) { p.textContent = one; p.style.display = one ? '' : 'none'; }
    };
    const talkTo = open => {
        if (!split) return;
        open = open === true ? 'talk' : open || '';
        const about = split.about, was = split.open;
        if (was === 'about' && open !== 'about' && about?.isConnected) { const c = about.querySelector('#collapse'); if (c?.offsetHeight) c.click(); }
        Object.assign(split, { open, since: performance.now(), kicked: false, tries: 0, told: open !== 'talk' });
        if (open) { split.ox = split.oy = 0; }
        if (open === 'about') split.panels = new Set([...document.querySelectorAll('ytd-watch-flexy #secondary ytd-engagement-panel-section-list-renderer')].filter(e => /EXPANDED/.test(e.getAttribute('visibility') ?? '')));
        divide();
        if (open === 'about') { split.about.scrollTop = 0; setTimeout(() => { const x = split?.open === 'about' && split.about?.querySelector('#expand'); if (x && x.offsetHeight) x.click(); }, 250); }
        for (const ms of [300, 1000]) setTimeout(() => { if (split?.open === open) divide(); }, ms);
    };
    // The words about the film open on the right as well, unless pages stand side by side.
    let paned = false;
    globalThis.tsugiTalk = open => talkTo(open);
    globalThis.tsugiPaned = (on, w = 0) => { wide = w; if (document.documentElement.getAttribute('data-tsugi-film') === 'short') { fit(); pin(); } if (on === paned) return; paned = on; divide(); };
    addEventListener('click', e => {
        if (!real(e) || !split?.about || split.open === 'about' || !split.about.contains(e.target)) return;
        const pressed = e.composedPath().find(x => x instanceof Element && x.matches('a[href],button,[role="button"],tp-yt-paper-button'));
        if (pressed && split.about.contains(pressed) && !pressed.closest('#expand')) return;
        setTimeout(() => talkTo('about'), 0);
    }, true);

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
    const soon = () => { due ||= setInterval(() => { clearInterval(due); due = 0; settle(); bare(); row(); maker(); divide(); shorts(); keep(0); areas(); }, 200); };
    new MutationObserver(soon).observe(document, { subtree: true, childList: true, attributes: true, attributeFilter: ['class'] });
    document.addEventListener('fullscreenchange', () => { state(); tick(); divide(); });
    addEventListener('resize', () => { if (refitting) return; if (document.documentElement.getAttribute('data-tsugi-film') === 'short') { fit(); pin(); } if (dock) grow(); setTimeout(() => { keep(0); areas(); }, 300); if (split) { split.ox = split.oy = 0; } row(); divide(); });
    addEventListener('popstate', () => { if (dock) grow(); uncover(); shorts(); });
    document.addEventListener('yt-navigate-start', () => setTimeout(shorts));
    document.addEventListener('yt-navigate-finish', () => { if (dock) grow(); bare(); if (document.documentElement.getAttribute('data-tsugi-row')) document.documentElement.setAttribute('data-tsugi-row', 'on'); row(); shorts(); keep(0); settle(); divide(); areas(); setTimeout(measure, 1500); });
    setInterval(() => { if (!document.hidden) { settle(); bare(); row(); maker(); divide(); if (dock && !on()) grow(); shorts(); keep(0); areas(); } }, 1000);
    bare();
    settle();
})();
