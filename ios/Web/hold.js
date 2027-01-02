// What a finger rests on or taps twice: links and pictures, in every frame, in Tsugi's own world.
// The app is told as soon as the finger comes down, because a long press is decided there and has
// no time to ask. Only fingers count, never what a page makes up.
(() => {
    'use strict';
    if (globalThis.tsugiHold) return;
    const conf = globalThis.tsugiHands ?? { twice: true, copy: true };
    const native = webkit.messageHandlers.tsugi;
    const say = m => native.postMessage(m).catch(() => {});
    const youtube = /(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname);

    const real = e => e.isTrusted || e.bench;
    const linkOf = path => {
        for (const n of path) {
            if (!(n instanceof Element)) continue;
            // A button inside of a link is meant by itself, as the three dots on a video's card are.
            if (n.matches('button,input,select,textarea,[role="button"],[contenteditable=""],[contenteditable="true"]') && !n.matches('a[href]')) return null;
            if (n.matches('a[href],area[href]')) return typeof n.href === 'string' && /^https?:/i.test(n.href) && n.href.length < 8000 ? n : null;
        }
        return null;
    };
    // Something a code could be drawn on: a picture, a drawing, a film that stands still.
    const pictureOf = path => {
        let n = 0;
        for (const e of path) {
            if (!(e instanceof Element) || ++n > 4) break;
            const name = e.localName;
            if (!(name === 'img' || name === 'canvas' || name === 'svg' || name === 'picture' || name === 'video' && e.paused || name === 'table' || n < 3 && /url\(/.test(getComputedStyle(e).backgroundImage))) continue;
            const r = e.getBoundingClientRect();
            if (r.width >= 40 && r.height >= 40) return r;
        }
        return null;
    };

    // ---- Two taps on a link ----
    // The first is let through at once where a page is loaded for it: should a second one follow,
    // the app takes that back, which costs nothing. A site that changes its page by itself has done
    // it by then, so there the first waits, as short as two taps follow each other.
    const WAIT = 190, FAR = 34;
    let down = null, first = null, soft = youtube, eat = -1e9, ate = null, again = -1e9, kept = null;
    const go = () => {
        const k = kept;
        kept = null;
        if (!k) return;
        clearTimeout(k.timer);
        // Pages like YouTube put their cards together anew at any moment, also while this tap waits. Then
        // it goes to the same link as it stands now, and if there is none any more, to where it led.
        if (!k.target.isConnected) {
            const same = a => a && a.isConnected && a.href === k.href ? a : null;
            k.target = same(k.a) ?? same(document.elementFromPoint(k.e.clientX, k.e.clientY)?.closest('a[href]')) ?? [...document.links].find(a => a.href === k.href && a.getClientRects().length);
            if (!k.target) { if (k.href && location.href === k.from) location.assign(k.href); return; }
        }
        const { clientX, clientY, screenX, screenY } = k.e;
        const c = new MouseEvent('click', { bubbles: true, cancelable: true, composed: true, view: window, detail: 1, button: 0, clientX, clientY, screenX, screenY });
        c.again = true;
        k.target.dispatchEvent(c);
    };
    const twice = (href, e) => {
        if (kept) { clearTimeout(kept.timer); kept = null; }
        first = null;
        eat = performance.now();
        ate = href;
        globalThis.tsugiTwice = eat;
        if (href && e.cancelable) e.preventDefault();
        say({ t: 'twice', href: href ?? null });
    };
    addEventListener('touchstart', e => {
        if (!real(e)) return;
        down = null;
        if (e.touches.length !== 1 || globalThis.tsugiRapid?.busy) { first = null; go(); return; }
        const path = e.composedPath(), p = e.touches[0], a = linkOf(path), pic = a ? null : pictureOf(path), now = performance.now();
        if (conf.copy) free(path, !!a, p);
        // More than two: nobody does that to open a tab. The page seemed not to answer, and the link is
        // to be opened right here.
        const more = a && now - eat < 1100 && a.href === ate || now - again < 900;
        if (more) first = null;
        const near = first && now - first.at < 330 && Math.hypot(p.clientX - first.x, p.clientY - first.y) < FAR;
        down = { x: p.clientX, y: p.clientY, at: now, href: a?.href ?? null, pic: !!pic, more, second: near && (a ? a.href === first.href : pic && first.pic) };
        // The first one goes on waiting for what becomes of this finger.
        if (down.second && kept) clearTimeout(kept.timer); else if (kept) go();
        // Also that it is on nothing of the kind: the app would wait for that otherwise.
        say({ t: 'grip', href: down.href, pic: pic ? [p.clientX - pic.left, p.clientY - pic.top, pic.width, pic.height] : null, words: a ? (a.innerText || a.getAttribute('aria-label') || a.title || '').replace(/\s+/g, ' ').trim().slice(0, 120) : '' });
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => {
        const p = e.touches[0];
        if (down && p && Math.hypot(p.clientX - down.x, p.clientY - down.y) > 10) { const was = down; down = null; first = null; if (was.second) go(); }
    }, { capture: true, passive: true });
    addEventListener('touchcancel', () => { const was = down; down = null; first = null; if (was?.second) go(); }, { capture: true, passive: true });
    addEventListener('touchend', e => {
        if (!real(e) || !down) return;
        const d = down, now = performance.now();
        down = null;
        if (now - d.at > 380 || !(d.href || d.pic)) { first = null; if (d.second) go(); return; }
        if (!conf.twice) return;
        if (d.more) {
            if (again < eat) say({ t: 'more', href: d.href });
            [again, eat, first] = [now, -1e9, null];
            return;
        }
        if (d.second) return twice(d.href, e);
        first = { href: d.href, pic: d.pic, x: d.x, y: d.y, at: now };
    }, { capture: true, passive: false });
    addEventListener('click', e => {
        if (!real(e) || e.again || !conf.twice) return;
        const now = performance.now();
        if (now - eat < 700) { e.preventDefault(); e.stopImmediatePropagation(); return; }
        const a = first?.href && now - first.at < 500 ? linkOf(e.composedPath()) : null;
        if (!a || e.metaKey || e.ctrlKey || e.shiftKey || a.href !== first.href) return;
        const own = a.target && !/^_(self|top|parent)$/i.test(a.target) || a.hasAttribute('download');
        if (!soft && !own) return;
        e.preventDefault(); e.stopImmediatePropagation();
        kept = { e, a, href: a.href, from: location.href, target: e.composedPath()[0], timer: setTimeout(() => {
            // It is on its way now: a tap after this is one of its own.
            first = null; say({ t: 'went' }); go();
        }, Math.max(0, WAIT - (now - first.at))) };
    }, true);
    // The page answered a tap on a link itself: it is one of those.
    addEventListener('click', e => { if (!soft && real(e) && e.defaultPrevented && linkOf(e.composedPath())) soft = true; });

    // ---- Words that a page won't let be marked ----
    // Only what the finger is on, and only if it is something to read: buttons, maps and games say
    // for good reasons that they aren't to be marked.
    const MARK = 'data-tsugi-read';
    let sheet = null;
    const NOT = 'button,input,select,textarea,canvas,video,nav,[role="button"],[role="tab"],[role="menuitem"],[role="slider"],[role="application"],[draggable="true"],[contenteditable=""],[contenteditable="true"],.leaflet-container,.mapboxgl-map,.maplibregl-map,.gm-style,.monaco-editor,.CodeMirror,.cm-editor';
    const dress = () => {
        if (sheet) return;
        sheet = new CSSStyleSheet();
        sheet.replaceSync(`[${MARK}],[${MARK}] :not(${NOT}){-webkit-user-select:text!important;user-select:text!important}[${MARK}] img,img[${MARK}]{-webkit-touch-callout:default!important}`);
        document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
    };
    const own = e => { let s = ''; for (const n of e.childNodes) if (n.nodeType === 3) s += n.data; return s.trim().length; };
    let reading = false;
    // On YouTube only what somebody wrote: a finger on a film, a Short or a card of the list moves those.
    const WRITTEN = '[class*="omment"],ytd-comments,ytd-comment-thread-renderer,ytm-comment-thread-renderer,ytd-watch-metadata,ytd-text-inline-expander,[class*="escription"]', FILM = '.html5-video-player,#player-container-id,shorts-page,ytd-shorts,ytd-reel-video-renderer,ytm-reel-player-overlay-renderer';
    // A game: what is drawn lies under the finger, or the page moves things itself.
    const played = (t, p) => !!globalThis.tsugiRapid?.busy || getComputedStyle(t).touchAction === 'none' || document.elementsFromPoint(p.clientX, p.clientY).some(e => e.localName === 'canvas' && e.offsetWidth > 200 && e.offsetHeight > 150);
    const free = (path, link, p) => {
        const t = path.find(n => n instanceof Element);
        reading = false;
        if (!t || !(t instanceof HTMLElement) || t.closest(NOT)) return;
        if (youtube && (link || !t.closest(WRITTEN) || t.closest(FILM))) return;
        if (played(t, p)) return;
        // Short words are read as well, but not where they name a link or something to press.
        const least = link || getComputedStyle(t).cursor === 'pointer' ? 12 : 2;
        if (t.localName === 'img') { if (getComputedStyle(t).webkitTouchCallout === 'none') { dress(); t.setAttribute(MARK, ''); } return; }
        let block = t;
        while (block && own(block) < least) { block = block.parentElement; if (!block || block === document.body || t.textContent.length > 4000 || block.textContent.length > 20000) { block = null; } }
        if (!block) return;
        reading = true;
        if (getComputedStyle(block).webkitUserSelect !== 'none' || block.closest(`[${MARK}]`)) return;
        // As far up as the page says no, so that a mark can go on over the paragraphs around.
        let top = block;
        for (let p = block.parentElement; p && p !== document.documentElement && getComputedStyle(p).webkitUserSelect === 'none' && !p.querySelector('canvas'); p = p.parentElement) top = p;
        dress();
        top.setAttribute(MARK, '');
    };
    const wide = on => {
        // For this site everything, whatever it is. Asked for by hand.
        dress();
        sheet.replaceSync(on ? '*:not(input):not(textarea){-webkit-user-select:text!important;user-select:text!important;-webkit-touch-callout:default!important}' : `[${MARK}],[${MARK}] :not(${NOT}){-webkit-user-select:text!important;user-select:text!important}`);
    };
    if (conf.open) { wide(true); }
    const typed = () => { const a = document.activeElement; return !!a && (a.isContentEditable || /^(INPUT|TEXTAREA|IFRAME)$/.test(a.tagName)); };
    // A page that forbids it listens for the moment and says no. It isn't told.
    for (const n of ['selectstart', 'copy', 'contextmenu']) {
        addEventListener(n, e => {
            if (!e.isTrusted || !(conf.open || conf.copy && (!youtube || reading)) || typed()) return;
            const t = e.composedPath().find(x => x instanceof Element) ?? e.target?.parentElement;
            if (!conf.open && (n === 'contextmenu' ? t?.localName !== 'img' && !reading : n === 'selectstart' && (!reading || t?.closest?.(NOT)))) return;
            if (n === 'copy' && !String(getSelection())) return;
            e.stopImmediatePropagation();
        }, true);
    }

    // ---- The long press ----
    // Tsugi has an answer of its own to a finger that rests on a link, so WebKit's doesn't come as well.
    const bare = new CSSStyleSheet();
    bare.replaceSync('a[href],a[href] *,area[href]{-webkit-touch-callout:none!important}');
    const calm = on => {
        const has = document.adoptedStyleSheets.includes(bare);
        if (on && !has) document.adoptedStyleSheets = [...document.adoptedStyleSheets, bare];
        else if (!on && has) document.adoptedStyleSheets = document.adoptedStyleSheets.filter(s => s !== bare);
    };
    calm(!!conf.hover);
    // A page that sets its own list of sheets drops this one.
    addEventListener('load', () => calm(!!conf.hover));
    addEventListener('touchstart', () => { if (conf.hover) calm(true); }, { capture: true, passive: true });

    globalThis.tsugiHold = { hover(on) { conf.hover = on; calm(on); }, open(on) { conf.open = on; wide(on); }, twice(on) { conf.twice = on; } };
})();
