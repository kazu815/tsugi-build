// Runs in the page's own world, before anything of the page does, in every frame. The sound of
// games and of players that make it themselves goes through one tap of Tsugi's before it leaves the
// page. How far that is open is said from Tsugi's own world, by an event whose name the page
// doesn't know; back goes only that there is sound at all.
(key => {
    'use strict';
    if (!key) return;
    const { apply, defineProperty } = Reflect, send = EventTarget.prototype.dispatchEvent, Note = CustomEvent, doc = document, parse = JSON.parse, text = JSON.stringify;
    let loud = 1, quiet = false, told = '';
    const level = () => quiet ? 0 : loud * loud;
    const taps = new WeakMap(), all = new Set(), Ref = WeakRef;
    const each = f => { for (const r of all) { const c = r.deref(); if (c) f(c); else all.delete(r); } };
    const tell = () => {
        let on = false;
        each(c => { if (c.state === 'running') on = true; });
        for (const m of loose) if (!m.paused && !m.ended) on = true;
        const now = text({ on });
        if (now === told) return;
        told = now;
        apply(send, doc, [new Note(key + 's', { detail: now })]);
    };
    const Base = window.BaseAudioContext ?? window.AudioContext, Live = window.AudioContext, loose = new Set();
    if (Base && Live) {
        const { connect, disconnect } = AudioNode.prototype, make = Base.prototype.createGain, Goal = AudioDestinationNode;
        const context = Object.getOwnPropertyDescriptor(AudioNode.prototype, 'context').get, gain = Object.getOwnPropertyDescriptor(GainNode.prototype, 'gain').get, value = Object.getOwnPropertyDescriptor(AudioParam.prototype, 'value').set;
        const goal = Object.getOwnPropertyDescriptor(Base.prototype, 'destination').get;
        const tap = c => {
            let t = taps.get(c);
            if (t) return t;
            t = apply(make, c, []);
            apply(connect, t, [apply(goal, c, [])]);
            apply(value, apply(gain, t, []), [level()]);
            taps.set(c, t);
            all.add(new Ref(c));
            c.addEventListener('statechange', tell);
            setTimeout(tell, 200);
            return t;
        };
        // Only what goes to the loudspeaker. A context that only computes has such an end as well.
        const ours = to => { if (!(to instanceof Goal)) return null; const c = apply(context, to, []); return c instanceof Live ? c : null; };
        AudioNode.prototype.connect = new Proxy(connect, { apply(f, self, args) {
            const c = ours(args[0]);
            if (!c) return apply(f, self, args);
            apply(f, self, [tap(c), ...[...args].slice(1, 2)]);
            return args[0];
        } });
        AudioNode.prototype.disconnect = new Proxy(disconnect, { apply(f, self, args) {
            const c = ours(args[0]), t = c && taps.get(c);
            return apply(f, self, t ? [t, ...[...args].slice(1)] : args);
        } });
    }
    // Sounds that were never put into the page: video.js can't find those.
    const Media = HTMLMediaElement.prototype, play = Media.play, own = Object.getOwnPropertyDescriptor(Media, 'volume'), dumb = Object.getOwnPropertyDescriptor(Media, 'muted');
    const wished = new WeakMap(), routed = new WeakMap();
    let mixer = null, fixed;
    const set = m => {
        if (quiet || loud === 0) { if (!wished.has(m)) { wished.set(m, apply(dumb.get, m, [])); apply(dumb.set, m, [true]); } return; }
        if (wished.has(m)) { apply(dumb.set, m, [wished.get(m)]); wished.delete(m); }
        if (fixed === undefined) { const was = apply(own.get, m, []); apply(own.set, m, [was > 0.5 ? 0.4 : 0.6]); fixed = Math.abs(apply(own.get, m, []) - was) < 0.01; apply(own.set, m, [was]); }
        if (loud === 1 && !routed.has(m)) return;
        if (!fixed) { apply(own.set, m, [loud]); routed.set(m, null); return; }
        if (!Live || routed.has(m)) return;
        // iOS keeps the volume to itself; what comes from the page's own place can go through the tap.
        try {
            const u = new URL(m.currentSrc || m.src, location.href);
            if (!/^(blob|data):$/.test(u.protocol) && u.origin !== location.origin && !m.crossOrigin) return;
            mixer ??= new Live();
            mixer.createMediaElementSource(m).connect(mixer.destination);
            mixer.resume();
            routed.set(m, null);
        } catch { /* it has a mixer already, or none can be had */ }
    };
    const over = m => { loose.delete(m); tell(); };
    Media.play = new Proxy(play, { apply(f, self, args) {
        if (self instanceof HTMLMediaElement && !self.isConnected) {
            if (!loose.has(self)) { loose.add(self); for (const n of ['pause', 'ended', 'emptied']) self.addEventListener(n, () => over(self), { once: true }); }
            set(self);
            setTimeout(tell, 100);
        }
        return apply(f, self, args);
    } });
    doc.addEventListener(key, e => {
        let m;
        try { m = parse(e.detail); } catch { return; }
        if (typeof m.loud === 'number') loud = Math.max(0, Math.min(1, m.loud));
        if (typeof m.quiet === 'boolean') quiet = m.quiet;
        each(c => { const t = taps.get(c); if (t) t.gain.value = level(); });
        for (const s of loose) set(s);
        told = '';
        tell();
    });
})(/*TUNE*/'');
