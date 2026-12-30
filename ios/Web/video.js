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
    const own = new WeakMap(), begun = new WeakMap();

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
    const live = v => v.duration > 1e8 || !!v.closest('.html5-video-player')?.querySelector('.ytp-time-display.ytp-live');
    const want = v => live(v) ? own.get(v) ?? (wished ? 1 : 0) : wished;
    const hold = v => {
        const r = want(v);
        // The small moving pictures in a list, and what a site puts before a film, go as they like.
        if (!r || v.playbackRate === r || v.closest('ytd-video-preview,#inline-preview-player,.ad-showing')) return;
        mine = performance.now();
        v.preservesPitch = true;
        v.defaultPlaybackRate = r;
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
    const edge = () => {
        const v = main;
        if (!v || v.paused || v.playbackRate <= 1 || !live(v)) return;
        const s = v.seekable, end = s.length ? s.end(s.length - 1) : Infinity, left = Number.isFinite(end) && end < 1e8 ? end - v.currentTime : Infinity;
        const badge = v.closest('.html5-video-player')?.querySelector('.ytp-live-badge'), now = performance.now();
        stops = stops.filter(t => now - t < 15000);
        if (left > 2 + (v.playbackRate - 1) * 1.5 && !badge?.classList.contains('ytp-live-badge-is-livehead') && !(badge?.disabled) && stops.length < 2) return;
        stops = [];
        own.set(v, 1); hold(v); say();
        native.postMessage({ t: 'live' }).catch(() => {});
    };
    setInterval(edge, 250);

    const hush = v => { if (quiet && !v.muted) { v.muted = true; v.tsugiHushed = true; } else if (!quiet && v.tsugiHushed) { v.muted = false; v.tsugiHushed = false; } };
    const meet = v => {
        if (known.has(v)) return;
        known.add(v);
        // Some pages forbid the small window. Whose screen is it?
        const free = () => { if (v.hasAttribute('disablepictureinpicture')) v.removeAttribute('disablepictureinpicture'); };
        free();
        new MutationObserver(free).observe(v, { attributes: true, attributeFilter: ['disablepictureinpicture'] });
        for (const e of ['play', 'playing', 'loadeddata', 'durationchange']) v.addEventListener(e, () => { hold(v); hush(v); say(); });
        v.addEventListener('loadstart', () => { own.delete(v); begun.set(v, performance.now()); learn(v); });
        for (const e of ['pause', 'ended', 'emptied', 'volumechange', 'webkitpresentationmodechanged', 'enterpictureinpicture', 'leavepictureinpicture']) v.addEventListener(e, say);
        // Only these come when the small window really stands; the mode changes with the mere wish.
        v.addEventListener('enterpictureinpicture', () => native.postMessage({ t: 'float', on: true }).catch(() => {}));
        v.addEventListener('leavepictureinpicture', () => native.postMessage({ t: 'float', on: false }).catch(() => {}));
        v.addEventListener('ratechange', () => {
            const now = performance.now(), r = want(v);
            if (v.playbackRate !== (r || 1)) {
                // The person chose another speed in the page's own player, or the page set its own
                // back, as it does for each new film. A tap that led to one is no such choice.
                if (now - tapped < 1500 && now - mine > 300 && now - (begun.get(v) ?? -1e9) > 4000 && !aimed?.closest?.('a[href]')) choose(v, v.playbackRate);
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

    globalThis.tsugiVideo = {
        rate(r) { choose(main ?? pick(), r); tapped = -1e9; for (const v of known) hold(v); say(); return main?.playbackRate ?? 0; },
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
        skip(s) { const v = main; if (v) v.currentTime = Math.max(0, Math.min(v.duration || 1e9, v.currentTime + s)); say(); },
        toggle() { const v = main; if (!v) return; if (v.paused) v.play().catch(() => {}); else v.pause(); },
        loop() { if (main) main.loop = !main.loop; say(); },
        // Which sound may stop others: iOS lets 'ambient' ones play along with everything.
        mix(type) { try { if (navigator.audioSession && navigator.audioSession.type !== type) navigator.audioSession.type = type; } catch { /* older */ } },
        mute(on) { quiet = on; for (const v of known) hush(v); say(); },
        full() { main?.webkitEnterFullscreen?.(); },
    };
    const look = () => { find(document); say(); };
    let soon = 0;
    new MutationObserver(list => {
        if (!soon && list.some(m => m.addedNodes.length)) soon = later(() => { soon = 0; look(); }, 150);
    }).observe(document, { subtree: true, childList: true });
    addEventListener('load', look);
    // A site may set its own speed again without a word.
    setInterval(() => { if (known.size) say(); if (main && !main.paused && performance.now() - tapped > 1500) hold(main); }, 1000);
    look();
    learn();
})();
