// The site's own clock, faster or slower. Runs in the page's world, before anything of the page does, in
// every frame, and only on sites where the person asked for it. Everything that tells the time or waits
// goes at the same pace: Date, performance.now, timers, the frames of an animation, CSS, and workers.
// A game that moves by a fixed amount with each frame gets more frames instead. Films are video.js's.
(conf => {
    'use strict';
    if (!conf.key || /(^|\.)(challenges\.cloudflare\.com|hcaptcha\.com|recaptcha\.net|arkoselabs\.com|funcaptcha\.com)$/.test(location.hostname) || /^\/recaptcha\//.test(location.pathname)) return;

    // Also sent into workers as text: nothing from outside may be used in here.
    const core = (self, first, worker) => {
        const { apply, defineProperty, construct } = Reflect, perf = self.performance, tick = perf.now, Real = self.Date, date = Real.now, now = () => apply(tick, perf, []);
        const sleep = self.setTimeout, wake = self.clearTimeout, beat = self.setInterval, rest = self.clearInterval;
        let rate = first, t0 = now(), v0 = t0, top = 0, base = null;
        // Within one step of a frame time goes on from where that step stands.
        const clock = () => {
            const t = now(), v = base ? base.v + (t - base.t) * Math.min(1, rate) : v0 + (t - t0) * rate;
            return top = Math.max(top, v);
        };
        // It never jumps and never goes back; with the next page it is right again.
        const wall = () => Math.floor(apply(date, Real, []) + clock() - now());
        perf.now = { now() { return clock(); } }.now;
        const Fake = new Proxy(Real, {
            construct: (T, a, N) => construct(T, a.length ? a : [wall()], N === Fake ? T : N),
            apply: () => new Real(wall()).toString(),
        });
        Real.now = { now() { return wall(); } }.now;
        try { defineProperty(Real.prototype, 'constructor', { value: Fake, writable: true, configurable: true }); } catch {}
        defineProperty(self, 'Date', { value: Fake, writable: true, configurable: true });

        // ---- Timers ----
        const all = new Map();
        let ids = 1e9;
        const run = f => typeof f === 'function' ? f : () => (0, eval)(String(f));
        self.setTimeout = { setTimeout(f, ms = 0, ...a) { return apply(sleep, self, [f, rate === 1 ? ms : ms / rate, ...a]); } }.setTimeout;
        const start = s => {
            const real = s.ms / rate;
            // Shorter than a browser allows: then more than once each time.
            s.id = apply(beat, self, [() => {
                let n = Math.ceil(8 / Math.max(0.5, real)) + 1;
                while (n-- > 0 && all.has(s.own) && s.due <= clock() + 0.5) { s.due += s.ms; apply(s.f, self, s.a); }
                if (s.due < clock() - Math.max(s.ms, 60 * rate)) s.due = clock() + s.ms;
            }, Math.max(4, real)]);
        };
        self.setInterval = { setInterval(f, ms = 0, ...a) {
            ms = Math.max(1, Number(ms) || 0);
            const s = { own: ++ids, f: run(f), ms, a, due: clock() + ms };
            all.set(s.own, s);
            start(s);
            return s.own;
        } }.setInterval;
        const end = id => { const s = all.get(Number(id)); if (!s) return false; all.delete(s.own); apply(rest, self, [s.id]); return true; };
        self.clearInterval = { clearInterval(id) { if (!end(id)) apply(rest, self, [id]); } }.clearInterval;
        self.clearTimeout = { clearTimeout(id) { if (!end(id)) apply(wake, self, [id]); } }.clearTimeout;

        // ---- Frames ----
        const ask = self.requestAnimationFrame, drop = self.cancelAnimationFrame;
        let queue = new Map(), frames = 0, asked = false, left = 0, last = null, cost = 0;
        const step = at => {
            const now_ = queue;
            queue = new Map();
            for (const [id, f] of now_) {
                if (gone.has(id)) continue;
                try { apply(f, self, [at]); } catch (e) { apply(sleep, self, [() => { throw e; }, 0]); }
            }
            gone.clear();
        };
        const gone = new Set();
        const frame = () => {
            asked = false;
            const end_ = v0 + (now() - t0) * rate, from = last === null || end_ - last > 400 * rate ? end_ - 16.7 * rate : last;
            left += rate;
            let n = Math.floor(left + 1e-6);
            left -= n;
            // Too much for this device: fewer steps, and each of them longer.
            if (n > 1) n = Math.max(1, Math.min(n, Math.floor(26 / Math.max(0.5, cost))));
            for (let i = 1; i <= n && queue.size; i++) {
                const t = now();
                base = { v: Math.max(top, from + (end_ - from) * i / n), t };
                top = base.v;
                step(base.v);
                cost += (now() - t - cost) * 0.2;
            }
            base = null;
            if (n) last = end_;
            if (queue.size) want(); else last = null;
        };
        const want = () => { if (!asked) { asked = true; apply(ask, self, [frame]); } };
        if (ask) {
            self.requestAnimationFrame = { requestAnimationFrame(f) { if (typeof f !== 'function') return apply(ask, self, [f]); const id = ++frames; queue.set(id, f); want(); return id; } }.requestAnimationFrame;
            self.cancelAnimationFrame = { cancelAnimationFrame(id) { if (!queue.delete(Number(id)) && Number(id) <= frames) gone.add(Number(id)); } }.cancelAnimationFrame;
        }
        // When something happened is told by the same clock.
        const stamp = self.Event && Object.getOwnPropertyDescriptor(self.Event.prototype, 'timeStamp');
        if (stamp?.get) defineProperty(self.Event.prototype, 'timeStamp', { ...stamp, get() { const t = apply(stamp.get, this, []); return t >= t0 ? v0 + (t - t0) * rate : Math.min(t, v0); } });

        // ---- Workers ----
        const Work = self.Worker, kids = [];
        if (Work) self.Worker = new Proxy(Work, { construct(T, [url, o], N) {
            let made = null;
            try {
                const u = new URL(url, worker ? worker.home : self.document.baseURI);
                if (o?.type !== 'module' && (u.protocol === 'blob:' || u.origin === self.location.origin)) {
                    const code = `(${core})(self,${rate},{home:${JSON.stringify(u.href)}});importScripts(${JSON.stringify(u.href)});`;
                    made = URL.createObjectURL(new Blob([code], { type: 'text/javascript' }));
                }
            } catch {}
            const w = construct(T, [made ?? url, o], N === self.Worker ? T : N);
            if (made) kids.push(w);
            return w;
        } });
        if (worker) {
            // It lives at an address of its own now; what it asks for goes by the old one.
            const home = worker.home, to = u => { try { return new URL(u, home).href; } catch { return u; } };
            if (!home.startsWith('blob:')) {
                try { defineProperty(self, 'location', { value: new URL(home), configurable: true }); } catch {}
                const bring = self.importScripts, get = self.fetch, open = self.XMLHttpRequest?.prototype.open;
                self.importScripts = (...u) => apply(bring, self, u.map(to));
                if (get) self.fetch = (u, o) => apply(get, self, [typeof u === 'string' ? to(u) : u, o]);
                if (open) self.XMLHttpRequest.prototype.open = function (m, u, ...a) { return apply(open, this, [m, to(u), ...a]); };
            }
            const hear = e => { const r = e.data?.tsugiTempo; if (typeof r !== 'number') return; e.stopImmediatePropagation(); pace(r); };
            self.addEventListener('message', hear);
        }
        const pace = r => {
            if (r === rate || !(r >= 0.1 && r <= 16)) return;
            const v = clock();
            (t0 = now(), v0 = v, rate = r);
            for (const s of all.values()) { apply(rest, self, [s.id]); s.due = Math.min(s.due, v + s.ms); start(s); }
            for (const w of kids) try { w.postMessage({ tsugiTempo: r }); } catch {}
        };
        return { pace, get rate() { return rate; } };
    };

    const mine = core(window, conf.rate, null), real = { beat: setInterval };
    // ---- What moves by itself ----
    const seen = new WeakMap(), playback = Object.getOwnPropertyDescriptor(Animation.prototype, 'playbackRate');
    const press = a => {
        let s = seen.get(a);
        if (!s) seen.set(a, s = { own: Reflect.apply(playback.get, a, []), at: 1 });
        if (s.at === mine.rate) return;
        s.at = mine.rate;
        try { Reflect.apply(playback.set, a, [s.own * s.at]); } catch {}
    };
    const sweep = () => { try { for (const a of document.getAnimations()) press(a); } catch {} };
    for (const e of ['animationstart', 'transitionrun', 'DOMContentLoaded']) addEventListener(e, sweep, true);
    const move = Element.prototype.animate;
    Element.prototype.animate = { animate(...a) { const m = Reflect.apply(move, this, a); press(m); return m; } }.animate;
    const again = () => { sweep(); setTimeout(again, 400 * mine.rate); };
    again();
    document.addEventListener(conf.key + 't', e => { if (typeof e.detail === 'number') { mine.pace(e.detail); sweep(); } });
})(/*TEMPO*/{});
