// YouTube changes how ads reach the player more often than lists can follow. What slips through
// is ended here: muted, sent to its last moment, and skipped.
(() => {
    if (!/(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname)) return;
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
            if (!quieted) { quieted = { v: video, muted: video.muted }; webkit.messageHandlers.tsugi.postMessage({ t: 'count', tally: { video: 1 } }); }
            video.muted = true;
            if (Number.isFinite(video.duration) && video.currentTime < video.duration - 0.3) video.currentTime = video.duration - 0.1;
        }
        for (const b of player.querySelectorAll(SKIP)) b.click();
    };
    new MutationObserver(look).observe(document, { subtree: true, attributes: true, attributeFilter: ['class'] });
    setInterval(look, 400);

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
    const put = e => { if (!e.hasAttribute(MARK)) { e.setAttribute(MARK, ''); webkit.messageHandlers.tsugi.postMessage({ t: 'count', tally: { hidden: 1 } }); } };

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
    const soon = () => { due ||= setTimeout(() => { due = 0; prompts(); }, 250); };
    if (window === window.top) {
        new MutationObserver(soon).observe(document, { subtree: true, childList: true, characterData: true });
        document.addEventListener('DOMContentLoaded', prompts);
        addEventListener('load', prompts);
        setInterval(prompts, 3000);
    }
})();
