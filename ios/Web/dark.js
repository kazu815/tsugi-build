// A dark page out of any page, with Dark Reader (MIT). Runs in Tsugi's own world.
(() => {
    if (!globalThis.DarkReader || globalThis.tsugiDark) return;
    globalThis.tsugiDark = true;
    DarkReader.setFetchMethod(async url => fetch(url, { credentials: 'omit' }));
    const light = () => {
        // Pages that are dark by themselves are left as they are.
        for (const e of [document.body, document.documentElement]) {
            const c = e && getComputedStyle(e).backgroundColor.match(/[\d.]+/g)?.map(Number);
            if (c && (c.length < 4 || c[3] > 0.5)) return c[0] * 0.3 + c[1] * 0.59 + c[2] * 0.11 > 110;
        }
        return true;
    };
    const go = () => { if (light()) DarkReader.enable({ brightness: 100, contrast: 95, darkSchemeBackgroundColor: '#0b0d12', darkSchemeTextColor: '#eceae4' }); };
    // Held dark until it is known, so that nothing flashes.
    const hold = document.createElement('style');
    hold.textContent = 'html{background:#0b0d12!important}body{visibility:hidden!important}';
    document.documentElement?.append(hold);
    const start = () => { hold.remove(); go(); };
    if (document.readyState === 'loading') addEventListener('DOMContentLoaded', start, { once: true }); else start();
    setTimeout(() => hold.remove(), 1500);
})();
