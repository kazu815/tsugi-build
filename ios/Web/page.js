// Runs in the page's own world, before anything of the page does, in every frame. It has no line
// to the app: all it can do is tell shield.js, through an event whose name the page doesn't know,
// that something was stopped. Everything it needs later it takes now, while it is still genuine.
(conf => {
    'use strict';
    const strong = conf.level === 'strong';
    const { apply, get, defineProperty, getOwnPropertyDescriptor } = Reflect;
    const send = EventTarget.prototype.dispatchEvent, Note = CustomEvent, stringify = JSON.stringify;
    const tell = (what, more) => apply(send, document, [new Note(conf.key, { detail: stringify({ what, ...more }) })]);

    const site = host => {
        const p = host.toLowerCase().split('.');
        if (p.length < 3 || /^[\d.]+$/.test(host)) return p.join('.');
        return p.slice(/^(co|ne|or|ac|go|com|net|org|gov|edu|gr|ed|lg|ad)$/.test(p.at(-2)) && p.at(-1).length === 2 ? -3 : -2).join('.');
    };
    const Address = URL;
    const parse = u => { try { return new Address(u, document.baseURI); } catch { return null; } };
    const web = u => u && (u.protocol === 'https:' || u.protocol === 'http:');
    const here = () => site(location.hostname);
    const foreign = u => web(u) && site(u.hostname) !== here();
    const wrap = (object, name, how) => {
        const real = object?.[name];
        if (typeof real === 'function') object[name] = new Proxy(real, { apply: how });
        return real;
    };

    // Shadow trees that close themselves off stay open to shield.js; the page sees them closed.
    const closed = new WeakSet();
    const rootOf = getOwnPropertyDescriptor(Element.prototype, 'shadowRoot');
    wrap(Element.prototype, 'attachShadow', (f, self, [init]) => {
        const hide = init?.mode === 'closed';
        const root = apply(f, self, [hide ? { ...init, mode: 'open' } : init]);
        if (hide) { closed.add(self); closed.add(root); }
        return root;
    });
    defineProperty(Element.prototype, 'shadowRoot', { ...rootOf, get: new Proxy(rootOf.get, { apply: (f, self) => closed.has(self) ? null : apply(f, self, []) }) });
    const mode = getOwnPropertyDescriptor(ShadowRoot.prototype, 'mode');
    if (mode?.get) defineProperty(ShadowRoot.prototype, 'mode', { ...mode, get: new Proxy(mode.get, { apply: (f, self) => closed.has(self) ? 'closed' : apply(f, self, []) }) });

    // ---- Looking for a blocker ----

    // Pages lay out bait named like an ad and look whether it is still there. It is hidden, and
    // says it isn't.
    const BAIT = /(^|[\s_-])(ads?|ads?-?(box|banner|unit|zone|slot|space|wrap(per)?|placement|container|content|google|sense)|banner[_-]?ads?|text[_-]?ads?|textad|ad-text|adsbygoogle|pub_(300x250m?|728x90)|sponsor(ed)?|carbonads|prebid|doubleclick|adbadge|ad-placeholder|bannerads?|reklama?|publicidad)([\s_-]|$)|adsbox|adbanner|google_?ads?|div-gpt-ad/i;
    const isBait = el => {
        if (!(el instanceof HTMLElement)) return false;
        const name = `${el.getAttribute('class') || ''} ${el.id}`;
        return name.length > 1 && BAIT.test(name) && el.childElementCount < 3 && (el.textContent || '').trim().length < 40;
    };
    const wished = (el, side) => parseInt(el.style[side], 10) || (side === 'height' ? 250 : 300);
    for (const [name, side] of [['offsetHeight', 'height'], ['offsetWidth', 'width'], ['clientHeight', 'height'], ['clientWidth', 'width'], ['scrollHeight', 'height'], ['scrollWidth', 'width']]) {
        const owner = name in HTMLElement.prototype && getOwnPropertyDescriptor(HTMLElement.prototype, name) ? HTMLElement.prototype : Element.prototype;
        const d = getOwnPropertyDescriptor(owner, name);
        if (d?.get) defineProperty(owner, name, { ...d, get: new Proxy(d.get, { apply: (f, self) => apply(f, self, []) || (isBait(self) && self.isConnected ? wished(self, side) : 0) }) });
    }
    const parent = getOwnPropertyDescriptor(HTMLElement.prototype, 'offsetParent');
    defineProperty(HTMLElement.prototype, 'offsetParent', { ...parent, get: new Proxy(parent.get, { apply: (f, self) => apply(f, self, []) || (self.isConnected && isBait(self) ? document.body : null) }) });
    wrap(Element.prototype, 'getBoundingClientRect', (f, self) => {
        const r = apply(f, self, []);
        return r.width || r.height || !self.isConnected || !isBait(self) ? r : new DOMRect(0, 0, wished(self, 'width'), wished(self, 'height'));
    });
    wrap(window, 'getComputedStyle', (f, self, args) => {
        const s = apply(f, self, args);
        if (args[1] || s.display !== 'none' || !isBait(args[0])) return s;
        const seen = { display: 'block', visibility: 'visible', opacity: '1', height: `${wished(args[0], 'height')}px`, width: `${wished(args[0], 'width')}px` };
        return new Proxy(s, {
            get: (t, k) => {
                if (k in seen) return seen[k];
                if (k === 'getPropertyValue') return p => seen[p] ?? t.getPropertyValue(p);
                const v = get(t, k, t);
                return typeof v === 'function' ? v.bind(t) : v;
            },
        });
    });

    // They also ask for well-known ad scripts and see whether that fails. These are refused anyway.
    const PROBE = /^https?:\/\/([^/]+\.)?(pagead2\.googlesyndication\.com|googlesyndication\.com|doubleclick\.net|googleadservices\.com|adservice\.google\.[a-z.]+|amazon-adsystem\.com|adnxs\.com|adsafeprotected\.com|media\.net|outbrain\.com|taboola\.com|criteo\.(com|net)|popads\.net|propellerads\.com|ads-twitter\.com|static\.ads-twitter\.com|exoclick\.com|exosrv\.com|adsterra\.com)\//i;
    const EMPTY = 'data:text/javascript,';
    wrap(window, 'fetch', (f, self, args) => {
        const u = parse(args[0] instanceof Request ? args[0].url : args[0]);
        if (!u || !PROBE.test(u.href)) return apply(f, self, args);
        return apply(f, self, [EMPTY]).then(r => {
            defineProperty(r, 'url', { value: u.href });
            if (args[1]?.mode === 'no-cors') defineProperty(r, 'type', { value: 'opaque' });
            return r;
        });
    });
    wrap(XMLHttpRequest.prototype, 'open', (f, self, args) => {
        const u = parse(args[1]);
        if (u && PROBE.test(u.href)) {
            args = [args[0] === 'HEAD' ? 'GET' : args[0], EMPTY, ...args.slice(2)];
            defineProperty(self, 'responseURL', { value: u.href, configurable: true });
        }
        return apply(f, self, args);
    });

    // Ad scripts whose absence breaks a page: players wait for them before they show the video.
    // They were refused; harmless doubles from uBlock Origin take their place at once.
    const DOUBLES = /*DOUBLES*/[];
    const stand = el => {
        const double = el instanceof HTMLScriptElement && el.src && DOUBLES.find(d => d[0].test(el.src));
        if (double && !double[2]) { double[2] = true; try { double[1](); } catch { /* a page can be anything */ } }
        return !!double;
    };
    // As soon as the tag is there: the page's next script may already rely on it.
    new MutationObserver(list => {
        for (const m of list) for (const n of m.addedNodes) if (n.nodeName === 'SCRIPT') stand(n);
    }).observe(document, { subtree: true, childList: true });
    addEventListener('error', e => {
        const el = e.target;
        if (!e.isTrusted || !(el instanceof HTMLScriptElement) || !stand(el)) return;
        e.stopImmediatePropagation();
        tell('refused');
        apply(send, el, [new Event('load')]);
    }, true);

    // What ad scripts would have left behind, for pages that ask for it straight away.
    const quiet = () => {};
    if (!window.adsbygoogle) {
        const list = Object.assign([], { loaded: true, push: quiet });
        window.adsbygoogle = list;
    }
    for (const n of ['canRunAds', 'canShowAds', 'isAdsDisplayed']) if (!(n in window)) defineProperty(window, n, { value: true, writable: true, configurable: true });

    if (!strong) return;

    // ---- Windows nobody asked for ----

    const TRUSTED = /^https:\/\/([^/]+\.)?(accounts\.google\.com|appleid\.apple\.com|idmsa\.apple\.com|login\.microsoftonline\.com|login\.live\.com|github\.com|facebook\.com|twitter\.com|x\.com|discord\.com|line\.me|login\.yahoo\.co\.jp|rakuten\.co(m|\.jp)|nintendo\.com|sony\.com|steamcommunity\.com|unity\.com|auth0\.com|okta\.com|pixiv\.net|amazon\.co(m|\.jp)|paypal\.com|stripe\.com|paypay\.ne\.jp)\//;
    const may = u => !foreign(u) || TRUSTED.test(u.href) || TRUSTED.test(location.href) || conf.allowed.includes(site(u.hostname));
    // The page believes its window opened. Many players go on only then.
    const pretend = onMove => {
        const nothing = new Proxy(function () {}, { get: (t, k) => k === Symbol.toPrimitive ? () => '' : k === 'then' ? undefined : nothing, apply: () => nothing, set: () => true });
        const place = new Proxy({}, {
            get: (t, k) => k === 'href' ? 'about:blank' : k === 'assign' || k === 'replace' ? onMove : k === Symbol.toPrimitive || k === 'toString' ? () => 'about:blank' : '',
            set: (t, k, v) => { if (k === 'href') onMove(v); return true; },
        });
        const self = new Proxy({}, {
            get: (t, k) => {
                switch (k) {
                case 'closed': return false;
                case 'opener': return window;
                case 'location': return place;
                case 'window': case 'self': case 'top': case 'parent': return self;
                case 'focus': case 'blur': case 'close': case 'postMessage': case 'moveTo': case 'resizeTo': return quiet;
                case 'length': return 0;
                case 'innerWidth': case 'outerWidth': return innerWidth;
                case 'innerHeight': case 'outerHeight': return innerHeight;
                case 'then': case Symbol.toPrimitive: return undefined;
                default: return nothing;
                }
            },
            set: (t, k, v) => { if (k === 'location') onMove(v); return true; },
        });
        return self;
    };
    const open = window.open;
    window.open = new Proxy(open, {
        apply(f, self, args) {
            const to = args[0] === undefined || args[0] === '' || args[0] === null ? null : parse(args[0]);
            if (to && to.href !== 'about:blank') {
                if (may(to)) return apply(f, self, args);
                tell('window', { to: to.href });
                return pretend(quiet);
            }
            // An empty window: what matters is where it is sent.
            let real = null;
            return pretend(v => {
                const u = parse(v);
                if (!u || real) return;
                if (may(u)) real = apply(f, self, [u.href, args[1], args[2]]);
                else tell('window', { to: u.href });
            });
        },
    });

    // A link the page presses itself is a window by another name.
    const pressed = a => {
        if (!(a instanceof HTMLAnchorElement) || a.hasAttribute('download')) return false;
        const u = parse(a.href);
        if (may(u)) return false;
        tell('window', { to: u.href });
        return true;
    };
    wrap(HTMLElement.prototype, 'click', (f, self, args) => pressed(self) ? undefined : apply(f, self, args));
    wrap(EventTarget.prototype, 'dispatchEvent', (f, self, args) => args[0]?.type === 'click' && !args[0].isTrusted && pressed(self) ? true : apply(f, self, args));
})(/*CONF*/{});
