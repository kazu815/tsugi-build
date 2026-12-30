// Pictures that never come. Looked for in the page itself, on the screen only; the app is told how
// many there are and one address to try from outside, nothing else.
(() => {
    'use strict';
    if (window !== window.top || globalThis.tsugiPictures) return;
    const native = webkit.messageHandlers.tsugi;
    const seen = new WeakMap();
    let asked = 0, told = 0;

    const waiting = () => {
        const now = performance.now(), late = [];
        let there = 0;
        for (const i of document.images) {
            const r = i.getBoundingClientRect();
            if (r.width < 60 || r.height < 34 || r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) continue;
            if (i.naturalWidth > 0) { there++; seen.delete(i); continue; }
            const src = i.currentSrc || i.src;
            // Without an address it waits for the page's own script to give it one.
            if (src && !/^https?:/.test(src)) continue;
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
            if (src) { i.removeAttribute('src'); i.setAttribute('src', src); }
        }
        // Those that wait to be seen are looked at anew.
        dispatchEvent(new Event('scroll')); dispatchEvent(new Event('resize'));
    };
    const look = () => {
        if (document.hidden || !navigator.onLine || document.readyState === 'loading') return;
        const now = performance.now(), { late, there } = waiting();
        // One or two broken pictures are the site's own affair.
        if (late.length < 3 || late.length < there) {
            if (told && !late.length && there) { told = 0; native.postMessage({ t: 'pictures', n: 0 }).catch(() => {}); }
            if (!late.length) asked = 0;
            return;
        }
        if (!asked) { asked = now; again(late); return; }
        if (now - asked < 6000 || told && now - told < 30000) return;
        told = now;
        const one = late.map(i => i.currentSrc || i.src).find(Boolean);
        native.postMessage({ t: 'pictures', n: late.length, one }).catch(() => {});
    };
    setInterval(look, 2000);
    globalThis.tsugiPictures = () => { const { late } = waiting(); again(late); return late.length; };
})();
