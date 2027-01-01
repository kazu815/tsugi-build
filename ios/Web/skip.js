// Runs in Tsugi's own world in every frame. Shows a button over the lower part of a film while
// something plays that one may want to pass over: what others have marked as advertising in it, and the
// opening and ending songs of series. Songs are found by what two episodes have in common (hear.js makes
// the prints of them). Nothing is ever skipped without being asked for. In doubt there is no button.
(() => {
    'use strict';
    if (globalThis.tsugiSkip) return;
    const conf = Object.assign({ key: '', songs: true, parts: true, auto: false, scout: false }, globalThis.tsugiSkips);
    const say = m => webkit.messageHandlers.tsugi.postMessage(m).catch(() => null);
    const youtube = /(^|\.)youtube\.com$/.test(location.hostname), top = window === window.top, FPS = 8;
    const real = e => e.isTrusted;
    const film = () => globalThis.tsugiVideo?.film?.() ?? null;

    // ---- Prints ----
    const MANY = new Uint8Array(65536);
    for (let i = 1; i < 65536; i++) MANY[i] = MANY[i >> 1] + (i & 1);
    const differ = (a, b) => { const x = a ^ b; return MANY[x & 65535] + MANY[x >>> 16]; };
    // 0: not known. 1: silence, which says nothing.
    const off = (a, b) => a === 1 || b === 1 ? a === b ? 10 : 18 : differ(a, b);
    const rest = ms => new Promise(r => { const i = setInterval(() => { clearInterval(i); r(); }, ms); });

    // How far `a` and `b` go along together on one line, around a place where they do.
    const along = (a, b, d, i) => {
        const WIN = 16, GAP = 24, same = k => { const j = k + d; return k < 0 || j < 0 || k >= a.length || j >= b.length || !a[k] || !b[j] ? -1 : off(a[k], b[j]); };
        const go = way => {
            let good = i, sum = 0, all = [], k = i, open = false, hole = 0;
            for (; ; k += way) {
                const s = same(k);
                // Where somebody jumped about, half a second here and there isn't known.
                if (s < 0 && ++hole <= 8 && k >= 0 && k + d >= 0 && k < a.length && k + d < b.length) continue;
                if (s < 0) { k -= way * (hole - 1); open = k > 16 && k + d > 16 && k < a.length - 32 && k + d < b.length - 32; break; }
                hole = 0;
                all.push(s); sum += s;
                if (all.length > WIN) sum -= all[all.length - 1 - WIN];
                if (all.length >= WIN && sum / WIN < 11.2) good = k; else if (Math.abs(k - good) > GAP) break;
            }
            // The last that is like the other is a bit before: the window still held what came earlier.
            let end = good;
            while (Math.abs(end - i) > WIN && (same(end) > 11 || same(end - way) > 12)) end -= way;
            return { end, open: open && Math.abs(k - good) <= GAP };
        };
        const l = go(-1), r = go(1);
        let sum = 0, n = 0, blocks = 0, fine = 0;
        for (let k = l.end; k + 8 <= r.end + 1; k += 8) { let s = 0; let m = 0; for (let q = 0; q < 8; q++) { const x = same(k + q); if (x >= 0) { s += x; m++; } } if (!m) continue; sum += s; n += m; blocks++; if (s / m < 11.5) fine++; }
        return { from: l.end, to: r.end + 1, open: l.open || r.open, error: n ? sum / n / 32 : 1, share: blocks ? fine / blocks : 0 };
    };
    // The stretches that two films have in common and that are as long as a song at the beginning or the end of an episode.
    const LOW = 60, HIGH = 115;
    // A song begins and ends. Music that somebody talks over fades in and out of what can be made out,
    // and before and after such a stretch there is still more alike than by chance.
    const sharp = (a, b, d, r) => {
        for (const [from, to] of [[r.from - 200, r.from - 20], [r.to + 20, r.to + 200]]) {
            let s = 0, n = 0;
            for (let k = Math.max(0, from, -d); k < Math.min(to, a.length, b.length - d); k++) if (a[k] > 1 || a[k] < 0) if (b[k + d] > 1 || b[k + d] < 0) { s += differ(a[k], b[k + d]); n++; }
            if (n > 40 && s / n < 14.2) return false;
        }
        return true;
    };
    const common = async (a, b, [a0, a1], [b0, b1]) => {
        const found = [], EVERY = 4, W = 16;
        let at = performance.now();
        for (let d = b0 - a1 + LOW * FPS; d < b1 - a0 - LOW * FPS; d++) {
            const from = Math.max(a0, b0 - d), to = Math.min(a1, b1 - d);
            let sum = 0, n = 0, until = 0, gone = 0;
            const line = [];
            for (let i = from; i < to; i += EVERY) {
                if (i < until) continue;
                const x = a[i], y = b[i + d];
                if (!x || !y) { if (++gone > 3) { line.length = 0; sum = n = 0; } continue; }
                gone = 0;
                const s = off(x, y);
                line.push(s); sum += s; n++;
                if (n > W) { sum -= line[n - 1 - W]; }
                if (n >= W && sum / W < 9.5) {
                    const r = along(a, b, d, i - (W >> 1) * EVERY);
                    until = Math.max(i + 1, r.to);
                    line.length = 0; sum = n = 0;
                    const s1 = (r.to - r.from) / FPS;
                    // One that goes on into what isn't known may be anything yet.
                    if (!r.open && s1 >= LOW && s1 <= HIGH && r.error < 0.27 && r.share > 0.85 && sharp(a, b, d, r)) found.push({ ...r, d });
                }
            }
            if (performance.now() - at > 6) { await rest(youtube ? 30 : 14); at = performance.now(); }
        }
        // The same song fits on several lines nearly as well: the best of those that lie over each other.
        found.sort((x, y) => x.error - y.error);
        return found.filter((x, n) => !found.slice(0, n).some(y => y.from < x.to && x.from < y.to));
    };
    // A known song in what is known of this film.
    const within = (song, a, from, to) => {
        const P = 8, L = 40;
        for (let p = Math.max(0, from); p + P + L <= to; p++) {
            let s = 0, k = 0, n = 0;
            for (; k < L; k++) { const x = a[p + P + k]; if (x) { s += off(x, song[P + k]); n++; } else if (k - n >= 8) break; if (k === 11 && s > 130) break; }
            if (k < L || s / n > 8.6) continue;
            const r = along(a, song, -p, p + P + (L >> 1));
            if (r.to - r.from < 64 || r.error > 0.27) continue;
            const whole = r.to - r.from >= song.length * 0.9;
            // It stopped being the song before the song was over: then it isn't the one that is meant.
            if (!r.open && !whole && r.to < a.length - 8) continue;
            if (r.from > p + 24) continue;
            return { from: p, to: p + song.length };
        }
        return null;
    };

    const pack = (x, from, to) => { let s = ''; const b = new Uint8Array(new Int32Array(x.subarray(from, to)).buffer); for (let i = 0; i < b.length; i += 8192) s += String.fromCharCode(...b.subarray(i, i + 8192)); return btoa(s); };
    const open = s => { const t = atob(s), b = new Uint8Array(t.length & ~3); for (let i = 0; i < b.length; i++) b[i] = t.charCodeAt(i); return new Int32Array(b.buffer); };
    const reach = n => Math.min(Math.round(n * 0.45), 12 * 60 * FPS);

    // ---- This film ----
    let now = null, known = null, busy = false, again = false, asked = '';
    const channel = () => youtube ? document.querySelector('ytd-watch-metadata ytd-channel-name a[href],ytm-slim-owner-renderer a[href],#owner a[href^="/@"],#owner a[href^="/channel/"]')?.getAttribute('href') ?? '' : '';
    const place = () => youtube ? new URLSearchParams(location.search).get('v') ?? '' : location.href.split('#')[0];
    const music = () => youtube && /^(Music|音楽)$/.test(document.querySelector('meta[itemprop="genre"]')?.content ?? '');
    const begin = (n, long) => { now = { n, long, bits: new Int32Array(Math.ceil(long * FPS) + 8), told: 0, count: 0, done: 0, at: place(), parts: [], since: performance.now() }; known = null; };
    if (conf.key && conf.songs) document.addEventListener(conf.key + 'p', e => {
        let m;
        try { m = JSON.parse(e.detail); } catch { return; }
        if (!(m.long > 0 && m.long < 8000) || !Array.isArray(m.bits) || m.bits.length > 4000 || !(m.from >= 0)) return;
        if (!now || now.n !== m.film || Math.abs(now.long - m.long) > 3 || now.at !== place()) begin(m.film, m.long);
        m.bits.forEach((b, i) => { const k = Math.round(m.from) + i; if (k < now.bits.length) { if (!now.bits[k]) now.count++; now.bits[k] = b | 0; } });
        now.odd = m.odd;
        if (conf.scout) return;
        compare();
    });
    const edges = x => { const r = reach(x.length); return [[0, r], [x.length - r, x.length]]; };
    const ask = async () => {
        const c = channel();
        if (youtube && !c) return null;
        const got = await say({ t: 'songs', c, long: now.long });
        if (!got) return null;
        return { shut: !!got.shut, c, songs: (got.songs ?? []).map(s => ({ id: s.id, kind: s.kind, seen: s.seen, bits: open(s.bits) })),
            films: (got.films ?? []).map(f => { const x = new Int32Array(Math.ceil(f.long * FPS) + 8); x.set(open(f.head).subarray(0, x.length)); const t = open(f.tail); if (t.length < x.length) x.set(t, x.length - t.length); return { mine: f.mine, bits: x }; }) };
    };
    const keep = () => {
        if (!now || !known || now.count < 60 * FPS || now.count - now.told < 20 * FPS && now.told) return;
        now.told = now.count;
        const r = reach(now.bits.length);
        say({ t: 'songs', c: known.c, film: { long: now.long, head: pack(now.bits, 0, r), tail: pack(now.bits, now.bits.length - r, now.bits.length) } });
    };
    const fits = s => !youtube || s >= 80 && s <= 100;
    const compare = async () => {
        if (busy) { again = true; return; }
        busy = true;
        try {
            do {
                again = false;
                const f = now;
                if (!f) break;
                known ??= await ask();
                if (!known || known.shut || f !== now || music()) break;
                for (const x of known.films) if (x.mine) for (let i = 0; i < f.bits.length && i < x.bits.length; i++) if (!f.bits[i] && x.bits[i]) { f.bits[i] = x.bits[i]; f.count++; }
                const sides = edges(f.bits);
                // First the songs that are known already.
                for (const [n, [from, to]] of sides.entries()) for (const s of known.songs) {
                    const kind = n ? 'ed' : 'op';
                    if (f.parts.some(p => p.kind === kind)) break;
                    const hit = within(s.bits, f.bits, from, to);
                    if (!hit || !fits((hit.to - hit.from) / FPS)) continue;
                    // On YouTube much has music in common that is no such song. Two aren't enough there.
                    if (s.seen !== true) { s.seen = await say({ t: 'songs', c: known.c, again: s.id }) === true; if (youtube && !s.seen) continue; }
                    f.parts.push({ kind, from: hit.from / FPS + 0.1, to: hit.to / FPS + 0.1 });
                }
                // Then what this film has in common with others.
                const fresh = f.count >= LOW * FPS && (f.count - f.done >= (youtube ? 60 : 20) * FPS || !f.done);
                if (fresh && f.parts.length < 2) {
                    f.done = f.count;
                    // Only the end of the film that there is more of than last time, and only if a song would fit into it.
                    const have = sides.map(([from, to]) => { let n = 0; for (let i = from; i < to; i++) if (f.bits[i]) n++; return n; }), more = have.map((n, i) => n >= LOW * FPS && n !== f.have?.[i]);
                    f.have = have;
                    for (const other of known.films.filter(x => !x.mine).slice(youtube ? -4 : -8)) {
                        const theirs = edges(other.bits);
                        for (const [n, mine] of sides.entries()) {
                            const kind = n ? 'ed' : 'op';
                            if (!more[n] || f.parts.some(p => p.kind === kind) || f.made?.[kind]) continue;
                            const all = (await common(f.bits, other.bits, mine, theirs[n])).filter(r => fits((r.to - r.from) / FPS));
                            if (f !== now) break;
                            // Several that are alike: the same music again and again is no opening.
                            if (!all.length || all.length > 2) continue;
                            const r = n ? all.at(-1) : all[0], id = await say({ t: 'songs', c: known.c, song: { kind, bits: pack(f.bits, r.from, r.to) } });
                            (f.made ??= {})[kind] = true;
                            if (!youtube) f.parts.push({ kind, from: r.from / FPS + 0.1, to: r.to / FPS + 0.1 });
                            if (id && !youtube) say({ t: 'songs', c: known.c, good: true });
                        }
                    }
                }
                keep();
                // Nothing to compare with yet: Tsugi may look at the next episode meanwhile.
                const v = film();
                if (!youtube && !f.parts.length && !f.scouted && f.count > 20 * FPS && v && !v.paused && v.currentTime > 5 && performance.now() - f.since > 15000) { f.scouted = true; say({ t: 'scout' }); }
            } while (again);
        } catch { /* then there is no button */ } finally { busy = false; }
    };
    addEventListener('pagehide', () => { if (now && !conf.scout) { now.told = 0; keep(); } });

    // ---- What others have marked ----
    let marked = { id: '', parts: [] };
    const marks = () => {
        if (!youtube || !top || !conf.parts && !conf.songs) return;
        const id = /^\/watch$/.test(location.pathname) ? new URLSearchParams(location.search).get('v') ?? '' : '';
        if (id === marked.id) return;
        marked = { id, parts: [] };
        if (!/^[\w-]{11}$/.test(id)) return;
        say({ t: 'parts', id }).then(got => {
            if (marked.id !== id || !Array.isArray(got)) return;
            marked.parts = got.filter(p => p.to > p.from && (p.kind === 'ad' ? conf.parts : conf.songs && p.to - p.from >= 80 && p.to - p.from <= 100)).map(p => ({ kind: p.kind, from: p.from, to: p.to, long: p.long || 0 }));
        });
    };

    // ---- The button ----
    const WORDS = { ad: '案件を飛ばす', op: 'OPを飛ばす', ed: 'EDを飛ばす' };
    let ui = null, hidden = new Set(), back = null;
    const build = () => {
        const host = document.createElement('div'), root = host.attachShadow({ mode: 'open' }), css = new CSSStyleSheet();
        host.setAttribute('data-tsugi-skip', '');
        css.replaceSync(`:host{all:initial;position:fixed;z-index:2147483646;right:auto;transform-origin:100% 100%;-webkit-user-select:none}
.r{display:flex;gap:8px;align-items:center;justify-content:flex-end;font:600 15px/1 -apple-system,system-ui,sans-serif}
button{all:unset;box-sizing:border-box;cursor:pointer;min-height:44px;color:#fff;background:rgba(22,22,26,.78);-webkit-backdrop-filter:blur(14px);backdrop-filter:blur(14px);border:1px solid rgba(255,255,255,.22);border-radius:22px;padding:0 18px;display:flex;align-items:center;gap:8px;white-space:nowrap}
button:active{background:rgba(70,70,78,.9)}button[hidden]{display:none}.x{padding:0;width:44px;justify-content:center}svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}`);
        root.adoptedStyleSheets = [css];
        const svg = d => { const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); s.setAttribute('viewBox', '0 0 24 24'); p.setAttribute('d', d); s.append(p); return s; };
        const row = document.createElement('div'), go = document.createElement('button'), words = document.createElement('span'), shut = document.createElement('button');
        row.className = 'r'; shut.className = 'x';
        go.append(words, svg('M5 5l8 7-8 7zM18 5v14')); shut.append(svg('M7 7l10 10M17 7L7 17'));
        shut.setAttribute('aria-label', 'このボタンを消す');
        row.append(shut, go); root.append(row);
        for (const n of ['touchstart', 'touchmove', 'touchend', 'touchcancel', 'pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mouseup', 'click', 'dblclick', 'contextmenu']) host.addEventListener(n, e => e.stopPropagation());
        go.addEventListener('click', e => { if (real(e)) press(); });
        shut.addEventListener('click', e => { if (real(e)) away(); });
        ui = { host, go, words, shut, mode: '', part: null, v: null };
    };
    const gone = () => { if (ui) { ui.host.remove(); ui.part = null; ui.mode = ''; } };
    const jump = (v, t) => { v.currentTime = Math.max(0, Math.min((v.duration || 1e9) - 0.3, t)); };
    const press = () => {
        const { v, part, mode } = ui;
        if (!v) return;
        if (mode === 'back') { jump(v, back.at); hidden.add(back.part); back = null; gone(); return; }
        if (mode === 'never') { say({ t: 'songs', c: channel(), shut: true }); if (known) known.shut = true; if (now) now.parts = []; marked.parts = marked.parts.filter(p => p.kind === 'ad'); back = null; gone(); return; }
        skip(v, part);
    };
    const skip = (v, part) => { back = { at: v.currentTime, part, until: performance.now() + 6000 }; jump(v, part.to); look(); };
    const away = () => {
        const { part, mode } = ui;
        if (part) hidden.add(part);
        // Put away, it asks once whether it is to stay away for good.
        if (mode === 'go' && part && part.kind !== 'ad') { back = { never: true, part, until: performance.now() + 6000 }; look(); } else { back = null; gone(); }
    };
    const look = () => {
        const v = film(), t = v?.currentTime ?? -1, r = v?.getBoundingClientRect();
        if (back && performance.now() > back.until) back = null;
        const parts = v && r.width * r.height > 12000 && !v.closest('.ad-showing') ? [...(now && Math.abs((v.duration || 0) - now.long) < 3 && now.at === place() ? now.parts : []), ...marked.parts] : [];
        const part = parts.find(p => !hidden.has(p) && !(p.long && Math.abs(p.long - v.duration) > 2.5) && t >= p.from && t < p.to - (p.kind === 'ad' ? 1 : 3));
        const mode = back ? back.never ? 'never' : 'back' : part ? 'go' : '';
        if (!mode || !v) { gone(); return; }
        if (mode === 'go' && conf.auto && part.kind !== 'ad' && !v.paused) { hidden.add(part); skip(v, part); return; }
        if (!ui) build();
        const text = mode === 'back' ? '元の場所に戻る' : mode === 'never' ? youtube ? 'このチャンネルでは出さない' : 'このサイトでは出さない' : WORDS[part.kind];
        if (ui.words.textContent !== text) { ui.words.textContent = text; ui.go.setAttribute('aria-label', text); }
        Object.assign(ui, { mode, part: part ?? back?.part ?? null, v });
        // Where Tsugi shows the film larger than the page has it, everything is as large as elsewhere.
        const k = Number(v.closest('[data-tsugi-full]')?.style.getPropertyValue('--tsugi-k')) || 1, on = document.fullscreenElement, s = ui.host.style;
        const right = Math.min(innerWidth, r.right), low = Math.min(innerHeight, r.bottom), high = Math.min(96, (low - Math.max(0, r.top)) * 0.24);
        s.zoom = String(1 / k);
        s.left = `${right * (k === 1 ? 1 : k) - 16}px`; s.top = `${low * (k === 1 ? 1 : k) - high}px`; s.transform = 'translate(-100%,-100%)';
        const home = on && on.localName !== 'video' ? on : document.documentElement;
        if (ui.host.parentNode !== home) home.append(ui.host);
    };
    if (!conf.scout) setInterval(() => { marks(); if (marked.parts.length || now?.parts.length || back || ui?.mode) look(); }, 400);

    // ---- In a page nobody sees, that only listens ahead ----
    if (conf.scout) {
        let tries = 0, quiet = 0, last = -1, late = false, over = false;
        const end = good => { if (over) return; over = true; clearInterval(beat); say({ t: 'scout', done: true, good }); };
        const beat = setInterval(() => {
            const v = film() ?? document.querySelector('video');
            if (!v) return;
            v.muted = true;
            if (!Number.isFinite(v.duration) || v.readyState < 1) { if (++tries % 6 === 1) v.play().catch(() => 0); if (tries === 16) v.parentElement?.click?.(); return; }
            if (v.paused) v.play().catch(() => 0);
            if (v.duration < 420 || v.duration > 7800) return end(false);
            let to = v.currentTime;
            for (let i = 0; i < v.buffered.length; i++) if (v.buffered.start(i) <= v.currentTime + 0.5 && v.buffered.end(i) > to) to = v.buffered.end(i);
            quiet = now && now.count !== last ? 0 : quiet + 1;
            last = now?.count ?? -1;
            if (quiet > 40) return end(false);
            if (!late && to > Math.min(330, v.duration * 0.4)) { late = true; share(); v.currentTime = Math.max(0, v.duration - 250); return; }
            if (late && quiet > (to > v.duration - 3 ? 3 : 14)) { share(); return end(true); }
            if (to - v.currentTime > 2.5) v.currentTime = to - 1;
        }, 500);
        const share = () => { if (!now || now.count < 30 * FPS) return; const r = reach(now.bits.length); say({ t: 'songs', c: '', film: { long: now.long, head: pack(now.bits, 0, r), tail: pack(now.bits, now.bits.length - r, now.bits.length) } }); };
    }

    // ---- The next episode, by what the page itself links to ----
    const digits = s => s.replace(/[０-９]/g, c => String.fromCharCode(c.charCodeAt(0) - 0xfee0));
    const number = s => { const m = /第\s*(\d{1,4})\s*(?:話|回|羽|章|夜)|[#＃♯]\s*(\d{1,4})|(?:episode|ep)\.?\s*(\d{1,4})|(\d{1,4})\s*話/i.exec(digits(s ?? '')); return m ? Number(m[1] ?? m[2] ?? m[3] ?? m[4]) : null; };
    const next = () => {
        const here = location.href.split('#')[0], all = [...document.querySelectorAll('a[href],link[rel="next"][href]')].filter(a => { try { const u = new URL(a.href); return u.host === location.host && /^https?:$/.test(u.protocol) && u.href.split('#')[0] !== here; } catch { return false; } });
        const words = a => `${a.textContent ?? ''} ${a.getAttribute('aria-label') ?? ''} ${a.title ?? ''} ${a.querySelector?.('img[alt]')?.alt ?? ''}`.replace(/\s+/g, ' ').slice(0, 300);
        const n = number(document.title) ?? number(document.querySelector('h1')?.textContent);
        const tell = a => { const w = words(a), m = number(w); if (a.rel === 'next' && n !== null) return 5; if (/次の?(話|エピソード|回)|next\s*ep/i.test(w)) return 4; if (n !== null && m === n + 1) return 3; if (/前の?(話|エピソード|回)|prev\w*\s*ep/i.test(w)) return 2; if (n !== null && m === n - 1) return 1; return 0; };
        let best = null, most = 0;
        for (const a of all) { const s = tell(a); if (s > most) { most = s; best = a; } }
        return best ? best.href.split('#')[0] : null;
    };
    globalThis.tsugiSkip = { next, number, along, common, within, state: () => ({ now: now && { long: now.long, count: now.count, parts: now.parts }, marked, mode: ui?.mode ?? '', films: known?.films.length ?? -1, flat: now ? now.bits.reduce((n, b) => n + (b === 1), 0) : 0, print: now ? [...now.bits.subarray(640, 664)].map(b => (b >>> 0).toString(16)).join('.') + '/' + now.odd : '' }), again() { known = null; if (now) { now.done = 0; now.have = null; } compare(); }, set(o) { Object.assign(conf, o); } };
})();
