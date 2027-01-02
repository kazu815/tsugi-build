// The videos of a page, in every frame, in Tsugi's own world. Says which one plays and does what
// the speed ring and the small-window button ask for.
(() => {
    'use strict';
    if (globalThis.tsugiVideo) return;
    const native = webkit.messageHandlers.tsugi;
    const known = new Set();
    // `wished` is the site's speed, kept by the app and handed to every next film. A live one has
    // its own, which is never kept.
    let quiet = false, main = null, wished = 0, mine = 0, tapped = -1e9, aimed = null, last = '';
    const own = new WeakMap(), begun = new WeakMap(), halted = new WeakMap();

    // One that repeats, because WebKit weighs short timers when it tells a tap from pointing.
    const later = (f, ms) => { const i = setInterval(() => { clearInterval(i); f(); }, ms); return i; };

    const find = root => {
        for (const v of root.querySelectorAll('video,audio')) meet(v);
        for (const e of root.querySelectorAll('*')) if (e.shadowRoot) find(e.shadowRoot);
    };
    // Sound without a picture has no size, and plays along in the list all the same.
    const size = v => { const r = v.getBoundingClientRect(); return r.width * r.height; };
    // The one that plays with sound counts most, then the largest.
    const pick = () => {
        let best = null, most = 0;
        for (const v of known) {
            if (!v.isConnected && v.webkitPresentationMode !== 'picture-in-picture') { known.delete(v); continue; }
            if (!v.currentSrc && !v.srcObject && v.readyState === 0) continue;
            const s = size(v);
            const n = (s < 12000 && v.webkitPresentationMode !== 'picture-in-picture' ? 0.01 : 1) * (s + 1) * (v.localName === 'audio' && v.paused ? 0 : 1) * (v.paused ? 1 : 4) * (v.muted ? 1 : 2);
            if (n > most) { most = n; best = v; }
        }
        return best;
    };
    const say = () => {
        main = pick();
        const v = main;
        const state = v && {
            playing: !v.paused && !v.ended, rate: (rush?.v === v ? rush.was : v.playbackRate) / tempo(v), time: Math.round(v.currentTime), length: Number.isFinite(v.duration) ? Math.round(v.duration) : 0,
            small: v.webkitPresentationMode === 'picture-in-picture' || document.pictureInPictureElement === v,
            can: !!(v.webkitSupportsPresentationMode?.('picture-in-picture') ?? document.pictureInPictureEnabled),
            full: v.webkitPresentationMode === 'fullscreen',
            loop: v.loop, muted: v.muted, big: size(v) >= 12000,
        };
        const text = JSON.stringify(state);
        if (text === last) return;
        last = text;
        native.postMessage({ t: 'video', state }).catch(() => {});
    };
    const live = v => globalThis.tsugiLive?.(v) ?? (v.duration > 1e8 || !!v.closest('.html5-video-player')?.querySelector('.ytp-time-display.ytp-live'));
    // While a finger rests on a film it goes faster. Nobody's choice of a speed is touched by that.
    let rush = null;
    // A whole site may go faster (speed.js): a film on it goes by both. A live one can't.
    const tempo = v => live(v) ? 1 : globalThis.tsugiTempo || 1;
    const want = v => { const k = tempo(v), r = rush?.v === v ? rush.r : live(v) ? own.get(v) ?? (wished ? 1 : 0) : wished; return k === 1 ? r : Math.min(16, (r || 1) * k); };
    const hold = v => {
        const r = want(v);
        // The small moving pictures in a list, and what a site puts before a film, go as they like.
        if (!r || v.playbackRate === r || v.closest('ytd-video-preview,#inline-preview-player,.ad-showing')) return;
        mine = performance.now();
        v.preservesPitch = true;
        if (rush?.v !== v) v.defaultPlaybackRate = r;
        v.playbackRate = r;
    };
    // What the site's speed is by now: it may have been changed in another tab.
    const learn = v => native.postMessage({ t: 'pace' }).then(r => { if (typeof r === 'number' && r >= 0.1 && r <= 16) { wished = r; for (const x of v ? [v] : known) hold(x); say(); } }, () => {});
    const choose = (v, r) => {
        if (v && live(v)) { own.set(v, r); return; }
        wished = r;
        native.postMessage({ t: 'pace', set: r }).catch(() => {});
    };
    // ---- Live ----
    // Faster than life, a live film soon reaches what is happening now, and there is nothing after
    // that: it stops, plays a moment, stops. Shortly before, it goes on at its own speed.
    let stops = [];
    const behind = v => { const s = v.seekable, end = s.length ? s.end(s.length - 1) : Infinity; return Number.isFinite(end) && end < 1e8 ? end - v.currentTime : Infinity; };
    const edge = () => {
        const v = main;
        if (!v || v.paused || v.playbackRate <= 1 || !live(v)) return;
        const left = behind(v);
        const badge = v.closest('.html5-video-player')?.querySelector('.ytp-live-badge'), now = performance.now();
        stops = stops.filter(t => now - t < 15000);
        if (left > 2 + (v.playbackRate - 1) * 1.5 && !badge?.classList.contains('ytp-live-badge-is-livehead') && !(badge?.disabled) && stops.length < 2) return;
        stops = [];
        if (rush?.v === v) return slower();
        own.set(v, 1); hold(v); say();
        native.postMessage({ t: 'live' }).catch(() => {});
    };
    setInterval(edge, 250);

    // ---- Faster while a finger rests ----
    const CONTROL = 'a[href],button,input,select,textarea,label,summary,[role="button"],[role="slider"],[role="menu"],[role="menuitem"],.ytp-progress-bar-container,.ytp-popup,.ytp-settings-menu,.vjs-control-bar,.jw-controlbar,.plyr__controls';
    const filmUnder = (path, x, y) => {
        for (const n of path) if (n instanceof Element && n.matches(CONTROL)) return null;
        let best = null, most = 0;
        for (const v of known) {
            if (v.localName !== 'video' || v.paused || v.ended || v.webkitPresentationMode === 'picture-in-picture' || v.closest('.ad-showing,ytd-video-preview,#inline-preview-player')) continue;
            const r = v.getBoundingClientRect(), s = r.width * r.height;
            if (s >= 12000 && s > most && x >= r.left && x <= r.right && y >= r.top && y <= r.bottom) { most = s; best = v; }
        }
        return best;
    };
    let flag = null;
    const sign = v => {
        flag?.remove();
        flag = null;
        if (!v) return;
        const r = v.getBoundingClientRect(), k = Number(v.closest('[data-tsugi-full]')?.style.getPropertyValue('--tsugi-k')) || 1, box = document.createElement('div'), on = document.fullscreenElement;
        flag = box;
        box.setAttribute('data-tsugi-rush', '');
        box.attachShadow({ mode: 'open' }).innerHTML = `<style>:host{all:initial;position:fixed;z-index:2147483647;pointer-events:none;transform:translateX(-50%)}b{display:block;font:700 15px/1 -apple-system,system-ui,sans-serif;color:#fff;background:rgba(0,0,0,.55);padding:9px 15px;border-radius:99px;white-space:nowrap}</style><b></b>`;
        box.shadowRoot.querySelector('b').textContent = `${Math.round(v.playbackRate * 100) / 100}倍`;
        box.style.cssText = `left:${Math.max(0, r.left) + Math.min(innerWidth, r.width) / 2}px;top:${Math.max(0, r.top) + 14 / k}px;zoom:${1 / k}`;
        if (k !== 1) { box.style.left = `${(r.left + r.width / 2) * k}px`; box.style.top = `${(r.top + 14 / k) * k}px`; }
        (on && on.localName !== 'video' ? on : document.documentElement).append(box);
    };
    const faster = (v, r) => {
        if (rush || !v || v.paused || !(r >= 0.1 && r <= 16) || v.playbackRate === r * tempo(v) || live(v) && r > 1 && behind(v) < 5) return false;
        rush = { v, r, was: v.playbackRate };
        mine = performance.now();
        v.preservesPitch = true;
        v.playbackRate = want(v);
        sign(v);
        native.postMessage({ t: 'press', on: true }).catch(() => {});
        return true;
    };
    const slower = () => {
        if (!rush) return;
        const { v, was } = rush;
        rush = null;
        mine = performance.now();
        v.playbackRate = was;
        sign(null);
        native.postMessage({ t: 'press', on: false }).catch(() => {});
        say();
    };
    let rest = null;
    const lift = () => { if (!rest) return; clearTimeout(rest.timer); for (const [e, a, b] of rest.still) { e.style.webkitUserSelect = a; e.style.webkitTouchCallout = b; } rest = null; };
    addEventListener('touchstart', e => {
        if (rush && e.touches.length > 1) slower();
        lift();
        const r = globalThis.tsugiRush ?? 2, p = e.touches[0];
        if (!r || !(e.isTrusted || e.bench) || e.touches.length !== 1 || globalThis.tsugiRapid?.busy) return;
        const path = e.composedPath(), v = filmUnder(path, p.clientX, p.clientY);
        if (!v) return;
        // iOS would mark words or offer a menu just then.
        const still = [v.closest('.html5-video-player') ?? v, path[0]].filter((x, i, a) => x instanceof HTMLElement && a.indexOf(x) === i).map(x => [x, x.style.webkitUserSelect, x.style.webkitTouchCallout]);
        for (const [x] of still) { x.style.webkitUserSelect = 'none'; x.style.webkitTouchCallout = 'none'; }
        rest = { v, x: p.clientX, y: p.clientY, still, timer: setTimeout(() => { if (rest && !e.defaultPrevented) faster(v, r); }, 430) };
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => {
        // Where it began to go faster the finger may wander; nothing else comes of it.
        if (rush && rest) { if (e.cancelable) e.preventDefault(); e.stopImmediatePropagation(); return; }
        const p = e.touches[0];
        if (rest && p && Math.hypot(p.clientX - rest.x, p.clientY - rest.y) > 8) lift();
    }, { capture: true, passive: false });
    for (const n of ['touchend', 'touchcancel']) addEventListener(n, e => {
        const was = rush && rest;
        lift();
        if (!was) return;
        slower();
        // And no tap either, which would stop the film or bring out the buttons.
        if (e.cancelable) e.preventDefault();
    }, { capture: true, passive: false });
    addEventListener('pagehide', () => { lift(); slower(); });

    // ---- Standing still ----
    // Now and then a film that should play gets nothing more. Tsugi first leaps a little for the
    // person, so little that nobody sees it; if that doesn't help the player alone is opened anew at
    // the same place, and at last the line and the page. Each once, and then it's left alone.
    const STEPS = [[2500, 0.1], [2000, 1], [2500, 'open'], [7000, 'line']];
    let stand = null, touchedLast = -1e9, sent = null;
    addEventListener('pointerdown', e => { if (e.isTrusted) touchedLast = performance.now(); }, true);
    // When the site last sent a piece of a film, and what it said. Only that, never from where.
    try {
        new PerformanceObserver(l => { for (const e of l.getEntries()) if (/videoplayback|\.(m4s|ts|mp4|webm|m3u8)(\?|$)/i.test(e.name)) sent = { at: e.responseEnd || performance.now(), status: e.responseStatus || 0 }; }).observe({ type: 'resource', buffered: true });
    } catch { /* older */ }
    const tell = m => native.postMessage({ t: 'film', ...m }).then(r => r, () => null);
    const leap = (v, to) => { v.currentTime = Math.max(0, Math.min(Number.isFinite(v.duration) ? v.duration - 0.5 : 1e9, to)); };
    const ahead = v => { for (let i = 0; i < v.buffered.length; i++) if (v.buffered.start(i) <= v.currentTime + 0.3 && v.buffered.end(i) > v.currentTime) return v.buffered.end(i) - v.currentTime; return 0; };
    const how = (v, s) => ({
        ready: v.readyState, net: v.networkState, ahead: Math.min(999, Math.round(ahead(v) * 10) / 10), at: Math.round(v.currentTime), err: v.error?.code ?? 0, rate: v.playbackRate, live: live(v),
        what: location.pathname.startsWith('/shorts') ? 'short' : 'film', paused: v.paused, ring: ringing(v.closest('.html5-video-player')), ad: !!v.closest('.ad-showing'), built: s.built, sent: sent ? Math.min(999, Math.round((performance.now() - sent.at) / 1000)) : -1, status: sent?.status ?? 0, touched: Math.min(999, Math.round((performance.now() - touchedLast) / 1000)),
    });
    // A plain file can be opened anew right here; how that goes at YouTube only the app can do.
    const reopen = (v, at) => {
        if (!/^https?:/.test(v.currentSrc) || v.srcObject) return false;
        const rate = v.playbackRate;
        v.addEventListener('loadedmetadata', () => { if (at > 1 && !live(v)) v.currentTime = at; v.playbackRate = rate; v.play().catch(() => {}); }, { once: true });
        v.load();
        v.play().catch(() => {});
        return true;
    };
    const ringing = player => {
        const r = player?.querySelector('.ytp-spinner');
        return !!player && (player.classList.contains('buffering-mode') || !!r && getComputedStyle(r).display !== 'none' && r.getBoundingClientRect().width > 0);
    };
    let turning = 0, turned = false;
    const nudge = async () => {
        const v = main, now = performance.now();
        const player = v?.closest('.html5-video-player'), page = location.pathname + (new URLSearchParams(location.search).get('v') ?? '');
        const there = v && v.localName === 'video' && size(v) >= 12000 && !document.hidden;
        // YouTube's turning ring counts as well, whatever the film says of itself: one that was refused
        // its start counts as paused, and nobody has paused it.
        const rings = there && v.paused && ringing(player);
        const meant = there && !v.ended && (rings || !v.paused && !v.error && (v.currentSrc || v.srcObject));
        if (!meant) {
            // Or the page itself is on its way and doesn't come.
            const bar = document.querySelector('yt-page-navigation-progress'), on = !document.hidden && window === window.top && !!bar && !bar.hidden && bar.offsetHeight > 0 && Number(bar.getAttribute('aria-valuenow') ?? 0) < 100;
            turning = on ? turning || now : 0;
            if (turning && now - turning > 5000 && !turned) { turned = true; tell({ wait: true, what: 'page', ready: 0, touched: Math.min(999, Math.round((now - touchedLast) / 1000)) }); }
            if (!on && turned) { turned = false; if (!stand?.said) tell({ wait: false }); }
            // Gone for a moment while the player is being put together: the count goes on.
            if (stand && (stand.page !== page || !(now - stand.seen < 3000))) quietDown();
            return;
        }
        if (stand?.page !== page) { quietDown(); stand = { page, v, src: v.currentSrc, time: v.currentTime, since: now, n: 0, ran: 0, began: false, built: 0 }; }
        const s = stand;
        s.seen = now;
        if (s.v !== v || s.src !== v.currentSrc) { if (s.src) s.built++; [s.v, s.src, s.time] = [v, v.currentSrc, v.currentTime]; }
        const moved = Math.abs(v.currentTime - s.time) > 0.04 && !v.seeking;
        if (moved && v.readyState > 2) {
            s.time = v.currentTime; s.since = now; s.first = undefined;
            if (!s.n && !s.said) { s.began = true; return; }
            s.ran ||= now;
            if (now - s.ran < 700) return;
            s.began = true;
            if (s.n) tell({ went: true, n: s.n });
            if (s.said) tell({ wait: false });
            [s.n, s.ran, s.said, s.gave] = [0, 0, false, false];
            return;
        }
        s.ran = 0;
        s.time = v.currentTime;
        // What the app shows while one waits: whose fault it is.
        // (The last moment of a film is no reason to say anything.)
        if (now - (s.first ??= s.since) > 4500 && now - (s.said || 0) > 4000 && !(v.duration - v.currentTime < 1)) { s.said = now; tell({ wait: true, ...how(v, s) }); }
        const step = STEPS[s.n];
        if (!step) { if (!s.gave && now - s.since > 9000) { s.gave = true; tell({ gave: true, n: s.n, ...how(v, s) }); } return; }
        // One that hasn't begun yet is still looking for its place, and has a little more time. A leap
        // would make a live one start far behind what is happening now: it goes on to the next step.
        const fresh = !s.began && !s.n;
        if (now - s.since < step[0] + (v.readyState > 2 && !s.n ? 2000 : 0) + (fresh ? 3000 : 0)) return;
        if (typeof step[1] === 'number' && (!s.began && !v.paused || live(v) || v.closest('.ad-showing'))) { s.n = 2; return; }
        s.n++; s.since = now;
        const told = tell({ n: s.n, step: typeof step[1] === 'number' ? 'leap' : step[1], ...how(v, s) });
        // Refused its start: what the app starts counts as the person's.
        if (v.paused) native.postMessage({ t: 'start' }).catch(() => {});
        if (typeof step[1] === 'number') { leap(v, v.currentTime + step[1]); s.time = v.currentTime; }
        else if (step[1] === 'open' && !await told && !reopen(v, v.currentTime)) s.since = now - 60000;
    };
    const quietDown = () => { if (stand?.said) tell({ wait: false }); stand = null; };
    setInterval(nudge, 500);

    const hush = v => { if (quiet && !v.muted) { v.muted = true; v.tsugiHushed = true; } else if (!quiet && v.tsugiHushed) { v.muted = false; v.tsugiHushed = false; } };
    // How loud, for this page alone. iOS keeps a page from setting a film's volume, but not from
    // sending its sound through a mixer. That can't be undone for a film, and a mixer may fall
    // silent in the background, so nothing goes through it until the person wants it quieter.
    let loud = 1, locked, mixer = null;
    const gains = new WeakMap();
    const tune = v => {
        if (loud === 1 && !gains.has(v) && (locked !== false || v.volume === 1)) return true;
        if (locked === undefined) { const was = v.volume; v.volume = was > 0.5 ? 0.4 : 0.6; locked = Math.abs(v.volume - was) < 0.01; v.volume = was; }
        if (!locked) { v.volume = loud; return true; }
        let g = gains.get(v);
        if (!g) {
            // From another site the mixer would get silence, and streams of iOS's own pass it by.
            let own = false;
            try { own = !v.srcObject && (v.currentSrc.startsWith('blob:') || new URL(v.currentSrc).origin === location.origin && !/\.m3u8/i.test(v.currentSrc)); } catch { /* nothing there yet */ }
            if (!own) return false;
            try {
                if (!mixer) { mixer = new AudioContext(); mixer.onstatechange = wakeMixer; }
                const s = mixer.createMediaElementSource(v);
                g = mixer.createGain();
                s.connect(g); g.connect(mixer.destination);
                gains.set(v, g);
            } catch { return false; }
        }
        wakeMixer();
        g.gain.value = loud * loud;
        return true;
    };
    // What a page makes itself, above all games: sound.js has its hand on that in the page's own world.
    const tune0 = globalThis.tsugiTune;
    let sounds = false;
    const pass = m => { if (tune0) document.dispatchEvent(new CustomEvent(tune0, { detail: JSON.stringify(m) })); };
    if (tune0) document.addEventListener(tune0 + 's', e => {
        let on = false;
        try { on = JSON.parse(e.detail).on === true; } catch { return; }
        if (on === sounds) return;
        sounds = on;
        native.postMessage({ t: 'sound', on }).catch(() => {});
    });
    // full.js: something fills this page's pane, or no longer does.
    if (tune0) document.addEventListener(tune0 + 'f', e => {
        let m;
        try { m = JSON.parse(e.detail); } catch { return; }
        native.postMessage({ t: 'inner', on: m.on === true, w: +m.w || 0, h: +m.h || 0 }).catch(() => {});
    });
    const wakeMixer = () => { if (mixer && mixer.state !== 'running' && mixer.state !== 'closed' && !document.hidden) mixer.resume().catch(() => {}); };
    document.addEventListener('visibilitychange', wakeMixer);

    const meet = v => {
        if (known.has(v)) return;
        known.add(v);
        // Some pages forbid the small window. Whose screen is it?
        const free = () => { if (v.hasAttribute('disablepictureinpicture')) v.removeAttribute('disablepictureinpicture'); };
        free();
        new MutationObserver(free).observe(v, { attributes: true, attributeFilter: ['disablepictureinpicture'] });
        for (const e of ['play', 'playing', 'loadeddata', 'durationchange']) v.addEventListener(e, () => { hold(v); hush(v); if (loud !== 1) tune(v); say(); });
        v.addEventListener('loadstart', () => { own.delete(v); begun.set(v, performance.now()); learn(v); });
        v.addEventListener('pause', () => halted.set(v, Date.now()));
        for (const e of ['pause', 'ended', 'emptied', 'volumechange', 'webkitpresentationmodechanged', 'enterpictureinpicture', 'leavepictureinpicture']) v.addEventListener(e, say);
        // Only these come when the small window really stands; the mode changes with the mere wish.
        v.addEventListener('enterpictureinpicture', () => native.postMessage({ t: 'float', on: true }).catch(() => {}));
        v.addEventListener('leavepictureinpicture', () => native.postMessage({ t: 'float', on: false }).catch(() => {}));
        v.addEventListener('ratechange', () => {
            const now = performance.now(), r = want(v);
            if (v.playbackRate !== (r || 1)) {
                // The person chose another speed in the page's own player, or the page set its own
                // back, as it does for each new film. A tap that led to one is no such choice.
                if (now - tapped < 1500 && now - mine > 300 && now - (begun.get(v) ?? -1e9) > 4000 && !aimed?.closest?.('a[href]')) choose(v, v.playbackRate / tempo(v));
                else setTimeout(() => hold(v), 60);
            }
            say();
        });
        // Nothing left to play, although the line is good enough for more.
        v.addEventListener('waiting', () => { if (v.playbackRate > 1 && !v.seeking) stops.push(performance.now()); });
        hush(v);
        say();
    };
    addEventListener('pointerdown', e => { if (e.isTrusted) { tapped = performance.now(); aimed = e.composedPath()[0]; } }, true);
    addEventListener('keydown', e => { if (e.isTrusted) { tapped = performance.now(); aimed = null; } }, true);

    const LYING = `
        [data-tsugi-bed]{position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;min-width:0!important;min-height:0!important;margin:0!important;padding:0!important;border:0!important;border-radius:0!important;transform:none!important;object-fit:contain!important;background:#000!important;z-index:2147483647!important;visibility:visible!important;opacity:1!important}
        [data-tsugi-bed] video{position:absolute!important;inset:0!important;width:100%!important;height:100%!important;margin:0!important;transform:none!important;object-fit:contain!important}
        [data-tsugi-bed] .html5-video-container{position:absolute!important;inset:0!important;width:100%!important;height:100%!important}
        [data-tsugi-bed]>:not(video):not(.html5-video-container):not(.ytp-caption-window-container){display:none!important}
        [data-tsugi-way]{transform:none!important;filter:none!important;backdrop-filter:none!important;perspective:none!important;contain:none!important;container-type:normal!important;will-change:auto!important;clip-path:none!important;mask:none!important;opacity:1!important;visibility:visible!important;content-visibility:visible!important}
        [data-tsugi-way]>:not([data-tsugi-way]):not([data-tsugi-bed]):not(head){opacity:0!important;pointer-events:none!important}
        html[data-tsugi-way],body[data-tsugi-way]{background:#000!important;overflow:hidden!important}`;
    let laid = null, ways = [], sheets = new Map();
    // Hides all that isn't on the way to this element; null brings everything back.
    const bare = e => {
        if (e === laid && (!e || e.hasAttribute('data-tsugi-bed') && ways.every(w => w.isConnected && w.hasAttribute('data-tsugi-way')))) return;
        laid?.removeAttribute('data-tsugi-bed');
        for (const w of ways) w.removeAttribute('data-tsugi-way');
        for (const [r, s] of sheets) r.adoptedStyleSheets = [...r.adoptedStyleSheets].filter(x => x !== s);
        [laid, ways] = [e, []]; sheets.clear();
        if (!e) { dispatchEvent(new Event('resize')); return; }
        e.setAttribute('data-tsugi-bed', '');
        const dress = r => { const s = new CSSStyleSheet(); s.replaceSync(LYING); r.adoptedStyleSheets = [...r.adoptedStyleSheets, s]; sheets.set(r, s); };
        dress(e.getRootNode());
        for (let n = e.parentNode; n; n = n.parentNode ?? n.host) {
            if (n instanceof ShadowRoot) { dress(n.host.getRootNode()); continue; }
            if (n instanceof Element) { n.setAttribute('data-tsugi-way', ''); ways.push(n); }
        }
        // Players measure themselves anew then.
        dispatchEvent(new Event('resize'));
    };

    globalThis.tsugiVideo = {
        rate(r) { choose(main ?? pick(), r); tapped = -1e9; for (const v of known) hold(v); say(); return main ? main.playbackRate / tempo(main) : 0; },
        // How fast the whole site goes.
        tempo(k) { globalThis.tsugiTempo = k; mine = performance.now(); for (const v of known) hold(v); say(); return k; },
        // Tsugi was left at `out` and is back since `back`. A film that stopped just then was stopped by iOS
        // and goes on; one that stopped at any other time was stopped by the person.
        resume(out, back) {
            const v = main ?? pick();
            if (!v || !v.paused || v.ended) return false;
            const t = halted.get(v) ?? 0;
            if (Math.abs(t - out) > 1500 && Math.abs(t - back) > 900) return false;
            v.play().catch(() => 0);
            return true;
        },
        async small(on) {
            const v = main ?? pick();
            if (!v) return false;
            const is = v.webkitPresentationMode === 'picture-in-picture' || document.pictureInPictureElement === v;
            if (on === undefined) on = !is;
            if (on === is) return true;
            if (v.webkitSetPresentationMode) v.webkitSetPresentationMode(on ? 'picture-in-picture' : 'inline');
            else if (on) await v.requestPictureInPicture(); else await document.exitPictureInPicture();
            return true;
        },
        // How the film is that doesn't go on, for the notes, when the person says so.
        how() { const v = main ?? pick(); return v ? how(v, stand ?? { built: 0 }) : null; },
        film() { return main ?? pick(); },
        drawn() { const v = main ?? pick(); return v ? [v.getVideoPlaybackQuality?.().totalVideoFrames ?? 0, Math.round(v.currentTime)] : null; },
        mode() { return main?.webkitPresentationMode ?? 'inline'; },
        // The film fills the page and nothing else is to be seen: for watching while lying down.
        // Gives the picture's size, or null where there is no film.
        bed(on) {
            const v = pick();
            if (!on || !v || v.localName !== 'video') { bare(null); return null; }
            // YouTube's player goes as a whole, because its subtitles belong to it.
            bare(v.closest('#movie_player') ?? v);
            return [v.videoWidth, v.videoHeight, innerWidth, innerHeight];
        },
        // The film is in a frame of this page that is so large.
        bedFrame(w, h) {
            const f = w > 0 && [...document.querySelectorAll('iframe')].find(f => Math.abs(f.clientWidth - w) < 3 && Math.abs(f.clientHeight - h) < 3);
            bare(f || null);
            return f ? [innerWidth, innerHeight] : null;
        },
        // The film as it stands, small, and where: a picture of the page has a hole there.
        still() {
            const v = main ?? pick();
            if (window !== window.top || !v || v.localName !== 'video' || v.readyState < 2 || !v.videoWidth) return null;
            const r = v.getBoundingClientRect(), k = Math.min(r.width / v.videoWidth, r.height / v.videoHeight), w = v.videoWidth * k, h = v.videoHeight * k;
            if (w < 40 || r.bottom < 0 || r.top > innerHeight) return null;
            try {
                const c = document.createElement('canvas');
                c.width = Math.min(520, v.videoWidth); c.height = Math.round(c.width * v.videoHeight / v.videoWidth);
                c.getContext('2d').drawImage(v, 0, 0, c.width, c.height);
                return { at: [(r.left + (r.width - w) / 2) / innerWidth, (r.top + (r.height - h) / 2) / innerWidth, w / innerWidth, h / innerWidth], src: c.toDataURL('image/jpeg', 0.75).split(',')[1] };
            } catch { return null; /* another site's film may not be read */ }
        },
        seek(t) { const v = main; if (v) v.currentTime = Math.max(0, Math.min(v.duration || 1e9, t)); say(); },
        skip(s) { const v = main; if (v) v.currentTime = Math.max(0, Math.min(v.duration || 1e9, v.currentTime + s)); say(); },
        toggle() { const v = main; if (!v) return; if (v.paused) v.play().catch(() => {}); else v.pause(); },
        // The same for a finger that the app itself has on the film.
        haste(on, r) { if (on) return faster(main ?? pick(), r); slower(); return true; },
        loop() { if (main) main.loop = !main.loop; say(); },
        // Which sound may stop others: iOS lets 'ambient' ones play along with everything.
        mix(type) { try { if (navigator.audioSession && navigator.audioSession.type !== type) navigator.audioSession.type = type; } catch { /* older */ } },
        mute(on) { quiet = on; pass({ quiet: on }); for (const v of known) hush(v); say(); },
        // Whether it could be done for what plays here.
        level(x) { loud = Math.max(0, Math.min(1, x)); pass({ loud }); let did = sounds; for (const v of known) if (v === main || !v.paused) did = tune(v) || did; return did; },
        full() { main?.webkitEnterFullscreen?.(); },
    };
    const look = () => { find(document); say(); };
    // Films in closed-off trees need a walk through the whole page, which YouTube has no use for.
    const youtube = /(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname);
    let soon = 0, deep = 0;
    new MutationObserver(list => {
        // What is new is looked through as it comes; the names of the parts are at hand without a walk.
        let met = false;
        for (const m of list) for (const n of m.addedNodes) if (n.nodeType === 1) {
            if (n.matches('video,audio')) { meet(n); met = true; } else if (n.firstElementChild) for (const v of n.querySelectorAll('video,audio')) { meet(v); met = true; }
        }
        if (met && !soon) soon = later(() => { soon = 0; say(); }, 150);
        deep ||= later(() => { deep = 0; look(); }, youtube ? 15000 : 1500);
    }).observe(document, { subtree: true, childList: true });
    addEventListener('load', look);
    // A site may set its own speed again without a word.
    setInterval(() => { if (known.size) say(); if (main && !main.paused && performance.now() - tapped > 1500) hold(main); }, 1000);
    look();
    learn();
})();
