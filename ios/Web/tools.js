// What the menu can do with a page. Loaded into Tsugi's own world the first time it's needed.
(() => {
    'use strict';
    if (globalThis.tsugiTools) return;
    const native = webkit.messageHandlers.tsugi;

    let place = null;

    // ---- Choosing something to hide ----

    let frame = null, box = null, chosen = null, trail = [];
    const esc = CSS.escape;
    // As short as still means only this, and without the numbers a site counts its boxes with.
    const selector = el => {
        const one = e => {
            if (e.id && !/\d{3,}|[a-f0-9]{8,}/.test(e.id) && document.querySelectorAll('#' + esc(e.id)).length === 1) return ['#' + esc(e.id), true];
            const names = [...e.classList].filter(c => !/\d{3,}|^(css|sc|jsx)-|[A-Za-z0-9_-]{24,}/.test(c)).slice(0, 3);
            let s = e.tagName.toLowerCase() + names.map(c => '.' + esc(c)).join('');
            const like = [...(e.parentElement?.children ?? [])].filter(x => x.matches(s));
            if (like.length > 1) s += `:nth-child(${[...e.parentElement.children].indexOf(e) + 1})`;
            return [s, false];
        };
        const parts = [];
        for (let e = el; e && e !== document.documentElement; e = e.parentElement) {
            const [s, enough] = one(e);
            parts.unshift(s);
            const whole = parts.join(' > ');
            if (enough || parts.length > 1 && document.querySelectorAll(whole).length === 1) return whole;
        }
        return parts.join(' > ');
    };
    const mark = () => {
        if (!chosen || !box) return;
        const r = chosen.getBoundingClientRect();
        box.style.cssText = `position:fixed;left:${r.left}px;top:${r.top}px;width:${r.width}px;height:${r.height}px;background:rgba(240,184,73,.28);outline:2px solid #F0B849;box-shadow:0 0 24px rgba(255,106,18,.6);pointer-events:none;transition:all .16s ease-out;z-index:2147483647`;
        native.postMessage({ t: 'picked', name: chosen.tagName.toLowerCase(), size: `${Math.round(r.width)}×${Math.round(r.height)}` }).catch(() => {});
    };
    const choose = e => {
        e.preventDefault(); e.stopImmediatePropagation();
        if (e.type !== 'click') return;
        frame.style.pointerEvents = 'none';
        const el = document.elementFromPoint(e.clientX, e.clientY);
        frame.style.pointerEvents = 'auto';
        if (!el || el === document.documentElement || el === document.body) return;
        chosen = el; trail = []; mark();
    };
    const TAPS = ['click', 'pointerdown', 'pointerup', 'mousedown', 'mouseup', 'touchstart', 'touchend'];

    // ---- Translating ----

    let texts = [], first = [];

    // YouTube's row at the top: with too little room its parts slide over each other, and the search
    // field shrinks to a sliver.
    const tight = () => {
        const row = document.querySelector('ytd-masthead #container');
        if (!row) return false;
        const seen = e => { const r = e?.getBoundingClientRect(); return r && r.width > 0 && r.height > 0 && getComputedStyle(e).visibility !== 'hidden' ? r : null; };
        const bits = [...row.querySelectorAll('button,a[href],input,yt-icon-button,img')].filter(e => !e.querySelector('button,a[href],input')).map(e => ({ e, r: seen(e) })).filter(b => b.r && b.r.width > 8 && b.r.top < 60);
        for (const a of bits) for (const b of bits) {
            if (a === b || a.e.contains(b.e) || b.e.contains(a.e)) continue;
            const w = Math.min(a.r.right, b.r.right) - Math.max(a.r.left, b.r.left), h = Math.min(a.r.bottom, b.r.bottom) - Math.max(a.r.top, b.r.top);
            // Buttons in one and the same case may lie over each other on purpose.
            if (w > 6 && h > 6 && a.e.parentElement?.parentElement !== b.e.parentElement?.parentElement && !a.e.closest('form')?.contains(b.e)) return true;
        }
        const field = seen(row.querySelector('input[name="search_query"],input#search'));
        return !!field && field.width < 150 && !document.activeElement?.matches('input');
    };

    globalThis.tsugiTools = {
        pick(on) {
            frame?.remove();
            frame = box = chosen = null;
            if (!on) return;
            // The watchman takes clear sheets away. Not this one.
            frame = globalThis.tsugiOwn = document.createElement('div');
            frame.style.cssText = 'position:fixed;inset:0;z-index:2147483647;cursor:crosshair;touch-action:pan-y';
            const root = frame.attachShadow({ mode: 'closed' });
            box = document.createElement('div');
            root.append(box);
            for (const t of TAPS) frame.addEventListener(t, choose, true);
            addEventListener('scroll', mark, { passive: true });
            document.documentElement.append(frame);
        },
        wider() { const p = chosen?.parentElement; if (p && p !== document.body && p !== document.documentElement) { trail.push(chosen); chosen = p; mark(); } },
        closer() { if (trail.length) { chosen = trail.pop(); mark(); } },
        // Returns the selector to remember.
        take() {
            if (!chosen) return null;
            const s = selector(chosen);
            for (const e of document.querySelectorAll(s)) e.style.setProperty('display', 'none', 'important');
            chosen = null; trail = []; box.style.cssText = '';
            return s;
        },

        read() {
            const copy = document.cloneNode(true);
            const a = new Readability(copy, { charThreshold: 250 }).parse();
            return a && { title: a.title, by: a.byline, site: a.siteName, body: a.content, dir: a.dir, lang: a.lang || document.documentElement.lang };
        },
        readable() {
            let n = 0;
            for (const p of document.querySelectorAll('p,article section,.article-body')) { const l = p.textContent.trim().length; if (l > 80) n += l; if (n > 700) return true; }
            return false;
        },

        // Texts in reading order, those in view first.
        gather() {
            const walk = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, { acceptNode: n => {
                const p = n.parentElement;
                if (!p || n.data.trim().length < 2 || !/\p{L}/u.test(n.data)) return 2;
                if (p.closest('script,style,noscript,code,pre,textarea,[translate="no"],.notranslate')) return 2;
                return p.offsetParent || getComputedStyle(p).position === 'fixed' ? 1 : 2;
            } });
            const found = [];
            for (let n; (n = walk.nextNode()) && found.length < 3000;) if (!texts.includes(n)) found.push(n);
            const from = texts.length;
            texts.push(...found); first.push(...found.map(n => n.data));
            return { from, texts: found.map(n => n.data.trim()) };
        },
        put(from, list) {
            list.forEach((t, i) => {
                const n = texts[from + i], o = first[from + i];
                if (n?.isConnected && t) n.data = /^\s*/.exec(o)[0] + t + /\s*$/.exec(o)[0];
            });
        },
        original() { texts.forEach((n, i) => { if (n.isConnected) n.data = first[i]; }); texts = []; first = []; },

        // How wide the page itself is made, against the room it has. One wide table or picture in
        // a page that fits doesn't count; the page's own frame does.
        fit() {
            const root = document.scrollingElement ?? document.documentElement, body = document.body;
            const have = document.documentElement.clientWidth;
            if (!body || !have) return null;
            const hides = e => /hidden|clip/.test(getComputedStyle(e).overflowX);
            let need = have, cut = false;
            if (root.scrollWidth > have + 4 || hides(body) || hides(document.documentElement)) {
                const tall = Math.min(innerHeight * 0.6, root.scrollHeight * 0.4);
                const walk = (e, depth) => {
                    for (const c of e.children) {
                        if (/^(TABLE|PRE|CODE|IMG|IFRAME|VIDEO|CANVAS|SCRIPT|STYLE|SVG)$/i.test(c.tagName)) continue;
                        const r = c.getBoundingClientRect(), s = getComputedStyle(c);
                        // Menus wait outside the edge until they're called.
                        if (!r.width || s.visibility === 'hidden' || r.left >= have - 2 || r.right <= 0) continue;
                        const bar = r.top + scrollY < 220 && r.height > 24 && r.left <= 40;
                        if (s.position !== 'fixed' && !bar && r.height < tall) continue;
                        const right = r.right + scrollX;
                        if (right > need && right < have * 4) { need = right; if (hides(e)) cut = true; }
                        if (depth && !/auto|scroll/.test(s.overflowX)) walk(c, depth - 1);
                    }
                };
                walk(body, 4);
            }
            return { have, need: Math.ceil(need), cut, tight: tight() };
        },

        // A page that gets narrower or wider flows anew. What was at the top stays there.
        keep() {
            place = null;
            if (scrollY < 40) return;
            for (let y = 90; y < innerHeight * 0.7 && !place; y += 30) {
                for (let e = document.elementFromPoint(innerWidth / 2, y); e && e !== document.body; e = e.parentElement) {
                    if (/^(fixed|sticky)$/.test(getComputedStyle(e).position)) { place = null; break; }
                    const r = e.getBoundingClientRect();
                    if (!place && r.height < innerHeight * 1.5) place = { e, part: Math.max(0, (y - r.top) / r.height), y };
                }
            }
        },
        settle() {
            if (!place?.e.isConnected) return;
            const r = place.e.getBoundingClientRect(), by = r.top + place.part * r.height - place.y;
            if (Math.abs(by) > 2) scrollBy({ top: by, behavior: 'instant' });
        },

        // The pictures a site offers for itself, the one that fits best first.
        icons() {
            const out = [];
            for (const l of document.querySelectorAll('link[rel~="icon" i],link[rel^="apple-touch-icon" i]')) {
                if (!/^https:/.test(l.href) || l.href.length > 2000 || /svg/i.test(l.type) || /\.svg([?#]|$)/i.test(l.href)) continue;
                const touch = /apple/i.test(l.rel), size = Math.max(0, ...(l.getAttribute('sizes') || '').split(/\s+/).map(s => parseInt(s) || 0)) || (touch ? 180 : 32);
                out.push([size < 48 ? 1000 - size : Math.abs(size - 96), l.href]);
            }
            const urls = out.sort((a, b) => a[0] - b[0]).slice(0, 3).map(o => o[1]);
            if (location.protocol === 'https:') urls.push(location.origin + '/favicon.ico');
            return [...new Set(urls)];
        },

        top() { scrollTo({ top: 0, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' }); },
    };
})();
