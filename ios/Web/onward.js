// A Short that has run to its end makes way for the next one, if that was switched on by the speed's ring.
// It never does so under a finger, with the comments open, or while the film stands still.
(() => {
    if (window !== window.top || !/^(www|m)\.youtube\.com$/.test(location.hostname) || globalThis.tsugiOnward) return;
    globalThis.tsugiOnward = true;
    const native = webkit.messageHandlers.tsugi, real = e => e.isTrusted;
    const on = () => location.pathname.startsWith('/shorts/');
    // Asked each time, so that the switch counts for every page at once.
    const wished = () => native.postMessage({ t: 'onward' }).then(r => r === true, () => false);

    const OPEN = 'ytd-shorts [visibility="ENGAGEMENT_PANEL_VISIBILITY_EXPANDED"],bottom-sheet-container:not([hidden])>*,dialog[open],tp-yt-paper-dialog[opened],tp-yt-iron-dropdown[focused]';
    const open = () => {
        const a = document.activeElement;
        return !!document.body?.hasAttribute('engagement-panel-open') || [...document.querySelectorAll(OPEN)].some(e => e.getClientRects().length) || !!a && (a.isContentEditable || /^(INPUT|TEXTAREA)$/.test(a.tagName));
    };
    // The film in the middle of the window.
    const film = () => [...document.querySelectorAll('video')].find(v => { const r = v.getBoundingClientRect(); return r.height > 100 && r.width > 50 && r.top < innerHeight / 2 && r.bottom > innerHeight / 2; }) ?? null;

    let fingers = 0, lifted = -1e9;
    addEventListener('touchstart', e => { if (real(e)) fingers = e.touches?.length || 1; }, { capture: true, passive: true });
    for (const n of ['touchend', 'touchcancel']) addEventListener(n, e => { if (real(e)) { fingers = e.touches?.length || 0; lifted = performance.now(); } }, { capture: true, passive: true });

    // YouTube's own ways to the next one: its button, its key, and where there is a long column of them, that.
    const WAYS = [
        () => {
            const b = document.querySelector('ytd-shorts #navigation-button-down button') ?? [...document.querySelectorAll('.ytShortsCarouselShortsA11yNavButton')].at(1);
            if (!b || b.disabled || b.getAttribute('aria-disabled') === 'true') return false;
            b.click(); return true;
        },
        () => { for (const n of ['keydown', 'keyup']) (document.body ?? document).dispatchEvent(new KeyboardEvent(n, { key: 'ArrowDown', code: 'ArrowDown', keyCode: 40, which: 40, bubbles: true, cancelable: true })); return true; },
        () => { const box = document.querySelector('ytd-shorts #shorts-container'); if (!box) return false; box.scrollBy({ top: box.clientHeight, behavior: 'smooth' }); return true; },
    ];
    let busy = false, gone = -1e9;
    const go = async v => {
        if (busy || !on() || fingers || open() || document.hidden) return;
        busy = true;
        try {
            if (!await wished() || fingers || open() || v && (v.paused && !v.ended)) return;
            const from = location.pathname;
            for (const way of WAYS) {
                if (!way()) continue;
                for (let i = 0; i < 12 && location.pathname === from; i++) await new Promise(r => { const t = setInterval(() => { clearInterval(t); r(); }, 100); });
                if (location.pathname !== from) gone = performance.now();
                if (location.pathname !== from || fingers) return;
            }
        } finally { since = performance.now(); busy = false; }
    };

    // Just before the end, because YouTube starts a Short over by itself; should that be missed, by the jump back.
    let armed = 0, last = { v: null, t: 0, at: '', src: '' }, since = performance.now(), path = '', rest = -1;
    const mine = v => on() && v.localName === 'video' && v === film() && Number.isFinite(v.duration) && v.duration > 1 && !v.closest('.ad-showing');
    document.addEventListener('timeupdate', e => {
        const v = e.target; if (!on() || !mine(v)) return;
        const t = v.currentTime, d = v.duration, left = (d - t) / Math.max(0.1, v.playbackRate), was = last;
        last = { v, t, at: location.pathname, src: v.currentSrc };
        if (was.v === v && was.at === last.at && was.src === last.src && was.t > d - Math.max(1, 0.5 * v.playbackRate) && t < Math.min(1.5, d / 3) * Math.max(1, v.playbackRate) && performance.now() - lifted > 600 && performance.now() - gone > 900) return void go(v);
        if (left > 0.4 || v.paused || armed) return;
        armed = setInterval(() => { clearInterval(armed); armed = 0; if (mine(v) && !v.paused && (v.duration - v.currentTime) / Math.max(0.1, v.playbackRate) < 0.3) go(v); }, Math.max(0, left * 1000 - 90));
    }, true);
    document.addEventListener('ended', e => { if (on() && mine(e.target) && performance.now() - gone > 900) go(e.target); }, true);

    // What never ends by itself: a live one goes on after 20 seconds, one that can't be played after 8.
    setInterval(() => {
        if (!on()) return;
        if (path !== location.pathname) { path = location.pathname; since = performance.now(); }
        if (fingers || open() || document.hidden) { since = performance.now(); return; }
        const v = film(), live = v && !v.paused && v.duration === Infinity, dead = !v || !!v.error || !v.currentSrc && !v.srcObject;
        // One that stands still right at its end, without a word of it.
        const end = v && !live && !v.paused && v.duration - v.currentTime < 0.5 && v.currentTime === rest;
        rest = v?.currentTime ?? -1;
        if (!live && !dead && !end) { since = performance.now(); return; }
        if (performance.now() - since > (live ? 20000 : end ? 1500 : 8000)) { since = performance.now(); go(live ? v : null); }
    }, 1000);
})();
