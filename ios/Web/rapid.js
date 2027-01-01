// Taps one place again and again, in whichever frame it is in: at a chosen spot, or for as long
// as a finger stays down. Each tap is the whole row of events a finger makes, in Tsugi's own world.
(() => {
    'use strict';
    if (globalThis.tsugiRapid) return;
    const native = webkit.messageHandlers.tsugi;
    const say = m => native.postMessage(m).catch(() => {});
    let aiming = false, holding = false, rate = 10, at = null, timer = 0, last = 0, owed = 0, hits = 0, told = 0, finger = null, was = null;

    const under = (x, y) => {
        let e = document.elementFromPoint(x, y), inner;
        while (e?.shadowRoot && (inner = e.shadowRoot.elementFromPoint(x, y)) && inner !== e) e = inner;
        return e;
    };
    const tap = (x, y) => {
        const e = under(x, y);
        if (!e || e.localName === 'iframe') return false;
        const base = { bubbles: true, cancelable: true, composed: true, view: window, clientX: x, clientY: y, screenX: x, screenY: y };
        const pointer = { ...base, pointerId: 1, pointerType: 'touch', isPrimary: true, width: 20, height: 20 };
        const mouse = { ...base, button: 0, detail: 1 };
        let plain = true;
        // The place is new: a page learns of it before the tap, as it would from a finger. Games
        // keep it, and let what a tap sets free fly up from there.
        const moved = !was || was.x !== x || was.y !== y, before = was?.e;
        was = { x, y, e };
        if (moved) e.dispatchEvent(new PointerEvent('pointermove', { ...pointer, button: -1, buttons: 0 }));
        const touch = (type, down) => {
            if (typeof Touch !== 'function' || typeof TouchEvent !== 'function') return;
            try {
                const t = new Touch({ identifier: 1, target: e, clientX: x, clientY: y, pageX: x + scrollX, pageY: y + scrollY, screenX: x, screenY: y, radiusX: 10, radiusY: 10, force: 1 });
                if (!e.dispatchEvent(new TouchEvent(type, { ...base, touches: down ? [t] : [], targetTouches: down ? [t] : [], changedTouches: [t] }))) plain = false;
            } catch { /* no made-up touches here */ }
        };
        e.dispatchEvent(new PointerEvent('pointerdown', { ...pointer, button: 0, buttons: 1, pressure: 0.5 }));
        touch('touchstart', true);
        e.dispatchEvent(new PointerEvent('pointerup', { ...pointer, button: 0, buttons: 0 }));
        touch('touchend', false);
        // As with a finger: a page that took the touch gets no mouse and no click.
        if (plain) {
            if (before !== e) {
                if (before?.isConnected) before.dispatchEvent(new MouseEvent('mouseout', { ...mouse, detail: 0, relatedTarget: e }));
                e.dispatchEvent(new MouseEvent('mouseover', { ...mouse, detail: 0, relatedTarget: before?.isConnected ? before : null }));
            }
            if (moved) e.dispatchEvent(new MouseEvent('mousemove', { ...mouse, detail: 0 }));
            e.dispatchEvent(new MouseEvent('mousedown', { ...mouse, buttons: 1 }));
            e.dispatchEvent(new MouseEvent('mouseup', mouse));
            // A detail of 1 says that a finger did it. Games count clicks without one as key presses.
            if (e.isConnected) e.dispatchEvent(new MouseEvent('click', mouse));
        }
        hits++;
        return true;
    };
    const tell = () => { if (hits) { say({ t: 'rapid', hits, on: !!timer }); hits = 0; } told = performance.now(); };
    const beat = () => {
        const now = performance.now();
        // Behind another tab or after a pause nothing is made up for.
        owed = Math.min(owed + (now - last) / 1000 * rate, 8);
        last = now;
        for (; owed >= 1; owed--) tap(at.x, at.y);
        if (now - told > 150) tell();
    };
    const go = (x, y) => {
        at = { x, y };
        if (timer) return;
        last = performance.now(); owed = 1;
        timer = setInterval(beat, 8);
        beat();
    };
    const stop = () => { clearInterval(timer); timer = 0; tell(); };

    const swallow = e => { e.preventDefault(); e.stopImmediatePropagation(); };
    for (const type of ['pointerdown', 'pointerup', 'pointercancel', 'touchstart', 'touchend', 'mousedown', 'mouseup', 'click', 'contextmenu']) {
        addEventListener(type, e => {
            if (!e.isTrusted || !(aiming || holding || finger !== null)) return;
            swallow(e);
            if (type === 'pointerdown') {
                if (aiming) { aiming = false; finger = -1; setTimeout(() => { if (finger === -1) finger = null; }, 700); say({ t: 'aim', x: e.clientX, y: e.clientY }); }
                else if (finger === null) { finger = e.pointerId; go(e.clientX, e.clientY); }
            } else if ((type === 'pointerup' || type === 'pointercancel') && finger === e.pointerId) {
                finger = null;
                stop();
            }
        }, { capture: true, passive: false });
    }
    // A finger that wanders takes the tapping along. Outside the page there is nothing under it,
    // so nothing is tapped until it is back.
    for (const type of ['pointermove', 'mousemove', 'touchmove']) {
        addEventListener(type, e => {
            if (!e.isTrusted || finger === null) return;
            if (type === 'pointermove' && finger === e.pointerId) at = { x: e.clientX, y: e.clientY };
            swallow(e);
        }, { capture: true, passive: false });
    }
    addEventListener('pagehide', stop);

    globalThis.tsugiRapid = {
        get busy() { return aiming || holding || finger !== null; },
        aim(on) { aiming = on; if (on) stop(); },
        hold(on, r) { holding = on; if (r) rate = r; if (!on) { finger = null; stop(); } },
        go(x, y, r) { rate = r; go(x, y); return !!under(x, y); },
        rate(r) { rate = r; },
        stop,
    };
    say({ t: 'frame' });
})();
