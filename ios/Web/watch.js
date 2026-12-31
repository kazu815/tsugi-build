// Pictures that never come. Looked for in the page itself, on the screen only; the app is told how
// many there are and one address to try from outside, nothing else.
(() => {
    'use strict';
    if (window !== window.top || globalThis.tsugiPictures) return;
    const native = webkit.messageHandlers.tsugi;
    const seen = new WeakMap();
    let asked = 0, told = 0;
    const tried = new WeakMap();

    const waiting = () => {
        const now = performance.now(), late = [];
        let there = 0;
        for (const i of document.images) {
            const r = i.getBoundingClientRect();
            if (r.width < 40 || r.height < 34 || r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) continue;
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
        if (now - asked < 6000 || told && now - told < 30000) return;
        told = now;
        const one = late.map(i => i.currentSrc || i.src).find(Boolean);
        native.postMessage({ t: 'pictures', n: late.length, one }).catch(() => {});
    };
    setInterval(look, 2000);
    // With `all` those, too, that have failed a moment ago: the line was just made anew for another page.
    globalThis.tsugiPictures = all => {
        const list = all ? [...document.images].filter(i => !i.naturalWidth && /^https?:/.test(i.currentSrc || i.src) && i.getClientRects().length) : waiting().late;
        again(list);
        return list.length;
    };
})();
