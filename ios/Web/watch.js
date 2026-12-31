// Pictures that never come. Looked for in the page itself, on the screen only; the app is told how
// many there are and one address to try from outside, nothing else.
(() => {
    'use strict';
    if (window !== window.top || globalThis.tsugiPictures) return;
    const native = webkit.messageHandlers.tsugi;
    const seen = new WeakMap();
    let asked = 0, told = 0;
    const tried = new WeakMap();

    const address = i => { const s = i.currentSrc || i.src; return /^https?:/.test(s) ? s : ''; };
    const waiting = () => {
        const now = performance.now(), late = [];
        let there = 0;
        for (const i of document.images) {
            const r = i.getBoundingClientRect();
            if (r.width < 40 || r.height < 34 || r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) continue;
            const src = address(i);
            // A point that only keeps the place for a picture isn't one.
            if (i.naturalWidth > 2 || i.naturalWidth && src || /^(data:image\/svg|blob:)/.test(i.currentSrc || i.src)) { there++; seen.delete(i); continue; }
            // Without an address it waits for the page's own script to give it one.
            const s = seen.get(i);
            if (!s || s.src !== src) { seen.set(i, { src, at: now }); continue; }
            if (now - s.at > 7000 && i.checkVisibility?.({ checkOpacity: false, checkVisibilityCSS: true }) !== false) late.push(i);
        }
        return { late, there };
    };
    const again = list => {
        for (const i of list) {
            const src = i.getAttribute('src'), set = i.getAttribute('srcset');
            if (set) { i.removeAttribute('srcset'); i.setAttribute('srcset', set); }
            if (src && address(i)) { i.removeAttribute('src'); i.setAttribute('src', src); }
        }
        // Those that wait to be seen are looked at anew.
        dispatchEvent(new Event('scroll')); dispatchEvent(new Event('resize'));
    };
    const look = () => {
        if (document.hidden || !navigator.onLine || document.readyState === 'loading') return;
        const now = performance.now(), { late, there } = waiting();
        // One or two broken pictures among many are the site's own affair. They are asked for once more
        // each, and that's all; where they are most of what the page has, more is wrong.
        const large = late.some(i => { const r = i.getBoundingClientRect(); return r.width * r.height > 9000; });
        if (late.length < 3 && !(large && late.length > there) || late.length < there) {
            const one = late.filter(i => tried.get(i) !== (i.currentSrc || i.src));
            for (const i of one) tried.set(i, i.currentSrc || i.src);
            if (one.length) again(one);
            if (told && !late.length && there) { told = 0; native.postMessage({ t: 'pictures', n: 0 }).catch(() => {}); }
            asked = 0;
            return;
        }
        if (!asked) { asked = now; again(late); return; }
        if (now - asked < 6000 || told && now - told < 15000) return;
        told = now;
        const one = late.map(address).find(Boolean);
        native.postMessage({ t: 'pictures', n: late.length, one, how: count() }).catch(() => {});
    };
    // In numbers only: pictures on the screen that are there, on their way, failed, and without an
    // address; then the largest film: how far it is, how wide, how many of its pictures were made, and when.
    const onScreen = e => { const r = e.getBoundingClientRect(); return r.width > 40 && r.height > 34 && r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth ? r : null; };
    const count = () => {
        const n = [0, 0, 0, 0];
        for (const i of document.images) if (onScreen(i)) n[!address(i) && i.naturalWidth < 3 ? 3 : i.naturalWidth ? 0 : i.complete ? 2 : 1]++;
        const v = film();
        return n.concat(v ? [v.readyState, v.videoWidth, v.getVideoPlaybackQuality?.().totalVideoFrames ?? -1, Math.round(v.currentTime)] : []);
    };
    const film = () => [...document.querySelectorAll('video')].filter(onScreen).sort((a, b) => b.offsetWidth * b.offsetHeight - a.offsetWidth * a.offsetHeight)[0];
    // Where pictures should be seen, so that the app can look whether they are: what has come may
    // still not be drawn. Words beside them tell whether the look itself can be trusted.
    globalThis.tsugiSight = () => {
        const bare = (e, r) => { const x = r.left + r.width / 2, y = r.top + r.height / 2, t = x > 0 && y > 0 && x < innerWidth && y < innerHeight && document.elementFromPoint(x, y); return t && (t === e || t.contains(e) || e.parentElement?.parentElement?.contains(t)); };
        const inner = r => [r.left + r.width * .15, r.top + r.height * .2, r.width * .7, r.height * .55].map(Math.round);
        const pictures = [], words = [];
        for (const i of document.images) {
            const r = i.naturalWidth > 40 && i.complete && onScreen(i);
            if (!r || r.width < 60 || getComputedStyle(i).visibility !== 'visible' || !(+getComputedStyle(i).opacity > .5) || !bare(i, r)) continue;
            pictures.push(inner(r)); if (pictures.length > 7) break;
        }
        for (const e of document.querySelectorAll('h1,h2,h3,a,p,span')) {
            const r = e.childElementCount || e.textContent.trim().length < 6 ? null : e.getBoundingClientRect();
            if (!r || r.width < 50 || r.height < 10 || r.top < 0 || r.bottom > innerHeight || r.left < 0 || r.right > innerWidth || !bare(e, r)) continue;
            words.push([r.left, r.top, Math.min(r.width, 160), Math.min(r.height, 40)].map(Math.round)); if (words.length > 3) break;
        }
        const v = film(), f = v && !v.paused && v.readyState > 1 && onScreen(v);
        return { wide: innerWidth, how: count(), pictures, words, film: f ? inner(f) : [] };
    };
    setInterval(look, 2000);
    // With `all` those, too, that have failed a moment ago: the line was just made anew for another page.
    globalThis.tsugiPictures = all => {
        const list = all ? [...document.images].filter(i => !i.naturalWidth && address(i) && i.getClientRects().length) : waiting().late;
        again(list);
        return list.length;
    };
})();
