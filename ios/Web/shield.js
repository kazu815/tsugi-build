// Tsugi's watchman, in every frame, in a world of its own: the page sees what it does to the
// document but can't reach its functions or its line to the app.
(conf => {
    'use strict';
    const native = webkit.messageHandlers.tsugi;
    const ask = (t, more) => native.postMessage({ t, ...more }).catch(() => null);
    const strong = conf.level === 'strong';
    const top = window === window.top;

    const site = host => {
        const p = host.toLowerCase().split('.');
        if (p.length < 3 || /^[\d.]+$/.test(host)) return p.join('.');
        return p.slice(/^(co|ne|or|ac|go|com|net|org|gov|edu|gr|ed|lg|ad)$/.test(p.at(-2)) && p.at(-1).length === 2 ? -3 : -2).join('.');
    };
    const mine = conf.site || site(location.hostname);
    const parse = u => { try { return new URL(u, document.baseURI); } catch { return null; } };
    const foreign = href => { const u = parse(href); return !!u && /^https?:$/.test(u.protocol) && site(u.hostname) !== mine && site(u.hostname) !== site(location.hostname); };

    // WebKit weighs every short timer set while a finger comes down, and may take the tap for
    // pointing at things if something new shows up when it fires. One that repeats isn't weighed.
    const later = (f, ms) => { const i = setInterval(() => { clearInterval(i); f(); }, ms); return i; };

    // ---- Counting ----

    let tally = {}, telling = 0;
    const count = (what, n = 1) => {
        tally[what] = (tally[what] || 0) + n;
        telling ||= later(() => { telling = 0; ask('count', { tally }); tally = {}; }, 250);
    };

    // ---- What the lists hide ----

    const HIDDEN = '{display:none!important}';
    const sheet = new CSSStyleSheet();
    const roots = new Set([document]);
    const dress = () => {
        for (const r of roots) {
            // A page that sets its own sheets drops this one.
            if (!r.adoptedStyleSheets.includes(sheet)) r.adoptedStyleSheets = [...r.adoptedStyleSheets, sheet];
        }
    };
    const hide = selectors => {
        if (!selectors?.length) return;
        // One rule each: a selector WebKit doesn't know costs only itself.
        // Added to what is there: all of them set anew would have the whole page looked over again.
        for (const s of selectors) try { sheet.insertRule(s + HIDDEN, sheet.cssRules.length); } catch { /* not known here */ }
        dress();
    };
    if (conf.hide?.length) hide(conf.hide);

    let page = null;
    const seen = new Set();
    let classes = [], ids = [];
    const names = el => {
        if (page && !page.generic) return;
        if (el.id && !seen.has('#' + el.id)) { seen.add('#' + el.id); ids.push(el.id); }
        for (const c of el.classList) if (!seen.has(c)) { seen.add(c); classes.push(c); }
    };
    const inquire = async () => {
        if (!page?.generic || !(classes.length || ids.length)) return;
        const asked = { classes, ids, keep: page.keep };
        classes = []; ids = [];
        hide(await ask('names', asked));
    };

    // ---- What the lists say in steps ----

    const pattern = s => {
        const m = /^\/(.+)\/([a-z]*)$/s.exec(s);
        try { return m ? new RegExp(m[1], m[2].replace(/[gy]/g, '')) : { test: t => t.includes(s) }; } catch { return { test: () => false }; }
    };
    const quoted = s => s.replace(/^(["'])(.*)\1$/s, '$2');
    const all = (root, s) => { try { return [...root.querySelectorAll(s)]; } catch { return []; } };
    const chain = (from, steps) => {
        let set = null;
        for (const { type, arg } of steps) {
            if (set && !set.length) return [];
            const keep = f => { set = (set ?? [...document.querySelectorAll('*')]).filter(f); };
            switch (type) {
            case 'css-selector':
                if (!set) set = [...roots].flatMap(r => all(from === document ? r : from, arg));
                else if (/^\s*[>+~]/.test(arg)) set = set.flatMap(e => {
                    if (/^\s*>/.test(arg)) return all(e, ':scope ' + arg);
                    return e.parentElement ? all(e.parentElement, ':scope > *').filter(x => { try { e.setAttribute('data-tsugi-here', ''); return x.matches('[data-tsugi-here]' + arg); } catch { return false; } finally { e.removeAttribute('data-tsugi-here'); } }) : [];
                });
                else if (/^\s/.test(arg)) set = set.flatMap(e => all(e, arg));
                else keep(e => { try { return e.matches(arg.startsWith(':') ? arg : '*' + arg) || e.matches(arg); } catch { return false; } });
                break;
            case 'has-text': { const p = pattern(quoted(arg)); keep(e => p.test(e.textContent)); break; }
            case 'min-text-length': keep(e => e.textContent.length >= +arg); break;
            case 'matches-attr': {
                const [, n, v] = /^("[^"]*"|[^=]+)(?:=(.*))?$/s.exec(arg) || [];
                const pn = pattern(quoted(n ?? '')), pv = v === undefined ? null : pattern(quoted(v));
                keep(e => [...e.attributes].some(a => pn.test(a.name) && (!pv || pv.test(a.value))));
                break;
            }
            case 'matches-css': case 'matches-css-before': case 'matches-css-after': {
                const i = arg.indexOf(':'), v = arg.slice(i + 1).trim();
                const p = /^\/.+\/$/.test(v) ? pattern(v) : { test: t => t === v };
                keep(e => p.test(getComputedStyle(e, type === 'matches-css' ? null : '::' + type.slice(12)).getPropertyValue(arg.slice(0, i).trim())));
                break;
            }
            case 'matches-path': { const p = pattern(quoted(arg)); keep(() => p.test(location.pathname + location.search)); break; }
            case 'matches-media': keep(() => matchMedia(arg).matches); break;
            case 'upward':
                set = [...new Set((set ?? []).map(e => {
                    if (!/^\d+$/.test(arg)) return e.parentElement?.closest(arg);
                    for (let i = +arg; i > 0 && e; i--) e = e.parentElement;
                    return e;
                }).filter(Boolean))];
                break;
            case 'xpath': {
                const next = [];
                for (const e of set ?? [document]) {
                    const r = document.evaluate(arg, e, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
                    for (let i = 0; i < r.snapshotLength; i++) if (r.snapshotItem(i) instanceof Element) next.push(r.snapshotItem(i));
                }
                set = next;
                break;
            }
            default: return [];
            }
        }
        return set ?? [];
    };
    const steps = () => {
        for (const { selector, action } of page?.steps ?? []) {
            let found;
            try { found = chain(document, selector); } catch { continue; }
            for (const e of found) {
                const [type, arg] = !action ? ['hide'] : typeof action === 'string' ? [action] : [action.type, action.arg];
                if (type === 'remove') { e.remove(); count('hidden'); }
                else if (type === 'style') { if (!e.style.cssText.includes(arg)) e.style.cssText += ';' + arg; }
                else if (type === 'remove-attr') e.removeAttribute(arg);
                else if (type === 'remove-class') e.classList.remove(arg);
                else put(e);
            }
        }
    };

    // ---- Taking things out ----

    // The page may put its own display back; as `!important` on the element itself this one stays.
    const gone = new WeakSet();
    function put(el) {
        if (gone.has(el) && el.style.display === 'none') return;
        el.style.setProperty('display', 'none', 'important');
        if (!gone.has(el)) { gone.add(el); count('hidden'); }
    }
    // Something laid over the page is taken out whole. What keeps coming back is only hidden, or
    // the two would keep each other busy.
    let removed = 0;
    const take = (el, what) => {
        if (what !== 'walls' && el.getElementsByTagName('*').length > 700) return;
        const outer = el.getRootNode() instanceof ShadowRoot && el.parentNode instanceof ShadowRoot && el.parentNode.host.childElementCount === 0 ? el.parentNode.host : el;
        if (removed++ < 60) outer.remove(); else put(outer);
        count(what);
    };

    const LABEL = /^[[【［(（]?\s*(PR|AD|ADS|広告|広告表示|スポンサー|スポンサード|スポンサーリンク|スポンサードリンク|プロモーション|sponsored( links?)?|promoted|advertisements?|advertorial|paid (post|content)|anzeige|publicit[ée]|publicidad|реклама|광고|廣告|广告|推廣)\s*[\]】］)）]?$/i;
    // Not only words for an ad but nothing else: "PR" may stand for other things.
    const SURE = /広告|スポンサ|sponsored|promoted|advertis|advertorial|anzeige|publici|реклама|광고|廣告|广告|推廣/i;

    const MEDIA = 'img,picture,video,canvas,svg,iframe,object,embed,input,select,textarea,button,audio';
    const clear = c => !c || c === 'transparent' || /,\s*0(\.0\d*)?\)$/.test(c) || /\/\s*0(\.0\d*)?\)$/.test(c);
    const shows = el => {
        if (el.offsetParent === null && getComputedStyle(el).position !== 'fixed') return false;
        const r = el.getBoundingClientRect();
        return r.width > 2 && r.height > 2;
    };
    // Whether there is anything to see here besides the word "ad".
    const empty = el => {
        const text = (el.innerText ?? el.textContent ?? '').trim();
        if (text && !(text.length < 24 && LABEL.test(text))) return false;
        return !all(el, MEDIA).some(m => shows(m) && !(m instanceof HTMLImageElement && m.complete && m.naturalWidth < 3));
    };
    // The room an ad was given goes too.
    const collapse = el => {
        put(el);
        let e = el;
        for (let i = 0; i < 8; i++) {
            const p = e.parentElement;
            if (!p || p === document.body || p === document.documentElement || /^(MAIN|ARTICLE|BODY|HTML|TD|TR|TABLE)$/.test(p.tagName)) break;
            if (p.childElementCount > 6 || !empty(p)) break;
            e = p;
        }
        if (e !== el) put(e);
        // A heading that announced it.
        const before = e.previousElementSibling;
        if (before && LABEL.test((before.textContent || '').trim()) && before.childElementCount < 3) put(before);
    };

    // ---- What failed to load ----

    // If it was refused here, its place is folded away. A script gets its stand-in and is told
    // that all went well: pages listen for the failure to find out about blockers.
    addEventListener('error', async e => {
        const el = e.target;
        if (!(el instanceof HTMLElement) || !e.isTrusted) return;
        const src = el.currentSrc || el.src || el.data || el.href;
        if (!src || !/^https?:/.test(src)) return;
        const kind = { SCRIPT: 'script', IMG: 'image', IFRAME: 'subdocument', VIDEO: 'media', AUDIO: 'media', LINK: 'stylesheet' }[el.tagName];
        if (!kind) return;
        if (kind === 'script' && site(parse(src).hostname) !== mine) {
            e.stopImmediatePropagation();
            const v = await ask('ad', { url: src, kind });
            if (v?.blocked) count('blocked');
            el.dispatchEvent(new Event(v?.blocked ? 'load' : 'error'));
            return;
        }
        const v = await ask('ad', { url: src, kind });
        if (!v?.blocked) return;
        count('blocked');
        if (kind !== 'stylesheet') collapse(el);
    }, true);
    // A refused frame doesn't fail aloud, so frames are asked about when they turn up.
    const asked = new WeakSet();
    const frames = async () => {
        for (const f of [...roots].flatMap(r => all(r, 'iframe[src^="http"],iframe[src^="//"],object[data^="http"],embed[src^="http"]'))) {
            if (asked.has(f)) continue;
            asked.add(f);
            const src = f.src || f.data;
            if (!foreign(src)) continue;
            const v = await ask('ad', { url: src, kind: 'subdocument' });
            if (v?.blocked) { count('blocked'); collapse(f); }
        }
    };
    // Slots that stayed empty because their script never came.
    const SLOT = 'ins.adsbygoogle,[id^="div-gpt-ad"],[id^="google_ads_"],[data-ad-slot],[data-ad-unit],[data-google-query-id],amp-ad,.trc_related_container,.OUTBRAIN,[id^="taboola-"]';

    // ---- Clear sheets and covers ----

    const opacity = el => {
        let o = 1;
        for (let e = el; e instanceof Element && o > 0.02; e = e.parentElement ?? e.getRootNode().host) o *= +getComputedStyle(e).opacity || 0;
        return o;
    };
    const paints = el => {
        const look = e => {
            const s = getComputedStyle(e);
            if (s.visibility === 'hidden' || s.display === 'none' || +s.opacity < 0.05) return false;
            if (/^(IMG|VIDEO|CANVAS|svg|INPUT|TEXTAREA|SELECT|OBJECT|EMBED)$/.test(e.tagName)) {
                if (e instanceof HTMLImageElement && e.complete && e.naturalWidth < 3) return false;
                return shows(e);
            }
            if (e.tagName === 'IFRAME') return shows(e);
            if (!clear(s.backgroundColor)) return true;
            if (s.backgroundImage !== 'none' && !/^url\("data:image\/(gif|png);base64,.{0,220}"\)$/.test(s.backgroundImage) && !/gradient\([^#]*\)/.test(s.backgroundImage.replace(/rgba?\([^)]*,\s*0(\.0\d*)?\)|transparent/g, '')) ) return true;
            if (parseFloat(s.borderTopWidth) > 0 && !clear(s.borderTopColor) && s.borderTopStyle !== 'none') return true;
            if (s.boxShadow !== 'none' || s.backdropFilter && s.backdropFilter !== 'none') return true;
            for (const p of ['::before', '::after']) {
                const q = getComputedStyle(e, p);
                if (q.content !== 'none' && q.content !== 'normal' && q.display !== 'none' && (!/^""$/.test(q.content) || !clear(q.backgroundColor) || q.backgroundImage !== 'none')) return true;
            }
            for (const n of e.childNodes) if (n.nodeType === 3 && n.data.trim() && !clear(s.color) && parseFloat(s.fontSize) > 1) return true;
            return false;
        };
        if (look(el)) return true;
        // What isn't shown at all says nothing, however much of it comes first. With this many parts on
        // the screen it is no sheet but the page itself.
        for (const root of [el, el.shadowRoot]) {
            if (!root) continue;
            let n = 0, met = 0;
            const walk = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT, { acceptNode: e => ++met < 700 && getComputedStyle(e).display === 'none' ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT });
            for (let e; (e = walk.nextNode()); n++) if (n > 160 || met >= 700 || look(e)) return true;
        }
        return false;
    };
    // What the whole page hangs on is never a thing laid over it, whatever it says or leads to.
    // YouTube lays its own parts over each other all the time; its ads are dealt with by youtube.js.
    const tube = /(^|\.)youtube\.com$/.test(location.hostname);
    const whole = el => el.childElementCount > 0 && (el.matches('ytd-app,ytm-app,#root,#app,#__next') || tube && (/^yt[dm]?-/.test(el.localName) || el.id === 'movie_player' || el.id === 'player'));
    const area = r => Math.max(0, Math.min(r.right, innerWidth) - Math.max(r.left, 0)) * Math.max(0, Math.min(r.bottom, innerHeight) - Math.max(r.top, 0)) / (innerWidth * innerHeight || 1);
    const layer = el => { const s = getComputedStyle(el); return s.position === 'static' && s.zIndex === 'auto' ? null : s; };
    const linksOut = el => {
        const a = el.matches('a[href]') ? [el] : [];
        return [...a, ...all(el, 'a[href]'), ...(el.shadowRoot ? all(el.shadowRoot, 'a[href]') : [])].filter(x => foreign(x.href));
    };
    const invisible = el => opacity(el) < 0.05 || !paints(el);

    // A sheet nobody can see that leads somewhere or lies over everything.
    const sheetOver = el => {
        if (el === document.documentElement || el === document.body || !(el instanceof HTMLElement) || globalThis.tsugiOwn === el || whole(el)) return false;
        const s = layer(el), r = el.getBoundingClientRect(), a = area(r);
        const link = el.closest('a[href]');
        if (link && link !== el && foreign(link.href)) return false; // The link itself is looked at.
        if (el.tagName === 'IFRAME') return a > 0.04 && !!s && foreign(el.src || 'about:blank') && opacity(el) < 0.05;
        const out = el.matches('a[href]') && foreign(el.href);
        if (!s && !out) return false;
        const z = s ? parseInt(s.zIndex, 10) || 0 : 0;
        // A clear link over its own card is ordinary. Over a player, or over far more, it isn't.
        const wide = a > 0.35 || z >= 1000 && a > 0.02 || coversPlayer(el, r);
        if (out && wide && invisible(el)) return true;
        if (a > 0.02 && el.childElementCount && linksOut(el).length && wide && invisible(el)) return true;
        // Nothing in it, on top of all: only a trap for the next tap.
        return a > 0.8 && z >= 100000 && s.position !== 'static' && el.childElementCount === 0 && !el.textContent.trim() && invisible(el) && !beside(el);
    };
    const coversPlayer = (el, r) => {
        return [...roots].flatMap(x => all(x, 'video,iframe')).some(v => {
            if (el.contains(v) || v === el) return false;
            const q = v.getBoundingClientRect();
            if (q.width < 160 || q.height < 90) return false;
            const w = Math.min(q.right, r.right) - Math.max(q.left, r.left), h = Math.min(q.bottom, r.bottom) - Math.max(q.top, r.top);
            return w > 0 && h > 0 && w * h > q.width * q.height * 0.4;
        });
    };
    // Menus put a clear sheet under themselves to close on a tap outside. Then something of
    // theirs lies above it.
    const beside = el => {
        const z = parseInt(getComputedStyle(el).zIndex, 10) || 0;
        return [...(el.parentElement?.children ?? [])].some(x => x !== el && x instanceof HTMLElement && shows(x) && layer(x) && (parseInt(getComputedStyle(x).zIndex, 10) || 0) >= z && paints(x));
    };

    const WALL = /(ad\s?-?block|adblock|ad blocker|content blocker|広告ブロッ[クカ]|広告を?ブロック|アドブロック|广告拦截|廣告攔截|광고 차단|werbeblocker|bloqueur de pub|bloqueador de anuncios)/i;
    const PLEA = /(disable|turn\s*(it\s*)?off|deactivat|whitelist|allow ?list|allow ads|pause|detected|using an|解除|無効|オフ|停止|許可|検出|検知|ご利用|使用|例外|关闭|關閉|비활성|해제|deaktivier|désactiv|desactiv)/i;
    const PAID = /(会員限定|有料会員|有料記事|有料プラン|この続き|続きを読むには|残り\s*[\d,]+\s*文字|購読(する|を|して)|subscribers? only|subscribe to (continue|read)|already a subscriber|members? only|start your (free )?trial|create (an|a free) account|to continue reading)/i;
    const LOGIN = 'input[type="password"],input[type="email"],input[autocomplete*="username"],input[name*="mail" i]';
    const TRICK = /(通知を?(許可|受け取|オン)|「?許可」?(を|ボタンを)?(クリック|タップ|押)|(click|tap|press) ["“'「]?allow|allow notifications?|show notifications|ウイルス(に感染|が検出)|感染しています|当選(しました|おめでとう)|おめでとうございます.{0,20}(当選|選ばれ)|you('ve| have) (won|been selected)|virus(es)? (detected|found)|your (iphone|ipad|device|mac) (is|has been|may be) (infected|hacked|damaged)|congratulations.{0,30}(won|winner|prize)|ロボットではない(こと|場合).{0,20}許可)/is;
    const CLOSE = /^(×|✕|✖|x|close( ad)?|skip( ad)?|広告を(閉じる|スキップ)|閉じる|スキップ)$/i;

    const SIZES = [[320, 50], [320, 100], [300, 250], [728, 90], [970, 90], [970, 250], [336, 280], [468, 60], [300, 600], [160, 600], [300, 50], [300, 100], [320, 480], [480, 320], [768, 1024], [1024, 768]];
    const adFrame = f => {
        const r = f.getBoundingClientRect();
        return SIZES.some(([w, h]) => Math.abs(r.width - w) < 4 && Math.abs(r.height - h) < 4) || /[/._-](ads?|adx|adserv\w*|banners?|sponsor|promo|interstitial|popunder)[/._?=-]/i.test(f.src);
    };

    let walls = 0;
    const unlock = () => {
        for (const e of [document.documentElement, document.body]) {
            if (!e) continue;
            const s = getComputedStyle(e);
            if (/hidden|clip/.test(s.overflowY)) e.style.setProperty('overflow', 'auto', 'important');
            if (s.position === 'fixed') e.style.setProperty('position', 'static', 'important');
            if (s.pointerEvents === 'none') e.style.setProperty('pointer-events', 'auto', 'important');
        }
        for (const e of document.body?.children ?? []) {
            const s = getComputedStyle(e);
            if (s.filter.includes('blur')) e.style.setProperty('filter', 'none', 'important');
            if (s.pointerEvents === 'none') e.style.setProperty('pointer-events', 'auto', 'important');
        }
    };
    const cover = el => {
        if (!(el instanceof HTMLElement) || el === document.body || el === document.documentElement || whole(el)) return null;
        const s = getComputedStyle(el);
        if (!/fixed|absolute|sticky/.test(s.position)) return null;
        const r = el.getBoundingClientRect(), a = area(r);
        if (a < 0.03 || s.visibility === 'hidden') return null;
        const text = (el.innerText || '').trim().slice(0, 3000);
        const login = all(el, LOGIN).length > 0;
        if (WALL.test(text) && PLEA.test(text) && !PAID.test(text) && !login) return 'wall';
        if (login || PAID.test(text) || all(el, 'main,article').length) return null;
        if (text.length < 600 && TRICK.test(text)) return 'trick';
        const z = parseInt(s.zIndex, 10) || 0;
        if (s.position !== 'fixed' && z < 1000) return null;
        const out = linksOut(el), own = all(el, 'a[href]').length - out.length;
        // Chats, bank checks and sign-ins come in frames of other sites, too. An ad's frame has an ad's measure or name.
        const frames = all(el, 'iframe').filter(f => foreign(f.src) && shows(f) && adFrame(f));
        const pictures = out.filter(l => l.querySelector('img,picture,video,canvas') || getComputedStyle(l).backgroundImage !== 'none');
        const ad = frames.length + pictures.length;
        if (!ad || own > 1 || all(el, 'video,form').some(shows) && !pictures.length) return null;
        const words = text.split(/\s*\n\s*/).filter(w => w && !CLOSE.test(w) && !LABEL.test(w));
        // Over the whole page, or a strip along an edge with nothing but the ad in it.
        if (a > 0.5 && words.join('').length < 160) return 'cover';
        const strip = r.height < innerHeight * 0.45 && (r.bottom > innerHeight - 4 || r.top < 4);
        const filled = [...frames, ...pictures].reduce((n, m) => { const q = m.getBoundingClientRect(); return n + q.width * q.height; }, 0) / (r.width * r.height);
        if (s.position === 'fixed' && !el.closest('header,nav') && words.join('').length < 60 && (strip && (filled > 0.2 || r.height < 130 && pictures.length < 2 && !own) || a < 0.25 && filled > 0.4)) return 'cover';
        return null;
    };

    const layers = () => {
        const found = new Set();
        const gather = root => {
            const at = (x, y) => root.elementsFromPoint ? root.elementsFromPoint(x, y) : [];
            for (const fx of [0.04, 0.25, 0.5, 0.75, 0.96]) for (const fy of [0.05, 0.25, 0.5, 0.75, 0.95]) {
                for (let e of at(innerWidth * fx, innerHeight * fy).slice(0, 6)) {
                    for (let i = 0; e && i < 6 && e !== document.body; i++, e = e.parentElement) found.add(e);
                }
            }
        };
        roots.forEach(gather);
        // Sheets that let taps through until they are needed aren't under any point.
        for (const e of document.body?.children ?? []) if (e instanceof HTMLElement && e.style.position) found.add(e);
        return found;
    };
    const sweep = () => {
        if (!document.body) return;
        for (const el of layers()) {
            if (!el.isConnected) continue;
            if (sheetOver(el)) { take(el, 'sheets'); continue; }
            const c = cover(el);
            if (!c) continue;
            take(el, c === 'cover' ? 'covers' : c === 'wall' ? 'walls' : 'tricks');
            // What dimmed the page behind it.
            for (const b of layers()) if (b.isConnected && b instanceof HTMLElement && area(b.getBoundingClientRect()) > 0.9 && /fixed/.test(getComputedStyle(b).position) && !b.textContent.trim() && !all(b, MEDIA).length) take(b, 'sheets');
            unlock();
            if (c === 'wall' && ++walls >= 1) ask('wall', { again: walls > 1 });
        }
        // Said in the page itself, where nothing can be taken away without losing the page.
        if (top && !walls && document.body.innerText.length < 900 && WALL.test(document.body.innerText) && PLEA.test(document.body.innerText)) { walls++; ask('wall', { whole: true }); }
    };

    // ---- Ads between the articles ----

    const labelled = new WeakSet();
    // Only what is new is looked through; everything once in a while, a little at a time.
    let fresh = new Set(), through = null, whole9 = -1e9;
    const cards = () => {
        if (!document.body) return;
        const end = performance.now() + 5;
        if (!through) {
            const all9 = performance.now() - whole9 > 6000, list = all9 ? [...roots] : [...fresh].filter(e => e.isConnected);
            if (all9) whole9 = performance.now();
            fresh = new Set();
            through = search(list);
        }
        while (performance.now() < end) if (through.next().done) { through = null; return; }
        soon();
    };
    function* search(list) {
        for (const root of list) {
            let met = 0;
            const walk = document.createTreeWalker(root === document ? document.body : root, NodeFilter.SHOW_TEXT);
            for (let n; (n = walk.nextNode());) {
                if (!(++met % 60)) yield;
                if (n.data.length >= 40 || !LABEL.test(n.data.trim())) continue;
                const label = n.parentElement;
                if (!label || labelled.has(label) || gone.has(label)) continue;
                labelled.add(label);
                if ((label.textContent || '').trim().length > 24 || !shows(label)) continue;
                if (label.closest('nav,header,footer,button,select,h1,h2,th,label,[role="navigation"],[role="tab"],[role="menu"],code,pre')) continue;
                const link = label.closest('a');
                if (link && LABEL.test(link.textContent.trim())) continue;
                const sure = SURE.test(n.data);
                let card = null;
                for (let e = label, i = 0; e && i < 9 && e !== document.body && !/^(MAIN|BODY)$/.test(e.tagName); i++, e = e.parentElement) {
                    const r = e.getBoundingClientRect();
                    if (r.height > innerHeight * 1.1) break;
                    const like = [...(e.parentElement?.children ?? [])].filter(x => x !== e && x.tagName === e.tagName && x.className?.toString().split(' ')[0] === e.className?.toString().split(' ')[0]);
                    const links = e.matches('a[href]') ? [e] : all(e, 'a[href]');
                    if (!links.length) { if (empty(e)) card = e; continue; }
                    const bought = links.some(a => foreign(a.href) || /sponsored/.test(a.rel) || /[?&/_.-](ads?|adclick|sponsor(ed)?|promo(ted)?|pr|click|redirect|rd)[=/?&_.-]/i.test(a.href));
                    if (like.length >= 2 && (bought || sure)) { card = e; break; }
                    if (bought && sure && links.every(a => foreign(a.href)) && r.height < innerHeight * 0.8) card = e;
                }
                if (card) collapse(card);
            }
        }
    }

    // ---- The tap itself ----

    // Before the page hears of it: a sheet that came a moment ago is gone when the tap lands.
    let last = null, again = 0;
    const early = e => {
        if (!e.isTrusted || !strong) return;
        const p = e.touches?.[0] ?? e;
        for (let i = 0; i < 4; i++) {
            const el = deepest(p.clientX, p.clientY);
            if (!el) return;
            let sheet = null;
            for (let x = el, n = 0; x && n < 5 && x !== document.body; n++, x = x.parentElement ?? x.getRootNode().host) if (sheetOver(x)) sheet = x;
            if (!sheet) break;
            take(sheet, 'sheets');
            e.stopImmediatePropagation();
        }
    };
    const deepest = (x, y) => {
        let el = document.elementFromPoint(x, y);
        while (el?.shadowRoot) {
            const inner = el.shadowRoot.elementFromPoint(x, y);
            if (!inner || inner === el) break;
            el = inner;
        }
        return el;
    };
    for (const t of ['touchstart', 'pointerdown', 'mousedown']) addEventListener(t, early, { capture: true, passive: true });
    addEventListener('click', e => {
        // `again`: hold.js had it wait for a second tap.
        if (!e.isTrusted && !e.again) return;
        const path = e.composedPath();
        const a = path.find(x => x instanceof Element && x.matches?.('a[href],area[href]'));
        // Only a link that could be seen counts as chosen.
        const chosen = a && !(strong && foreign(a.href) && invisible(a) && area(a.getBoundingClientRect()) > 0.02) ? a.href : null;
        last = { target: path[0], x: e.clientX, y: e.clientY, at: performance.now(), link: a };
        ask('touch', { href: chosen, thin: thin() });
        if (a && !chosen) { e.preventDefault(); e.stopImmediatePropagation(); take(a, 'sheets'); pass(); }
    }, true);
    // The tap meant what lay beneath.
    const pass = () => {
        if (!last || performance.now() - again < 600) return;
        again = performance.now();
        const el = deepest(last.x, last.y);
        if (el && el !== last.target && !el.contains(last.target)) (el.closest('a,button,[role="button"],input,video,label,summary') ?? el).click();
    };
    const thin = () => (document.body?.innerText.length ?? 0) < 400 && document.getElementsByTagName('*').length < 120;
    if (top) {
        // Told ahead, so that it is known when the page moves on by itself.
        const say = () => ask('page', { thin: thin() });
        addEventListener('DOMContentLoaded', say);
        addEventListener('load', say);
    }

    // page.js stopped something. If the tap had landed on a clear sheet, the sheet was the trap.
    document.addEventListener(conf.key, e => {
        let m;
        try { m = JSON.parse(e.detail); } catch { return; }
        if (m.what === 'refused') count('blocked');
        if (m.what !== 'window') return;
        count('windows');
        const fresh = last && performance.now() - last.at < 1200;
        ask('window', { to: String(m.to).slice(0, 2000), touched: !!fresh });
        if (!fresh) return;
        let trap = null;
        for (let x = last.target, i = 0; x instanceof HTMLElement && i < 4 && x !== document.body && x !== document.documentElement; i++, x = x.parentElement) {
            if (layer(x) && area(x.getBoundingClientRect()) > 0.02 && !x.closest('a[href]') && invisible(x)) trap = x;
        }
        if (trap) { take(trap, 'sheets'); setTimeout(pass, 0); }
    });

    // ---- Keeping watch ----

    const adopt = root => {
        if (roots.has(root)) return;
        roots.add(root);
        dress();
        watch(root);
        for (const e of root.querySelectorAll('*')) { names(e); if (e.shadowRoot) adopt(e.shadowRoot); }
    };
    let light = 0, heavy = 0, spent = 0, brief = 0, moved = -1e9, put_off = 0, swept = -1e9;
    // While a finger moves the page nothing of this holds it up; a tap is looked at by itself.
    const rolling = () => performance.now() - moved < 250 && put_off++ < 8;
    const soon = () => {
        light ||= later(() => { light = 0; const t = performance.now(); dress(); inquire(); steps(); frames(); brief = performance.now() - t; }, Math.max(performance.now() - moved < 250 ? 250 : 60, brief * 25));
        // The dear part runs less often the longer it takes.
        if (strong) heavy ||= later(() => {
            heavy = 0;
            if (rolling()) return soon();
            put_off = 0;
            const t = performance.now();
            try {
                // YouTube lays nothing clear over its pages; there a look now and then is enough.
                if (!tube || t - swept > 4000) { swept = t; sweep(); }
                cards(); slots();
            } catch { /* a page can be anything */ }
            spent = performance.now() - t;
        }, Math.max(180, spent * 20));
    };
    const slots = () => {
        if (document.readyState !== 'complete') return;
        for (const s of [...roots].flatMap(r => all(r, SLOT))) if (!gone.has(s) && s.isConnected && empty(s)) collapse(s);
    };
    const watch = root => new MutationObserver(list => {
        for (const m of list) {
            if (m.type === 'attributes') { if (m.target.nodeType === 1) names(m.target); continue; }
            for (const n of m.addedNodes) {
                if (n.nodeType !== 1) continue;
                if (strong) fresh.add(n);
                names(n);
                if (n.shadowRoot) adopt(n.shadowRoot);
                // YouTube's own parts have no closed-off trees with anything to look for.
                if (tube) continue;
                for (const e of n.getElementsByTagName('*')) { names(e); if (e.shadowRoot) adopt(e.shadowRoot); }
            }
        }
        soon();
    }).observe(root, { subtree: true, childList: true, attributes: true, attributeFilter: tube ? ['src'] : ['class', 'id', 'style', 'src'] });
    watch(document);
    // A tree attached to an element that is already there makes no change to see.
    setInterval(() => {
        if (document.hidden || tube || performance.now() - moved < 250) return;
        for (const r of [...roots]) for (const e of r.querySelectorAll('*')) if (e.shadowRoot && !roots.has(e.shadowRoot)) { adopt(e.shadowRoot); soon(); }
    }, 1500);
    addEventListener('load', soon);
    addEventListener('scroll', () => { moved = performance.now(); soon(); }, { passive: true, capture: true });

    ask('hello', { url: location.href }).then(p => {
        if (!p) return;
        page = p;
        hide(p.hide);
        for (const e of document.querySelectorAll('*')) { names(e); if (e.shadowRoot) adopt(e.shadowRoot); }
        soon();
    });
})(/*CONF*/{});
