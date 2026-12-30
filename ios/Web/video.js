// The videos of a page, in every frame, in Tsugi's own world. Says which one plays and does what
// the speed ring and the small-window button ask for.
(() => {
    'use strict';
    if (globalThis.tsugiVideo) return;
    const native = webkit.messageHandlers.tsugi;
    const known = new Set();
    let quiet = false, main = null, wished = 0, mine = 0, tapped = -1e9, last = '';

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
            playing: !v.paused && !v.ended, rate: v.playbackRate, time: Math.round(v.currentTime), length: Number.isFinite(v.duration) ? Math.round(v.duration) : 0,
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
    const hold = v => {
        if (!wished || v.playbackRate === wished) return;
        mine = performance.now();
        v.preservesPitch = true;
        v.defaultPlaybackRate = wished;
        v.playbackRate = wished;
    };
    // ---- Live ----
    // Faster than life, a live film soon reaches what is happening now, and there is nothing after
    // that: it stops, plays a moment, stops. Shortly before, it goes on at its own speed.
    const live = v => v.duration > 1e8 || !!v.closest('.html5-video-player')?.querySelector('.ytp-time-display.ytp-live');
    let stops = [];
    const edge = () => {
        const v = main;
        if (!v || v.paused || v.playbackRate <= 1 || !live(v)) return;
        const s = v.seekable, end = s.length ? s.end(s.length - 1) : Infinity, left = Number.isFinite(end) && end < 1e8 ? end - v.currentTime : Infinity;
        const badge = v.closest('.html5-video-player')?.querySelector('.ytp-live-badge'), now = performance.now();
        stops = stops.filter(t => now - t < 15000);
        if (left > 2 + (v.playbackRate - 1) * 1.5 && !badge?.classList.contains('ytp-live-badge-is-livehead') && !(badge?.disabled) && stops.length < 2) return;
        stops = [];
        wished = 1; hold(v); say();
        native.postMessage({ t: 'live' }).catch(() => {});
    };
    setInterval(edge, 250);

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
    const wakeMixer = () => { if (mixer && mixer.state !== 'running' && mixer.state !== 'closed' && !document.hidden) mixer.resume().catch(() => {}); };
    document.addEventListener('visibilitychange', wakeMixer);

    const meet = v => {
        if (known.has(v)) return;
        known.add(v);
        // Some pages forbid the small window. Whose screen is it?
        const free = () => { if (v.hasAttribute('disablepictureinpicture')) v.removeAttribute('disablepictureinpicture'); };
        free();
        new MutationObserver(free).observe(v, { attributes: true, attributeFilter: ['disablepictureinpicture'] });
        for (const e of ['play', 'playing', 'loadeddata']) v.addEventListener(e, () => { hold(v); hush(v); if (loud !== 1) tune(v); say(); });
        for (const e of ['pause', 'ended', 'emptied', 'volumechange', 'durationchange', 'webkitpresentationmodechanged', 'enterpictureinpicture', 'leavepictureinpicture']) v.addEventListener(e, say);
        // Only these come when the small window really stands; the mode changes with the mere wish.
        v.addEventListener('enterpictureinpicture', () => native.postMessage({ t: 'float', on: true }).catch(() => {}));
        v.addEventListener('leavepictureinpicture', () => native.postMessage({ t: 'float', on: false }).catch(() => {}));
        v.addEventListener('ratechange', () => {
            if (wished && v.playbackRate !== wished) {
                // The person chose another speed in the page's own player, or the page set its own back.
                if (performance.now() - tapped < 1500 && performance.now() - mine > 300) wished = v.playbackRate;
                else setTimeout(() => hold(v), 60);
            }
            say();
        });
        // Nothing left to play, although the line is good enough for more.
        v.addEventListener('waiting', () => { if (v.playbackRate > 1 && !v.seeking) stops.push(performance.now()); });
        hush(v);
        say();
    };
    addEventListener('pointerdown', e => { if (e.isTrusted) tapped = performance.now(); }, true);
    addEventListener('keydown', e => { if (e.isTrusted) tapped = performance.now(); }, true);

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
        rate(r) { wished = r; tapped = -1e9; for (const v of known) hold(v); say(); return main?.playbackRate ?? 0; },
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
        seek(t) { const v = main; if (v) v.currentTime = Math.max(0, Math.min(v.duration || 1e9, t)); say(); },
        skip(s) { const v = main; if (v) v.currentTime = Math.max(0, Math.min(v.duration || 1e9, v.currentTime + s)); say(); },
        toggle() { const v = main; if (!v) return; if (v.paused) v.play().catch(() => {}); else v.pause(); },
        loop() { if (main) main.loop = !main.loop; say(); },
        // Which sound may stop others: iOS lets 'ambient' ones play along with everything.
        mix(type) { try { if (navigator.audioSession && navigator.audioSession.type !== type) navigator.audioSession.type = type; } catch { /* older */ } },
        mute(on) { quiet = on; for (const v of known) hush(v); say(); },
        // Whether it could be done for what plays here.
        level(x) { loud = Math.max(0, Math.min(1, x)); let did = false; for (const v of known) if (v === main || !v.paused) did = tune(v) || did; return did; },
        full() { main?.webkitEnterFullscreen?.(); },
    };
    const look = () => { find(document); say(); };
    let soon = 0;
    new MutationObserver(list => {
        if (!soon && list.some(m => m.addedNodes.length)) soon = later(() => { soon = 0; look(); }, 150);
    }).observe(document, { subtree: true, childList: true });
    addEventListener('load', look);
    setInterval(() => { if (known.size) say(); }, 1000);
    look();
})();
