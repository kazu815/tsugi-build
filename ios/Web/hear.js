// Runs in the page's own world, in every frame, before anything of the page does. What a player hands
// over to be heard (and only what it hands over unprotected, for a film as long as an episode) is turned
// into a print: 32 bits for every eighth of a second, from which nothing can be heard again. Songs that
// two episodes have in common are found by these. The sound itself is forgotten at once. The prints go
// to Tsugi's own world by an event whose name the page doesn't know, and nothing of them goes elsewhere.
(key => {
    'use strict';
    // On an iPhone only the managed ones have names. What they come from does the work there as well.
    const holder = (C, what) => { for (let p = C?.prototype; p; p = Object.getPrototypeOf(p)) if (Object.hasOwn(p, what)) return p; return null; };
    const sources = [...new Set([window.MediaSource, window.ManagedMediaSource].map(C => holder(C, 'addSourceBuffer')).filter(Boolean))];
    const buffers = [...new Set([window.SourceBuffer, window.ManagedSourceBuffer].map(C => holder(C, 'appendBuffer')).filter(Boolean))], Off = window.OfflineAudioContext;
    if (!key || !sources.length || !buffers.length || !Off) return;
    const { apply } = Reflect, send = EventTarget.prototype.dispatchEvent, Note = CustomEvent, doc = document, text = JSON.stringify, later = setTimeout.bind(window);
    const RATE = 11025, WIDE = 4096, STEP = RATE / 8, LEAST = 420, MOST = 7800;
    const shift = Object.getOwnPropertyDescriptor(buffers[0], 'timestampOffset').get, tracks = new WeakMap();
    const long = sources.map(p => Object.getOwnPropertyDescriptor(p, 'duration')?.get).filter(Boolean);
    const lasts = s => { for (const g of long) try { return apply(g, s, []); } catch { /* of the other kind */ } return NaN; };

    // ---- From sound to prints ----
    const cos = new Float32Array(WIDE / 2), sin = new Float32Array(WIDE / 2), bell = new Float32Array(WIDE), turn = new Uint16Array(WIDE);
    let set = false;
    const edges = [];
    const ready = () => {
        if (set) return;
        set = true;
        for (let i = 0; i < WIDE / 2; i++) { cos[i] = Math.cos(2 * Math.PI * i / WIDE); sin[i] = Math.sin(2 * Math.PI * i / WIDE); }
        for (let i = 0; i < WIDE; i++) { bell[i] = 0.5 - 0.5 * Math.cos(2 * Math.PI * i / WIDE); let r = 0; for (let b = 1, n = i; b < WIDE; b <<= 1, n >>= 1) r = r << 1 | n & 1; turn[i] = r; }
        for (let i = 0; i <= 33; i++) edges.push(Math.round(250 * (3300 / 250) ** (i / 33) * WIDE / RATE));
    };
    const re = new Float32Array(WIDE), im = new Float32Array(WIDE);
    // How strong each of the 33 bands is. Null: as good as silent.
    const bands = (pcm, at) => {
        let loud = 0;
        for (let i = 0; i < WIDE; i++) { const v = pcm[at + i]; loud += v * v; re[turn[i]] = v * bell[i]; }
        if (loud / WIDE < 4e-7) return null;
        im.fill(0);
        for (let n = 2; n <= WIDE; n <<= 1) {
            const h = n >> 1, s = WIDE / n;
            for (let i = 0; i < WIDE; i += n) for (let j = 0, k = 0; j < h; j++, k += s) {
                const a = i + j, b = a + h, x = re[b] * cos[k] + im[b] * sin[k], y = im[b] * cos[k] - re[b] * sin[k];
                re[b] = re[a] - x; im[b] = im[a] - y; re[a] += x; im[a] += y;
            }
        }
        const out = new Float32Array(33);
        for (let b = 0; b < 33; b++) { let e = 0; for (let i = edges[b]; i < Math.max(edges[b] + 1, edges[b + 1]); i++) e += re[i] * re[i] + im[i] * im[i]; out[b] = Math.log(e + 1e-9); }
        return out;
    };

    // ---- What a player hands over ----
    const u32 = (b, i) => (b[i] << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3]) >>> 0, name = (b, i) => String.fromCharCode(b[i], b[i + 1], b[i + 2], b[i + 3]);
    const u64 = (b, i) => u32(b, i) * 4294967296 + u32(b, i + 4);
    const boxes = function* (b, from, to) {
        for (let i = from; i + 8 <= to;) {
            let n = u32(b, i), head = 8;
            if (n === 1) { n = u64(b, i + 8); head = 16; } else if (n === 0) n = to - i;
            if (n < head) return;
            yield { t: name(b, i + 4), at: i, in: i + head, end: i + n };
            i += n;
        }
    };
    const inside = (b, box, ...path) => { let now = [box]; for (const p of path) now = now.flatMap(x => [...boxes(b, x.in, x.end)].filter(y => y.t === p)); return now; };
    // The sound in the head of a film: how it is packed, or null.
    const head = (b, moov) => {
        for (const trak of inside(b, moov, 'trak')) {
            const stsd = inside(b, trak, 'mdia', 'minf', 'stbl', 'stsd')[0], mdhd = inside(b, trak, 'mdia', 'mdhd')[0], tkhd = inside(b, trak, 'tkhd')[0];
            if (!stsd || !mdhd || !tkhd) continue;
            const kind = name(b, stsd.in + 12);
            // Protected: that is left alone.
            if (kind === 'enca') return { shut: true };
            if (kind !== 'mp4a') continue;
            const entry = stsd.in + 8, v = b[entry + 16 + 1], id = u32(b, tkhd.in + (b[tkhd.in] ? 20 : 12)), scale = u32(b, mdhd.in + (b[mdhd.in] ? 20 : 12));
            const esds = [...boxes(b, entry + 36 + (v === 1 ? 16 : v === 2 ? 36 : 0), entry + u32(b, entry))].find(x => x.t === 'esds');
            if (!esds) continue;
            let i = esds.in + 4, asc = null;
            const size = () => { let n = 0; for (let k = 0; k < 4; k++) { const c = b[i++]; n = n << 7 | c & 127; if (!(c & 128)) break; } return n; };
            while (i < esds.end) {
                const tag = b[i++], n = size();
                if (tag === 3) { const f = b[i + 2]; i += 3 + (f & 128 ? 2 : 0) + (f & 64 ? 1 + b[i + 3] : 0) + (f & 32 ? 2 : 0); } else if (tag === 4) i += 13; else if (tag === 5) { asc = b.slice(i, i + n); break; } else i += n;
            }
            if (!asc || asc.length < 2) continue;
            const object = asc[0] >> 3, rate = (asc[0] & 7) << 1 | asc[1] >> 7, many = asc[1] >> 3 & 15;
            if (rate > 12 || !many) continue;
            const trex = inside(b, moov, 'mvex', 'trex').find(x => u32(b, x.in + 4) === id);
            return { id, scale, rate, many, profile: Math.min(3, Math.max(0, (object === 5 || object === 29 ? 2 : object) - 1)), size: trex ? u32(b, trex.in + 16) : 0, time: trex ? u32(b, trex.in + 12) : 0 };
        }
        return null;
    };
    // One piece of sound as a stream that can be read by itself: each packet with its own short head.
    const packets = (b, moof, h) => {
        const out = [];
        let begin = null;
        for (const traf of inside(b, moof, 'traf')) {
            const tf = inside(b, traf, 'tfhd')[0], td = inside(b, traf, 'tfdt')[0];
            if (!tf || u32(b, tf.in + 4) !== h.id) continue;
            const f = u32(b, tf.in) & 0xffffff;
            let i = tf.in + 8, base = moof.at, size = h.size;
            if (f & 1) { base = moof.at + u64(b, i) - moof.file; i += 8; }
            if (f & 2) i += 4; if (f & 8) i += 4; if (f & 16) { size = u32(b, i); i += 4; }
            if (td) begin ??= b[td.in] ? u64(b, td.in + 4) : u32(b, td.in + 4);
            let after = base;
            for (const r of inside(b, traf, 'trun')) {
                const g = u32(b, r.in) & 0xffffff, n = u32(b, r.in + 4);
                let p = r.in + 8, at = after;
                if (g & 1) { at = base + (u32(b, p) | 0); p += 4; }
                if (g & 4) p += 4;
                for (let k = 0; k < n && p <= r.end; k++) {
                    let s = size;
                    if (g & 256) p += 4; if (g & 512) { s = u32(b, p); p += 4; } if (g & 1024) p += 4; if (g & 2048) p += 4;
                    if (s <= 0 || s > 8000 || at + s > b.length) return null;
                    out.push([at, s]); at += s;
                }
                after = at;
            }
        }
        if (begin === null || !out.length) return null;
        return { list: out.map(([at, n]) => b.slice(at, at + n)), at: begin / h.scale, head: h };
    };

    const RATES = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350];
    const pack = (h, list) => {
        const a = new Uint8Array(list.reduce((n, p) => n + p.length + 7, 0));
        let o = 0;
        for (const p of list) {
            const n = p.length + 7;
            a[o] = 255; a[o + 1] = 241; a[o + 2] = h.profile << 6 | h.rate << 2 | h.many >> 2; a[o + 3] = (h.many & 3) << 6 | n >> 11; a[o + 4] = n >> 3; a[o + 5] = (n & 7) << 5 | 31; a[o + 6] = 252;
            a.set(p, o + 7);
            o += n;
        }
        return a;
    };
    // ---- One after the other, and never much at once ----
    const queue = [];
    let busy = false, numbers = 0;
    const next = async () => {
        if (busy) return;
        busy = true;
        while (queue.length) {
            const { film, piece } = queue.shift();
            try { await print(film, piece); } catch { film.bad = (film.bad ?? 0) + 1; }
            await new Promise(r => later(r, 30));
        }
        busy = false;
    };
    // A decoder begins and ends a little beside the sound it is given, each system in its own way. So every
    // piece is read with the last packets before it and without its own last ones: what lies between is whole,
    // and one piece goes on exactly where the one before it ended.
    const EDGE = 3;
    const print = async (film, piece) => {
        ready();
        const long = 1024 / RATES[piece.head.rate], was = film.tail, on = was && Math.abs(was.at + was.list.length * long - piece.at) < 0.06;
        const list = on ? [...was.list, ...piece.list] : piece.list, lead = on ? was.lead : 0, from = on ? was.at : piece.at;
        if (list.length < 4 * EDGE) { film.tail = { list, at: from, lead }; return; }
        film.tail = { list: list.slice(-2 * EDGE), at: from + (list.length - 2 * EDGE) * long, lead: EDGE };
        const got = await new Off(1, 1, RATE).decodeAudioData(pack(piece.head, list).buffer), begin = Math.round(lead * long * RATE), n = Math.min(got.length, Math.round((list.length - EDGE) * long * RATE)) - begin;
        const at = from + lead * long, fits = on && film.rest, old = fits ? film.rest.pcm : new Float32Array(0), pcm = new Float32Array(old.length + n);
        pcm.set(old);
        for (let c = 0; c < Math.min(2, got.numberOfChannels); c++) { const d = got.getChannelData(c); for (let i = 0; i < n; i++) pcm[old.length + i] += d[begin + i]; }
        const start = at - old.length / RATE, bits = [];
        let k = Math.max(0, Math.ceil(start * 8 - 0.001)), first = k + (fits ? 0 : 1), before = fits ? film.rest.bands : null, done = 0;
        for (; ; k++) {
            const i = Math.round((k / 8 - start) * RATE);
            if (i + WIDE > pcm.length) break;
            const now = bands(pcm, i);
            if (fits || bits.length || before !== null || k >= first) {
                let w = 0;
                if (now && before) for (let b = 0; b < 32; b++) if (now[b] - now[b + 1] - before[b] + before[b + 1] > 0) w |= 1 << b;
                // Nothing to be heard says nothing: 1 stands for that, and 0 for what isn't known.
                if (k >= first) bits.push(now && before ? w === 0 || w === 1 ? 2 : w : 1);
            }
            before = now;
            done = i;
            if (bits.length % 24 === 23) await new Promise(r => later(r, 4));
        }
        const kept = Math.max(0, Math.round((k / 8 - start) * RATE));
        film.rest = { pcm: pcm.slice(Math.min(kept, pcm.length)), bands: before };
        if (bits.length) apply(send, doc, [new Note(key + 'p', { detail: text({ film: film.n, long: film.long, from: first, bits, odd: got.length - Math.round(list.length * long * RATE) }) })]);
    };
    const take = (t, chunk, offset) => {
        if (t.shut || queue.length > 400) return;
        const long = lasts(t.source);
        // What is waiting until the page says how long the film is, is kept, but not without end.
        if (long > 0 && Number.isFinite(long)) { if (long < LEAST || long > MOST) { t.rest = null; return; } } else if (long === Infinity || t.rest && t.rest.length > 6e6) { t.rest = null; return; }
        let b = chunk;
        if (t.rest) { b = new Uint8Array(t.rest.length + chunk.length); b.set(t.rest); b.set(chunk, t.rest.length); t.rest = null; }
        let i = 0;
        const known = /^(ftyp|styp|moov|moof|mdat|sidx|free|skip|emsg|prft|ssix|mfra|uuid|pssh)$/;
        if (b.length >= 8 && !known.test(name(b, 4))) { b = chunk; t.moof = null; if (b.length >= 8 && !known.test(name(b, 4))) return; }
        for (; i + 8 <= b.length;) {
            let n = u32(b, i);
            const kind = name(b, i + 4);
            if (n === 1) n = i + 16 <= b.length ? u64(b, i + 8) : Infinity;
            if (n < 8 || !known.test(kind)) return;
            if (i + n > b.length) break;
            if (kind === 'moov') {
                const h = head(b, { in: i + 8, end: i + n });
                if (h?.shut) { t.shut = true; return; }
                t.head = h;
            } else if (kind === 'moof') t.moof = b.slice(i, i + n);
            else if (kind === 'mdat' && t.moof && t.head) {
                const whole = new Uint8Array(t.moof.length + n);
                whole.set(t.moof); whole.set(b.subarray(i, i + n), t.moof.length);
                const p = packets(whole, { at: 0, in: 8, end: t.moof.length, file: 0 }, t.head);
                t.moof = null;
                if (p && Number.isFinite(long)) {
                    if (!t.film || Math.abs(t.film.long - long) > 3) t.film = { n: ++numbers, long };
                    p.at += offset;
                    queue.push({ film: t.film, piece: p });
                    next();
                }
            }
            i += n;
        }
        if (i < b.length) t.rest = b.slice(i);
    };
    for (const P of sources) {
        P.addSourceBuffer = new Proxy(P.addSourceBuffer, { apply(f, self, args) {
            const made = apply(f, self, args), kind = String(args[0]);
            if (/^(audio|video)\/mp4/i.test(kind) && (/mp4a/i.test(kind) || /^audio/i.test(kind) && !/codecs/i.test(kind))) tracks.set(made, { source: self, rest: null, head: null, moof: null });
            return made;
        } });
    }
    for (const P of buffers) P.appendBuffer = new Proxy(P.appendBuffer, { apply(f, self, args) {
        const t = tracks.get(self), d = args[0];
        if (t && !t.shut && d) try {
            const copy = d instanceof ArrayBuffer ? new Uint8Array(d.slice(0)) : ArrayBuffer.isView(d) ? new Uint8Array(d.buffer, d.byteOffset, d.byteLength).slice() : null, offset = apply(shift, self, []);
            if (copy) later(() => { try { take(t, copy, offset); } catch { t.rest = t.moof = null; } }, 0);
        } catch { /* the page's own matter */ }
        return apply(f, self, args);
    } });
})(/*TUNE*/'');
