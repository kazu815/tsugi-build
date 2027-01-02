// The full screen of a page that shares the screen with another: it fills its own pane and no more, and
// the other one stays in sight. Runs in the page's own world, before anything of the page does, in every
// frame. The page asks as it always does and hears what it always hears; iOS isn't asked at all. Beside
// nothing else, all of this stands aside. Whether there is something beside it is said from Tsugi's own
// world, by an event whose name the page doesn't know.
(conf => {
    'use strict';
    if (!conf.key) return;
    const { apply, defineProperty, getOwnPropertyDescriptor: own } = Reflect, send = EventTarget.prototype.dispatchEvent, Note = CustomEvent, Ev = Event;
    const doc = document, Doc = Document.prototype, El = Element.prototype, Vid = HTMLVideoElement.prototype, text = JSON.stringify, parse = JSON.parse, soon = Promise.resolve.bind(Promise);
    let inside = !!conf.on, now = null;

    const IN = 'data-tsugi-in', WAY = 'data-tsugi-in-way', FILM = 'data-tsugi-in-film';
    const STYLE = `
        [${IN}]{position:fixed!important;inset:0!important;width:100%!important;height:100%!important;max-width:none!important;max-height:none!important;min-width:0!important;min-height:0!important;margin:0!important;padding:0!important;border:0!important;border-radius:0!important;transform:none!important;box-sizing:border-box!important;background:#000!important;z-index:2147483646!important;visibility:visible!important;opacity:1!important}
        video[${IN}]{object-fit:contain!important}
        [${FILM}="way"]{position:static!important;width:100%!important;height:100%!important;max-width:none!important;max-height:none!important;padding:0!important;margin:0!important;transform:none!important}
        [${FILM}="film"]{position:absolute!important;inset:0!important;width:100%!important;height:100%!important;max-width:none!important;max-height:none!important;margin:0!important;transform:none!important;object-fit:contain!important}
        [${WAY}]{transform:none!important;translate:none!important;scale:none!important;rotate:none!important;filter:none!important;backdrop-filter:none!important;perspective:none!important;contain:none!important;container-type:normal!important;will-change:auto!important;clip-path:none!important;mask:none!important;opacity:1!important;visibility:visible!important;content-visibility:visible!important;overflow:visible!important;z-index:2147483646!important}
        [${WAY}]>:not([${WAY}]):not([${IN}]):not(head){visibility:hidden!important;pointer-events:none!important}
        html[${WAY}],body[${WAY}]{overflow:hidden!important;background:#000!important}`;
    const sheets = new Map();
    const dress = root => { if (sheets.has(root)) return; const s = new CSSStyleSheet(); s.replaceSync(STYLE + theirs(root)); root.adoptedStyleSheets = [...root.adoptedStyleSheets, s]; sheets.set(root, s); };
    // What the page's own sheets say of its full screen holds here as well.
    const theirs = root => {
        let out = '', n = 0;
        const walk = (rules, wrap) => { for (const r of rules) {
            if (++n > 20000 || out.length > 60000) return;
            if (r.cssRules?.length && !r.selectorText) { walk(r.cssRules, r.media ? s => `@media ${r.conditionText ?? r.media.mediaText}{${s}}` : wrap); continue; }
            if (!r.selectorText || !/:(-webkit-)?full-?screen(?!-)/i.test(r.selectorText)) continue;
            const s = `${r.selectorText.replace(/:(-webkit-)?full-?screen(?!-)/gi, `[${IN}]`)}{${r.style.cssText}}`;
            out += '\n' + (wrap ? wrap(s) : s);
        } };
        for (const s of root.styleSheets) { try { walk(s.cssRules, null); } catch { /* another site's */ } }
        return out;
    };
    let ways = [], films = [], keys = null, had = null;
    const lay = e => {
        dress(doc); if (e.getRootNode() !== doc) dress(e.getRootNode());
        e.setAttribute(IN, '');
        for (let n = e.parentNode; n; n = n.parentNode ?? n.host) {
            if (n instanceof ShadowRoot) { dress(n.host.getRootNode()); continue; }
            if (n instanceof Element) { n.setAttribute(WAY, ''); ways.push(n); }
        }
    };
    const lift = () => {
        for (const e of doc.querySelectorAll(`[${IN}]`)) e.removeAttribute(IN);
        now?.e.removeAttribute(IN);
        for (const w of ways) w.removeAttribute(WAY);
        for (const f of films) f.removeAttribute(FILM);
        for (const [r, s] of sheets) r.adoptedStyleSheets = [...r.adoptedStyleSheets].filter(x => x !== s);
        ways = []; films = []; sheets.clear();
        keys?.remove(); keys = null;
    };
    // A player that only learns from iOS how large it is now keeps its film as small as before.
    const stretch = e => {
        if (now?.e !== e || e instanceof HTMLVideoElement) return;
        const v = [...e.querySelectorAll('video')].sort((a, b) => b.offsetWidth * b.offsetHeight - a.offsetWidth * a.offsetHeight)[0];
        if (!v) return;
        const r = v.getBoundingClientRect();
        if (r.width > innerWidth * .97 || r.height > innerHeight * .97) return;
        v.setAttribute(FILM, 'film'); films.push(v);
        for (let n = v.parentElement; n && n !== e; n = n.parentElement) { n.setAttribute(FILM, 'way'); films.push(n); }
        apply(send, window, [new Ev('resize')]);
    };
    // A film by itself has nothing on it to get back with.
    const key = e => {
        keys = doc.createElement('div');
        keys.attachShadow({ mode: 'closed' }).innerHTML = '<style>:host{all:initial;position:fixed;left:10px;top:10px;z-index:2147483647;visibility:visible!important;pointer-events:auto!important}button{all:unset;width:44px;height:44px;border-radius:22px;background:rgba(0,0,0,.5);display:grid;place-items:center;-webkit-tap-highlight-color:transparent}svg{width:22px;height:22px;fill:#fff}</style><button aria-label="全画面を終わる"><svg viewBox="0 0 24 24"><path d="M8 4h2v6H4V8h4zM14 4h2v4h4v2h-6zM4 14h6v6H8v-4H4zM14 14h6v2h-4v4h-2z"/></svg></button>';
        keys.addEventListener('click', ev => { ev.stopPropagation(); leave(); });
        e.parentNode?.insertBefore(keys, e.nextSibling);
        if (keys.parentNode) keys.setAttribute(WAY, '');
    };
    const tell = (on, far) => apply(send, doc, [new Note(conf.key + 'f', { detail: text({ on, far: !!far, w: innerWidth, h: innerHeight }) })]);
    const say = (e, ...names) => { for (const n of names) apply(send, e, [new Ev(n, { bubbles: true, composed: true })]); };
    const changed = e => { const t = e.isConnected ? e : doc; say(t, 'fullscreenchange', 'webkitfullscreenchange'); apply(send, window, [new Ev('resize')]); };
    const enter = (e, film) => {
        if (now?.e === e) return;
        if (now) leave();
        const v = e instanceof HTMLVideoElement;
        now = { e, film: !!film };
        // Said first: with it goes how large the frame is as it stands.
        tell(true);
        lay(e);
        if (v) { had = e.controls; e.controls = true; key(e); }
        setTimeout(() => stretch(e), 350);
        if (film) { if (v) say(e, 'webkitbeginfullscreen', 'webkitpresentationmodechanged'); }
        soon().then(() => { if (now?.e === e) changed(e); });
    };
    const leave = () => {
        if (!now) return false;
        const { e, film } = now;
        lift();
        now = null;
        if (e instanceof HTMLVideoElement && had !== null) { e.controls = had; had = null; }
        tell(false);
        if (film) say(e, 'webkitendfullscreen', 'webkitpresentationmodechanged');
        soon().then(() => changed(e));
        return true;
    };

    // ---- What a page asks with ----
    const wrap = (o, name, f) => { const d = own(o, name); if (typeof d?.value === 'function') defineProperty(o, name, { ...d, value: new Proxy(d.value, { apply: f }) }); };
    const ours = e => inside && e instanceof Element && e.isConnected;
    wrap(El, 'requestFullscreen', (f, e, a) => { if (!ours(e)) return apply(f, e, a); enter(e); return soon(); });
    for (const n of ['webkitRequestFullscreen', 'webkitRequestFullScreen']) wrap(El, n, (f, e, a) => { if (!ours(e)) return apply(f, e, a); enter(e); });
    for (const n of ['webkitEnterFullscreen', 'webkitEnterFullScreen']) wrap(Vid, n, (f, e, a) => { if (!ours(e)) return apply(f, e, a); const b = box(e); if (b && now?.e === b) leave(); else if (b) enter(b); else enter(e, true); });
    for (const n of ['webkitExitFullscreen', 'webkitExitFullScreen']) wrap(Vid, n, (f, e, a) => { if (!now) return apply(f, e, a); leave(); });
    wrap(Vid, 'webkitSetPresentationMode', (f, e, a) => { if (a[0] === 'fullscreen' && ours(e)) return enter(e, true); if (now && a[0] === 'inline') return void leave(); return apply(f, e, a); });
    wrap(Doc, 'exitFullscreen', (f, d, a) => { if (!now) return apply(f, d, a); leave(); return soon(); });
    for (const n of ['webkitExitFullscreen', 'webkitCancelFullScreen']) wrap(Doc, n, (f, d, a) => { if (!now) return apply(f, d, a); leave(); });
    const get = (o, name, f) => { const d = own(o, name); if (d?.get) defineProperty(o, name, { ...d, get: new Proxy(d.get, { apply: (g, self) => { const x = f(self); return x === undefined ? apply(g, self, []) : x; } }) }); };
    // Nobody is told of what stands in a closed tree.
    const shown = root => { if (!now) return undefined; if (now.film) return undefined; let e = now.e; for (let r = e.getRootNode(); r !== root; r = e.getRootNode()) { if (!(r instanceof ShadowRoot)) return null; e = r.host; } return e; };
    for (const n of ['fullscreenElement', 'webkitFullscreenElement', 'webkitCurrentFullScreenElement']) { get(Doc, n, shown); get(ShadowRoot.prototype, n, shown); }
    get(Doc, 'webkitIsFullScreen', () => now ? true : undefined);
    for (const n of ['fullscreenEnabled', 'webkitFullscreenEnabled']) get(Doc, n, () => inside ? true : undefined);
    get(Vid, 'webkitDisplayingFullscreen', e => now?.e === e ? true : undefined);
    get(Vid, 'webkitPresentationMode', e => now?.film && now.e === e ? 'fullscreen' : undefined);
    // YouTube's page for telephones hands the bare film to iOS. In a pane its whole player goes along, with the buttons on it.
    const BOX = '#player-container-id,#player-container,.player-container';
    const box = v => /(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname) && (v.closest('#movie_player') ? v.closest(BOX) ?? v.closest('#movie_player') : null);

    // The button of iOS's own row on a film asks nobody. It has just begun then, and goes on in the pane.
    doc.addEventListener('webkitbeginfullscreen', e => {
        const v = e.target;
        if (!inside || !e.isTrusted || !(v instanceof HTMLVideoElement)) return;
        const back = now?.e === v;
        e.stopImmediatePropagation();
        const out = own(Vid, 'webkitExitFullscreen')?.value;
        setTimeout(() => { const was = now; now = null; try { out && apply(out, v, []); } finally { now = was; } if (back) leave(); else enter(v, true); if (!v.paused || was) v.play().catch(() => {}); }, 0);
    }, true);
    addEventListener('keydown', e => { if (now && e.key === 'Escape') leave(); }, true);
    addEventListener('pagehide', () => { if (now) leave(); });

    // ---- What Tsugi says ----
    doc.addEventListener(conf.key + 'i', e => {
        let m;
        try { m = parse(e.detail); } catch { return; }
        if ('on' in m) { inside = m.on === true; if (!inside) leave(); }
        if (m.out) leave();
        // The film is in a frame of this page that is so large: the frame goes along.
        if (m.frame) {
            const [w, h] = m.frame, f = [...doc.querySelectorAll('iframe')].find(f => Math.abs(f.clientWidth - w) < 3 && Math.abs(f.clientHeight - h) < 3 && f.getClientRects().length);
            if (f && !now) { now = { e: f, film: false, frame: true }; tell(true, true); lay(f); }
        }
        if (m.free && now?.frame) { lift(); now = null; }
    });
})(/*FULL*/{});
