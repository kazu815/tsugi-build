// YouTube changes how ads reach the player more often than lists can follow. What slips through
// is ended here: muted, sent to its last moment, and skipped.
(() => {
    if (!/(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname)) return;
    // WebKit weighs every short timer that is set while a finger comes down: if something new shows
    // up when it fires, the tap counts as pointing at things and no click follows. Tsugi's own
    // timers must not be among them, and one that repeats isn't.
    const later = (f, ms) => { const i = setInterval(() => { clearInterval(i); f(); }, ms); return i; };
    const native = webkit.messageHandlers.tsugi;
    const SKIP = '.ytp-ad-skip-button-modern,.ytp-skip-ad-button,.ytp-ad-skip-button,.ytp-ad-overlay-close-button,.ytm-skip-ad-button';
    let quieted = null;
    const look = () => {
        const player = document.querySelector('.html5-video-player.ad-showing,.html5-video-player.ad-interrupting');
        const video = player?.querySelector('video');
        if (!player) {
            if (quieted) { quieted.v.muted = quieted.muted; quieted = null; }
            return;
        }
        if (video) {
            if (!quieted) { quieted = { v: video, muted: video.muted }; native.postMessage({ t: 'count', tally: { video: 1 } }); }
            video.muted = true;
            if (Number.isFinite(video.duration) && video.currentTime < video.duration - 0.3) video.currentTime = video.duration - 0.1;
        }
        for (const b of player.querySelectorAll(SKIP)) b.click();
    };
    // It is said by the player's own class; what else changes on the page doesn't matter.
    new MutationObserver(list => { if (list.some(m => m.target.classList.contains('html5-video-player'))) look(); }).observe(document, { subtree: true, attributes: true, attributeFilter: ['class'] });
    setInterval(look, 400);

    // ---- "Experiencing interruptions?" ----
    // YouTube says so when a video starts late, which it does where ads are missing. Known by its
    // words or by the help page it leads to; other notices ("saved to Watch later") stay.

    const CUT = 'data-tsugi-cut';
    const NOTICE = 'yt-notification-action-renderer,ytm-notification-action-renderer,tp-yt-paper-toast,snackbar-container,toast-container,[class*="nackbar"],[class*="oastContainer"]';
    const LATE = /再生.{0,8}(中断|途切れ)|experiencing interruptions/i;
    const cut = document.createElement('style');
    cut.textContent = `[${CUT}]{display:none!important}`;
    const notices = () => {
        for (const e of document.querySelectorAll(NOTICE)) {
            const text = e.textContent || '';
            const late = text.length < 300 && !e.querySelector('video') && (LATE.test(text) || !!e.querySelector('a[href*="youtube/answer/3037019"]'));
            if (e.getAttribute(CUT) === 'box' || late === e.hasAttribute(CUT)) continue;
            if (!late) { e.removeAttribute(CUT); continue; }
            if (!cut.isConnected) (document.head ?? document.documentElement).append(cut);
            e.setAttribute(CUT, '');
            native.postMessage({ t: 'count', tally: { hidden: 1 } });
        }
    };
    // What it says, if that is little. Of a large part only as much is read as it takes to know.
    const brief = n => {
        if (n.nodeType === 3) return n.data.length > 300 ? null : n.data;
        if (n.nodeType !== 1) return null;
        const walk = document.createTreeWalker(n, NodeFilter.SHOW_TEXT);
        let text = '', met = 0;
        for (let t; (t = walk.nextNode());) { text += t.data; if (text.length > 300 || ++met > 40) return null; }
        return text;
    };
    const about = list => list.some(m => m.type === 'attributes' ? m.target.matches(NOTICE) : m.target.parentElement?.closest(NOTICE) || m.target.matches?.(NOTICE) || [...m.addedNodes].some(n => n.nodeType === 1 && (n.matches(NOTICE) || n.firstElementChild && n.querySelector(NOTICE))));
    // By whatever name YouTube calls the box: what has these words and stands fixed over the page.
    const boxed = list => {
        for (const m of list) for (const n of m.type === 'characterData' ? [m.target] : m.addedNodes) {
            const text = brief(n);
            if (!text || !LATE.test(text)) continue;
            for (let e = n.nodeType === 1 ? n : n.parentElement; e && e !== document.body; e = e.parentElement) {
                if (e.hasAttribute(CUT) || (e.textContent || '').length > 300 || e.querySelector('video,h1')) break;
                if (getComputedStyle(e).position !== 'fixed') continue;
                if (!cut.isConnected) (document.head ?? document.documentElement).append(cut);
                e.setAttribute(CUT, 'box');
                native.postMessage({ t: 'count', tally: { hidden: 1 } });
                break;
            }
        }
        for (const e of document.querySelectorAll(`[${CUT}="box"]`)) if (!LATE.test(e.textContent || '')) e.removeAttribute(CUT);
    };
    // Runs before the change is drawn, so that nothing flashes up.
    new MutationObserver(list => { if (about(list)) notices(); boxed(list); }).observe(document, { subtree: true, childList: true, characterData: true, attributes: true, attributeFilter: ['opened', 'href'] });

    // ---- Light and dark ----
    // YouTube asks once, when it opens, whether the iPad is dark. When Tsugi's look changes later
    // it follows at once, unless the person chose one of the two in YouTube itself.
    if (window === window.top) {
        const mq = matchMedia('(prefers-color-scheme: dark)'), root = document.documentElement, is = () => root.hasAttribute('dark');
        let was = mq.matches;
        const chosen = () => { const f = parseInt(document.cookie.match(/(?:^|; )PREF=[^;]*?\bf6=([0-9a-f]+)/)?.[1] ?? '0', 16); return !!(f & 0x80400) && !(f & 0x40000000); };
        mq.addEventListener('change', () => {
            const followed = is() === was && !chosen();
            was = mq.matches;
            if (followed) later(() => { if (is() !== mq.matches) root.toggleAttribute('dark', mq.matches); }, 120);
        });
    }

    // ---- One tap, one video ----

    const PLAYER = '.html5-video-player,#player-controls,ytm-custom-control';
    const FILM = /^\/(watch|shorts\/|live\/)/;
    const film = u => { try { const l = new URL(u, location.href); return /(^|\.)youtube\.com$/.test(l.hostname) && FILM.test(l.pathname) ? l.searchParams.get('v') ?? l.pathname : null; } catch { return null; } };
    let touch = null, finger = -1e9, made = -1e9, making = false, wanted = null;
    const inPlayer = e => e.composedPath().some(x => x instanceof Element && x.matches(PLAYER));
    const linkOf = e => e.composedPath().find(x => x instanceof HTMLAnchorElement && x.href);

    // The mouse that WebKit makes up for a finger opens previews and buttons over the video. They
    // are what makes a tap count as pointing. A real mouse keeps them, and so does the player.
    const hover = e => {
        if (!e.isTrusted || performance.now() - finger > 1500) return;
        if (touch && !touch.hover) { touch.hover = true; const t = touch; later(() => press(t), 550); }
        if (!inPlayer(e)) e.stopImmediatePropagation();
    };
    for (const t of ['mousemove', 'mouseover', 'mouseenter']) addEventListener(t, hover, true);
    addEventListener('pointerdown', e => {
        if (!e.isTrusted) return;
        if (e.pointerType === 'mouse') { finger = -1e9; touch = null; }
        if (wanted && inPlayer(e)) wanted = null;
    }, true);
    addEventListener('touchstart', e => {
        if (!e.isTrusted) return;
        const p = e.touches[0], a = linkOf(e);
        finger = performance.now();
        touch = e.touches.length === 1 && a && film(a.href) && !inPlayer(e) ? { a, target: e.composedPath()[0], x: p.clientX, y: p.clientY, at: finger, from: location.href } : null;
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => {
        const p = e.touches[0];
        if (touch && p && Math.hypot(p.clientX - touch.x, p.clientY - touch.y) > 10) touch = null;
    }, { capture: true, passive: true });
    addEventListener('touchcancel', () => { touch = null; }, true);
    addEventListener('touchend', e => {
        if (!e.isTrusted) return;
        finger = performance.now();
        if (touch && finger - touch.at > 450) touch = null; // held, not tapped
        // The first tap on a page comes as a click only after most of a second, whatever else is on
        // the page, and whoever taps again by then has tapped twice. A little longer than a click
        // usually takes, the link is pressed for the person; what comes late isn't another one.
        if (touch) { const t = touch; later(() => press(t), 330); }
    }, { capture: true, passive: true });
    // WebKit saw the tap and still sent no click: the link is pressed for it.
    const press = t => {
        if (touch !== t) return;
        touch = null;
        // Two taps: that film goes into a tab of its own.
        if (performance.now() - (globalThis.tsugiTwice ?? -1e9) < 1500) return;
        if (location.href !== t.from || !t.a.isConnected) return;
        made = performance.now(); making = true;
        try { (t.target.isConnected && typeof t.target.click === 'function' ? t.target : t.a).click(); } finally { making = false; }
    };
    // The same for everything else that can be pressed: thumbs, saving, subscribing, a row of a menu. WebKit
    // takes a tap for mere pointing when something on the page shows up or goes just then. It is pressed
    // once, whatever comes late: a second press of a thumb would take the first one back.
    const KEY = 'button,[role="button"],a[href],[role="tab"],[role="menuitem"],[role="option"],tp-yt-paper-item,yt-chip-cloud-chip-renderer,summary';
    const named = e => `${e.localName} ${e.getAttribute('aria-label') ?? e.textContent.trim().slice(0, 60)}`;
    let key = null;
    addEventListener('touchstart', e => {
        if (!e.isTrusted && !e.again) return;
        key = null;
        if (touch || e.touches.length !== 1 || inPlayer(e)) return;
        const path = e.composedPath().filter(x => x instanceof Element), b = path.find(x => x.matches(KEY));
        if (!b || path.some(x => x.matches('input,textarea,select,[contenteditable="true"]')) || b.matches('[disabled],[aria-disabled="true"]')) return;
        const p = e.touches[0];
        key = { b, on: path[0], x: p.clientX, y: p.clientY, at: performance.now(), name: named(b), from: location.href };
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => { const p = e.touches[0]; if (key && p && Math.hypot(p.clientX - key.x, p.clientY - key.y) > 10) key = null; }, { capture: true, passive: true });
    addEventListener('touchcancel', () => { key = null; }, true);
    addEventListener('touchend', e => {
        const k = key; if (!k || !e.isTrusted && !e.again) return;
        if (performance.now() - k.at > 450) { key = null; return; }
        later(() => {
            if (key !== k) return;
            key = null;
            // Tsugi took it, or it has led on already.
            if (e.defaultPrevented || location.href !== k.from) return;
            let b = k.on.isConnected && typeof k.on.click === 'function' ? k.on : k.b.isConnected ? k.b : null;
            // Made anew under the finger: the one that stands there now, if it says the same.
            if (!b) { const now = document.elementFromPoint(k.x, k.y)?.closest(KEY); if (now && named(now) === k.name) b = now; }
            if (!b) return;
            made = performance.now(); making = true;
            try { b.click(); } finally { making = false; }
        }, 330);
    }, { capture: true, passive: true });
    addEventListener('click', e => {
        if (!e.isTrusted && !e.again && !making) return;
        if (e.isTrusted || e.again) key = null;
        // The real one, late after all.
        if ((e.isTrusted || e.again) && !making && performance.now() - made < 3000 && finger < made) { made = -1e9; e.preventDefault(); e.stopImmediatePropagation(); return; }
        touch = null;
        const a = linkOf(e), id = a && film(a.href);
        if (id && !e.metaKey && !e.ctrlKey && !onKey(e, a)) arrive(a.href, id);
        if (id && !e.metaKey && !e.ctrlKey) { want(id); if (id !== film(location.href) && /^\/watch/.test(a.pathname) && a.target !== '_blank') globalThis.tsugiOpened?.(a, id); }
    }, true);

    // ---- One tap, the buttons on the film ----
    // The player for telephones shows and hides them when it is clicked, and the same taps get lost
    // on it: no click comes of them. It also doesn't listen as long as it believes that no film is
    // on. Both are seen by the buttons: they have to change with a tap on the film itself.
    const PANEL = '#player-control-overlay', BLANK = /(^|\s)(player-controls-(content|background|background-container|middle|bottom|top)|fullscreen-controls|top-full-screen-controls)(\s|$)/;
    const lit = o => o.classList.contains('fadein');
    let lamp = null;
    addEventListener('touchstart', e => {
        if (!e.isTrusted) return;
        const path = e.composedPath(), t = path[0], o = path.find(x => x instanceof Element && x.matches(PANEL)), p = e.touches[0];
        lamp = o && e.touches.length === 1 && t instanceof Element && (t === o || BLANK.test(t.getAttribute('class') ?? '')) ? { o, t, x: p.clientX, y: p.clientY, at: performance.now(), lit: lit(o), up: 0, clicks: 0 } : null;
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => { const p = e.touches[0]; if (lamp && p && Math.hypot(p.clientX - lamp.x, p.clientY - lamp.y) > 10) lamp = null; }, { capture: true, passive: true });
    addEventListener('touchcancel', () => { lamp = null; }, true);
    addEventListener('touchend', e => {
        if (!e.isTrusted || !lamp) return;
        const l = lamp;
        if (performance.now() - l.at > 450) { lamp = null; return; }
        l.up = performance.now();
        later(() => lamps(l), 340);
    }, { capture: true, passive: true });
    addEventListener('click', e => {
        if (!lamp?.up || !e.composedPath().includes(lamp.o)) return;
        // The real one, after it was done for the person.
        if (e.isTrusted && lamp.made && performance.now() - lamp.made < 1600) { lamp.made = 0; e.preventDefault(); e.stopImmediatePropagation(); return; }
        lamp.clicks++;
    }, true);
    const lamps = (l, again) => {
        // A finger that came after it has its own.
        if (lamp !== l || !l.o.isConnected || lit(l.o) !== l.lit) return;
        const click = () => { l.made = performance.now(); (l.t.isConnected ? l.t : l.o).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, composed: true, clientX: l.x, clientY: l.y, detail: 1, view: window })); };
        if (again) { click(); return; }
        if (!l.clicks) click();
        later(() => {
            if (lamp !== l || !l.o.isConnected || lit(l.o) !== l.lit) return;
            native.postMessage({ t: 'lamp' });
            later(() => lamps(l, true), 160);
        }, 160);
    };

    // YouTube changes the page by itself, without loading one. When that gets stuck every tap is
    // seen and none leads anywhere; then the video's page is opened the ordinary way.
    const onKey = (e, a) => { for (const x of e.composedPath()) { if (x === a) return false; if (x instanceof Element && x.matches('button,[role="button"],yt-icon-button,ytd-menu-renderer,ytd-thumbnail-overlay-toggle-button-renderer')) return true; } return false; };
    let going = 0, under = -1e9, goal = null;
    // It says so itself when it has begun. A live film can take it many seconds, and opening the page
    // on top of that would load everything twice.
    for (const n of ['yt-navigate-start', 'yt-navigate', 'yt-page-data-fetched']) document.addEventListener(n, () => { under = performance.now(); }, true);
    const arrive = (href, id) => {
        const from = location.href, since = performance.now();
        if (window !== window.top || id === film(from)) return;
        // Pressed once more while it is on its way: the time already spent waiting counts.
        if (goal?.id === id && goal.from === from && since - goal.at < 13000) return;
        goal = { id, from, at: since };
        const mine = ++going;
        const stuck = () => mine === going && location.href === from && !document.hidden;
        later(() => {
            if (!stuck()) return;
            if (under < since - 50) return location.assign(href);
            later(() => { if (stuck()) location.assign(href); }, 9000);
        }, 3500);
    };

    // A page may start sound for one second after a tap. When YouTube takes longer to get the
    // video, it stands still although it was chosen; the app then starts it in the person's name.
    const want = id => { wanted = { id, until: performance.now() + 20000, still: 0, next: 0, tries: 0 }; };
    const main = () => {
        let best = null, most = 40000;
        for (const v of document.querySelectorAll('.html5-video-player video')) {
            const r = v.getBoundingClientRect(), n = r.width * r.height;
            if (n > most) { most = n; best = v; }
        }
        return best;
    };
    globalThis.tsugiStart = async () => {
        const v = main();
        if (!v || !v.paused) return !!v;
        try { await v.play(); return true; } catch { return false; }
    };
    if (window === window.top) {
        // Opened as a page of its own; one that comes back from before stays as it was.
        const here = film(location.href);
        if (here && performance.getEntriesByType('navigation')[0]?.type === 'navigate') want(here);
        let seen = here;
        setInterval(() => {
            // From Short to Short one goes by a sweep, and that doesn't count as a tap.
            const id = film(location.href);
            if (id !== seen) { seen = id; if (location.pathname.startsWith('/shorts/')) want(id); }
            if (!wanted) return;
            const now = performance.now(), v = main();
            if (now > wanted.until) { wanted = null; return; }
            if (document.hidden || film(location.href) !== wanted.id || !v || v.readyState < 1) { wanted.still = 0; return; }
            if (!v.paused) { if (v.readyState > 2) wanted = null; return; }
            if (v.ended || document.querySelector('.html5-video-player.ad-showing')) return;
            wanted.still ||= now;
            if (now - wanted.still < 500 || now < wanted.next) return;
            if (++wanted.tries > 5) { wanted = null; return; }
            wanted.next = now + 1000;
            native.postMessage({ t: 'start' });
        }, 250);
    }

    // ---- Where an ad was taken out of the rows of videos ----
    // The next video moves up. Two things keep it from doing so by itself: the first video of each
    // row has a wider margin, worked out while the ad was still there; and a shelf that goes across
    // the whole page (Shorts, for one) stands where the ad had filled the row above it.

    const FILL = 'data-tsugi-fill', ORDER = 'data-tsugi-order';
    const rows = new CSSStyleSheet();
    rows.replaceSync(`[${FILL}]{padding-left:var(--tsugi-more)!important;box-sizing:border-box!important}
        [${FILL}] ytd-rich-item-renderer[is-in-first-column]{margin-left:var(--tsugi-side)!important}
        [${FILL}] ytd-rich-grid-row,[${FILL}] ytd-rich-grid-row>#contents{display:contents!important}
        [${FILL}] [data-tsugi-gone]{display:none!important}`);
    const AD = 'ytd-ad-slot-renderer,ytd-in-feed-ad-layout-renderer,ytd-display-ad-renderer,ytd-promoted-sparkles-web-renderer,ytd-promoted-video-renderer,ytd-video-masthead-ad-v3-renderer,ad-slot-renderer,feed-ad-metadata-view-model';
    const wide = e => e.localName !== 'ytd-rich-item-renderer';
    const fill = grid => {
        const list = [...grid.children].flatMap(e => e.localName === 'ytd-rich-grid-row' ? [...e.querySelectorAll('ytd-rich-item-renderer')] : [e]);
        const items = list.filter(e => !wide(e));
        if (items.length < 3) return;
        if (!document.adoptedStyleSheets.includes(rows)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, rows];
        for (const e of items) { const ad = !!e.querySelector(AD); if (ad !== e.hasAttribute('data-tsugi-gone')) e.toggleAttribute('data-tsugi-gone', ad); }
        // The margins, as they are without the change made here.
        const first = items.find(e => e.hasAttribute('is-in-first-column')), other = items.find(e => !e.hasAttribute('is-in-first-column'));
        if (!grid.hasAttribute(FILL)) {
            const side = other ? parseFloat(getComputedStyle(other).marginLeft) || 0 : 0;
            const more = first && other ? Math.max(0, (parseFloat(getComputedStyle(first).marginLeft) || 0) - side) : 0;
            grid.style.setProperty('--tsugi-more', (parseFloat(getComputedStyle(grid).paddingLeft) || 0) + more + 'px');
            grid.style.setProperty('--tsugi-side', side + 'px');
            grid.setAttribute(FILL, '');
        }
        const shown = list.filter(e => e.offsetWidth > 0 && e.offsetHeight > 0);
        const one = shown.find(e => !wide(e));
        if (!one) return;
        const m = getComputedStyle(one), room = grid.clientWidth - parseFloat(getComputedStyle(grid).paddingLeft) - parseFloat(getComputedStyle(grid).paddingRight);
        const many = Math.max(1, Math.floor((room + 2) / (one.getBoundingClientRect().width + parseFloat(m.marginLeft) + parseFloat(m.marginRight))));
        // Shelves wait until the row above them is full.
        const out = [], late = [];
        let n = 0;
        for (const e of shown) {
            if (e.localName === 'ytd-continuation-item-renderer') { late.push(e); continue; }
            if (wide(e)) { if (n % many) late.push(e); else out.push(e); continue; }
            out.push(e);
            if (++n % many === 0) for (let i = late.length; i--;) if (late[i].localName !== 'ytd-continuation-item-renderer') out.push(...late.splice(i, 1));
        }
        const end = late.sort((a, b) => (a.localName === 'ytd-continuation-item-renderer') - (b.localName === 'ytd-continuation-item-renderer'));
        out.push(...end);
        const plain = out.every((e, i) => e === shown[i]);
        if (plain && !grid.hasAttribute(ORDER)) return;
        grid.toggleAttribute(ORDER, !plain);
        out.forEach((e, i) => { const o = plain ? '' : String(i + 1); if (e.style.order !== o) e.style.order = o; });
    };
    if (window === window.top) {
        let last = 0;
        const gaps = () => {
            if (document.hidden || performance.now() - moved < 250 && last++ < 4) return;
            last = 0;
            for (const g of document.querySelectorAll('ytd-rich-grid-renderer>#contents')) {
                if (!g.offsetWidth) continue;
                // Only when something has changed.
                const now = [g.childElementCount, g.clientWidth, g.querySelectorAll('ytd-rich-item-renderer').length, g.querySelectorAll(AD).length, g.offsetHeight].join();
                if (now === g.tsugiWas) continue;
                fill(g);
                g.tsugiWas = [g.childElementCount, g.clientWidth, g.querySelectorAll('ytd-rich-item-renderer').length, g.querySelectorAll(AD).length, g.offsetHeight].join();
            }
        };
        setInterval(gaps, 400);
        addEventListener('resize', () => later(gaps, 150));
    }

    // ---- "Watch this in the app" ----
    // Known by what they say and where they stand, because YouTube's own names for them change.
    // What Tsugi hides can come back as something else, so each is looked at again every time.

    const MARK = 'data-tsugi-app';
    const sheet = new CSSStyleSheet();
    sheet.replaceSync(`[${MARK}],ytm-mealbar-promo-renderer,ytm-app-promo-renderer,ytm-watch-metadata-app-promo-renderer,a[href^="vnd.youtube:"],a[href^="youtube:"],a[href^="intent:"]{display:none!important}`);
    // The whole of what a button says.
    const BUTTON = /^(youtube\s*)?(の\s*)?アプリ(版)?(で|を|に)(開く|見る|観る|視聴(する)?|続ける|続行(する)?|使う|使用(する)?|切り替える|入手(する)?|ダウンロード(する)?|インストール(する)?)$|^(open|watch|continue|view)( this)?( video)? in( the)?( youtube)? app$|^(open|get|use)( the)?( youtube)? app$/i;
    // Somewhere in what a bar says.
    const BAR = /youtube\s*(の\s*)?アプリ|アプリ(で|を)(開|見|観|視聴|続|使|入手|ダウンロード|インストール)|\b(youtube|in the|open|get the) app\b/i;
    // What only the page itself has.
    const PAGE = 'input,textarea,video,h1,h2,a[href*="/watch"],a[href*="/shorts/"],a[href*="/@"]';
    const says = e => (e.textContent || '').replace(/\s+/g, ' ').trim();
    const pressed = e => e.matches('a,button,[role="button"],[role="link"]');

    const bar = e => {
        const text = says(e);
        if (text.length > 160 || !BAR.test(text) || e.matches(PAGE) || e.querySelector(PAGE)) return false;
        return !!e.querySelector('a,button,[role="button"]');
    };
    const large = e => { const r = e.getBoundingClientRect(); return r.width >= innerWidth * 0.5 && r.height >= 24 && r.height <= 220; };
    // It stays while the page scrolls, or it's the first thing on the page.
    const stuck = e => {
        for (let x = e; x && x !== document.body; x = x.parentElement) if (/fixed|sticky/.test(getComputedStyle(x).position)) return true;
        return e.getBoundingClientRect().top + scrollY < 100;
    };
    const put = e => { if (!e.hasAttribute(MARK)) { e.setAttribute(MARK, ''); native.postMessage({ t: 'count', tally: { hidden: 1 } }); } };

    const prompts = () => {
        if (!document.body) return;
        if (!document.adoptedStyleSheets.includes(sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
        for (const e of document.querySelectorAll('meta[name="apple-itunes-app"]')) e.remove();
        for (const e of document.querySelectorAll(`[${MARK}]`)) if (!BUTTON.test(says(e)) && !bar(e)) e.removeAttribute(MARK);
        for (let e of document.querySelectorAll('a,button,[role="button"]')) {
            if (e.closest(`[${MARK}]`) || (e.textContent || '').length > 60) continue;
            const text = says(e);
            if (!BUTTON.test(text)) continue;
            // The empty case around it goes along.
            while (e.parentElement && e.parentElement !== document.body && says(e.parentElement) === text && !e.parentElement.querySelector(PAGE)) e = e.parentElement;
            put(e);
        }
        const spots = new Set();
        for (const x of [0.12, 0.5, 0.88]) for (const y of [12, 44, 84, 124, innerHeight - 90, innerHeight - 30]) for (const e of document.elementsFromPoint(innerWidth * x, y)) spots.add(e);
        for (const e of spots) if (e !== document.body && e !== document.documentElement && !pressed(e) && !e.parentElement?.closest(`[${MARK}]`) && large(e) && bar(e) && stuck(e)) put(e);
    };
    let due = 0;
    let moved = -1e9;
    const soon = () => { due ||= later(() => { due = 0; if (performance.now() - moved < 250) return soon(); prompts(); }, 250); };
    // Whether something new speaks of an app at all.
    const APP = /アプリ|\bapp\b/i;
    if (window === window.top) {
        addEventListener('scroll', () => { moved = performance.now(); }, { capture: true, passive: true });
        new MutationObserver(list => { for (const m of list) for (const n of m.type === 'characterData' ? [m.target] : m.addedNodes) { const t = brief(n); if (t ? APP.test(t) : t === null && n.nodeType === 1 && n.localName.startsWith('ytm-')) return soon(); } }).observe(document, { subtree: true, childList: true, characterData: true });
        document.addEventListener('DOMContentLoaded', prompts);
        addEventListener('load', prompts);
        setInterval(() => { if (!document.hidden && performance.now() - moved > 400) prompts(); }, 4000);
    }

    // ---- Answers to a comment ----
    // "Show more replies" and its like stand alone in their row, at the left. There the whole row counts
    // as the button, so that it can be reached with either thumb. Nothing about its looks changes.
    const TALK = 'ytd-comments,ytm-engagement-panel,ytd-engagement-panel-section-list-renderer,bottom-sheet-container,[class*="omment"]';
    const PART = 'a[href],button,input,textarea,select,[role="button"],[role="link"],[role="tab"],[contenteditable="true"]';
    const alone = (at, x, y) => {
        const talk = at?.closest(TALK);
        if (!talk || at.closest(PART) || !/^yt[dm]?-|omment|heet|anel/i.test(talk.localName + ' ' + talk.className)) return null;
        // On words that somebody wrote nothing is pressed.
        if ([...at.childNodes].some(n => n.nodeType === 3 && n.data.trim())) return null;
        // From the place outwards, until something to press is in the same row.
        for (let box = at; box; box = box.parentElement) {
            const row = [...box.querySelectorAll(PART)].filter(e => { const r = e.getBoundingClientRect(); return r.width > 4 && r.height > 4 && y > r.top - 10 && y < r.bottom + 10 && r.right > 0 && r.left < innerWidth && getComputedStyle(e).visibility !== 'hidden'; });
            const own = row.filter(e => !row.some(o => o !== e && o.contains(e)));
            if (own.length > 1) return null;
            if (own.length) {
                const b = own[0].matches('button') ? own[0] : own[0].querySelector('button') ?? own[0], r = b.getBoundingClientRect();
                // One with words on it, in the list itself: not the cross or the heading above.
                const list = b.closest('ytd-comments,ytd-comment-thread-renderer,ytm-comment-thread-renderer,[class*="omment"],ytm-item-section-renderer,ytd-item-section-renderer,ytd-continuation-item-renderer,ytm-continuation-item-renderer');
                return b.matches('button,[role="button"]') && list && b.innerText?.trim().length > 1 && r.height < 70 && !b.disabled && !b.closest('[id*="header" i],[class*="header" i],form') ? b : null;
            }
            if (box === talk) return null;
        }
        return null;
    };
    if (window === window.top) {
        let down = null;
        addEventListener('touchstart', e => {
            const t = e.touches?.[0];
            down = e.isTrusted && e.touches?.length === 1 ? { x: t.clientX, y: t.clientY, at: performance.now(), on: e.composedPath()[0] } : null;
        }, { capture: true, passive: true });
        addEventListener('touchmove', e => { const t = e.touches?.[0]; if (down && t && Math.hypot(t.clientX - down.x, t.clientY - down.y) > 9) down = null; }, { capture: true, passive: true });
        addEventListener('scroll', () => { down = null; }, { capture: true, passive: true });
        addEventListener('touchcancel', () => { down = null; }, { capture: true, passive: true });
        let pressed = -1e9;
        addEventListener('touchend', e => {
            const d = down; down = null;
            if (!d || !e.isTrusted || performance.now() - d.at > 600 || !(d.on instanceof Element)) return;
            const b = alone(d.on, d.x, d.y); if (!b) return;
            if (e.cancelable) e.preventDefault();
            e.stopPropagation(); pressed = performance.now(); b.click();
        }, { capture: true, passive: false });
        // With a pointer.
        addEventListener('click', e => {
            if (!e.isTrusted || performance.now() - pressed < 1500 || !(e.target instanceof Element)) return;
            const b = alone(e.target, e.clientX, e.clientY); if (!b) return;
            e.preventDefault(); e.stopPropagation(); b.click();
        }, true);
    }
})();
