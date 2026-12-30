// The line between passkey.js and the app, in Tsugi's own world. Only in the page itself, never in
// a frame of it. The app looks for itself who is asking.
(conf => {
    'use strict';
    if (location.protocol !== 'https:' || top !== self) return;
    const native = webkit.messageHandlers.tsugi;
    const back = m => document.dispatchEvent(new CustomEvent(`${conf.key}-back`, { detail: JSON.stringify(m) }));
    document.addEventListener(conf.key, async e => {
        let m;
        try { m = JSON.parse(e.detail); } catch { return; }
        if (!Number.isInteger(m?.n) || !['create', 'get', 'stop'].includes(m.what)) return;
        const a = await native.postMessage({ t: 'passkey', what: m.what, options: m.options ?? {}, pressed: navigator.userActivation?.isActive ?? true }).catch(() => null);
        if (m.what !== 'stop') back(a?.id ? { n: m.n, ok: a } : { n: m.n, error: a?.error ?? 'NotAllowedError' });
    });
})(/*PASS*/{});
