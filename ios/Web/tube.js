// YouTube's page, handled the way its app is: the buttons where the app has them, a pull down that
// makes the film small, a page that slides up when a film is opened and changes at once when
// another one is chosen. All of it only leans on YouTube's own player: Tsugi's buttons press the
// ones YouTube has, and where one isn't there Tsugi's doesn't show. If the player itself isn't
// found, YouTube's stays as it is.
(() => {
    'use strict';
    if (window !== window.top || location.hostname !== 'www.youtube.com' || globalThis.tsugiTube) return;
    globalThis.tsugiTube = true;
    const NS = 'http://www.w3.org/2000/svg';
    const el = (name, cls, ...inside) => { const e = document.createElement(name); if (cls) e.className = cls; e.append(...inside); return e; };
    const icon = (...paths) => {
        const s = document.createElementNS(NS, 'svg');
        s.setAttribute('viewBox', '0 0 24 24');
        for (const d of paths) { const p = document.createElementNS(NS, 'path'); p.setAttribute('d', d); s.append(p); }
        return s;
    };
    const PATHS = {
        play: 'M8 5.2v13.6L19 12z', pause: 'M7 5h3.6v14H7zM13.4 5H17v14h-3.6z', again: 'M12 5V1.5L7 6l5 4.5V7a5.5 5.5 0 1 1-5.5 5.5h-2A7.5 7.5 0 1 0 12 5z',
        prev: 'M6 6h2v12H6zM9.5 12 18 6v12z', next: 'M16 6h2v12h-2zM6 6l8.5 6L6 18z', down: 'M5.3 8.3 12 15l6.7-6.7 1.4 1.4L12 17.8 3.9 9.7z',
        gear: 'M13.9 2l.5 2.6c.6.2 1.1.5 1.6.9l2.5-.9 1.9 3.3-2 1.7a7 7 0 0 1 0 1.8l2 1.7-1.9 3.3-2.5-.9c-.5.4-1 .7-1.6.9l-.5 2.6h-3.8l-.5-2.6c-.6-.2-1.1-.5-1.6-.9l-2.5.9-1.9-3.3 2-1.7a7 7 0 0 1 0-1.8l-2-1.7 1.9-3.3 2.5.9c.5-.4 1-.7 1.6-.9L10.1 2zM12 7.8a2.7 2.7 0 1 0 0 5.4 2.7 2.7 0 0 0 0-5.4z',
        words: 'M4 5h16a1.5 1.5 0 0 1 1.5 1.5v11A1.5 1.5 0 0 1 20 19H4a1.5 1.5 0 0 1-1.5-1.5v-11A1.5 1.5 0 0 1 4 5zm2 4.2v5.6h4.6v-2H9.4v.4H7.6v-2.4h1.8v.4h1.2v-2zm7.4 0v5.6H18v-2h-1.2v.4H15v-2.4h1.8v.4H18v-2z',
        pip: 'M4 4h16a1.5 1.5 0 0 1 1.5 1.5V11h-2V6h-15v12H11v2H4a1.5 1.5 0 0 1-1.5-1.5v-13A1.5 1.5 0 0 1 4 4zm9.5 9h7a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1v-5a1 1 0 0 1 1-1z',
        air: 'M12 14.5 18 21H6zM4 4h16a1.5 1.5 0 0 1 1.5 1.5v10A1.5 1.5 0 0 1 20 17h-1.6l-1.8-2h2.9V6h-15v9h2.9l-1.8 2H4a1.5 1.5 0 0 1-1.5-1.5v-10A1.5 1.5 0 0 1 4 4z',
        full: 'M4 4h6v2H6v4H4zM14 4h6v6h-2V6h-4zM4 14h2v4h4v2H4zM18 14h2v6h-6v-2h4z', less: 'M8 4h2v6H4V8h4zM14 4h2v4h4v2h-6zM4 14h6v6H8v-4H4zM14 14h6v2h-4v4h-2z', close: 'M6.4 5 12 10.6 17.6 5 19 6.4 13.4 12l5.6 5.6-1.4 1.4-5.6-5.6L6.4 19 5 17.6l5.6-5.6L5 6.4z',
    };
    const on = path => /^\/watch/.test(path ?? location.pathname);
    const clock = s => {
        s = Math.max(0, Math.floor(s || 0));
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, two = n => String(n).padStart(2, '0');
        return h ? `${h}:${two(m)}:${two(s % 60)}` : `${m}:${two(s % 60)}`;
    };
    const first = (root, ...names) => { for (const n of names) for (const e of root.querySelectorAll(n)) if (getComputedStyle(e).display !== 'none') return e; return null; };

    // ---- What of YouTube's own is put aside while Tsugi's buttons are there ----

    const HERE = 'data-tsugi-tube';
    const sheet = new CSSStyleSheet();
    sheet.replaceSync(`
        [${HERE}] .ytp-chrome-bottom,[${HERE}] .ytp-chrome-top,[${HERE}] .ytp-gradient-bottom,[${HERE}] .ytp-gradient-top,[${HERE}] .ytp-bezel,[${HERE}] .ytp-bezel-text-wrapper,[${HERE}] .ytp-doubletap-ui-legacy,[${HERE}] .ytp-cued-thumbnail-overlay .ytp-large-play-button{opacity:0!important;pointer-events:none!important}
        [${HERE}] .ytp-settings-menu{opacity:0!important;pointer-events:none!important}
        [data-tsugi-scrub] .ytp-tooltip,[${HERE}] .ytp-tooltip,[data-tsugi-scrub] .ytp-caption-window-container{opacity:0!important}
        [data-tsugi-full] .ytp-caption-window-container{zoom:var(--tsugi-k);width:calc(100%*var(--tsugi-k))!important;height:calc(100%*var(--tsugi-k))!important;transform:scale(calc(1/var(--tsugi-k)));transform-origin:0 0;will-change:transform}
        [${HERE}="bare"] .caption-window.ytp-caption-window-bottom{margin-bottom:12px!important}
        [data-tsugi-split]{overflow:hidden!important}
        [data-tsugi-split]>body{overflow:hidden!important;height:100vh!important;min-height:0!important;position:relative!important}
        [data-tsugi-left]{display:flex!important;flex-direction:column!important;height:var(--tsugi-high)!important;min-height:0!important;overflow:hidden!important}
        [data-tsugi-left]>*{flex:none}
        yt-page-navigation-progress,ytd-app>#progress,yt-progress-bar{display:none!important}
        ytd-pull-to-refresh,yt-pull-to-refresh,#pull-to-refresh,[id*="pull-to-refresh" i],[class*="pull-to-refresh" i],[class*="pulltorefresh" i],[data-tsugi-round]{display:none!important}
        :root:not([data-tsugi-glow]) :is(#cinematics,#cinematics-container,#cinematics-full-bleed-container){display:none!important}
        [data-tsugi-menu] :is(.ytp-settings-menu,.ytp-popup.ytp-settings-menu){opacity:0!important;pointer-events:none!important}
        [data-tsugi-cols] ytd-rich-grid-renderer{--ytd-rich-grid-items-per-row:var(--tsugi-cols)!important;--ytd-rich-grid-item-margin:12px!important;--ytd-rich-grid-item-max-width:none!important}
        [data-tsugi-home] ytd-rich-grid-renderer>#contents>*{order:3}
        ${[1, 2, 3, 4].map(n => `[data-tsugi-home][data-tsugi-cols="${n}"] ytd-rich-grid-renderer>#contents>ytd-rich-item-renderer:nth-child(-n+${n} of ytd-rich-item-renderer:not([hidden]):not(:has(ytd-ad-slot-renderer)))`).join()}{order:1}
        [data-tsugi-home] ytd-rich-grid-renderer>#contents>ytd-rich-section-renderer:nth-child(1 of ytd-rich-section-renderer:has(ytd-rich-shelf-renderer[is-shorts],ytm-shorts-lockup-view-model)){order:2}
        [data-tsugi-home] :is(ytd-rich-shelf-renderer[is-shorts],ytd-rich-shelf-renderer:has(ytm-shorts-lockup-view-model)) #contents{display:flex!important;flex-wrap:nowrap!important;overflow-x:auto!important;overflow-y:hidden!important;scrollbar-width:none!important;overscroll-behavior-x:contain!important}
        [data-tsugi-home] :is(ytd-rich-shelf-renderer[is-shorts],ytd-rich-shelf-renderer:has(ytm-shorts-lockup-view-model)) #contents>ytd-rich-item-renderer{display:block!important;flex:0 0 calc((100% - 60px)/(var(--tsugi-shorts,6) + .3))!important;width:auto!important;max-width:none!important;margin:0 12px 0 0!important}
        [data-tsugi-home] :is(ytd-rich-shelf-renderer[is-shorts],ytd-rich-shelf-renderer:has(ytm-shorts-lockup-view-model)) :is(.expand-collapse-button,#show-more-button,#show-less-button,.button-container){display:none!important}
        [data-tsugi-film] #masthead-container,[data-tsugi-film] ytd-masthead{display:none!important}
        [data-tsugi-paned] ytd-masthead :is(#logo,ytd-topbar-logo-renderer,#country-code){display:none!important}
        [data-tsugi-foot] ytd-mini-guide-renderer,[data-tsugi-foot] #guide[persistent]{display:none!important}
        [data-tsugi-foot] ytd-page-manager{margin-left:0!important;padding-bottom:64px!important}
        [data-tsugi-foot] ytd-app{--ytd-mini-guide-width:0px!important;--ytd-persistent-guide-width:0px!important}
        [data-tsugi-foot]:not([data-tsugi-foot="you"]) ytd-masthead #guide-button{display:none!important}
        [data-tsugi-foot] ytd-rich-grid-renderer{--ytd-rich-grid-gutter-margin:16px!important}
        [data-tsugi-foot] :is(ytd-rich-shelf-renderer[is-shorts],ytd-rich-shelf-renderer:has(ytm-shorts-lockup-view-model)) #contents{--ytd-rich-grid-items-per-row:var(--tsugi-shorts,6)!important;--ytd-rich-grid-slim-items-per-row:var(--tsugi-shorts,6)!important}
        [data-tsugi-foot] ytd-rich-shelf-renderer .shortsLockupViewModelHost{position:relative!important}
        [data-tsugi-foot] ytd-rich-shelf-renderer .shortsLockupViewModelHostOutsideMetadata{position:absolute!important;left:0!important;right:0!important;bottom:0!important;margin:0!important;padding:34px 10px 10px!important;box-sizing:border-box!important;border-radius:0 0 12px 12px!important;background:linear-gradient(#0000,#000b)!important;pointer-events:none!important}
        [data-tsugi-foot] ytd-rich-shelf-renderer .shortsLockupViewModelHostOutsideMetadata :is(h3,a,span,div){color:#fff!important}
        [data-tsugi-glass] :is(#masthead-container,ytd-masthead,ytd-masthead #background,ytd-masthead>#container){background:none!important;box-shadow:none!important;border-color:#0000!important}
        [data-tsugi-glass] :is(#frosted-glass,ytd-app #frosted-glass){display:none!important}
        [data-tsugi-glass] #masthead-container::before{content:"";position:absolute;inset:0;z-index:-1;pointer-events:none;background:#fffffff0}
        [data-tsugi-glass][dark] #masthead-container::before{background:#0f0f0ff0}
        @supports ((backdrop-filter:blur(1px)) or (-webkit-backdrop-filter:blur(1px))){
        [data-tsugi-glass] #masthead-container::before{background:#ffffff94;-webkit-backdrop-filter:blur(26px) saturate(1.8);backdrop-filter:blur(26px) saturate(1.8)}
        [data-tsugi-glass][dark] #masthead-container::before{background:#0f0f0f8c}}
        [data-tsugi-glass][data-tsugi-split]>body{margin-top:calc(-1*var(--tsugi-lift))!important;padding-top:var(--tsugi-lift)!important;height:calc(100vh + var(--tsugi-lift))!important;box-sizing:border-box!important}
        [data-tsugi-film],[data-tsugi-film] ytd-app,[data-tsugi-film] ytd-watch-flexy,[data-tsugi-film] ytd-shorts{--ytd-toolbar-height:0px!important;--ytd-masthead-height:0px!important;--ytd-watch-flexy-masthead-height:0px!important}
        [data-tsugi-film] ytd-page-manager{margin-top:0!important}
        [data-tsugi-beside] ytd-shorts .navigation-container,[data-tsugi-beside] ytd-shorts #navigation-button-up,[data-tsugi-beside] ytd-shorts #navigation-button-down{display:none!important}
        [data-tsugi-beside] ytd-shorts reel-action-bar-view-model,[data-tsugi-beside] ytd-shorts #actions[data-tsugi-acts],[data-tsugi-beside] ytd-shorts yt-reel-metapanel-view-model{zoom:var(--tsugi-zoom)!important}
        [data-tsugi-beside] ytd-shorts yt-reel-metapanel-view-model{max-width:100%!important;box-sizing:border-box!important}
        [data-tsugi-pin]{scroll-snap-type:none!important;scroll-behavior:auto!important;overflow-y:hidden!important}
        [data-tsugi-fill]{min-height:var(--tsugi-fill)!important}
        [data-tsugi-film="short"],[data-tsugi-film="short"]>body{overflow:hidden!important}
        [data-tsugi-row] ytd-masthead #center{display:none!important}
        [data-tsugi-row="find"] ytd-masthead #center{display:flex!important;flex:1 1 auto!important;max-width:none!important;margin:0 8px!important}
        [data-tsugi-row="find"] ytd-masthead #center>*{max-width:none!important}[data-tsugi-row="find"] ytd-masthead #center>yt-searchbox,[data-tsugi-row="find"] ytd-masthead #center>ytd-searchbox{flex:1!important;margin:0!important}
        [data-tsugi-row="find"] ytd-masthead #center #voice-search-button,[data-tsugi-row="find"] ytd-masthead #center [class*="learButton"],[data-tsugi-row="find"] ytd-masthead #center [class*="lear-button"]{display:none!important}
        [data-tsugi-row="find"] ytd-masthead #start #logo,[data-tsugi-row="find"] ytd-masthead #buttons>:not(.tsugi-find){display:none!important}
        [data-tsugi-row="find"] ytd-masthead #start,[data-tsugi-row="find"] ytd-masthead #end{min-width:0!important;flex:none!important}
        [data-tsugi-row] ytd-masthead #end{margin-left:auto!important}
        [data-tsugi-row] [data-tsugi-make]{display:none!important}[data-tsugi-row="make"] [data-tsugi-make]{display:flex!important}
        [data-tsugi-narrow] ytd-masthead #logo{width:34px!important;overflow:hidden!important;padding-right:0!important}
        [data-tsugi-narrow] ytd-masthead #country-code{display:none!important}
        [data-tsugi-chips]{position:fixed!important;margin:0!important;padding:0!important;height:56px!important;min-width:0!important;max-width:none!important;background:none!important;border:0!important;z-index:2021!important;display:flex!important;align-items:center!important;box-sizing:border-box!important}
        [data-tsugi-chips] *{min-width:0}
        [data-tsugi-chips] #chips-content,[data-tsugi-chips] #scroll-container{width:100%!important;max-width:none!important;margin:0!important;padding:0!important;background:none!important}
        [data-tsugi-chips] #scroll-container{overflow:hidden!important;scrollbar-width:none!important;overscroll-behavior-x:contain!important;-webkit-mask-image:linear-gradient(90deg,#000 calc(100% - 30px),#0000)!important;mask-image:linear-gradient(90deg,#000 calc(100% - 30px),#0000)!important}
        [data-tsugi-chips] #chips{gap:0!important;transform:none!important;white-space:nowrap!important;padding:0 26px 0 0!important;margin:0!important;width:max-content!important}
        [data-tsugi-chips] yt-chip-cloud-chip-renderer{margin:0;padding:0!important}
        [data-tsugi-chips] yt-chip-cloud-chip-renderer button,[data-tsugi-chips] yt-chip-cloud-chip-renderer [class*="hipShapeChip"]{padding-left:10px!important;padding-right:10px!important}
        [data-tsugi-chips] #left-arrow,[data-tsugi-chips] #right-arrow{display:none!important}
        [data-tsugi-row="find"] [data-tsugi-chips]{visibility:hidden!important;pointer-events:none!important}
        [data-tsugi-chiprow]{height:0!important;min-height:0!important;margin:0!important;padding:0!important;border:0!important}
        [data-tsugi-onerow] #frosted-glass{height:56px!important}[data-tsugi-onerow] ytd-rich-grid-renderer>#contents{padding-top:14px!important}
        [data-tsugi-side]{padding:0!important;margin:0!important}[data-tsugi-side] [data-tsugi-left]{padding:0!important;margin:0!important}
        [data-tsugi-side] :is(#player,#player-container-outer,#player-container-inner,#player-container,ytd-player,ytd-player>#container){overflow:visible!important}
        [data-tsugi-side] #movie_player:is([data-tsugi-tube]):not([data-tsugi-full]){overflow:visible!important;clip-path:inset(0 0 -7px)}
        [data-tsugi-side] ytd-player,[data-tsugi-side] #movie_player,[data-tsugi-side] #movie_player video{border-radius:0!important}
        [data-tsugi-clear]{contain:none!important;container-type:normal!important;content-visibility:visible!important;transform:none!important;translate:none!important;scale:none!important;rotate:none!important;filter:none!important;backdrop-filter:none!important;perspective:none!important;will-change:auto!important;clip-path:none!important;clip:auto!important;mask:none!important;isolation:auto!important;opacity:1!important;z-index:auto!important;mix-blend-mode:normal!important}
        [data-tsugi-below]{flex:1 1 0!important;min-height:0!important;overflow:hidden!important;overscroll-behavior:contain!important;padding:12px 12px 0!important;margin:0!important;box-sizing:border-box!important}
        [data-tsugi-below][data-tsugi-loose]{overflow-y:auto!important;padding-bottom:28px!important}
        [data-tsugi-else],[data-tsugi-split] [data-tsugi-below]>ytd-merch-shelf-renderer{display:none!important}
        [data-tsugi-form="wide"]{--ytd-watch-flexy-sidebar-width:var(--tsugi-side)!important}
        [data-tsugi-form="wide"] [data-tsugi-side]{flex:none!important;width:calc(100vw - var(--tsugi-side))!important;min-width:0!important;max-width:none!important}
        [data-tsugi-right]{flex:none!important;width:var(--tsugi-side)!important;min-width:0!important;max-width:none!important;height:var(--tsugi-high)!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding:18px 24px 28px!important;margin:0!important;box-sizing:border-box!important}
        [data-tsugi-glass][data-tsugi-split][data-tsugi-low] ytd-app{top:var(--tsugi-lift)!important}
        [data-tsugi-glass] [data-tsugi-right]{margin-top:calc(-1*var(--tsugi-lift))!important;height:calc(var(--tsugi-high) + var(--tsugi-lift))!important;padding-top:calc(18px + var(--tsugi-lift))!important}
        [data-tsugi-right]:not([data-tsugi-tags]) :is(yt-related-chip-cloud-renderer,yt-chip-cloud-renderer){display:none!important}
        [data-tsugi-split] ytd-watch-metadata{margin:0!important;padding:0!important}
        [data-tsugi-split] ytd-watch-metadata :is(#title,#top-row,#bottom-row,#above-the-fold){margin:0!important;padding:0!important}
        [data-tsugi-split] ytd-watch-metadata #title h1,[data-tsugi-split] ytd-watch-metadata>h1{margin:0!important;font-size:17px!important;line-height:24px!important;font-weight:600!important;max-height:none!important;cursor:pointer!important}
        [data-tsugi-split] ytd-watch-metadata #title h1 yt-formatted-string,[data-tsugi-split] ytd-watch-metadata>h1{display:-webkit-box!important;-webkit-line-clamp:1!important;-webkit-box-orient:vertical!important;overflow:hidden!important;font-size:17px!important;line-height:24px!important}
        [data-tsugi-form="tall"] ytd-watch-metadata #title h1 yt-formatted-string,[data-tsugi-form="slim"] ytd-watch-metadata #title h1 yt-formatted-string{-webkit-line-clamp:2!important}
        [data-tsugi-split] .tsugi-meta{margin:3px 0 11px!important}
        [data-tsugi-split] ytd-watch-metadata #top-row{display:block!important}
        [data-tsugi-split] ytd-watch-metadata #owner{display:flex!important;align-items:center!important;min-width:0!important;width:100%!important;margin:0!important}
        [data-tsugi-split] #owner ytd-video-owner-renderer{flex:1 1 auto!important;min-width:0!important;margin:0!important;padding:0!important}
        [data-tsugi-split] #owner #avatar,[data-tsugi-split] #owner #avatar img{width:32px!important;height:32px!important}[data-tsugi-split] #owner #avatar{margin-right:12px!important}
        [data-tsugi-split] #owner #upload-info{display:flex!important;flex-direction:row!important;align-items:baseline!important;gap:8px!important;justify-content:flex-start!important;min-width:0!important;margin:0!important;text-align:left!important}
        [data-tsugi-split] #owner ytd-channel-name{min-width:0!important;font-size:15px!important}[data-tsugi-split] #owner #owner-sub-count{flex:none!important;font-size:13px!important}
        [data-tsugi-split] #owner #owner-sub-count[data-tsugi-many]{font-size:0!important}[data-tsugi-many]::after{content:attr(data-tsugi-many);font-size:13px;line-height:18px}
        [data-tsugi-split] #owner #subscribe-button{margin:0 0 0 8px!important;flex:none!important}
        [data-tsugi-acts-row]{display:block!important;width:100%!important;max-width:none!important;min-width:0!important;margin:12px 0!important;overflow:hidden!important}
        [data-tsugi-acts-row] :is(#actions-inner,#menu){width:max-content!important;max-width:none!important;margin:0!important;display:block!important}
        [data-tsugi-acts-list]{display:flex!important;width:max-content!important;justify-content:flex-start!important}
        [data-tsugi-acts-row] button{height:32px!important;line-height:32px!important;font-size:13px!important}
        [data-tsugi-word]{width:auto!important;padding:0 13px 0 10px!important;border-radius:16px!important}
        [data-tsugi-word]::after{content:attr(data-tsugi-word);margin-left:6px;font-weight:500;white-space:nowrap}
        [data-tsugi-about]:not([data-tsugi-talk="open"]){position:absolute!important;visibility:hidden!important;pointer-events:none!important;height:0!important;overflow:hidden!important;margin:0!important;padding:0!important}
        [data-tsugi-split] ytd-watch-metadata :is(ytd-metadata-row-container-renderer,#teaser-carousel,ytd-comments-entry-point-header-renderer){display:none!important}
        [data-tsugi-talk]{position:fixed!important;box-sizing:border-box!important;margin:0!important;overflow-y:auto!important;overflow-x:hidden!important;overscroll-behavior:contain!important;padding:0 16px 28px!important;background:var(--tsugi-bg)!important;z-index:2005!important}
        [data-tsugi-talk="open"]{display:block!important;visibility:visible!important;opacity:1!important;max-height:none!important;max-width:none!important;min-width:0!important;min-height:0!important;transform:none!important;content-visibility:visible!important;contain:none!important;border-radius:0!important}
        [data-tsugi-talk="open"] :is(ytd-item-section-renderer,#sections,#contents,ytd-comment-thread-renderer,ytd-comments-header-renderer,ytd-text-inline-expander){content-visibility:visible!important}
        [data-tsugi-force] :is(ytd-item-section-renderer,#sections,#contents,ytd-comment-thread-renderer,ytd-comment-view-model,#comment,#main,#body,#content-text,#expander,#content,#snippet,#expanded){display:block!important;visibility:visible!important;opacity:1!important;content-visibility:visible!important;contain:none!important;height:auto!important;max-height:none!important;transform:none!important}
        [data-tsugi-sorted] ytd-comments-header-renderer :is(#title,#sort-menu){display:none!important}
        [data-tsugi-talk="open"] :is(#collapse,#expand,#snippet-expand){display:none!important}
        [data-tsugi-talk="shut"]{visibility:hidden!important;opacity:0!important;pointer-events:none!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) yt-lockup-view-model{display:block!important;width:100%!important;margin:0 0 26px!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) yt-lockup-view-model>div{display:flex!important;flex-direction:column!important;height:auto!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) yt-lockup-view-model :is([class*="ContentImage"],[class*="content-image"]){width:100%!important;max-width:none!important;padding:0!important;margin:0!important;flex:none!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) yt-lockup-view-model :is(yt-thumbnail-view-model,yt-collection-thumbnail-view-model,[class*="ThumbnailViewModelImage"]){width:100%!important;max-width:none!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) yt-lockup-view-model :is([class*="LockupViewModelMetadata"],[class*="lockup-view-model__metadata"]){width:100%!important;padding:10px 0 0!important;margin:0!important;flex:none!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) yt-lockup-view-model h3,[data-tsugi-split] :is(#related,[data-tsugi-right]) yt-lockup-view-model h3 *{font-size:15px!important;line-height:20px!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) ytd-compact-video-renderer{margin:0 0 26px!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) ytd-compact-video-renderer #dismissible{display:block!important}
        [data-tsugi-split] :is(#related,[data-tsugi-right]) ytd-compact-video-renderer ytd-thumbnail{width:100%!important;height:auto!important;aspect-ratio:16/9!important;margin:0 0 10px!important}
        [data-tsugi-form="tall"] [data-tsugi-below] #related :is(#items,#contents){display:grid!important;grid-template-columns:repeat(2,minmax(0,1fr))!important;gap:0 14px!important}
        [data-tsugi-form="tall"] [data-tsugi-below] #related :is(#items,#contents)>:not(yt-lockup-view-model):not(ytd-compact-video-renderer){grid-column:1/-1!important}
        [data-tsugi-below] #related{margin-top:22px!important;padding:0!important;width:100%!important;max-width:none!important}
        [data-tsugi-gone],[data-tsugi-name],ytd-miniplayer[data-tsugi-mini] #info-bar{display:none!important}
        [data-tsugi-mini]{border-radius:14px!important;overflow:hidden!important}
        [data-tsugi-level]{transform:none!important;translate:none!important;scale:none!important;rotate:none!important;filter:none!important;backdrop-filter:none!important;perspective:none!important;will-change:auto!important;contain:none!important;container-type:normal!important;content-visibility:visible!important}
        [data-tsugi-fixed]{position:fixed!important}
        [data-tsugi-fixed][popover]{inset:auto 16px 16px auto!important;margin:0!important;border:0!important;padding:0!important;background:none!important;color:inherit!important;max-width:none!important;max-height:none!important}
        ytd-miniplayer .ytp-miniplayer-ui,ytd-miniplayer .ytp-chrome-bottom,ytd-miniplayer .ytp-gradient-bottom,ytd-miniplayer .ytp-bezel{opacity:0!important;pointer-events:none!important}
        [data-tsugi-going] ytd-miniplayer,[data-tsugi-going] ytd-miniplayer *{visibility:hidden!important}
        [data-tsugi-shorts] ytd-miniplayer{visibility:hidden!important;pointer-events:none!important}[data-tsugi-shorts] ytd-miniplayer *{visibility:hidden!important}
        [data-tsugi-docked]{position:fixed!important;z-index:2100!important;margin:0!important;border-radius:28px!important;overflow:hidden!important;box-shadow:0 12px 40px #000a!important}`);
    const dress = () => { if (!document.adoptedStyleSheets.includes(sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet]; };

    // ---- The buttons ----

    let player = null, video = null, ui = null, shown = false, hiding = 0, scrub = null, dock = null;
    const LOOK = `
        :host{all:initial;position:absolute;inset:0;z-index:70;pointer-events:none;font:500 14px -apple-system,system-ui,sans-serif;color:#fff;-webkit-user-select:none;-webkit-tap-highlight-color:transparent}
        *{box-sizing:border-box}
        .dim{position:absolute;inset:0;background:#0007;opacity:0;transition:opacity .18s}
        .all{position:absolute;inset:0;opacity:0;transition:opacity .18s}
        .on .dim,.on .all{opacity:1}
        button{all:unset;position:relative;display:grid;place-items:center;width:44px;height:44px;border-radius:50%;pointer-events:none;cursor:pointer}
        .on button{pointer-events:auto}
        button:active,button.down{background:#fff3}
        button[hidden]{display:none}
        svg{width:26px;height:26px;fill:#fff;pointer-events:none}
        .mid{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;gap:min(9%,64px)}
        .mid button{background:#0006;width:52px;height:52px}
        .mid .big{width:68px;height:68px}.mid .big svg{width:42px;height:42px}
        .lt{position:absolute;left:8px;top:8px}
        .rt{position:absolute;right:8px;top:8px;display:flex;gap:6px}
        .lb{position:absolute;left:12px;right:64px;bottom:16px;display:flex;gap:8px;align-items:center;font-variant-numeric:tabular-nums;pointer-events:none}
        .lb>div,.lb>button{flex:none;box-sizing:border-box;height:30px;line-height:30px;border-radius:15px;padding:0 11px;background:#0005}
        .lb>button{flex:0 1 auto;min-width:0;width:auto;display:flex;align-items:center;gap:4px;font-weight:600}.lb>button[hidden]{display:none}.lb>button span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.lb>button svg{width:15px;height:15px;flex:none}
        .lb i{font-style:normal;opacity:.7}
        .rb{position:absolute;right:10px;bottom:14px}.rb button{background:#0007;width:40px;height:40px}
        .auto{width:40px;height:22px;border-radius:11px;background:#fff6;position:relative;pointer-events:none}
        .auto::after{content:'';position:absolute;left:2px;top:2px;width:18px;height:18px;border-radius:50%;background:#fff;transition:transform .18s}
        .auto.yes{background:#fffc}.auto.yes::after{transform:translateX(18px);background:#111}
        .off svg{opacity:.55}
        .line{position:absolute;left:0;right:0;bottom:0;height:26px;pointer-events:none}
        .on .line{pointer-events:auto}
        .bars{position:absolute;left:0;right:0;bottom:0;height:5px;-webkit-mask:var(--cuts,none);mask:var(--cuts,none)}
        .line b{position:absolute;left:0;bottom:0;height:1.5px;background:#fff5;width:100%;transition:height .12s}
        .line b+b{background:#fff6;width:0}.line b+b+b{background:#f03;width:0}
        .hold .line b{height:4px}
        .knob{position:absolute;bottom:-5px;width:12px;height:12px;margin-left:-6px;border-radius:50%;background:#f03;opacity:0;transform:scale(.4);transition:opacity .15s,transform .15s}
        .on .knob{opacity:1;transform:none}.hold .knob{transform:scale(1.4)}
        .at{position:absolute;bottom:40px;transform:translateX(-50%);background:#000b;border-radius:10px;padding:6px 10px;font-weight:600;opacity:0;font-variant-numeric:tabular-nums}
        .hold .at{opacity:1}.hold .mid,.hold .lt,.hold .rt,.hold .lb,.hold .rb{visibility:hidden}.hold .dim{opacity:0}
        .scene{position:absolute;left:0;top:0;display:none;transform-origin:0 0;background-repeat:no-repeat;background-color:#000}
        .leap{position:absolute;top:0;bottom:0;width:38%;display:grid;place-items:center;font-size:15px;font-weight:600;opacity:0;background:#fff2}
        .leap.l{left:0;border-radius:0 50% 50% 0}.leap.r{right:0;border-radius:50% 0 0 50%}
        .leap.go{animation:go .6s ease-out}@keyframes go{0%{opacity:0}20%{opacity:1}100%{opacity:0}}
        .small .mid,.small .rt,.small .lb,.small .rb,.small .lt,.small .line .knob{display:none}
        .mini{display:none}.small .mini{display:flex;position:absolute;inset:0;align-items:center;justify-content:center;gap:18%;background:#0004}
        .small .mini button{pointer-events:auto;width:calc(56px*var(--k,1));height:calc(56px*var(--k,1));background:#0007}
        .small .mini svg{width:calc(30px*var(--k,1));height:calc(30px*var(--k,1))}
        .menu{position:absolute;right:10px;top:10px;width:min(400px,calc(100% - 20px));max-height:calc(100% - 20px);overflow:hidden;border-radius:16px;background:#1c1c1ef5;opacity:0;transform:translateY(-8px) scale(.97);transform-origin:100% 0;transition:opacity .16s ease-out,transform .22s cubic-bezier(.2,.9,.3,1);visibility:hidden;display:flex}
        .list .menu{opacity:1;transform:none;visibility:visible;pointer-events:auto}
        .list .all,.list .line{opacity:0;pointer-events:none}.list .dim{opacity:1}
        .leaf{flex:none;width:100%;max-height:100%;overflow-y:auto;overscroll-behavior:contain;padding:6px 0;transition:transform .24s cubic-bezier(.2,.9,.3,1),opacity .16s}
        .end .mid{align-items:flex-end;padding-bottom:var(--end,16px)}.end .mid .big{width:52px;height:52px}.end .mid .big svg{width:30px;height:30px}.end .dim{opacity:0}
        .leaf.next{transform:translateX(40px);opacity:0}.leaf.past{transform:translateX(-40px);opacity:0}.leaf.gone{position:absolute;inset:0;pointer-events:none}
        .row{display:flex;align-items:center;gap:16px;min-height:50px;padding:0 18px;font-size:16px;cursor:pointer;transition:background .12s}
        .row.down{background:#fff2;transition:none}.row svg{width:24px;height:24px;flex:none}.row span{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
        .row i{font-style:normal;opacity:.72;font-size:14px;max-width:52%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
        .row em{width:46px;height:28px;border-radius:14px;background:#fff4;position:relative;flex:none;transition:background .18s}.row em::after{content:'';position:absolute;left:3px;top:3px;width:22px;height:22px;border-radius:50%;background:#fff;transition:transform .18s}
        .row em.yes{background:#fff;}.row em.yes::after{transform:translateX(18px);background:#111}
        .row.head{font-weight:600;min-height:46px;border-bottom:1px solid #fff2}.row .end{width:18px;height:18px;opacity:.7}
        .lock{position:absolute;left:50%;bottom:34px;transform:translate(-50%,8px);display:flex;align-items:center;gap:10px;height:48px;padding:0 22px;border-radius:24px;background:#000b;font-size:15px;font-weight:600;opacity:0;transition:opacity .18s,transform .18s;pointer-events:none}
        .locked .all,.locked .line,.locked .dim{opacity:0;pointer-events:none}.unlock .lock{opacity:1;transform:translate(-50%,0)}
        @media (prefers-reduced-motion:reduce){*{transition:none!important;animation:none!important}}`;

    // YouTube's player takes its size anew when the window's changes.
    let refitting = false;
    const refit = () => { refitting = true; try { dispatchEvent(new Event('resize')); } finally { refitting = false; } };
    const press = (...names) => { const b = player && first(player, ...names); if (b) b.click(); return !!b; };
    // What each button does, and when a finger last did it: the click iOS may still make of it is late.
    const acts = new Map();
    let pushed = -1e9;
    const build = () => {
        const host = el('div');
        const root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
        look.replaceSync(LOOK);
        root.adoptedStyleSheets = [look];
        const button = (label, paths, f, cls) => {
            const b = el('button', cls, ...paths.map(p => icon(p)));
            b.setAttribute('aria-label', label);
            // Only a person's finger; the page can't press these.
            b.addEventListener('click', e => { if (!e.isTrusted && !e.bench) return; e.stopPropagation(); e.preventDefault(); if (performance.now() - pushed > 700) f(); });
            acts.set(b, f);
            return b;
        };
        const u = { host };
        u.play = button('再生', [PATHS.pause], () => { toggle(); stay(); }, 'big');
        u.prev = button('前の動画', [PATHS.prev], () => { if (!press('.ytp-prev-button')) history.back(); });
        u.next = button('次の動画', [PATHS.next], () => press('.ytp-next-button'));
        u.down = button('小さくする', [PATHS.down], () => { if (!ask('small')) shrink(); });
        u.auto = button('自動再生', [], () => { press('[data-tooltip-target-id="ytp-autonav-toggle-button"]', '.ytp-autonav-toggle', '.ytp-autonav-toggle-button'); setTimeout(state, 200); stay(); });
        u.knobs = el('span', 'auto'); u.auto.append(u.knobs);
        u.air = button('AirPlay', [PATHS.air], () => { press('.ytp-airplay-button', '.ytp-remote-button') || video?.webkitShowPlaybackTargetPicker?.(); });
        u.pip = button('小窓にする', [PATHS.pip], () => { globalThis.tsugiVideo?.small(); });
        u.pip.hidden = globalThis.tsugiPip === false || !globalThis.tsugiVideo;
        u.words = button('字幕', [PATHS.words], () => { press('.ytp-subtitles-button'); setTimeout(state, 200); stay(); });
        u.gear = button('設定', [PATHS.gear], () => menuOpen());
        u.menu = el('div', 'menu'); u.lock = el('div', 'lock', icon(PATHS.lock), document.createTextNode('ロックを外す'));
        u.full = button('全画面', [PATHS.full], () => { if (ask(filled || document.fullscreenElement ? 'page' : 'full')) return; press('.ytp-fullscreen-button') || (document.fullscreenElement ? document.exitFullscreen() : player?.requestFullscreen?.()); });
        u.time = el('span'); u.length = el('i');
        u.loaded = el('b'); u.done = el('b'); u.knob = el('span', 'knob'); u.at = el('span', 'at');
        u.bars = el('div', 'bars', el('b'), u.loaded, u.done);
        u.line = el('div', 'line', u.bars, u.knob);
        u.part = button('チャプター', [], () => { if (!filled && !document.fullscreenElement) talkTo('parts'); });
        u.partName = el('span'); u.part.append(u.partName, icon(PATHS.on)); u.part.hidden = true;
        u.left = el('div', 'leap l', '10秒戻る'); u.right = el('div', 'leap r', '10秒進む');
        u.again = button('元の大きさに戻す', [PATHS.full], () => grow());
        u.stop = button('閉じる', [PATHS.close], () => { video?.pause(); grow(); });
        u.playSmall = button('再生', [PATHS.pause], () => toggle());
        u.scene = el('div', 'scene');
        u.box = el('div', '', u.scene, el('div', 'dim'), u.left, u.right, el('div', 'all',
            el('div', 'lt', u.down), el('div', 'rt', u.auto, u.pip, u.air, u.words, u.gear), el('div', 'mid', u.prev, u.play, u.next),
            el('div', 'lb', el('div', '', u.time, u.length), u.part), el('div', 'rb', u.full)), u.line, u.at, el('div', 'mini', u.again, u.playSmall, u.stop), u.menu, u.lock);
        root.append(u.box);
        // Nor does the player hear of the buttons that lie on it.
        for (const n of TOUCHES) host.addEventListener(n, e => e.stopPropagation());
        return u;
    };

    // Tsugi itself moves the film: to the whole screen, to the corner, and back. The page only asks.
    let filled = false;
    const native = webkit.messageHandlers.tsugi;
    const ask = go => { if (!globalThis.tsugiStage || dock) return false; native.postMessage({ t: 'stage', go }).catch(() => {}); return true; };
    const toggle = () => {
        if (!video) return;
        if (video.ended) video.currentTime = 0;
        if (video.paused || video.ended) video.play().catch(e => { if (e?.name !== 'AbortError') press('.ytp-play-button'); state(); }); else video.pause();
        // The sign changes with the finger, not once the film has got going.
        state();
    };
    // Whether a film is live. YouTube's own sign for it is brought up to date only while its buttons
    // show, so after a change it may still speak of the film before. What the picture that was tapped
    // said about it counts more.
    const kinds = new Map(), vid = () => new URLSearchParams(location.search).get('v') ?? '';
    const live = () => {
        const k = on() ? kinds.get(vid()) : undefined;
        return k ?? (!!video && video.duration > 1e8 || !!player?.querySelector('.ytp-time-display.ytp-live'));
    };
    globalThis.tsugiLive = v => v && v === video && on() ? live() : null;
    // With another film everything that was known about the one before is dropped, the bar included.
    let film = '', stale = 0, begun = 0, loads = -1e9, leapt = -1e9;
    const fresh = () => {
        const id = on() ? vid() : '';
        if (id === film) return;
        film = id;
        if (menu) menuShut();
        if (locked) lockUp(false);
        [scrub, tap, stale, begun] = [null, null, id && (video ?? document.querySelector('#movie_player video'))?.currentSrc && performance.now() - loads > 1500 ? performance.now() : 0, 0];
        ui?.box.classList.remove('hold');
        tick();
    };
    // A live film starts at what is happening now, unless the address names a moment.
    const front = () => {
        if (!film || !video || video.paused || begun === -1 || stale || !live()) return;
        begun ||= performance.now();
        if (performance.now() - begun > 12000 || /[?&](t|start)=/.test(location.search)) { begun = -1; return; }
        if (video.readyState < 3) return;
        const s = video.seekable, end = s.length ? s.end(s.length - 1) : 0;
        if (!Number.isFinite(end) || end > 1e8 || end <= 0) return;
        if (end - video.currentTime < 25) { begun = -1; return; }
        // One leap may get lost while the film is only just beginning.
        if (performance.now() - leapt < 1200) return;
        leapt = performance.now();
        const b = player.querySelector('.ytp-live-badge');
        if (b && !b.disabled && b.offsetParent !== null) b.click(); else video.currentTime = end - 3;
    };
    const state = () => {
        if (!ui || !video) return;
        ending(); if (video.ended) setTimeout(ending, 500);
        const p = video.ended ? PATHS.again : video.paused ? PATHS.play : PATHS.pause;
        for (const b of [ui.play, ui.playSmall]) { b.firstChild.firstChild.setAttribute('d', p); b.setAttribute('aria-label', video.paused ? '再生' : '一時停止'); }
        ui.full.firstChild.firstChild.setAttribute('d', filled || document.fullscreenElement ? PATHS.less : PATHS.full);
        const sub = first(player, '.ytp-subtitles-button'), auto = first(player, '[data-tooltip-target-id="ytp-autonav-toggle-button"]', '.ytp-autonav-toggle', '.ytp-autonav-toggle-button');
        ui.words.hidden = !sub; ui.words.classList.toggle('off', sub?.getAttribute('aria-pressed') !== 'true');
        ui.auto.hidden = !auto;
        ui.knobs.classList.toggle('yes', !!(auto?.matches('[aria-checked="true"]') || auto?.querySelector('[aria-checked="true"]')));
        ui.next.hidden = !player.querySelector('.ytp-next-button');
        ui.gear.hidden = !player.querySelector('.ytp-settings-button');
        ui.air.hidden = !first(player, '.ytp-airplay-button', '.ytp-remote-button') && !video.webkitShowPlaybackTargetPicker;
    };
    // From where to where the bar goes: a live film's goes back as far as one may.
    const span = () => {
        if (!live()) return [0, video.duration < 1e8 ? video.duration : 0];
        const s = video.readyState > 1 ? video.seekable : [], n = s.length;
        return n && s.end(n - 1) < 1e8 ? [s.start(0), s.end(n - 1)] : [0, video.currentTime || 0];
    };
    // At the end YouTube lays the next films over the picture. The buttons stand below them.
    const ending = () => {
        if (!ui) return;
        const tiles = video?.ended ? [...player.querySelectorAll('.html5-endscreen [class*="videowall-still"],.ytp-endscreen-content a,.ytp-fullscreen-grid a')].filter(e => e.offsetHeight > 40 && getComputedStyle(e).visibility !== 'hidden') : [];
        const yes = tiles.length > 0;
        ui.box.classList.toggle('end', yes);
        if (!yes) return;
        const p = seat(), row = Math.min(...tiles.map(e => e.getBoundingClientRect().top));
        let low = Math.max(...tiles.map(e => e.getBoundingClientRect().bottom));
        // No room below: only the first row stays.
        if (p.bottom - low < 74) { for (const e of tiles) if (e.getBoundingClientRect().top > row + 30) e.setAttribute('data-tsugi-gone', ''); low = Math.max(...tiles.map(e => e.getBoundingClientRect()).filter(q => q.height && q.top <= row + 30).map(q => q.bottom)); }
        const free = p.bottom - low;
        ui.box.style.setProperty('--end', `${Math.round(free > 74 ? Math.min(free / 2 - 26, free - 60) : 8)}px`);
    };
    const tick = () => {
        if (!ui || !video) return;
        if (stale && performance.now() - stale > 2500) stale = 0;
        const [low, high] = span(), d = stale ? 0 : high - low;
        const t = stale ? 0 : scrub ? scrub.to : video.currentTime, part = d ? Math.max(0, Math.min(1, (t - low) / d)) : 0;
        ui.time.textContent = live() ? 'ライブ' : clock(t);
        ui.length.textContent = live() || stale ? '' : ` / ${clock(d)}`;
        ui.done.style.width = ui.knob.style.left = `${part * 100}%`;
        const b = video.buffered;
        let end = 0;
        for (let i = 0; i < b.length; i++) if (b.start(i) <= t + 1) end = Math.max(end, b.end(i));
        ui.loaded.style.width = `${d ? Math.max(0, Math.min(100, (end - low) / d * 100)) : 0}%`;
        const now = stale ? null : parts.list.findLast(x => x.at <= t + 0.2), name = now?.name ?? '';
        if (ui.partName.textContent !== name) { ui.partName.textContent = name; ui.part.hidden = !name; ui.part.setAttribute('aria-label', name ? `チャプター ${name}` : 'チャプター'); lit(); }
    };
    // ---- The film's chapters ----
    // YouTube's page knows them: when each begins, its name and its picture. The line has a gap between
    // two of them, as in the app.
    const parts = { id: '', list: [], tries: 0, due: 0 };
    const cuts = () => {
        if (!ui) return;
        const [low, high] = span(), d = high - low, all = parts.list.slice(1).map(x => (x.at - low) / d * 100).filter(n => n > 0 && n < 100);
        const v = d > 0 && all.length ? `linear-gradient(90deg,${['#000 0', ...all.map(n => `#000 calc(${n.toFixed(3)}% - 1.5px),#0000 calc(${n.toFixed(3)}% - 1.5px),#0000 calc(${n.toFixed(3)}% + 1.5px),#000 calc(${n.toFixed(3)}% + 1.5px)`), '#000 100%'].join()})` : 'none';
        if (ui.bars.style.getPropertyValue('--cuts') !== v) ui.bars.style.setProperty('--cuts', v);
    };
    const chapters = () => {
        const id = on() ? vid() : '';
        if (id !== parts.id) { Object.assign(parts, { id, list: [], tries: 0 }); clearTimeout(parts.due); parts.due = 0; cuts(); tick(); }
        if (!id || parts.list.length || parts.due || parts.tries > 5) { if (parts.list.length) cuts(); return; }
        parts.due = setTimeout(async () => {
            parts.tries++;
            const got = await native.postMessage({ t: 'chapters', id }).catch(() => null);
            parts.due = 0;
            if (parts.id !== id || !Array.isArray(got) || got.length < 2) return;
            parts.list = got; cuts(); tick(); if (split?.open === 'parts') lie();
        }, 500 + parts.tries * 1500);
    };
    // The one that is on stands out in the list.
    const lit = () => { const list = split?.parts; if (!list?.children.length) return; const t = video?.currentTime ?? 0, k = parts.list.findLastIndex(x => x.at <= t + 0.2); [...list.children].forEach((e, i) => e.classList.toggle('now', i === k)); };
    let faded = -1e9;
    const show = yes => {
        if (shown && !yes) faded = performance.now();
        shown = yes;
        ui?.box.classList.toggle('on', yes);
        player?.setAttribute(HERE, yes ? 'on' : 'bare');
        clearTimeout(hiding);
        if (yes) { state(); tick(); stay(); }
    };
    // Gone by themselves after a while, but not while the film stands still or a menu is open.
    function stay(ms = 3000) {
        clearTimeout(hiding);
        hiding = setTimeout(() => { if (menu || locked) return; if (video?.paused || scrub) stay(1500); else show(false); }, ms);
    }
    // ---- What the wheel opens ----

    // YouTube's own menu does the work, out of sight; its rows are shown in the app's order.
    PATHS.quality = 'M9 4.5a2.5 2.5 0 0 1 2.4 1.8H21v1.6h-9.6a2.5 2.5 0 0 1-4.8 0H3V6.3h3.6A2.5 2.5 0 0 1 9 4.5zm6 9.5a2.5 2.5 0 0 1 2.4 1.8H21v1.6h-3.6a2.5 2.5 0 0 1-4.8 0H3v-1.6h9.6A2.5 2.5 0 0 1 15 14z';
    PATHS.pace = 'M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zm0 1.7a7.3 7.3 0 1 0 0 14.6 7.3 7.3 0 0 0 0-14.6zM10 8.2v7.6l6-3.8z';
    PATHS.voice = 'M9 5a3.5 3.5 0 1 1 0 7 3.5 3.5 0 0 1 0-7zM2.5 19.5v-1.3C2.5 15.4 5.6 14 9 14s6.5 1.4 6.5 4.2v1.3zM16.4 5.2l1.2-1.2a6.4 6.4 0 0 1 0 9l-1.2-1.2a4.7 4.7 0 0 0 0-6.6zM19.4 2.4l1.1-1.2a10 10 0 0 1 0 14.6l-1.1-1.2a8.3 8.3 0 0 0 0-12.2z';
    PATHS.lock = 'M12 2.5A4.5 4.5 0 0 1 16.5 7v2H18a1.5 1.5 0 0 1 1.5 1.5v9A1.5 1.5 0 0 1 18 21H6a1.5 1.5 0 0 1-1.5-1.5v-9A1.5 1.5 0 0 1 6 9h1.5V7A4.5 4.5 0 0 1 12 2.5zm0 1.8A2.7 2.7 0 0 0 9.3 7v2h5.4V7A2.7 2.7 0 0 0 12 4.3zM12 13a1.4 1.4 0 0 0-.7 2.6V17h1.4v-1.4A1.4 1.4 0 0 0 12 13z';
    PATHS.on = 'm9.5 0 8.3 8.4L9.5 17 8 15.4l6.6-7L8 1.6z'; PATHS.check = 'M9.4 16.6 4.8 12l-1.4 1.4 6 6L20.6 8.2l-1.4-1.4z'; PATHS.back = 'M15.4 4.6 14 3.2 5.2 12l8.8 8.8 1.4-1.4L8 12z';
    const ORDER = [[/^(画質|Quality)/i, PATHS.quality, '画質'], [/^(再生速度|Playback speed|Speed)/i, PATHS.pace, '再生速度'], [/^(字幕|Subtitles|Captions)/i, PATHS.words, '字幕'], [/^(音声トラック|Audio track)/i, PATHS.voice, '音声トラック']];
    const GLOW = /^(シネマティック|Ambient mode|Cinematic)/i;
    let menu = null, locked = false;
    const held = yes => native.postMessage({ t: 'press', on: yes }).catch(() => {});
    const theirs = () => { const all = [...(player?.querySelectorAll('.ytp-settings-menu .ytp-panel') ?? [])].filter(p => p.offsetHeight > 0 || p.querySelector('.ytp-menuitem')); return all.length === 1 ? all[0] : all.find(p => !/animate/.test(p.className)) ?? all[all.length - 1] ?? null; };
    const read = p => [...(p?.querySelectorAll('.ytp-menuitem') ?? [])].filter(i => getComputedStyle(i).display !== 'none' && i.getAttribute('aria-disabled') !== 'true').map(i => {
        const text = q => (i.querySelector(q)?.textContent ?? '').replace(/\s+/g, ' ').trim();
        return { i, name: text('.ytp-menuitem-label'), value: text('.ytp-menuitem-content'), art: i.querySelector('.ytp-menuitem-icon svg'), box: i.getAttribute('role') === 'menuitemcheckbox' || !!i.querySelector('.ytp-menuitem-toggle-checkbox'), yes: i.getAttribute('aria-checked') === 'true', one: i.getAttribute('role') === 'menuitemradio' };
    }).filter(x => x.name);
    const until = (f, ms) => new Promise(done => { const end = performance.now() + ms, step = () => { const v = f(); if (v || performance.now() > end) done(v); else setTimeout(step, 24); }; step(); });
    const rowOf = (name, f, o = {}) => {
        const e = el('div', 'row' + (o.head ? ' head' : ''));
        if (o.icon) { const a = typeof o.icon === 'string' ? icon(o.icon) : o.icon.cloneNode(true); a.removeAttribute('class'); a.setAttribute('fill', '#fff'); e.append(a); } else if (o.blank) { const a = icon('M0 0'); e.append(a); }
        const s = el('span'); s.textContent = name; e.append(s);
        if (o.value) { const v = el('i'); v.textContent = o.value; e.append(v); }
        if (o.box) e.append(el('em', o.yes ? 'yes' : ''));
        if (o.more) { const a = icon(PATHS.on); a.setAttribute('viewBox', '0 -3.5 26 24'); a.classList.add('end'); e.append(a); }
        e.setAttribute('role', o.box ? 'switch' : 'button'); e.setAttribute('aria-label', name + (o.value ? ' ' + o.value : ''));
        if (menu) menu.rows.set(e, f);
        e.addEventListener('click', x => { if (!x.isTrusted && !x.bench || performance.now() - pushed < 700) return; f(e); });
        return e;
    };
    const leaf = (rows, way) => {
        const now = el('div', 'leaf', ...rows), old = menu.leaf;
        menu.leaf = now;
        if (old && way) {
            now.classList.add(way > 0 ? 'next' : 'past');
            old.classList.add('gone');
            ui.menu.append(now);
            void now.offsetWidth;
            now.classList.remove('next', 'past'); old.classList.add(way > 0 ? 'past' : 'next');
            setTimeout(() => old.remove(), 240);
        } else ui.menu.replaceChildren(now);
    };
    const mainLeaf = way => {
        const all = read(theirs());
        menu.rows.clear(); menu.deep = 0;
        const rows = [], left = new Set(all);
        for (const [is, art, name] of ORDER) {
            const x = all.find(x => is.test(x.name)); if (!x) continue;
            left.delete(x);
            rows.push(rowOf(name, () => deeper(x.i, name), { icon: art, value: x.value, more: true }));
        }
        rows.push(rowOf('画面のロック', () => { menuShut(); lockUp(true); }, { icon: PATHS.lock }));
        // The light around the film stays off unless it is asked for here.
        if (left.size) rows.push(rowOf('その他', () => rest(1), { icon: PATHS.gear, more: true }));
        menu.left = left;
        leaf(rows, way);
        return true;
    };
    const rest = way => {
        menu.rows.clear(); menu.deep = 1; menu.up = () => mainLeaf(-1);
        const names = [...menu.left].map(x => x.name);
        leaf([rowOf('その他', () => menu.up(), { icon: PATHS.back, head: true }), ...read(theirs()).filter(x => names.includes(x.name)).map(x => {
            const yes = GLOW.test(x.name) ? x.yes && glows() : x.yes;
            return rowOf(x.name, e => {
                if (!x.box) return deeper(x.i, x.name, true);
                const next = !e.querySelector('em').classList.contains('yes');
                e.querySelector('em').classList.toggle('yes', next);
                if (GLOW.test(x.name)) glow(next, x.i); else x.i.click();
            }, { icon: x.art ?? PATHS.gear, value: x.box ? '' : x.value, box: x.box, yes, more: !x.box });
        })], way);
    };
    // YouTube's own menu is only ever opened behind Tsugi's, to read from it and to press in it, and is never seen.
    // It may come and go by itself, and takes a moment for both: what counts is what it says of itself.
    const box = () => player?.querySelector('.ytp-settings-menu');
    const open = () => {
        const m = box(); if (!m) return false;
        const said = player.querySelector('.ytp-settings-button')?.getAttribute('aria-expanded');
        return said === 'true' || said !== 'false' && getComputedStyle(m).display !== 'none' && m.offsetHeight > 0;
    };
    let closing = 0, reading = false;
    const closeTheirs = () => {
        if (closing) return;
        const mine = player; let n = 0, calm = 0, next = 0;
        mine?.setAttribute('data-tsugi-menu', '');
        closing = setInterval(() => {
            const now = performance.now();
            if (menu || reading || mine !== player) { clearInterval(closing); closing = 0; return; }
            if (!open()) { if (++calm > 5) { clearInterval(closing); closing = 0; mine?.removeAttribute('data-tsugi-menu'); } return; }
            calm = 0;
            // One press, and time for it to go: a second one too soon would bring it back.
            if (now < next || n > 8) return;
            n++; next = now + 450; press('.ytp-settings-button');
        }, 70);
    };
    const openTheirs = async ms => {
        const end = performance.now() + ms;
        let next = 0;
        while (performance.now() < end) {
            if (read(theirs()).length && open()) return true;
            // (It may take more than a second to come. A press too many would put it away again.)
            if (!open() && performance.now() > next) { next = performance.now() + 1700; press('.ytp-settings-button'); }
            await new Promise(r => setTimeout(r, 30));
        }
        return read(theirs()).length > 0;
    };
    // Into one of YouTube's own lists: qualities, speeds, languages.
    const deeper = async (item, name, fromRest = false) => {
        const was = theirs(), m = menu; m.busy = true;
        item.click();
        const p = await until(() => { const p = theirs(); return p && p !== was && read(p).length ? p : null; }, 700);
        if (menu !== m) return;
        m.busy = false;
        if (!p) { menuShut(); return; }
        listing(m, p, name, fromRest);
    };
    const listing = (m, p, name, fromRest) => {
        m.rows.clear(); m.deep = 2;
        const back = async () => {
            const b = theirs()?.querySelector('.ytp-panel-back-button,.ytp-panel-header button,.ytp-panel-title'); b?.click();
            await until(() => { const q = theirs(); return q && q !== p && read(q).length; }, 600);
            if (menu === m) { if (fromRest) rest(-1); else mainLeaf(-1); }
        };
        m.up = back;
        leaf([rowOf(name, back, { icon: PATHS.back, head: true }), ...read(p).map(x => rowOf(x.name, async e => {
            for (const o of m.leaf.querySelectorAll('.row:not(.head) svg')) o.style.visibility = 'hidden';
            const c = e.querySelector('svg'); if (c) c.style.visibility = '';
            const now = theirs();
            x.i.click();
            if (!x.one) { const q = await until(() => { const q = theirs(); return q && q !== now && read(q).length ? q : null; }, 500); if (q && menu === m) return listing(m, q, x.name, fromRest); }
            setTimeout(() => { if (menu === m) menuShut(); }, 140);
        }, { icon: PATHS.check, value: x.value })).map((e, i) => { const x = read(p)[i]; if (x && !x.yes) e.querySelector('svg').style.visibility = 'hidden'; return e; })], 1);
    };
    const menuOpen = async () => {
        if (menu || !player) return;
        const m = menu = { rows: new Map(), leaf: null, left: new Set(), deep: 0 };
        player.setAttribute('data-tsugi-menu', '');
        clearTimeout(hiding);
        // What is Tsugi's own in it is there at once; YouTube's comes as soon as it can be read, and is never shown itself.
        const ready = read(theirs()).length > 0 && open() || await Promise.race([openTheirs(4000), new Promise(r => setTimeout(r, 260, null))]);
        if (menu !== m) return;
        mainLeaf(0);
        if (!ready) until(() => menu !== m || open() && read(theirs()).length > 0, 4000).then(() => { if (menu === m && m.deep === 0 && read(theirs()).length) mainLeaf(0); });
        held(true);
        ui.box.classList.add('list');
    };
    const menuShut = () => {
        if (!menu) return;
        menu = null;
        held(false);
        ui.box.classList.remove('list');
        closeTheirs();
        setTimeout(() => { if (!menu) ui?.menu.replaceChildren(); }, 260);
        state(); stay();
    };
    const lockUp = yes => {
        locked = yes; held(yes);
        ui.box.classList.toggle('locked', yes); ui.box.classList.toggle('unlock', yes);
        clearTimeout(hiding);
        if (yes) { show(false); lockShown(); } else show(true);
    };
    let lockAt = 0;
    const lockShown = () => { ui.box.classList.add('unlock'); clearTimeout(lockAt); lockAt = setTimeout(() => ui?.box.classList.remove('unlock'), 3000); };
    // The light that YouTube paints around the film from the film itself, all the time.
    const glows = () => { try { return localStorage.getItem('tsugi-glow') === 'on'; } catch { return false; } };
    const glow = (yes, item) => {
        try { localStorage.setItem('tsugi-glow', yes ? 'on' : 'off'); } catch { /* private */ }
        document.documentElement.toggleAttribute('data-tsugi-glow', yes);
        if (item && (item.getAttribute('aria-checked') === 'true') !== yes) item.click();
    };
    document.documentElement.toggleAttribute('data-tsugi-glow', glows());
    // Once a page: YouTube is told to stop painting it, and not only not to show it.
    let dimmed = false;
    const dimOut = async () => {
        if (dimmed || glows() || menu || shown || !on() || !video || video.readyState < 3 || video.paused || open() || !document.querySelector('#cinematics canvas,#cinematics-container canvas')) return;
        dimmed = true;
        player.setAttribute('data-tsugi-menu', '');
        reading = true;
        try {
            if (await openTheirs(1500) && !menu) { const x = read(theirs()).find(x => GLOW.test(x.name)); if (x?.yes) x.i.click(); }
        } finally { reading = false; }
        if (!menu) closeTheirs();
    };

    const settle = () => {
        const p = on() ? document.querySelector('#movie_player') : null, v = p?.querySelector('video');
        const box = p?.getBoundingClientRect();
        // Only a player that is known well enough to be replaced.
        fresh();
        const good = !!v && (dock || box.width > 240) && !!p.querySelector('.ytp-chrome-bottom') && !p.classList.contains('ad-showing');
        if (!good) {
            if (ui?.host.isConnected && !dock) { ui.host.remove(); player?.removeAttribute(HERE); }
            if (p?.classList.contains('ad-showing')) p.removeAttribute(HERE);
            return;
        }
        dress();
        ui ??= build();
        if (player !== p || !ui.host.isConnected) { player = p; p.append(ui.host); show(shown); }
        if (video !== v) {
            video = v;
            for (const e of ['play', 'pause', 'ended', 'loadedmetadata', 'seeked']) v.addEventListener(e, () => { state(); tick(); if (e === 'play' && shown) stay(); });
            for (const e of ['emptied', 'loadstart', 'loadedmetadata', 'durationchange']) v.addEventListener(e, () => { if (v === video) { if (e === 'emptied' || e === 'loadstart') loads = performance.now(); stale = 0; setTimeout(tick, 60); } });
            v.addEventListener('timeupdate', () => { if (v === video) front(); });
            for (const e of ['timeupdate', 'progress']) v.addEventListener(e, () => { if (shown || dock || e === 'timeupdate') tick(); });
        }
        if (!player.hasAttribute(HERE)) player.setAttribute(HERE, shown ? 'on' : 'bare');
        // Left open by whatever it was: it isn't seen, but it would take fingers and keys.
        if (!menu && !reading && !closing && open()) closeTheirs();
    };

    // ---- Fingers on the film ----

    let finger = null, tap = null, calmed = false;
    // Pulled down at the top, the app would load the page anew. Not with a finger on the film.
    const calm = yes => { if (yes !== calmed) { calmed = yes; native.postMessage({ t: 'calm', on: yes }).catch(() => {}); } };
    // Things of YouTube's that lie on the film and are meant to be tapped.
    const THEIRS = '.ytp-ce-element,.ytp-cards-teaser,.ytp-cards-button,.ytp-settings-menu,.ytp-popup,.ytp-panel,.ytp-suggestion-set,.ytp-error,.ytp-autonav-endscreen-countdown-container,.ytp-ad-skip-button,.ytp-ad-skip-button-modern,.ytp-skip-ad-button,.ytp-paid-content-overlay-link,.iv-branding,.html5-endscreen a,.ytp-fullscreen-grid,a[href],button';
    const onFilm = e => {
        if (!player || !ui?.host.isConnected || !e.composedPath().includes(player)) return false;
        const t = e.composedPath()[0];
        // chat.js: the window over the film.
        if (e.composedPath().some(x => x instanceof Element && (x.hasAttribute('data-tsugi-chat') || x.hasAttribute('data-tsugi-skip')))) return false;
        return e.composedPath().includes(ui.host) ? 'ours' : !(t instanceof Element && t.closest(THEIRS));
    };
    // The red line can be moved from anywhere in the lower part of the film, up to a little below its middle.
    // It is meant once the finger goes sideways.
    const line = (x, y) => { const r = seat(); return !dock && y > r.bottom - Math.max(46, r.height * 0.45) && y < r.bottom + 14 && x > r.left && x < r.right; };
    // Where the film's buttons are laid out; in full screen only as far as the screen shows it.
    const seat = () => (ui?.host.isConnected ? ui.host : player).getBoundingClientRect();
    const real = e => e.isTrusted || e.bench || e.again;

    // The button a finger is meant for, with some room around it. iOS's own click comes late or not at
    // all: where the finger rests a little, slips a little, taps twice in a row, or something on the
    // page changes meanwhile. So the finger itself counts, and what it began on.
    const aim = (x, y) => {
        if (dock || scrub || menu || locked || !ui?.host.isConnected || !(shown || performance.now() - faded < 320)) return null;
        let best = null, near = 1e9;
        const k = ui.host.getBoundingClientRect().width / (ui.host.offsetWidth || 1) || 1;
        for (const b of acts.keys()) {
            const q = b.getBoundingClientRect(); if (!q.width || b === ui.again || b === ui.stop || b === ui.playSmall) continue;
            const room = (b === ui.play || b === ui.prev || b === ui.next ? 18 : b === ui.full ? 12 : 5) * k;
            const d = Math.hypot(Math.max(q.left - x, 0, x - q.right), Math.max(q.top - y, 0, y - q.bottom));
            if (d <= room && d + Math.hypot(x - q.left - q.width / 2, y - q.top - q.height / 2) / 1e3 < near) { near = d; best = b; }
        }
        return best;
    };
    // Under a finger on the menu: its row, unless the list is being moved.
    let rowed = null;
    const rowAt = (x, y) => { for (const e of menu?.rows.keys() ?? []) { const q = e.getBoundingClientRect(), m = ui.menu.getBoundingClientRect(); if (q.height && x >= q.left && x <= q.right && y >= Math.max(q.top, m.top) && y <= Math.min(q.bottom, m.bottom)) return e; } return null; };
    const inMenu = (x, y) => { const m = ui.menu.getBoundingClientRect(); return x >= m.left && x <= m.right && y >= m.top && y <= m.bottom; };
    let push = null;
    const loose = () => { const h = push; push = null; if (h?.b) { h.b.classList.remove('down'); native.postMessage({ t: 'press', on: false }).catch(() => {}); } return h; };
    let touchedAt = -1e9, fingerAt = -1e9;
    addEventListener('touchstart', e => { if (real(e)) fingerAt = performance.now(); }, { capture: true, passive: true });
    addEventListener('touchstart', e => {
        if (!real(e)) return;
        touchedAt = performance.now();
        const p = e.touches[0], film = onFilm(e);
        finger = null;
        if (e.touches.length > 1) loose();
        if (!film || e.touches.length !== 1) return;
        calm(true);
        if (locked) { e.preventDefault(); finger = null; push = { lock: true, x: p.clientX, y: p.clientY }; return; }
        if (menu) {
            const e1 = inMenu(p.clientX, p.clientY) ? rowAt(p.clientX, p.clientY) : null;
            finger = null;
            rowed = { e: e1, out: !inMenu(p.clientX, p.clientY), x: p.clientX, y: p.clientY };
            e1?.classList.add('down');
            if (rowed.out) e.preventDefault();
            return;
        }
        const b = aim(p.clientX, p.clientY);
        if (b) {
            push = { b, x: p.clientX, y: p.clientY };
            b.classList.add('down');
            clearTimeout(hiding);
            native.postMessage({ t: 'press', on: true }).catch(() => {});
            e.preventDefault();
            return;
        }
        finger = { x: p.clientX, y: p.clientY, at: performance.now(), way: '', ours: film === 'ours' };
        finger.bar = line(p.clientX, p.clientY) && !e.composedPath().some(x => x instanceof HTMLButtonElement);
    }, { capture: true, passive: false });
    addEventListener('touchmove', e => {
        if (rowed && real(e)) {
            const p = e.touches[0];
            if (rowed.out && e.cancelable) e.preventDefault();
            if (Math.hypot(p.clientX - rowed.x, p.clientY - rowed.y) > 12) { rowed.e?.classList.remove('down'); rowed = { e: null, out: false, x: 0, y: 0, moved: true }; }
            return;
        }
        if (push?.lock) { if (e.cancelable) e.preventDefault(); return; }
        if (push && real(e)) {
            const p = e.touches[0], q = push.b.getBoundingClientRect();
            if (e.cancelable) e.preventDefault();
            if (Math.hypot(Math.max(q.left - p.clientX, 0, p.clientX - q.right), Math.max(q.top - p.clientY, 0, p.clientY - q.bottom)) > 44) { loose(); stay(); }
            return;
        }
        if (!finger || !real(e)) return;
        const p = e.touches[0], dx = p.clientX - finger.x, dy = p.clientY - finger.y;
        if (e.touches.length > 1) { if (finger.way === 'pull') drop(0); finger = null; return; }
        if (!finger.way && finger.bar && Math.abs(dx) > 5 && Math.abs(dx) > Math.abs(dy)) { finger.way = 'scrub'; finger.x = p.clientX; scrubbing(); }
        // Up and down belongs to Tsugi itself.
        if (!finger.way && globalThis.tsugiStage && !dock && Math.abs(dy) > 9 && Math.abs(dy) > Math.abs(dx) * 1.2) { finger = null; calm(false); return; }
        if (!finger.way && Math.hypot(dx, dy) > 9) {
            finger.way = dy > 0 && dy > Math.abs(dx) * 1.2 && !dock ? 'pull' : dock ? 'carry' : 'scroll';
            // YouTube keeps the page behind a full screen where it was; pulling then only leaves it.
            if (finger.way === 'pull' && !document.fullscreenElement && scrollY > 4) finger.way = 'scroll';
        }
        // From the first bit on: once iOS has begun to pull the page it can't be told otherwise.
        if (!finger.way && dy > 0 && dy > Math.abs(dx) && (scrollY < 5 || document.fullscreenElement)) e.preventDefault();
        if (finger.way === 'scrub') { slide(p.clientX - finger.x); e.preventDefault(); }
        if (finger.way === 'pull') { e.preventDefault(); finger.v = dy - (finger.dy ?? 0); finger.dy = dy; if (!document.fullscreenElement) pull(dx, dy); }
        if (finger.way === 'carry') { e.preventDefault(); [finger.dx, finger.dy] = [dx, dy]; carry(dx, dy); }
    }, { capture: true, passive: false });
    const end = e => {
        if (rowed && real(e)) {
            const r0 = rowed; rowed = null; finger = null; calm(false); touchedAt = performance.now();
            r0.e?.classList.remove('down');
            if (r0.moved) return;
            if (e.cancelable) e.preventDefault();
            if (e.type !== 'touchend') return;
            pushed = performance.now();
            if (r0.out) menuShut(); else if (r0.e && !menu?.busy) menu?.rows.get(r0.e)?.(r0.e);
            return;
        }
        if (push?.lock) {
            const q = ui.lock.getBoundingClientRect(), l = push; push = null; finger = null; calm(false); touchedAt = performance.now();
            if (e.cancelable) e.preventDefault();
            if (e.type === 'touchend' && ui.box.classList.contains('unlock') && l.x > q.left - 14 && l.x < q.right + 14 && l.y > q.top - 14 && l.y < q.bottom + 14) lockUp(false); else lockShown();
            return;
        }
        const f = finger, h = real(e) ? loose() : null;
        finger = null;
        calm(false);
        touchedAt = performance.now();
        if (h) {
            if (e.cancelable) e.preventDefault();
            if (!shown) show(true); else stay();
            if (e.type === 'touchend') { pushed = performance.now(); tap = null; acts.get(h.b)?.(); }
            return;
        }
        if (!f || !real(e)) return;
        if (f.way === 'scrub') {
            if (e.type === 'touchend' && video) { video.currentTime = scrub.to; scenes(true); } else scenes(false);
            scrub = null; ui.box.classList.remove('hold'); player.removeAttribute('data-tsugi-scrub'); show(true); e.preventDefault();
        } else if (f.way === 'pull') {
            const go = e.type === 'touchend' && (f.dy > 110 || f.v > 9 && f.dy > 40);
            if (document.fullscreenElement) { if (go) press('.ytp-fullscreen-button') || document.exitFullscreen(); } else if (go) shrink(); else drop(180);
        } else if (f.way === 'carry') leave(f.dx, f.dy);
        else if (!f.way && !f.ours && e.type === 'touchend' && performance.now() - f.at < 450) {
            // Without this the browser would make a mouse click of it, and YouTube would stop the film.
            e.preventDefault();
            touched(f.x);
        }
    };
    addEventListener('touchend', end, { capture: true, passive: false });
    addEventListener('touchcancel', end, { capture: true, passive: false });
    // Only the button in the middle stops the film or lets it go on. YouTube's own player listens to
    // touches, pointers and clicks on all of it, each by itself, so none of them gets that far.
    let sealed = false;
    const seal = e => {
        if (!real(e)) return;
        // What began on the film ends there, wherever the finger is by then.
        const starts = /start|down/.test(e.type), film = on() && player && onFilm(e) === true;
        if (starts) sealed = film;
        if (!film && !(sealed && /end|up|cancel/.test(e.type))) return;
        e.stopPropagation();
        if (/click|mouse/.test(e.type) && e.cancelable) e.preventDefault();
        if (e.type === 'click' && !(performance.now() - touchedAt < 700)) touched(e.clientX);
    };
    const TOUCHES = ['touchstart', 'touchmove', 'touchend', 'touchcancel', 'pointerdown', 'pointerup', 'mousedown', 'mouseup', 'click', 'dblclick', 'contextmenu'];
    for (const n of TOUCHES) addEventListener(n, seal, { capture: true, passive: false });
    // With a mouse or a trackpad the buttons come when it moves.
    addEventListener('pointermove', e => { if (e.isTrusted && e.pointerType === 'mouse' && onFilm(e)) { if (!shown) show(true); else stay(); } }, { capture: true, passive: true });

    const touched = x => {
        if (menu) return menuShut();
        if (locked) return lockShown();
        if (dock) return grow();
        const r = player.getBoundingClientRect(), part = (x - r.left) / r.width, side = part < 0.36 ? -1 : part > 0.64 ? 1 : 0, now = performance.now();
        // The second of two taps on one side leaps, as does each one after it.
        if (tap && side && tap.side === side && now - tap.at < 320 && video && !live()) {
            clearTimeout(tap.wait);
            tap = { side, at: now, n: (tap.n || 0) + 1 };
            video.currentTime = Math.max(0, Math.min(video.duration || 1e9, video.currentTime + side * 10));
            const b = side < 0 ? ui.left : ui.right;
            b.textContent = `${tap.n * 10}秒${side < 0 ? '戻る' : '進む'}`;
            b.classList.remove('go'); void b.offsetWidth; b.classList.add('go');
            show(false);
            return;
        }
        tap = { side, at: now };
        show(!shown);
    };
    // The line goes as far as the finger does, from where it was: putting the finger down moves nothing.
    const scrubbing = () => {
        const [low, high] = span();
        scrub = { to: video.currentTime, was: high > low ? (video.currentTime - low) / (high - low) : 0 };
        ui.box.classList.add('hold', 'on');
        player.setAttribute('data-tsugi-scrub', '');
        clearTimeout(hiding);
        scene('mouseover');
    };
    const slide = dx => {
        const r = seat(), part = Math.max(0, Math.min(1, scrub.was + dx / r.width));
        const [low, high] = span();
        scrub.to = low + part * (high - low);
        ui.at.textContent = live() ? (high - scrub.to < 5 ? 'ライブ' : `-${clock(high - scrub.to)}`) : clock(scrub.to);
        ui.at.style.left = `${Math.max(5, Math.min(95, part * 100))}%`;
        tick();
        scene('mousemove', part);
    };
    // YouTube has a small picture of each moment for whoever points at its own line with a mouse.
    // It is asked for them that way, and they are shown as large as the film.
    let sceneAt = 0;
    const scene = (kind, part = scrub?.was ?? 0) => {
        const bar = player.querySelector('.ytp-progress-bar') ?? player.querySelector('.ytp-progress-bar-container');
        if (!bar || live()) return;
        const r = bar.getBoundingClientRect();
        if (r.width < 40) return;
        for (const n of kind === 'mouseover' ? ['mouseover', 'mouseenter'] : ['mousemove']) bar.dispatchEvent(new MouseEvent(n, { bubbles: n !== 'mouseenter', cancelable: true, composed: true, clientX: r.left + part * r.width, clientY: r.top + r.height / 2, view: window }));
        if (kind === 'mousemove') { cancelAnimationFrame(sceneAt); sceneAt = requestAnimationFrame(paint); }
    };
    const paint = () => {
        if (!scrub) return;
        const from = [...player.querySelectorAll('.ytp-tooltip-bg,.ytp-tooltip [style*="background"],.ytp-fine-scrubbing-thumbnails [style*="background"]')].find(e => /url\(/.test(e.style.backgroundImage) && parseFloat(e.style.width || e.offsetWidth) > 20);
        const s = from?.style, u = s?.backgroundImage.match(/url\(["']?(https:\/\/[\w.-]+\.(?:ytimg|ggpht)\.com\/[^"')]+)["']?\)/)?.[1];
        if (!u) return;
        const w = parseFloat(s.width) || from.offsetWidth, h = parseFloat(s.height) || from.offsetHeight, look = getComputedStyle(from), size = look.backgroundSize.split(' ').map(parseFloat), at = look.backgroundPosition.split(' ').map(parseFloat);
        const host = ui.host.offsetWidth ? { w: ui.host.offsetWidth, h: ui.host.offsetHeight } : { w: 1, h: 1 }, k = Math.min(host.w / w, host.h / h);
        Object.assign(ui.scene.style, { width: `${w}px`, height: `${h}px`, backgroundImage: `url("${u}")`, backgroundPosition: `${at[0] || 0}px ${at[1] || 0}px`, backgroundSize: size[0] ? `${size[0]}px ${size[1] || size[0]}px` : 'auto',
            transform: `translate(${(host.w - w * k) / 2}px,${(host.h - h * k) / 2}px) scale(${k})`, display: 'block' });
    };
    // Kept until the film itself has the new moment, so that the old one isn't seen again.
    const scenes = wait => {
        const v = video, bar = player.querySelector('.ytp-progress-bar') ?? player.querySelector('.ytp-progress-bar-container'), since = performance.now();
        for (const n of ['mouseout', 'mouseleave']) bar?.dispatchEvent(new MouseEvent(n, { bubbles: n !== 'mouseleave', composed: true, view: window }));
        const off = () => { if (!scrub) ui.scene.style.display = 'none'; };
        if (!wait || ui.scene.style.display !== 'block') return off();
        const look = () => { if (scrub) return; if (!v.seeking && v.readyState > 2 || performance.now() - since > 4000) setTimeout(off, 60); else setTimeout(look, 40); };
        setTimeout(look, 40);
    };

    // ---- Small ----

    // What moves: YouTube's own frame around the player, the room it takes is given up with it.
    const frame = () => player?.closest('ytd-player') ?? player?.parentElement ?? null;
    const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
    const pull = (dx, dy) => {
        const f = frame(); if (!f) return;
        const k = Math.max(0.5, 1 - dy / (innerHeight * 1.5));
        show(false);
        f.style.transition = 'none'; f.style.transformOrigin = '50% 0'; f.style.zIndex = '2100'; f.style.position ||= 'relative';
        f.style.transform = `translate(${dx * 0.35}px,${dy * 0.8}px) scale(${k})`;
    };
    const clean = f => { for (const s of ['transition', 'transform', 'transformOrigin', 'zIndex', 'position', 'left', 'top', 'width', 'height']) f.style[s] = ''; };
    const drop = ms => {
        const f = frame(); if (!f) return;
        f.style.transition = ms && !still() ? `transform ${ms}ms cubic-bezier(.2,.8,.3,1)` : 'none';
        f.style.transform = 'none';
        setTimeout(() => clean(f), ms + 20);
    };
    // YouTube has a small player of its own that stays while one goes on looking around, just like
    // the app's. Only where it doesn't answer does Tsugi lay the film in the corner itself.
    const shrink = async () => {
        const f = frame(); if (!f) return;
        if (document.fullscreenElement) await document.exitFullscreen().catch(() => {});
        const from = location.href;
        drop(0);
        const key = { key: 'i', code: 'KeyI', keyCode: 73, which: 73, bubbles: true, cancelable: true, composed: true };
        document.body.dispatchEvent(new KeyboardEvent('keydown', key));
        for (let i = 0; i < 14; i++) {
            await new Promise(r => setTimeout(r, 50));
            if (location.href !== from || document.querySelector('ytd-miniplayer[active],ytd-app[miniplayer-is-active],ytd-miniplayer[enabled] video')) return;
        }
        lay(f);
    };
    const lay = f => {
        const r = f.getBoundingClientRect(), w = Math.min(400, innerWidth * 0.36), k = w / r.width;
        // The page below moves up into the room.
        const room = f.closest('#player') ?? f.parentElement;
        dock = { f, k, w: r.width, h: r.height, room, high: room.style.cssText, x: innerWidth - w - 20, y: innerHeight - r.height * k - 24 };
        f.setAttribute('data-tsugi-docked', '');
        Object.assign(f.style, { width: `${r.width}px`, height: `${r.height}px`, left: '0', top: '0', transformOrigin: '0 0', transition: 'none', transform: `translate(${r.left}px,${r.top}px)` });
        // A box around it may shift what is fixed; what is measured counts.
        const s = f.getBoundingClientRect();
        dock.ox = s.left - r.left; dock.oy = s.top - r.top;
        room.style.setProperty('height', '0', 'important'); room.style.setProperty('min-height', '0', 'important'); room.style.setProperty('padding', '0', 'important');
        ui.host.style.setProperty('--k', String(1 / k));
        ui.box.style.setProperty('--k', String(1 / k));
        ui.box.classList.add('small');
        show(false); state();
        requestAnimationFrame(() => { f.style.transition = still() ? 'none' : 'transform .28s cubic-bezier(.2,.8,.3,1)'; place(0, 0); });
        setTimeout(areas, 330);
    };
    const place = (dx, dy) => { dock.f.style.transform = `translate(${dock.x - dock.ox + dx}px,${dock.y - dock.oy + dy}px) scale(${dock.k})`; };
    const carry = (dx, dy) => { dock.f.style.transition = 'none'; place(dx, dy); };
    const leave = (dx = 0, dy = 0) => {
        if (!dock) return;
        dock.f.style.transition = still() ? 'none' : 'transform .25s cubic-bezier(.2,.8,.3,1)';
        // Pushed out below it is put away, as in the app.
        if (dy > dock.h * dock.k * 0.45) { video?.pause(); return grow(); }
        const w = dock.w * dock.k;
        dock.x = dock.x + dx + w / 2 < innerWidth / 2 ? 20 : innerWidth - w - 20;
        if (dy < -innerHeight * 0.3) return grow();
        place(0, 0);
    };
    const grow = () => {
        if (!dock) return;
        const { f, room, high } = dock;
        dock = null;
        f.removeAttribute('data-tsugi-docked');
        clean(f);
        room.style.cssText = high;
        ui.box.classList.remove('small');
        bare();
        scrollTo(0, 0);
        show(true);
    };

    // ---- YouTube's own small player, on the pages around ----
    // It follows the finger from the first bit on, wherever it is held, and comes to rest in the
    // corner it was let go near. The page behind it doesn't hear of that finger.

    const mini = () => {
        if (dock || on()) return null;
        const e = document.querySelector('ytd-miniplayer'), film = e?.querySelector('video');
        if (!film || film.getBoundingClientRect().width < 60) return null;
        let box = null;
        for (let x = film; x; x = x.parentElement) {
            const r = x.getBoundingClientRect();
            if (r.width > innerWidth * 0.75 || r.height > innerHeight * 0.85) break;
            if (r.width) box = x;
            if (x === e) break;
        }
        return box;
    };
    let grab = null, corner = null, dropped = -1e9;
    const offset = e => { const n = getComputedStyle(e).translate.split(' ').map(parseFloat); return [n[0] || 0, n[1] || 0]; };
    const shift = (e, x, y, ms) => {
        e.style.setProperty('transition', ms && !still() ? `translate ${ms}ms cubic-bezier(.2,.8,.3,1)` : 'none', 'important');
        e.style.setProperty('translate', `${Math.round(x)}px ${Math.round(y)}px`, 'important');
    };
    // Said to the whole page only when it is something else: each time all of it is looked over again.
    const ground = (k, v) => { const s = document.documentElement.style; if (s.getPropertyValue(k) !== v) s.setProperty(k, v); };
    // How far the page goes on behind the browser's own bar. Its row is glass then, as the bar is, and the
    // list beside a film goes up behind it instead of being cut off. Says whether anything passes there.
    globalThis.tsugiLift = n => {
        const root = document.documentElement, on = n > 0;
        if (root.hasAttribute('data-tsugi-glass') !== on) root.toggleAttribute('data-tsugi-glass', on);
        ground('--tsugi-lift', `${Math.max(0, Math.round(n))}px`);
        return on && (!root.hasAttribute('data-tsugi-film') || root.getAttribute('data-tsugi-form') === 'wide' && root.hasAttribute('data-tsugi-split'));
    };
    const roofOf = () => Math.max(0, document.querySelector('#masthead-container,ytd-masthead')?.getBoundingClientRect().bottom ?? 56);
    // On a film's page YouTube's own bar with the search goes, as in its app. With the film in the
    // corner, and on all other pages, it's there.
    const bare = () => {
        const root = document.documentElement, short = /^\/shorts(\/|$)/.test(location.pathname), now = short ? 'short' : on() && !dock ? '' : null;
        if (short) { watched(); fit(); }
        if (now === root.getAttribute('data-tsugi-film')) return;
        dress();
        if (short) pin(500);
        if (now === null) root.removeAttribute('data-tsugi-film'); else root.setAttribute('data-tsugi-film', now);
        if (!short) { back?.remove(); back = null; const s = document.querySelector('ytd-shorts'); if (s) { s.style.scale = s.style.transformOrigin = ''; } reel = null; }
        setTimeout(() => { refit(); if (short) fit(); });
    };
    // A Short is as high as the window without anything lying over it. YouTube counts with a window
    // that is higher than what can be seen of it; then the whole of it is made that much smaller.
    let back = null;
    const fit = () => {
        const s = document.querySelector('ytd-shorts'); if (!s || !s.offsetHeight) return;
        if (scrollY) scrollTo(0, 0);
        // Beside other pages the app shows the whole page smaller, because YouTube's pages are wide.
        // A Short needs no such width: its buttons and words are made as large as they are elsewhere.
        // Only those: were the whole Short made larger, YouTube would lay it out for a room it hasn't.
        const small = wide ? innerWidth / wide : 1;
        let z = small > 1.08 ? Math.min(3, small) : 1;
        const root = document.documentElement, was = parseFloat(s.style.scale) || 1, has = root.hasAttribute('data-tsugi-beside') && parseFloat(root.style.getPropertyValue('--tsugi-zoom')) || 1;
        const acts = [...s.querySelectorAll('reel-action-bar-view-model,ytd-reel-video-renderer #actions')].find(e => e.offsetHeight > 40);
        if (acts && z > 1) z = Math.max(1, Math.min(z, innerHeight * 0.78 / (acts.getBoundingClientRect().height / has / was)));
        if (Math.abs(z - has) > 0.03) { if (z === 1) root.style.removeProperty('--tsugi-zoom'); else root.style.setProperty('--tsugi-zoom', z.toFixed(3)); }
        if (z > 1) for (const e of s.querySelectorAll('#actions')) e.toggleAttribute('data-tsugi-acts', !e.querySelector('reel-action-bar-view-model'));
        root.toggleAttribute('data-tsugi-beside', z > 1);
        const high = Math.max(...[s, ...s.querySelectorAll('#shorts-container,ytd-reel-video-renderer,ytd-reel-video-renderer-cow,.reel-video-in-sequence-new')].map(e => e.offsetHeight ? e.getBoundingClientRect().height : 0)) / was;
        const k = high > innerHeight + 1 ? Math.max(0.6, innerHeight / high) : 1;
        if (Math.abs(k - was) > 0.004) Object.assign(s.style, { scale: k === 1 ? '' : String(k), transformOrigin: '50% 0' });
        // The way back, beside the film and never on it.
        const film = [...s.querySelectorAll('video')].map(v => v.getBoundingClientRect()).find(r => r.height > 100 && r.top < innerHeight / 2 && r.bottom > innerHeight / 2);
        const rail = document.querySelector('ytd-mini-guide-renderer')?.getBoundingClientRect(), left = (rail?.width && rail.left > -5 && rail.width < 120 ? rail.right : 0) + 10;
        if (!back) {
            back = el('div', 'tsugi-back');
            const root = back.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
            look.replaceSync(':host{all:initial;position:fixed;top:10px;z-index:2100}button{all:unset;display:grid;place-items:center;width:44px;height:44px;border-radius:50%;background:var(--g);cursor:pointer;-webkit-tap-highlight-color:transparent}button:active{opacity:.6}svg{width:24px;height:24px;fill:var(--fg)}');
            root.adoptedStyleSheets = [look];
            const b = el('button', '', icon('M20 11H7.8l5.6-5.6L12 4l-8 8 8 8 1.4-1.4L7.8 13H20z'));
            b.setAttribute('aria-label', '戻る');
            b.addEventListener('click', e => {
                if (!real(e)) return;
                e.preventDefault(); e.stopPropagation();
                const from = location.href;
                if (history.length > 1) history.back();
                setTimeout(() => { if (location.href === from) location.assign('/'); }, 900);
            });
            root.append(b);
        }
        if (!back.isConnected) document.documentElement.append(back);
        tint(back);
        back.style.left = `${left}px`;
        back.style.display = film && film.left < left + 50 ? 'none' : '';
    };

    // The Short that is being watched stays the one, whatever happens to the size of the page. All of
    // them stand in one long column: with another height the old place in it belongs to another one.
    let wide = 0, reel = null, pinned = 0;
    const scroller = e => { for (let x = e.parentElement; x; x = x.parentElement) if (/auto|scroll/.test(getComputedStyle(x).overflowY) || x.hasAttribute('data-tsugi-pin')) return x; return null; };
    // The one that takes up most of the window. Its upper edge needn't be at the window's: the height
    // may just have changed.
    const watched = () => {
        if (pinned || !/^\/shorts(\/|$)/.test(location.pathname)) return;
        let most = innerHeight * 0.5;
        for (const e of document.querySelectorAll('ytd-shorts ytd-reel-video-renderer,ytd-shorts ytd-reel-video-renderer-cow,ytd-shorts .reel-video-in-sequence-new')) {
            const r = e.getBoundingClientRect(), seen = Math.min(r.bottom, innerHeight) - Math.max(r.top, 0);
            if (r.height > 100 && seen > most) { most = seen; reel = e; }
        }
    };
    let free = null;
    const pin = (ms = 1600) => {
        if (!reel?.isConnected) return;
        const box = scroller(reel); if (!box) return;
        const first = !pinned, me = reel;
        pinned = Math.max(pinned, performance.now() + ms);
        const put = () => {
            if (!me.isConnected) return;
            // While the heights don't fit each other yet it fills the window alone: of no other one
            // is ever so much seen that YouTube would take it for the one that is watched.
            const high = `${Math.ceil(box.clientHeight)}px`;
            if (me.style.getPropertyValue('--tsugi-fill') !== high) me.style.setProperty('--tsugi-fill', high);
            const s = me.closest('ytd-shorts')?.style, off = (me.getBoundingClientRect().top - box.getBoundingClientRect().top) / ((parseFloat(s?.scale) || 1) * (parseFloat(s?.zoom) || 1));
            if (Math.abs(off) > 0.8) box.scrollTop += off;
        };
        if (!first) return put();
        put();
        box.setAttribute('data-tsugi-pin', '');
        me.setAttribute('data-tsugi-fill', '');
        // Told of a new height before anybody looks which one is on the screen now. A picture later
        // YouTube would already have gone on to the one that stands at the old place.
        const eye = new ResizeObserver(put);
        for (const e of [box, ...me.parentElement.children]) eye.observe(e);
        box.addEventListener('scroll', put);
        let wait = 0;
        const go = () => {
            put();
            const left = pinned - performance.now();
            if (left > 0 && me.isConnected) return wait = setTimeout(go, Math.min(left + 5, 250));
            pinned = 0;
            free = null;
            eye.disconnect();
            box.removeEventListener('scroll', put);
            me.removeAttribute('data-tsugi-fill');
            me.style.removeProperty('--tsugi-fill');
            box.removeAttribute('data-tsugi-pin');
        };
        free = () => { clearTimeout(wait); pinned = 1; go(); };
        go();
    };
    // Whoever wants to go on to the next one isn't held back.
    for (const n of ['touchstart', 'wheel', 'keydown']) addEventListener(n, e => { if (e.isTrusted) free?.(); }, { capture: true, passive: true });
    document.addEventListener('scrollend', watched, true);

    // ---- One row at the top ----
    // The mark, the subjects ("all", "games"), and the buttons in one row, which leaves more room
    // for the films. What is YouTube's stays YouTube's and is only shown at another place; where that
    // doesn't work out, the page stays as it was.

    // The subjects lie 8 points apart, whatever room each of them keeps around itself.
    const near = box => {
        const list = box.querySelector('#chips') ?? box, all = [...list.children].filter(e => e.offsetWidth), sign = all.length + ':' + Math.round(all.at(-1)?.offsetLeft ?? 0);
        if (box.tsugiNear === sign || !all.length) return;
        const seen = e => { const b = e.querySelector('button,[role="tab"],[class*="hipShapeChip"],a') ?? e; return b.getBoundingClientRect(); };
        const at = all.map(seen);
        for (let i = 1; i < all.length; i++) {
            const gap = at[i].left - at[i - 1].right, was = parseFloat(all[i].style.marginLeft) || 0;
            if (at[i].width && Math.abs(gap - 8) > 1 && gap < 120) all[i].style.setProperty('margin-left', `${Math.round((was + 8 - gap) * 10) / 10}px`, 'important');
        }
        box.tsugiNear = all.length + ':' + Math.round(all.at(-1).offsetLeft);
    };
    // They follow the finger, run on when it is let go fast, and give a little at both ends.
    let flick = null;
    const strip = e => { const c = e.composedPath().find(x => x instanceof Element && (x.hasAttribute('data-tsugi-chips') || x.matches('#chips-wrapper,yt-chip-cloud-renderer,yt-related-chip-cloud-renderer,[data-tsugi-acts-row]'))); return c && { c, list: c.querySelector('#chips') ?? c.querySelector('[data-tsugi-acts-list]') ?? c }; };
    const roll = (f, x) => { f.x = x; f.list.style.setProperty('translate', `${Math.round(x * 2) / 2}px 0`, 'important'); f.list.tsugiX = x; };
    const least = f => Math.min(0, f.c.getBoundingClientRect().right - 12 - (f.list.lastElementChild?.getBoundingClientRect().right ?? 0) + (f.list.tsugiX ?? 0));
    addEventListener('touchstart', e => {
        const s = e.touches.length === 1 && real(e) ? strip(e) : null;
        if (flick) cancelAnimationFrame(flick.run);
        flick = s && { ...s, x0: e.touches[0].clientX, y0: e.touches[0].clientY, from: s.list.tsugiX ?? 0, x: s.list.tsugiX ?? 0, v: 0, at: performance.now(), last: e.touches[0].clientX, on: false };
        if (flick) { for (const q of [flick.c, ...flick.c.querySelectorAll('#scroll-container,#chips-content')]) if (q.scrollLeft) q.scrollLeft = 0; flick.low = least(flick); }
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => {
        const f = flick; if (!f) return;
        const p = e.touches[0], dx = p.clientX - f.x0, dy = p.clientY - f.y0, now = performance.now();
        if (!f.on) { if (Math.hypot(dx, dy) < 6) return; if (Math.abs(dx) < Math.abs(dy)) { flick = null; return; } f.on = true; }
        if (e.cancelable) e.preventDefault();
        e.stopPropagation();
        f.v = 0.6 * f.v + 0.4 * (p.clientX - f.last) / Math.max(1, now - f.at); f.at = now; f.last = p.clientX;
        const x = f.from + dx;
        roll(f, x > 0 ? x * 0.35 : x < f.low ? f.low + (x - f.low) * 0.35 : x);
    }, { capture: true, passive: false });
    for (const n of ['touchend', 'touchcancel']) addEventListener(n, e => {
        const f = flick; flick = null;
        if (!f?.on) return;
        e.stopPropagation(); if (e.cancelable) e.preventDefault();
        let v = performance.now() - f.at > 80 ? 0 : f.v * 16, t = performance.now();
        const go = now => {
            const k = Math.min(3, (now - t) / 16.7); t = now;
            if (f.x > 0 || f.x < f.low) { const to = f.x > 0 ? 0 : f.low; v *= 0.7 ** k; f.x += (to - f.x) * (1 - 0.8 ** k) + v * k; if (Math.abs(to - f.x) < 0.5 && Math.abs(v) < 0.5) return roll(f, to); } else { v *= 0.95 ** k; f.x += v * k; }
            roll(f, f.x);
            if (Math.abs(v) > 0.15 || f.x > 0 || f.x < f.low) f.run = requestAnimationFrame(go);
        };
        f.run = requestAnimationFrame(go);
        flick = null; running = f;
    }, { capture: true, passive: false });
    let running = null;
    addEventListener('touchstart', () => { if (running) { cancelAnimationFrame(running.run); running = null; } }, { capture: true, passive: true });

    let find = null, gaveUp = '', gaveAt = 0, misses = 0, stood = false;
    const row = () => {
        const root = document.documentElement, head = document.querySelector('ytd-masthead'), start = head?.querySelector('#start'), end = head?.querySelector('#end'), center = head?.querySelector('#center');
        const chips = first(document, 'ytd-page-manager>:not([hidden]) ytd-feed-filter-chip-bar-renderer #chips-wrapper', 'ytd-page-manager>:not([hidden]) ytd-search-header-renderer yt-chip-cloud-renderer', 'ytd-page-manager>:not([hidden]) ytd-search yt-chip-cloud-renderer');
        const off = () => { for (const e of document.querySelectorAll('[data-tsugi-chips],[data-tsugi-chiprow]')) { e.removeAttribute('data-tsugi-chips'); e.removeAttribute('data-tsugi-chiprow'); for (const s of ['left', 'top', 'width']) e.style[s] = ''; } root.removeAttribute('data-tsugi-onerow'); };
        if (root.hasAttribute('data-tsugi-film') || !start || !end || !center || head.getBoundingClientRect().height < 40) { if (root.hasAttribute('data-tsugi-row')) { root.removeAttribute('data-tsugi-row'); off(); } return; }
        dress();
        if (!root.hasAttribute('data-tsugi-row')) root.setAttribute('data-tsugi-row', 'on');
        const buttons = end.querySelector('#buttons') ?? end;
        for (const e of buttons.children) {
            const make = !e.matches('.tsugi-find') && /^(作成|Create)$/i.test((e.textContent || e.querySelector('[aria-label]')?.getAttribute('aria-label') || '').trim());
            if (make !== e.hasAttribute('data-tsugi-make')) e.toggleAttribute('data-tsugi-make', make);
        }
        if (!find) {
            const host = el('div', 'tsugi-find'), r = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
            look.replaceSync(':host{all:initial;display:inline-block;flex:none}button{all:unset;display:flex;align-items:center;gap:8px;height:40px;min-width:40px;justify-content:center;border-radius:20px;cursor:pointer;color:var(--fg);font:15px -apple-system,system-ui,sans-serif;-webkit-tap-highlight-color:transparent}button.said{background:var(--g);padding:0 14px 0 10px;max-width:220px;box-sizing:border-box;justify-content:flex-start;margin-right:6px}button:active{opacity:.6}span{overflow:hidden;white-space:nowrap;text-overflow:ellipsis}span:empty{display:none}svg{width:24px;height:24px;fill:var(--fg);flex:none}');
            r.adoptedStyleSheets = [look];
            const b = el('button', '', icon('M10.5 3a7.5 7.5 0 0 1 5.9 12.1l4.6 4.6-1.4 1.4-4.6-4.6A7.5 7.5 0 1 1 10.5 3zm0 2a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11z'), el('span'));
            // What it does is settled when the finger comes down; the field keeps out of it.
            let open = true;
            for (const n of ['pointerdown', 'mousedown', 'touchstart']) b.addEventListener(n, e => { if (n === 'pointerdown') open = root.getAttribute('data-tsugi-row') !== 'find'; if (n === 'mousedown') e.preventDefault(); e.stopPropagation(); }, n === 'touchstart' ? { passive: true } : undefined);
            b.addEventListener('click', e => { if (!real(e)) return; e.preventDefault(); e.stopPropagation(); seek(open && root.getAttribute('data-tsugi-row') !== 'find'); open = true; });
            r.append(b);
            find = { host, b, glass: b.querySelector('path').getAttribute('d') };
        }
        const me = [...buttons.children].reverse().find(e => e.matches('ytd-topbar-menu-button-renderer') || e.querySelector('#avatar-btn')) ?? null;
        if (find.host.parentElement !== buttons || (me && find.host.nextElementSibling !== me)) buttons.insertBefore(find.host, me);
        const finding = root.getAttribute('data-tsugi-row') === 'find', words = finding || !location.pathname.startsWith('/results') ? '' : (new URLSearchParams(location.search).get('search_query') ?? '');
        find.b.className = words ? 'said' : '';
        if (find.b.lastChild.textContent !== words) find.b.lastChild.textContent = words;
        find.b.querySelector('path').setAttribute('d', finding ? PATHS.close : find.glass);
        find.b.setAttribute('aria-label', finding ? '検索を閉じる' : '検索');
        tint(find.host);
        const at = location.pathname + innerWidth;
        if (gaveUp && (gaveUp !== at || performance.now() - gaveAt > 4000)) gaveUp = '';
        if (!chips || gaveUp) { if (root.hasAttribute('data-tsugi-onerow')) off(); return; }
        for (const e of document.querySelectorAll('[data-tsugi-chips]')) if (e !== chips) { e.removeAttribute('data-tsugi-chips'); for (const s of ['left', 'top', 'width']) e.style[s] = ''; }
        const last = start.querySelector('#logo') ?? start.lastElementChild ?? start;
        const place = () => {
            const l = Math.max(last.getBoundingClientRect().right, start.querySelector('#guide-button')?.getBoundingClientRect().right ?? 0) + 14, r = Math.min(...[...buttons.children].filter(e => e.offsetWidth).map(e => e.getBoundingClientRect().left), innerWidth) - 10;
            return [l, r - l];
        };
        let [x, w] = place();
        const narrow = root.hasAttribute('data-tsugi-narrow');
        if (!finding && (narrow ? w > 420 : w < 300)) { root.toggleAttribute('data-tsugi-narrow', !narrow); [x, w] = place(); }
        if (finding) return;
        chips.setAttribute('data-tsugi-chips', '');
        const bar = chips.closest('ytd-feed-filter-chip-bar-renderer') ?? chips.parentElement;
        if (bar !== chips) bar.setAttribute('data-tsugi-chiprow', '');
        root.setAttribute('data-tsugi-onerow', '');
        const y = head.getBoundingClientRect().top;
        const set = (a, b) => { const s = { left: `${Math.round(a)}px`, top: `${Math.round(b)}px`, width: `${Math.round(Math.max(60, w))}px` }; for (const k in s) if (chips.style[k] !== s[k]) chips.style[k] = s[k]; };
        const old = [parseFloat(chips.style.left) || x, parseFloat(chips.style.top) || y];
        set(...old);
        const got = chips.getBoundingClientRect();
        if (Math.abs(got.left - x) > 1.5 || Math.abs(got.top - y) > 1.5) set(old[0] + x - got.left, old[1] + y - got.top);
        near(chips);
        // Is it really to be seen and pressed there?
        if (document.querySelector('ytd-popup-container tp-yt-iron-dropdown:not([aria-hidden="true"]),tp-yt-app-drawer[opened],tp-yt-paper-dialog[opened]') || cover) return;
        const hit = document.elementFromPoint(x + Math.min(40, w / 2), y + 28);
        if (hit && chips.contains(hit)) { misses = 0; stood = true; }
        // Something may lie there for a moment, as while the browser's bars go and come. Where it has
        // worked once it stays; else it is given up only after several looks, and tried again later.
        if (hit && !chips.contains(hit) && !stood) {
            if (!chips.closest('[data-tsugi-clear]')) { for (let e = chips.parentElement; e; e = e.parentElement) e.setAttribute('data-tsugi-clear', ''); set(x, y); if (chips.contains(document.elementFromPoint(x + Math.min(40, w / 2), y + 28))) return; }
            if (++misses < 5) return setTimeout(row, 300);
            misses = 0; gaveUp = at; gaveAt = performance.now(); off();
        }
    };
    let shutAt = -1e9, listAt = -1e9;
    const field = () => [...document.querySelectorAll('ytd-masthead #center input')].find(e => e.offsetWidth > 0) ?? document.querySelector('ytd-masthead #center input');
    const seek = open => {
        const root = document.documentElement;
        root.setAttribute('data-tsugi-row', open ? 'find' : 'on');
        const input = field();
        if (open) {
            // Tsugi lets the keyboard come for it: iPadOS wouldn't always, for a page that asks by itself.
            native.postMessage({ t: 'type' }).catch(() => {});
            input?.focus(); input?.select?.();
        } else { shutAt = performance.now(); input?.blur(); document.activeElement?.blur?.(); }
        row();
    };
    // Shut is shut: nothing puts the cursor back into it.
    addEventListener('focusin', e => { if (performance.now() - shutAt < 800 && e.target instanceof HTMLInputElement && e.target.closest('ytd-masthead')) e.target.blur(); }, true);
    const SUGGESTED = '[class*="earchboxComponentSuggestions"],.sbdd_a,[role="listbox"]';
    addEventListener('touchmove', e => { if (e.composedPath().some(x => x instanceof Element && x.matches(SUGGESTED))) listAt = performance.now(); }, { capture: true, passive: true });
    // The keyboard was put away: then the field goes, too, unless the list below it was only scrolled.
    globalThis.tsugiTyped = () => { if (document.documentElement.getAttribute('data-tsugi-row') === 'find' && performance.now() - listAt > 1200) seek(false); };
    addEventListener('pointerdown', e => {
        const row = document.documentElement.getAttribute('data-tsugi-row');
        if (!real(e) || row !== 'find' && row !== 'make') return;
        if (e.composedPath().some(x => x instanceof Element && x.matches(`ytd-masthead,.tsugi-find,ytd-popup-container,tp-yt-iron-dropdown,${SUGGESTED}`))) return;
        seek(false);
    }, true);
    // Uploading stands in the person's own menu.
    const maker = () => {
        const own = document.querySelector('ytd-popup-container ytd-multi-page-menu-renderer ytd-active-account-header-renderer'), menu = own?.closest('ytd-multi-page-menu-renderer'), make = document.querySelector('[data-tsugi-make]');
        if (!menu || !make || !menu.offsetHeight || menu.querySelector('.tsugi-make')) return;
        const host = el('div', 'tsugi-make'), r = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
        look.replaceSync(':host{all:initial;display:block}button{all:unset;display:flex;align-items:center;gap:16px;width:100%;height:40px;padding:0 16px;box-sizing:border-box;cursor:pointer;color:var(--fg);font:14px -apple-system,system-ui,sans-serif}button:active{background:var(--g)}svg{width:24px;height:24px;fill:var(--fg)}');
        r.adoptedStyleSheets = [look];
        const b = el('button', '', icon('M11 4h2v7h7v2h-7v7h-2v-7H4v-2h7z'), '作成');
        b.addEventListener('click', e => {
            if (!real(e)) return;
            document.documentElement.setAttribute('data-tsugi-row', 'make');
            setTimeout(() => (make.querySelector('button,a,yt-icon-button') ?? make).click(), 60);
        });
        r.append(b); tint(host);
        (own.closest('#header') ?? own).after(host);
    };
    // The corner stays the same one when YouTube lays the small player out anew.
    // It stands still whatever the page does. Something around it that is moved, filtered or closed off
    // in itself would take it along: that is undone, and if it still goes along, the browser is asked
    // to show it above the page altogether.
    let seenAt = null, tamed = 0;
    const LEVEL = [['transform', 'none'], ['translate', 'none'], ['scale', 'none'], ['rotate', 'none'], ['filter', 'none'], ['backdropFilter', 'none'], ['perspective', 'none'], ['containerType', 'normal']];
    const steady = () => {
        const m = mini();
        if (!m) { seenAt = null; return; }
        const holder = m.closest('ytd-miniplayer') ?? m, mine = getComputedStyle(holder).position === 'fixed' ? holder : [m, ...(function* () { for (let e = m.parentElement; e; e = e.parentElement) yield e; })()].find(e => getComputedStyle(e).position === 'fixed');
        const y = scrollY, top = m.getBoundingClientRect().top - (offset(m)[1] || 0);
        // It went along with the page since the last look.
        if (seenAt && seenAt.m === m && !grab && Math.abs(y - seenAt.y) > 30 && Math.abs(top - seenAt.top + (y - seenAt.y)) < 12) {
            const why = [];
            if (tamed === 0) {
                for (let e = (mine ?? holder).parentElement; e; e = e.parentElement) {
                    const c = getComputedStyle(e), bad = LEVEL.filter(([k, v]) => c[k] && c[k] !== v).map(x => x[0]);
                    if (/transform|filter|perspective|translate|scale|rotate|contain/.test(c.willChange)) bad.push('willChange');
                    if (/paint|layout|strict|content/.test(c.contain)) bad.push('contain');
                    if (bad.length) { e.setAttribute('data-tsugi-level', ''); why.push(`${e.localName}#${e.id}:${bad.join('+')}`); }
                }
                if (!mine) { holder.setAttribute('data-tsugi-fixed', ''); why.push('position'); }
            } else if (tamed === 1 && holder.showPopover) {
                const q = holder.getBoundingClientRect();
                holder.setAttribute('data-tsugi-fixed', ''); holder.style.setProperty('width', `${q.width}px`, 'important'); holder.style.setProperty('height', `${q.height}px`, 'important');
                holder.setAttribute('popover', 'manual');
                try { holder.showPopover(); } catch { holder.removeAttribute('popover'); }
                why.push('above');
            }
            tamed++;
            native.postMessage({ t: 'round', name: `mini ${tamed}: ${why.join(' ')}`.slice(0, 120), mini: true }).catch(() => {});
            seenAt = null;
            return;
        }
        if (!seenAt || seenAt.m !== m || Math.abs(y - seenAt.y) > 30) seenAt = { m, y, top };
    };
    let steadying = 0;
    addEventListener('scroll', () => { steadying ||= setTimeout(() => { steadying = 0; steady(); }, 60); }, { capture: true, passive: true });
    const keep = ms => {
        const m = corner && !grab && mini();
        if (!m) return;
        const r = m.getBoundingClientRect(), [x, y] = offset(m), left = r.left - x, top = r.top - y;
        const to = [(corner[0] ? innerWidth - 16 - r.width : 16) - left, (corner[1] ? innerHeight - 16 - footHigh() - r.height : roofOf() + 12) - top];
        if (Math.abs(to[0] - x) > 1 || Math.abs(to[1] - y) > 1) shift(m, ...to, ms);
    };
    // On the small film lie two buttons that stay, and a thin red line. Everything else of it opens
    // the film's page again; YouTube's own player would stop the film for a tap.
    let knobs = null;
    const small = () => {
        const m = mini();
        if (!m) { if (knobs) { knobs.host.remove(); knobs = null; } return; }
        dress();
        const v = m.querySelector('video'), box = v.closest('#movie_player,.html5-video-player') ?? v.parentElement;
        // The name below it isn't wanted.
        for (let e = box; e && e !== m; e = e.parentElement) for (const o of e.parentElement.children) if (o !== e && !o.contains(v) && !o.matches('.tsugi-knobs,style,script,template') && !o.hasAttribute('data-tsugi-name')) o.setAttribute('data-tsugi-name', '');
        if (!m.hasAttribute('data-tsugi-mini')) m.setAttribute('data-tsugi-mini', '');
        if (!knobs) {
            const host = el('div', 'tsugi-knobs'), root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
            look.replaceSync(':host{all:initial;position:absolute;inset:0;z-index:90;cursor:pointer;-webkit-user-select:none;-webkit-tap-highlight-color:transparent}button{all:unset;position:absolute;top:2px;width:52px;height:52px;display:grid;place-items:center;cursor:pointer}button:active{opacity:.6}.p{left:2px}.x{right:2px}svg{width:28px;height:28px;fill:#fff;filter:drop-shadow(0 0 3px #000c) drop-shadow(0 1px 1px #0008);pointer-events:none}i{position:absolute;left:0;bottom:0;height:3px;width:100%;background:#fff4}b{position:absolute;left:0;bottom:0;height:3px;width:100%;background:#f03;transform-origin:0 0;transform:scaleX(0)}');
            root.adoptedStyleSheets = [look];
            const play = el('button', 'p', icon(PATHS.pause)), x = el('button', 'x', icon(PATHS.close)), bar = el('b');
            x.setAttribute('aria-label', '閉じる');
            root.append(play, x, el('i'), bar);
            knobs = { host, play, x, bar, v: null };
        }
        const k = knobs;
        if (k.host.parentElement !== box) box.append(k.host);
        if (k.v !== v) { k.v = v; for (const n of ['play', 'pause', 'timeupdate', 'ended', 'loadedmetadata']) v.addEventListener(n, () => { if (knobs?.v === v) beat(); }); }
        beat();
    };
    const beat = () => {
        const { play, bar, v } = knobs, d = v.duration;
        play.firstChild.firstChild.setAttribute('d', v.ended ? PATHS.again : v.paused ? PATHS.play : PATHS.pause);
        play.setAttribute('aria-label', v.paused ? '再生' : '一時停止');
        bar.style.transform = `scaleX(${d > 0 && d < 1e8 ? Math.min(1, v.currentTime / d) : 1})`;
    };
    // Which of them is meant: the place counts, not what YouTube has lying there.
    const knob = (x, y) => {
        const r = knobs?.host.getBoundingClientRect(); if (!r?.width) return null;
        return y - r.top < 56 ? x - r.left < 56 ? 'play' : r.right - x < 56 ? 'close' : 'open' : 'open';
    };
    const work = what => {
        const v = knobs?.v, m = mini(); if (!v || !m) return;
        if (what === 'play') { if (v.paused) v.play().catch(() => {}); else v.pause(); }
        else if (what === 'close') { v.pause(); const b = m.querySelector('.ytp-miniplayer-close-button,#close,[aria-label*="閉じる"],[aria-label*="Close"]') ?? document.querySelector('ytd-miniplayer .ytp-miniplayer-close-button'); if (b) b.click(); else document.body.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true, composed: true })); }
        else if (!ask('grow')) wider();
    };
    // Back to the film's own page; YouTube has a button for it.
    const wider = () => {
        const b = document.querySelector('ytd-miniplayer .ytp-miniplayer-expand-watch-page-button,ytd-miniplayer .ytp-miniplayer-expand-button,ytd-miniplayer [aria-label*="開く"]');
        if (b) b.click(); else document.body.dispatchEvent(new KeyboardEvent('keydown', { key: 'i', code: 'KeyI', keyCode: 73, which: 73, bubbles: true, cancelable: true, composed: true }));
    };
    const hold = e => {
        if (!real(e)) return;
        const type = e.type;
        if (type === 'touchstart') {
            const p = e.touches[0], m = e.touches.length === 1 ? mini() : null;
            grab = m && e.composedPath().includes(m) ? { m, x: p.clientX, y: p.clientY, from: offset(m), moved: false, v: [0, 0], last: [p.clientX, p.clientY, performance.now()] } : null;
            if (grab) e.stopPropagation();
            return;
        }
        if (!grab) {
            if (knobs && /click|pointer|mouse/.test(type) && e.composedPath().includes(knobs.host.parentElement)) {
                e.stopPropagation(); if (e.cancelable) e.preventDefault();
                if (type === 'click' && performance.now() - dropped > 700) work(knob(e.clientX, e.clientY));
                return;
            }
            if (performance.now() - dropped < 500 && /click|pointer|mouse/.test(type) && mini()?.contains(e.target)) { e.stopPropagation(); if (e.cancelable) e.preventDefault(); }
            return;
        }
        // Clicks that come of a mere tap are YouTube's; everything else about this finger isn't.
        if (!/click|mouse/.test(type)) e.stopPropagation();
        if (type === 'touchmove') {
            if (e.cancelable) e.preventDefault();
            const p = e.touches[0], dx = p.clientX - grab.x, dy = p.clientY - grab.y, now = performance.now(), dt = Math.max(1, now - grab.last[2]);
            if (!grab.moved && Math.hypot(dx, dy) < (knobs && knob(grab.x, grab.y) !== 'open' ? 22 : 8)) return;
            grab.moved = true;
            grab.v = [0, 1].map(i => 0.6 * grab.v[i] + 0.4 * ([p.clientX, p.clientY][i] - grab.last[i]) / dt);
            grab.last = [p.clientX, p.clientY, now];
            shift(grab.m, grab.from[0] + dx, grab.from[1] + dy, 0);
        } else if (type === 'touchend' || type === 'touchcancel') {
            const g = grab;
            grab = null;
            if (!g.moved && (!knobs || type === 'touchcancel')) return;
            if (e.cancelable) e.preventDefault();
            dropped = performance.now();
            if (!g.moved) return work(knob(g.x, g.y));
            const r = g.m.getBoundingClientRect();
            corner = [r.left + r.width / 2 + g.v[0] * 160 > innerWidth / 2, r.top + r.height / 2 + g.v[1] * 160 > innerHeight / 2];
            keep(280);
            setTimeout(areas, 320);
        }
    };
    for (const n of ['touchstart', 'touchmove', 'touchend', 'touchcancel', 'pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mouseup', 'click']) addEventListener(n, hold, { capture: true, passive: false });

    // While a Short is watched the small player is out of sight and its film waits; back on the other
    // pages it is there again, at the same place, and goes on if it was playing.
    let waiting = null, played = -1e9;
    document.addEventListener('timeupdate', e => { if (e.target.closest?.('ytd-miniplayer') && !e.target.paused) played = performance.now(); }, true);
    const shorts = () => {
        const now = /^\/shorts(\/|$)/.test(location.pathname), root = document.documentElement;
        if (now !== root.hasAttribute('data-tsugi-shorts')) { dress(); root.toggleAttribute('data-tsugi-shorts', now); areas(); }
        if (now) {
            const v = document.querySelector('ytd-miniplayer video');
            if (v && waiting?.v !== v) waiting = { v, go: !v.paused || performance.now() - played < 700 };
            if (v && !v.paused) v.pause();
        } else if (waiting) {
            const { v, go } = waiting;
            waiting = null;
            if (go && v.isConnected && v.closest('ytd-miniplayer')) v.play().catch(() => {});
            keep(0);
        }
    };

    // Tsugi itself is told where a finger belongs to a film, so that pulling the page to load it anew
    // is out of the question from the first moment on, and, on the small one, moving the page as well.
    let told = '[]';
    const areas = () => {
        const out = [], add = (e, whole) => { const r = e?.getBoundingClientRect(); if (r && r.width > 60 && r.height > 40) out.push([whole, r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight].map(n => Math.round(n * 1000) / 1000)); };
        if (dock) add(dock.f, 1); else if (on()) { if (player?.isConnected) add(player, 0); } else if (!document.documentElement.hasAttribute('data-tsugi-shorts')) add(mini(), 1);
        // Where a page has columns or films that move by themselves, pulling down is never meant for all of it.
        if (split || document.documentElement.getAttribute('data-tsugi-film') === 'short') out.push([0, 0, 0, 1, 1]);
        const reels = document.documentElement.getAttribute('data-tsugi-film') === 'short' && !document.querySelector('ytd-shorts [visibility="ENGAGEMENT_PANEL_VISIBILITY_EXPANDED"]');
        let film = null;
        if (on() && !dock && !cover && player?.isConnected && player.hasAttribute(HERE)) {
            const r = player.getBoundingClientRect();
            if (r.width > 60 && r.height > 40) film = [...[r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight].map(n => Math.round(n * 1e5) / 1e5), Math.round((video?.videoWidth && video.videoHeight ? video.videoWidth / video.videoHeight : r.width / r.height) * 1000) / 1000];
        }
        const w = !film && !reels ? mini()?.querySelector('video')?.getBoundingClientRect() : null;
        const small = w ? [w.left / innerWidth, w.top / innerHeight, w.width / innerWidth, w.height / innerHeight].map(n => Math.round(n * 1e4) / 1e4) : null;
        const s = JSON.stringify([out, film, reels, small]);
        if (s !== told) { told = s; native.postMessage({ t: 'hands', at: out, film, reels, small }).catch(() => {}); }
    };
    // The page that is left for a film is kept by Tsugi as a picture, for the way back.
    addEventListener('pointerdown', e => {
        if (!real(e) || on() || document.documentElement.hasAttribute('data-tsugi-shorts')) return;
        if (e.composedPath().some(x => x instanceof HTMLAnchorElement && /\/(watch\?|shorts\/)/.test(x.href))) native.postMessage({ t: 'list' }).catch(() => {});
    }, { capture: true, passive: true });
    // Whether the page around has something to show where it will be seen.
    const painted = () => {
        let n = 0;
        for (const [x, y] of [[0.2, 0.25], [0.5, 0.25], [0.2, 0.5], [0.5, 0.5], [0.3, 0.75], [0.8, 0.3]]) {
            const e = document.elementFromPoint(innerWidth * x, innerHeight * y);
            if (e && e.closest('ytd-page-manager img,ytd-page-manager a,ytd-page-manager h1,ytd-page-manager h3,ytd-page-manager yt-formatted-string,ytd-page-manager [class*="etadata"],ytd-page-manager video,ytd-page-manager button')) n++;
        }
        return n > 1;
    };
    // The app sees nothing but one colour where the page should be. What Tsugi laid over it or changed
    // in it goes, and is put there anew; what it was like is said, in names only, for the diary.
    globalThis.tsugiMend = () => {
        const root = document.documentElement, f = document.querySelector('ytd-watch-flexy'), box = e => { const r = e?.getBoundingClientRect(); return r ? [r.left, r.top, r.width, r.height].map(Math.round).join() : '-'; };
        const marks = [...root.attributes].map(a => a.name).filter(n => n.startsWith('data-tsugi-')).map(n => n.slice(11)).join('+');
        const at = [[0.3, 0.3], [0.8, 0.5], [0.3, 0.8]].map(([x, y]) => { const e = document.elementFromPoint(innerWidth * x, innerHeight * y); return e ? e.localName + (e.id ? '#' + e.id.slice(0, 20) : '') : '-'; }).join('/');
        const how = `${location.pathname.split('/')[1].slice(0, 12)}、巻${Math.round(scrollY)}/${Math.round(document.body.scrollTop)}、印${marks}、点${at}、動画${box(document.querySelector('#movie_player'))}、面${box(f)}${f?.hasAttribute('hidden') ? '隠' : ''}、体${box(document.body)}、覆${cover ? 1 : 0}分${split ? 1 : 0}隅${dock ? 1 : 0}`;
        uncover();
        unsplit();
        for (const n of ['split', 'form', 'going', 'low', 'film']) root.removeAttribute(`data-tsugi-${n}`);
        for (const e of document.querySelectorAll('[data-tsugi-docked],[data-tsugi-full]')) { e.removeAttribute('data-tsugi-docked'); e.removeAttribute('data-tsugi-full'); }
        document.body.scrollTop = 0;
        if (on()) scrollTo(0, 0);
        refit(); all();
        return how.slice(0, 400);
    };
    globalThis.tsugiFilm = {
        // The player into iOS's full screen, or out of it. Tsugi has a picture of it over all that.
        async real(yes) {
            const is = () => !!document.fullscreenElement;
            if (is() === yes) return true;
            const wait = ms => new Promise(done => { const i = setInterval(() => { if (is() === yes) { clearInterval(i); clearTimeout(end); done(true); } }, 20), end = setTimeout(() => { clearInterval(i); done(false); }, ms); });
            if (yes) { show(false); if (!press('.ytp-fullscreen-button')) player?.requestFullscreen?.()?.catch?.(() => {}); } else document.exitFullscreen().catch(() => {});
            if (await wait(yes ? 700 : 1500)) return true;
            if (yes) { player?.requestFullscreen?.()?.catch?.(() => {}); return wait(700); }
            return false;
        },
        // The buttons stay as large as they are and crisp, though the film is shown k times as large.
        full(o) {
            filled = !!o;
            globalThis.tsugiFull = o || null;
            const host = ui?.host; if (!host) return;
            for (const k of ['left', 'top', 'right', 'bottom', 'width', 'height', 'transform', 'transformOrigin', 'willChange']) host.style[k] = '';
            player.toggleAttribute('data-tsugi-full', filled);
            if (o) {
                player.style.setProperty('--tsugi-k', String(o.k));
                Object.assign(host.style, { left: `${o.x}px`, top: `${o.y}px`, right: 'auto', bottom: 'auto', width: `${o.w * o.k}px`, height: `${o.h * o.k}px`, transform: `scale(${1 / o.k})`, transformOrigin: '0 0', willChange: 'transform' });
            }
            state(); tick();
        },
        // Into YouTube's own small player. Says where that is once it lies still and has the film.
        async small() {
            const f = frame(); if (!f) return null;
            show(false);
            const key = { key: 'i', code: 'KeyI', keyCode: 73, which: 73, bubbles: true, cancelable: true, composed: true };
            corner = [true, true];
            document.body.dispatchEvent(new KeyboardEvent('keydown', key));
            let last = '', bareLooks = 0;
            for (let i = 0; i < 70; i++) {
                await new Promise(r => setTimeout(r, 30));
                bare(); small(); keep(0);
                // The list must not come up cut to the shape of the film's page.
                if (!on()) divide();
                const m = mini(), v = m?.querySelector('video');
                if (!m) { if (i === 34 && on()) { lay(f); await new Promise(r => setTimeout(r, 340)); const r = f.getBoundingClientRect(); return [r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight]; } continue; }
                const r = v.getBoundingClientRect(), now = [r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight], s = now.map(n => n.toFixed(3)).join();
                if (s === last && v.readyState > 1 && (painted() || ++bareLooks > 34)) { footing(); areas(); return now; }
                last = s;
            }
            return null;
        },
        // From there back to its own page: where the film lies then.
        async grow() {
            wider();
            let last = '', since = 0;
            for (let i = 0; i < 90; i++) {
                await new Promise(r => setTimeout(r, 30));
                settle(); bare(); divide();
                const v = on() ? document.querySelector('#movie_player video') : null, r = v && player?.getBoundingClientRect();
                if (!r || r.width < 240 || !v.isConnected || v.closest('ytd-miniplayer')) continue;
                const now = [r.left / innerWidth, r.top / innerHeight, r.width / innerWidth, r.height / innerHeight], s = now.map(n => n.toFixed(3)).join();
                if (s !== last) { last = s; since = i; } else if (i - since > 4 && v.readyState > 1) { areas(); return now; }
            }
            return null;
        },
        quiet() { for (const v of document.querySelectorAll('ytd-shorts video')) v.pause(); },
    };
    let rolling = 0;
    addEventListener('scroll', () => { rolling ||= setTimeout(() => { rolling = 0; areas(); }, 90); }, { capture: true, passive: true });

    // ---- The next page before it is there ----

    // As the app does it: at once the film's place is black, the new title stands below it, and everything
    // else is there in outline, of the size and at the places it will have. Then comes the film, by itself,
    // and then, once, all the rest. Nothing of the film before is seen again, and nothing comes twice.
    const COVER = `
        :host{all:initial;position:fixed;left:0;right:0;bottom:0;z-index:2010;pointer-events:none;overflow:hidden}
        .p{position:absolute;inset:0;transform:translateY(100%);will-change:transform}
        .p.now{transform:none;animation:in .1s linear}@keyframes in{from{opacity:0}}
        .p.up{animation:up .26s cubic-bezier(.2,.8,.25,1) forwards}@keyframes up{to{transform:none}}
        .r{position:absolute;inset:0;background:var(--bg)}
        .r.away,.v.away{opacity:0;transition:opacity .14s}
        .r>*,.v{position:absolute}.v{background:#000}
        h1{margin:0;font:600 17px/24px -apple-system,system-ui,sans-serif;color:var(--fg);display:-webkit-box;-webkit-line-clamp:var(--lines,1);-webkit-box-orient:vertical;overflow:hidden}
        .g{background:var(--g)}`;
    let cover = null, usual = null;
    // Where everything stood on the last film's page that was looked at.
    const measure = () => {
        if (!split || split.open || dock || filled || document.fullscreenElement || !player?.isConnected) return;
        const at = e => { const r = e?.getBoundingClientRect(); return r && r.width > 3 && r.height > 3 ? [r.left, r.top, r.width, r.height] : null; };
        const v = at(player), h = at(split.title.querySelector('h1')), side = at(split.right);
        if (!v || !h || v[2] < 200) return;
        const row = [...split.title.querySelectorAll('#actions button')].map(at).filter(r => r && r[0] + r[2] < v[0] + v[2]).slice(0, 7), door = at(split.door), seg = [];
        // The two thumbs are one piece.
        for (const r of row) { const l = seg.at(-1); if (l && r[0] - (l[0] + l[2]) < 2 && Math.abs(l[1] - r[1]) < 2) l[2] = r[0] + r[2] - l[0]; else seg.push([...r]); }
        const pics = [...(split.right ?? split.below).querySelectorAll('yt-thumbnail-view-model,ytd-thumbnail')].map(at).filter(r => r && r[3] > 40);
        usual = { wide: innerWidth, high: innerHeight, v, h, side, row: seg, door, meta: at(split.meta), face: at(split.title.querySelector('#owner #avatar')), sub: at(split.title.querySelector('#owner #subscribe-button button,#owner #subscribe-button')), step: pics.length > 1 && pics[0][0] === pics[1][0] ? pics[1][1] - pics[0][1] : 0, pic: pics[0] ?? null };
    };
    // Not seen yet: as the page is going to be laid out (divide).
    const expected = () => {
        const two = innerWidth >= 1000, high = Math.max(200, innerHeight), side = two ? Math.round(Math.max(innerWidth * 0.313, innerWidth - (high - 246) * 16 / 9)) : 0;
        const w = innerWidth - side, y = Math.round(w * 9 / 16), pw = side ? side - 48 : innerWidth - 24;
        return { wide: innerWidth, high: innerHeight, v: [0, 0, w, y], h: [12, y + 12, w - 24, two ? 24 : 48], side: side ? [w, 0, side, high] : null, meta: [12, y + 39 + (two ? 0 : 24), w - 24, 18], face: [12, y + 68 + (two ? 0 : 24), 32, 32], sub: [w - 112, y + 66 + (two ? 0 : 24), 100, 36],
            row: [0, 1, 2, 3, 4].map(i => [12 + (i ? 138 + (i - 1) * 92 : 0), y + 112 + (two ? 0 : 24), i ? 84 : 130, 32]), door: [12, y + 156 + (two ? 0 : 24), w - 24, 66], step: 0, pic: [side ? w + 24 : 12, side ? 18 : y + 270, pw, Math.round(pw * 9 / 16)] };
    };
    const named = a => {
        const card = a.closest('ytd-rich-item-renderer,ytd-video-renderer,ytd-compact-video-renderer,yt-lockup-view-model,ytd-grid-video-renderer,ytd-playlist-video-renderer,ytd-playlist-panel-video-renderer') ?? a;
        const t = card.querySelector('#video-title,h3,.yt-lockup-metadata-view-model__title,.yt-lockup-metadata-view-model-wiz__title');
        return (t?.getAttribute('title') || t?.textContent || a.getAttribute('title') || '').replace(/\s+/g, ' ').trim().slice(0, 200);
    };
    const uncover = () => {
        if (!cover) return;
        const c = cover;
        cover = null;
        clearInterval(c.watch);
        document.documentElement.removeAttribute('data-tsugi-going');
        for (const e of [c.rest, c.hole]) e.classList.add('away');
        setTimeout(() => c.host.remove(), 160);
        areas();
    };
    globalThis.tsugiOpened = (a, id) => {
        if (!/^[\w-]{6,20}$/.test(id) || !document.body) return;
        measure();
        uncover();
        // What the picture says: its length, or that it is live now.
        const card = a.closest('ytd-rich-item-renderer,ytd-video-renderer,ytd-compact-video-renderer,yt-lockup-view-model,ytd-grid-video-renderer,ytd-playlist-panel-video-renderer') ?? a;
        const signs = [...card.querySelectorAll('.badge-style-type-live-now,.badge-style-type-live-now-alternate,ytd-thumbnail-overlay-time-status-renderer,yt-thumbnail-badge-view-model,.yt-badge-shape--thumbnail-live,.ytBadgeShapeThumbnailLive,.badge-shape-wiz__text,.ytBadgeShapeText,.yt-badge-shape__text')];
        if (signs.some(e => /badge.*live/i.test(e.className) || e.getAttribute('overlay-style') === 'LIVE' || /^\s*(ライブ(配信中)?|LIVE( NOW)?)\s*$/i.test(e.textContent))) kinds.set(id, true);
        else if (signs.some(e => /^\s*(\d+:)?\d{1,2}:\d\d\s*$/.test(e.textContent))) kinds.set(id, false);
        else kinds.delete(id);
        const again = on(), title = named(a), old = again ? video : document.querySelector('ytd-miniplayer video');
        const heading = () => document.querySelector('ytd-watch-flexy ytd-watch-metadata h1')?.textContent.replace(/\s+/g, ' ').trim() ?? '', before = heading();
        const list = () => [...document.querySelectorAll('ytd-watch-flexy #related a[href*="/watch?"]')].slice(0, 6).map(x => x.href).join(), listed = list();
        // It begins as high as the page does, behind the browser's bar as well.
        const lift = parseFloat(document.documentElement.style.getPropertyValue('--tsugi-lift')) || 0, top = -lift;
        const u = usual?.wide === innerWidth && usual.high === innerHeight ? usual : expected(), dark = paints();
        const host = el('div'), root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet();
        look.replaceSync(COVER); root.adoptedStyleSheets = [look];
        host.style.top = `${top}px`;
        const rest = el('div', 'r'), hole = el('div', 'v'), page = el('div', `p ${again || still() ? 'now' : 'up'}`, rest, hole);
        page.style.setProperty('--bg', dark ? '#0f0f0f' : '#fff'); page.style.setProperty('--fg', dark ? '#f1f1f1' : '#0f0f0f'); page.style.setProperty('--g', dark ? '#272727' : '#e9e9e9');
        const put = (e, x, y, w, h, round) => { Object.assign(e.style, { left: `${x}px`, top: `${y - top}px`, width: `${w}px`, height: h ? `${h}px` : '', borderRadius: round ? `${round}px` : '' }); return e; };
        const g = (r, round) => r && rest.append(put(el('div', 'g'), ...r, round));
        put(hole, ...u.v);
        if (title) { const t = put(el('h1', '', title), u.h[0], u.h[1], u.h[2]); t.style.setProperty('--lines', u.h[3] > 30 ? '2' : '1'); rest.append(t); }
        if (u.meta) g([u.meta[0], u.meta[1] + 4, Math.min(160, u.meta[2]), 10], 5);
        if (u.face) { g(u.face, 99); g([u.face[0] + u.face[2] + 12, u.face[1] + u.face[3] / 2 - 6, 150, 12], 6); }
        g(u.sub, 18); for (const r of u.row) g(r, 16);
        g(u.door, 12);
        // The list beside it, or below: pictures as large as they are going to be, and the lines under them.
        if (u.pic) {
            const [x, y, w, h] = u.pic, step = u.step || h + 92;
            for (let i = 0; i < 8 && y + i * step < innerHeight; i++) { const t = y + i * step; g([x, t, w, h], 12); g([x, t + h + 12, w * 0.86, 13], 6); g([x, t + h + 34, w * 0.5, 11], 6); }
        }
        root.append(page);
        document.documentElement.append(host);
        document.documentElement.setAttribute('data-tsugi-going', '');
        dress();
        show(false);
        // What played stops at once, as in the app.
        const was = old && !old.paused;
        if (was) old.pause();
        if (dock) grow();
        const from = location.href, since = performance.now();
        let there = 0, film = false, told = false, quiet = 0;
        const c = cover = { host, page, rest, hole, watch: setInterval(() => {
            if (cover !== c) return clearInterval(c.watch);
            const now = performance.now(), moved = location.href !== from, p = document.querySelector('#movie_player'), v = p?.querySelector('video');
            if (!moved) { if (now - since > 4000) { if (was) old.play().catch(() => {}); uncover(); } return; }
            if (!on()) return uncover();
            const h = heading();
            // The page speaks of this film now: by its title, or, where that isn't known, by any other than before.
            if (h && (title ? h === title : h !== before) || now - since > 3000 && h && h !== before) there ||= now;
            const playing = v && !v.paused && v.readyState > 2 && (v.currentSrc || v.srcObject) && !stale;
            // The film itself, as soon as it moves, whatever is still missing around it.
            if (!film && now - since > 240 && (playing || there && now - there > 2500)) {
                film = true;
                const r = p?.getBoundingClientRect();
                if (r?.width > 200) {
                    put(hole, r.left, r.top, r.width, r.height);
                    const [x, y, w, d] = [r.left, r.top - top, r.width, r.height];
                    rest.style.clipPath = `path(evenodd,"M0 0H${innerWidth}V${innerHeight - top}H0ZM${x} ${y}H${x + w}V${y + d}H${x}Z")`;
                }
                hole.classList.add('away');
                timed(id, 'film', now - since);
            }
            // The rest once all of it is the new film's, laid out, and at its place for two looks.
            if (!told && there && (again ? list() !== listed : list()) || there && now - there > 1400) { if (!told) { told = true; divide(); quiet = now; } }
            if (told && now - quiet > 60 && !c.shown) { c.shown = true; rest.classList.add('away'); timed(id, 'page', now - since); }
            if (film && c.shown || now - since > 8000) uncover();
        }, 40) };
    };
    // How long it took, for the diary: from the finger to the film, and to the page around it.
    const timed = (id, what, ms) => native.postMessage({ t: 'opened', what, ms: Math.round(ms) }).catch(() => {});

    // ---- The film's page, laid out as in the app ----
    // The film stands still. Below it, in as few lines as the app has: the title, how often it was
    // seen, the channel, the buttons, one comment. On the right the list, large; in a narrow room the
    // list goes on below. The description and the comments come up as a sheet over the list, with a
    // short bar to pull them down by. YouTube's elements stay where they are in the page, so that
    // everything in them goes on working: only their place on the screen and their size are others.

    const TALK = `
        :host{all:initial;display:block;font:14px/20px -apple-system,system-ui,sans-serif;color:var(--fg);-webkit-user-select:none}
        button{all:unset;box-sizing:border-box;cursor:pointer;-webkit-tap-highlight-color:transparent}
        .door{display:block;width:100%;background:var(--g);border-radius:12px;padding:10px 12px 12px;margin:0}
        .door:active,.head button:active,.meta:active{opacity:.6}
        b{font-weight:600}.n{opacity:.65;margin-left:8px;font-weight:400}
        .one{display:flex;gap:8px;align-items:flex-start;margin-top:8px}.one img{width:24px;height:24px;border-radius:50%;flex:none;background:var(--g)}.one img:not([src]){display:none}
        p{margin:2px 0 0;font-size:13px;line-height:18px;display:-webkit-box;-webkit-line-clamp:var(--lines,2);-webkit-box-orient:vertical;overflow:hidden}
        .meta{display:flex;width:100%;font-size:13px;line-height:18px;color:var(--fg);white-space:nowrap}.meta span{opacity:.65;overflow:hidden;text-overflow:ellipsis}.meta b{flex:none;margin-left:6px}
        .head{position:fixed;box-sizing:border-box;background:var(--bg);z-index:2006;touch-action:none;border-radius:14px 14px 0 0}
        .head::before{content:'';position:absolute;top:6px;left:50%;width:40px;height:4px;margin-left:-20px;border-radius:2px;background:var(--fg);opacity:.35}
        .top{display:flex;align-items:center;height:56px;padding:10px 4px 0 16px;box-sizing:border-box;font-size:17px}.top span{flex:1}
        .top button{width:44px;height:44px;display:grid;place-items:center}
        .sort{display:flex;gap:8px;padding:2px 16px 10px;height:44px;box-sizing:border-box}.sort:empty{display:none}
        .sort button{padding:0 12px;line-height:32px;height:32px;border-radius:8px;background:var(--g);font-weight:500}.sort button.now{background:var(--fg);color:var(--bg)}
        .say{position:fixed;display:none;flex-direction:column;align-items:center;gap:14px;padding:28px 20px;box-sizing:border-box;text-align:center;z-index:2006}
        .say.on{display:flex}.say button{background:var(--g);border-radius:18px;padding:8px 18px;font-weight:600;display:none}.say.stuck button{display:block}
        .say i{width:26px;height:26px;border-radius:50%;border:3px solid var(--g);border-top-color:var(--fg);animation:s .9s linear infinite}.say.stuck i{display:none}@keyframes s{to{transform:rotate(1turn)}}
        .parts{position:fixed;display:none;box-sizing:border-box;overflow:auto;overscroll-behavior:contain;padding:6px 0 28px;background:var(--bg);z-index:2005}.parts.on{display:block}
        .parts button{display:flex;width:100%;gap:12px;align-items:center;padding:8px 16px}.parts button.now{background:var(--g)}.parts img{width:40%;max-width:150px;aspect-ratio:16/9;object-fit:cover;border-radius:8px;flex:none;background:var(--g)}
        .parts span{min-width:0;font-weight:600;font-size:14px;line-height:19px;overflow-wrap:anywhere}.parts i{display:table;font-style:normal;margin-top:5px;padding:1px 5px;border-radius:4px;background:#3ea6ff2e;color:#3ea6ff;font-size:13px}
        .copy{position:fixed;display:none;box-sizing:border-box;overflow:auto;overscroll-behavior:contain;padding:4px 16px 28px;background:var(--bg);z-index:2005;-webkit-user-select:text}.copy.on{display:block}
        .copy a{color:#3ea6ff;text-decoration:none}.copy .c{display:flex;gap:12px;margin:0 0 18px}.copy .c img{width:32px;height:32px;border-radius:50%;flex:none}.copy .c small{opacity:.65;font-size:12px}.copy .c div{white-space:pre-wrap;overflow-wrap:anywhere;min-width:0}.copy .t{white-space:pre-wrap;overflow-wrap:anywhere}
        svg{width:22px;height:22px;fill:var(--fg)}`;
    let split = null, tried = false;
    const paints = () => {
        const c = [document.querySelector('ytd-app'), document.body, document.documentElement].map(x => x && getComputedStyle(x).backgroundColor.match(/[\d.]+/g)?.map(Number)).find(c => c && c[3] !== 0);
        return document.documentElement.hasAttribute('dark') || !!c && c[0] + c[1] + c[2] < 380;
    };
    const tint = e => { const d = paints(); for (const [k, v] of [['--bg', d ? '#0f0f0f' : '#fff'], ['--fg', d ? '#f1f1f1' : '#0f0f0f'], ['--g', d ? '#272727' : '#f2f2f2']]) if (e.style.getPropertyValue(k) !== v) e.style.setProperty(k, v); return d; };
    const childWith = (parent, inside) => [...parent.children].find(c => c === inside || c.contains(inside)) ?? null;
    const MARKS = ['left', 'below', 'right', 'talk', 'side', 'clear', 'force', 'word', 'acts-row', 'acts-list', 'else', 'about', 'many'];
    const unsplit = () => {
        if (!split) return;
        home();
        for (const n of MARKS) for (const e of document.querySelectorAll(`[data-tsugi-${n}]`)) e.removeAttribute(`data-tsugi-${n}`);
        for (const n of ['split', 'form']) document.documentElement.removeAttribute(`data-tsugi-${n}`);
        for (const e of [split.talk, split.about]) if (e) for (const s of ['left', 'top', 'width', 'height', 'translate', 'transition']) e.style[s] = '';
        if (split.top) split.top.style.minHeight = '';
        split.door.remove(); split.head.remove(); split.meta.remove();
        split = null;
        setTimeout(() => refit());
    };
    // Where the comments were before they had to be taken out of their place.
    const home = () => { if (split?.home) { split.home.replaceWith(split.talk); split.home = null; } };
    // WebKit sends no click when the page changes under the finger, and YouTube's always does. The finger
    // leaving the key is enough, and what may still come after it isn't another press.
    const quick = (key, f) => {
        let at = null, done = -1e9;
        key.addEventListener('touchstart', e => { const p = e.touches[0]; at = real(e) && e.touches.length === 1 ? { x: p.clientX, y: p.clientY } : null; }, { passive: true });
        key.addEventListener('touchmove', e => { const p = e.touches[0]; if (at && Math.hypot(p.clientX - at.x, p.clientY - at.y) > 10) at = null; }, { passive: true });
        key.addEventListener('touchcancel', () => { at = null; });
        key.addEventListener('touchend', e => { if (!at) return; at = null; done = performance.now(); if (e.cancelable) e.preventDefault(); e.stopPropagation(); f(); }, { passive: false });
        key.addEventListener('click', e => { if (!real(e)) return; e.preventDefault(); e.stopPropagation(); if (performance.now() - done > 700) f(); });
    };
    const divide = () => {
        const flexy = document.querySelector('ytd-watch-flexy'), title = flexy?.querySelector('ytd-watch-metadata'), film = flexy?.querySelector('#movie_player');
        if (!on() || !film || !title || !title.offsetHeight || document.fullscreenElement) return unsplit();
        if (flexy.hasAttribute('theater') && !tried) { tried = true; press('.ytp-size-button'); return; }
        const left = title.closest('#primary-inner') ?? title.closest('#primary');
        const below = left && childWith(left, title), top = left && childWith(left, film);
        // Built in another way than it's known: then the page stays one piece.
        if (!below || !top || below === top || flexy.hasAttribute('theater')) return unsplit();
        const right = [...flexy.querySelectorAll('#secondary')].find(e => e.offsetWidth > 100 && !left.contains(e)) ?? null;
        const talk = split?.home ? split.talk : flexy.querySelector('ytd-comments#comments,ytd-comments');
        const about = title.querySelector('#description'), was = !split;
        if (!split) {
            const make = cls => { const host = el('div'), root = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet(); look.replaceSync(TALK); root.adoptedStyleSheets = [look]; host.className = cls; return [host, root]; };
            const [door, dr] = make('tsugi-door'), [head, hr] = make('tsugi-head'), [meta, mr] = make('tsugi-meta');
            const b = el('button', 'door', el('b', '', 'コメント'), el('span', 'n'), el('div', 'one', el('img'), el('p')));
            b.setAttribute('aria-label', 'コメントを開く'); quick(b, () => talkTo('talk'));
            const x = el('button', '', icon(PATHS.close)); x.setAttribute('aria-label', '閉じる'); quick(x, () => away());
            const sort = el('div', 'sort'), h = el('div', 'head', el('div', 'top', el('span', '', el('b', '', 'コメント'), el('span', 'n')), x), sort);
            const again = el('button', '', 'もう一度読み込む'), say = el('div', 'say', el('i'), el('span'), again), copy = el('div', 'copy'), list = el('div', 'parts');
            quick(again, () => { split.since = performance.now(); if (split.tries++) location.assign(`/watch?v=${vid()}&t=${Math.floor(video?.currentTime || 0)}s`); else { kick(); lie(); } });
            const m = el('button', 'meta', el('span'), el('b', '', '…その他'));
            m.setAttribute('aria-label', '概要を開く'); quick(m, () => talkTo('about'));
            dr.append(b); hr.append(h, copy, list, say); mr.append(m);
            split = { door, head, meta, m, b, h, sort, say, copy, parts: list, open: '', id: '', tries: 0, since: 0 };
            document.documentElement.append(head);
            scrollTo(0, 0);
        }
        Object.assign(split, { left, below, right, talk, about, top, title });
        const mark = (e, n, v = '') => { if (e && e.getAttribute(`data-tsugi-${n}`) !== v) e.setAttribute(`data-tsugi-${n}`, v); };
        mark(document.documentElement, 'split', split.open ? 'talk' : 'on');
        mark(document.documentElement, 'form', right ? 'wide' : innerWidth > 500 ? 'tall' : 'slim');
        // YouTube's outermost part may hang on the upper edge of the page, which goes up behind the bar now.
        const app = document.querySelector('ytd-app');
        if (app) document.documentElement.toggleAttribute('data-tsugi-low', getComputedStyle(app).position === 'absolute');
        mark(left, 'left'); mark(below, 'below'); mark(right, 'right'); mark(left.closest('#primary') ?? left, 'side'); mark(about, 'about');
        // The room for the words below the film is kept free, whatever the shape of the window.
        const ends = Math.max(0, left.getBoundingClientRect().top + scrollY), high = Math.max(200, innerHeight - ends);
        ground('--tsugi-high', `${Math.round(high)}px`);
        ground('--tsugi-side', `${Math.round(Math.max(innerWidth * 0.313, innerWidth - (high - 246) * 16 / 9))}px`);
        const dark = tint(split.door); tint(split.head); tint(split.meta);
        ground('--tsugi-bg', dark ? '#0f0f0f' : '#fff');
        // The room kept for the film may be smaller than the film: the title then lay behind it.
        if (!dock) {
            const f = film.getBoundingClientRect().height, r = top.getBoundingClientRect();
            if (f > 100 && (film.getBoundingClientRect().bottom > r.bottom + 1 || split.top?.style.minHeight)) { const v = `${Math.round(f)}px`; if (top.style.minHeight !== v) top.style.minHeight = v; }
        } else if (top.style.minHeight) top.style.minHeight = '';
        const after = childWith(below, title);
        if (split.door.previousSibling !== after) after.after(split.door);
        split.door.style.display = talk ? 'block' : 'none';
        const h1 = title.querySelector('#title') ?? title.querySelector('h1');
        if (h1 && split.meta.previousSibling !== h1) h1.after(split.meta);
        for (const c of below.children) if (c !== after && c !== split.door && c !== talk && !c.contains(talk ?? null) && !c.querySelector('#related,yt-lockup-view-model,ytd-compact-video-renderer') && c.id !== 'related' && !c.hasAttribute('data-tsugi-else')) c.setAttribute('data-tsugi-else', '');
        words();
        const id = new URLSearchParams(location.search).get('v') ?? '';
        if (id !== split.id) {
            Object.assign(split, { id, open: '', from: performance.now(), tries: 0, told: false, way: 0 });
            split.copy.className = 'copy';
            for (const e of [right, talk, below]) if (e) e.scrollTop = 0;
            for (const e of document.querySelectorAll('[data-tsugi-force]')) e.removeAttribute('data-tsugi-force');
        }
        // It opens at the title, whatever YouTube scrolls to while it is being put together.
        if (performance.now() - split.from < 4000 && !(fingerAt > split.from) && below.scrollTop) below.scrollTop = 0;
        lie();
        tell();
        if (right) {
            // What doesn't fit gives up a line of the comment first; then it can be scrolled after all.
            const over = below.scrollHeight - below.clientHeight, lines = split.door.style.getPropertyValue('--lines') || '2';
            if (over > 1 && lines === '2') split.door.style.setProperty('--lines', '1');
            below.toggleAttribute('data-tsugi-loose', over > 1 && lines === '1');
        } else { split.door.style.setProperty('--lines', '2'); below.toggleAttribute('data-tsugi-loose', true); }
        if (was) setTimeout(() => refit());
    };
    // YouTube shows most buttons without a word where there is little room. The app never does.
    const WORDS = [[/^(共有|Share)/i, '共有'], [/保存|Save/i, '保存'], [/^(質問|Ask)/i, '質問する'], [/オフライン|ダウンロード|Download/i, 'オフライン'], [/クリップ|Clip/i, 'クリップ'], [/Thanks|サンクス/i, 'Thanks'], [/報告|Report/i, '報告'], [/リミックス|Remix/i, 'リミックス'], [/ハイプ|Hype/i, 'ハイプ']];
    const words = () => {
        const row = split.title.querySelector('#actions'); if (!row) return;
        const menu = row.querySelector('#menu ytd-menu-renderer,ytd-menu-renderer') ?? row;
        for (const [e, n] of [[row, 'acts-row'], [menu, 'acts-list']]) if (!e.hasAttribute(`data-tsugi-${n}`)) e.setAttribute(`data-tsugi-${n}`, '');
        for (const b of row.querySelectorAll('button[aria-label]')) {
            const said = b.textContent.trim(), w = said ? '' : WORDS.find(([k]) => k.test(b.getAttribute('aria-label')))?.[1] ?? '';
            if ((b.getAttribute('data-tsugi-word') ?? '') !== w) { if (w) b.setAttribute('data-tsugi-word', w); else b.removeAttribute('data-tsugi-word'); }
        }
        const info = split.about?.querySelector('#info,ytd-watch-info-text #info,#info-container');
        const tags = [...split.about?.querySelectorAll('#info a[href^="/hashtag/"],#super-title a,a[href^="/hashtag/"]') ?? []].slice(0, 2).map(a => a.textContent.trim());
        // Only the number, as in the app: "93.6万".
        const many = split.title.querySelector('#owner-sub-count'), n = many?.textContent.match(/[\d.,]+\s*[万億千KMB]?/i)?.[0].replace(/\s/g, '') ?? '';
        if (many && (many.getAttribute('data-tsugi-many') ?? '') !== n) { if (n) many.setAttribute('data-tsugi-many', n); else many.removeAttribute('data-tsugi-many'); }
        // Out of sight it has no text as it would be seen, only the one it holds.
        const said = [(info?.innerText || info?.textContent || split.about?.querySelector('b')?.textContent || '').replace(/\s+/g, ' ').trim().split(/ (?=#)/)[0].slice(0, 80), ...tags].filter(Boolean).join('  '), at = split.m.firstChild;
        if (at.textContent !== said) at.textContent = said;
    };
    // Over the list, or, with one column, over everything below the film.
    const lie = () => {
        const { head, h, open, right, below, about, talk, say, copy } = split, q = (right ?? below).getBoundingClientRect();
        // The list goes on up behind the browser's bar. What lies over it begins where the bar ends.
        const r = { left: q.left, top: Math.max(0, q.top), width: q.width };
        head.style.display = open ? 'block' : 'none';
        split.parts.className = open === 'parts' ? 'parts on' : 'parts';
        const mark = (e, v) => { if (e && e.getAttribute('data-tsugi-talk') !== v) { if (v) e.setAttribute('data-tsugi-talk', v); else if (e.hasAttribute('data-tsugi-talk')) { e.removeAttribute('data-tsugi-talk'); for (const s of ['left', 'top', 'width', 'height']) e.style[s] = ''; } } };
        mark(talk, open === 'talk' ? 'open' : 'shut'); mark(about, open === 'about' ? 'open' : null);
        const me = open === 'about' ? about : talk;
        if (!open) { say.className = 'say'; copy.className = 'copy'; for (const e of document.querySelectorAll('[data-tsugi-clear]')) e.removeAttribute('data-tsugi-clear'); split.ox = split.oy = 0; }
        else {
            h.querySelector('b').textContent = open === 'about' ? '概要' : open === 'parts' ? 'チャプター' : 'コメント';
            h.querySelector('.n').style.display = open === 'talk' ? '' : 'none';
            sorts();
        }
        if (open === 'parts') {
            const sign = `${parts.id} ${parts.list.length}`, list = split.parts;
            if (list.tsugiSign !== sign) {
                list.tsugiSign = sign;
                list.replaceChildren(...parts.list.map(x => {
                    const pic = el('img'); if (x.pic) { pic.loading = 'lazy'; pic.src = x.pic; }
                    const b = el('button', '', pic, el('span', '', x.name, el('i', '', clock(x.at))));
                    quick(b, () => { if (video) { video.currentTime = x.at + 0.01; tick(); lit(); if (split.right == null) away(); } });
                    return b;
                }));
            }
            lit();
            Object.assign(h.style, { left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px` });
            const d = h.offsetHeight || 56;
            Object.assign(list.style, { left: `${r.left}px`, top: `${r.top + d}px`, width: `${r.width}px`, height: `${Math.max(80, innerHeight - r.top - d)}px` });
            say.className = 'say'; copy.className = 'copy';
            return;
        }
        if (!me) return;
        const deep = open ? h.offsetHeight || 56 : 0;
        const want = { left: r.left, top: r.top + deep, width: r.width, height: Math.max(80, innerHeight - r.top - deep) };
        Object.assign(h.style, { left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px` });
        const set = (x, y) => { const s = { left: `${Math.round(x)}px`, top: `${Math.round(y)}px`, width: `${Math.round(want.width)}px`, height: `${Math.round(want.height)}px` }; for (const k in s) if (me.style[k] !== s[k]) me.style[k] = s[k]; };
        if (split.pulled) return;
        set(want.left + (split.ox ?? 0), want.top + (split.oy ?? 0));
        // A box around it may shift what is fixed; what is measured counts.
        const off = split.rising ? 0 : 1, got = me.getBoundingClientRect();
        if (off && (Math.abs(got.left - want.left) > 1.5 || Math.abs(got.top - want.top) > 1.5)) { split.ox = (split.ox ?? 0) + want.left - got.left; split.oy = (split.oy ?? 0) + want.top - got.top; set(want.left + split.ox, want.top + split.oy); }
        for (const e of [say, copy]) Object.assign(e.style, { left: `${want.left}px`, top: `${want.top}px`, width: `${want.width}px` });
        copy.style.height = `${want.height}px`;
        if (!open || cover || split.rising) return;
        // Whether anything of it is to be seen is asked of the screen, at a dozen places, not of the
        // page: it was there more than once without a word of it being drawn.
        const parts = open === 'talk' ? 'ytd-comment-thread-renderer,ytd-comment-view-model,ytd-comments-header-renderer,ytd-message-renderer,ytd-comment-simplebox-renderer' : '#snippet,#expanded,#plain-snippet-text,ytd-text-inline-expander,ytd-watch-info-text,ytd-structured-description-content-renderer,yt-attributed-string,p,b,a,div';
        const n = open === 'talk' ? me.querySelectorAll('ytd-comment-thread-renderer').length || me.querySelectorAll('#content-text').length : me.textContent.trim().length;
        const now = performance.now(), late = now - split.since;
        const seen = () => {
            for (const k of [0.06, 0.14, 0.24, 0.36, 0.5, 0.68]) for (const j of [0.14, 0.4]) {
                const e = document.elementFromPoint(want.left + want.width * j, want.top + want.height * k);
                if (!e || e === me || !me.contains(e)) continue;
                const p = e.closest(parts);
                if (p && p !== me && me.contains(p) && (!p.checkVisibility || p.checkVisibility({ contentVisibilityAuto: true, opacityProperty: true, visibilityProperty: true }))) return true;
            }
            return false;
        };
        let shown = n > 0 && seen();
        if (n > 0 && !shown) {
            // First the boxes around it are kept from cutting it off, then everything in it is told to be
            // seen, then it is taken out of them; and if all that is of no use, its words are copied.
            const steps = [
                () => { for (let e = me.parentElement; e; e = e.parentElement) e.setAttribute('data-tsugi-clear', ''); split.ox = split.oy = 0; set(want.left, want.top); },
                () => me.setAttribute('data-tsugi-force', ''),
                () => { me.scrollTop = 1; me.scrollTop = 0; refit(); },
                () => {
                    if (open !== 'talk' || split.home) return;
                    split.home = document.createComment('');
                    talk.before(split.home);
                    (document.querySelector('ytd-app') ?? document.body).append(talk);
                    if (!seen()) document.documentElement.append(talk);
                },
                () => copied(me, open),
            ];
            while (!shown && (split.way ?? 0) < steps.length) { steps[split.way ?? 0](); split.way = (split.way ?? 0) + 1; shown = split.way < steps.length ? seen() : true; }
            if (split.way >= steps.length) { copied(me, open); shown = true; }
        }
        if (open !== 'talk') { say.className = 'say'; return; }
        // Something is always said: that they are on their way, or that they don't come.
        const note = [...me.querySelectorAll('ytd-message-renderer,#message')].some(e => e.offsetHeight && e.textContent.trim());
        if (!n && !note && late > 3500 && !split.kicked) { split.kicked = true; kick(); }
        const stuck = late > 10000;
        say.className = n || note ? 'say' : stuck ? 'say on stuck' : 'say on';
        say.querySelector('span').textContent = stuck ? 'コメントが届きません' : 'コメントを読み込んでいます';
        if (!split.told && (n || note || stuck) && late > 900) { split.told = true; native.postMessage({ t: 'talk', way: split.way ?? 0, n: note && !n ? -1 : n, late: Math.round(late / 1000), again: !!split.kicked }).catch(() => {}); }
    };
    // The words themselves, laid out by Tsugi. Only for when YouTube's own can't be brought to the screen.
    const copied = (me, open) => {
        const c = split.copy, all = open === 'talk' ? [...me.querySelectorAll('ytd-comment-thread-renderer')].slice(0, 200) : [], sign = `${split.id} ${open} ${open === 'talk' ? all.length : me.textContent.length}`;
        c.className = 'copy on';
        if (c.tsugiSign === sign) return;
        c.tsugiSign = sign;
        const text = (e, q) => e.querySelector(q)?.textContent.replace(/\s+/g, ' ').trim() ?? '';
        if (open === 'talk') c.replaceChildren(...all.map(t => {
            const img = el('img'), src = t.querySelector('#author-thumbnail img,yt-img-shadow img')?.src;
            if (/^https:\/\/[\w.-]+\.(ggpht|googleusercontent)\.com\//.test(src ?? '')) img.src = src;
            return el('div', 'c', img, el('div', '', el('small', '', `${text(t, '#author-text')}  ${text(t, '#published-time-text')}`), el('div', '', t.querySelector('#content-text')?.innerText ?? ''), el('small', '', text(t, '#vote-count-middle') && `高評価 ${text(t, '#vote-count-middle')}`)));
        })); else {
            const box = el('div', 't'), from = me.querySelector('#expanded,#attributed-snippet-text,#plain-snippet-text') ?? me;
            const walk = (e, to) => { for (const x of e.childNodes) { if (x.nodeType === 3) to.append(x.data); else if (x.nodeType === 1 && !/^(STYLE|SCRIPT|TEMPLATE|SVG|BUTTON)$/i.test(x.tagName)) { if (x.tagName === 'A' && /^https?:/.test(x.href)) { const a = el('a', '', x.textContent); a.href = x.href; a.addEventListener('click', v => { if (!real(v)) return; v.preventDefault(); x.click(); }); to.append(a); } else if (x.tagName === 'BR') to.append('\n'); else walk(x, to); } } };
            walk(from, box); c.replaceChildren(box);
        }
    };
    // What YouTube can sort them by, as buttons, as in the app.
    const sorts = () => {
        const { sort, talk, open } = split, all = open === 'talk' ? [...talk?.querySelectorAll('#sort-menu tp-yt-paper-listbox a,#sort-menu a.yt-dropdown-menu,#sort-menu [role="option"]') ?? []] : [];
        const names = all.map(a => (a.querySelector('.item')?.textContent ?? a.textContent).replace(/\s+/g, ' ').trim().replace(/^(評価順|Top comments|Top)$/i, '人気順').slice(0, 12)), now = all.findIndex(a => a.matches('.iron-selected,[aria-selected="true"]') || a.querySelector('.iron-selected'));
        const sign = names.join() + now;
        if (sort.tsugiSign === sign) return;
        sort.tsugiSign = sign;
        sort.replaceChildren(...all.map((a, i) => { const b = el('button', i === now ? 'now' : '', names[i]); quick(b, () => { for (const o of sort.children) o.className = o === b ? 'now' : ''; talk.scrollTop = 0; a.click(); }); return b; }));
        talk?.toggleAttribute('data-tsugi-sorted', all.length > 1);
    };
    // YouTube fetches the comments when their place comes into sight. That is told to it anew.
    const kick = () => {
        const talk = split?.talk; if (!talk) return;
        for (const c of talk.querySelectorAll('ytd-continuation-item-renderer')) { c.style.setProperty('display', 'none', 'important'); setTimeout(() => c.style.removeProperty('display'), 80); }
        talk.scrollTop = 1;
        setTimeout(() => { talk.scrollTop = 0; for (const e of [window, document, talk]) e.dispatchEvent(new Event('scroll')); refit(); }, 160);
    };
    const tell = () => {
        const { talk, b, h } = split;
        const n = (talk?.querySelector('#count')?.textContent.match(/[\d,.]+\s*[万億KMk]?/) ?? [''])[0].trim();
        const first = talk?.querySelector('ytd-comment-thread-renderer'), one = (first ?? talk)?.querySelector('#content-text')?.textContent.replace(/\s+/g, ' ').trim().slice(0, 160) ?? '';
        for (const e of [b.querySelector('.n'), h.querySelector('.n')]) if (e.textContent !== n) e.textContent = n;
        const p = b.querySelector('p'), i = b.querySelector('img'), src = first?.querySelector('#author-thumbnail img')?.src ?? '';
        if (p.textContent !== one) { p.textContent = one; b.querySelector('.one').style.display = one ? '' : 'none'; }
        if (/^https:\/\/[\w.-]+\.(ggpht|googleusercontent)\.com\//.test(src) && i.src !== src) i.src = src;
    };
    // The sheet and what is in it move as one.
    const sheets = () => split ? [split.h, split.say, split.copy, split.open === 'parts' ? split.parts : split.open === 'about' ? split.about : split.talk].filter(Boolean) : [];
    const heave = (y, ms = 0) => { for (const e of sheets()) { e.style.setProperty('transition', ms && !still() ? `translate ${ms}ms cubic-bezier(.2,.8,.25,1)` : 'none', 'important'); e.style.setProperty('translate', y ? `0 ${Math.round(y)}px` : 'none', 'important'); } };
    const settled = () => { for (const e of sheets()) { e.style.removeProperty('transition'); e.style.removeProperty('translate'); } };
    // As YouTube had it: nothing stays open below the film.
    const fold = () => {
        const about = split.about, c = about?.isConnected && about.querySelector('#collapse');
        if (c && split.opened) c.click();
        split.opened = false;
    };
    const talkTo = open => {
        if (!split) return;
        open = open === true ? 'talk' : open || '';
        const was = split.open;
        if (was === open) return;
        settled();
        if (was === 'about') fold();
        Object.assign(split, { open, since: performance.now(), kicked: false, tries: 0, told: open !== 'talk', way: 0, pulled: false, rising: !!open && !was && !still() });
        split.copy.className = 'copy';
        if (open) split.ox = split.oy = 0;
        divide();
        if (split?.rising) {
            heave(innerHeight - split.h.getBoundingClientRect().top);
            void split.h.offsetWidth;
            heave(0, 260);
            setTimeout(() => { if (split?.rising) { split.rising = false; settled(); divide(); } }, 280);
        }
        if (open === 'about') { split.about.scrollTop = 0; setTimeout(() => { const x = split?.open === 'about' && split.about?.querySelector('#expand'); if (x) { split.opened = true; x.click(); } }, still() ? 60 : 200); }
        for (const ms of [420, 900, 1600]) setTimeout(() => { if (split?.open === open) divide(); }, ms);
    };
    // Down and out of sight; what was below it has been there all the time.
    const away = (ms = 220) => {
        if (!split?.open) return;
        if (still()) return talkTo('');
        const me = split.open;
        split.pulled = true;
        heave(innerHeight - split.h.offsetTop, ms);
        setTimeout(() => { if (split?.open === me) { split.pulled = false; talkTo(''); } }, ms);
    };
    let drag = null;
    addEventListener('touchstart', e => {
        drag = null;
        if (!split?.open || e.touches.length !== 1 || !real(e)) return;
        const path = e.composedPath(), me = split.open === 'parts' ? split.parts : split.open === 'about' ? split.about : split.talk, top = path.includes(split.h), box = path.includes(split.copy) ? split.copy : path.includes(me) ? me : null;
        if (top || box) drag = { x: e.touches[0].clientX, y: e.touches[0].clientY, top, box, on: false, dy: 0, v: 0, at: performance.now() };
    }, { capture: true, passive: true });
    addEventListener('touchmove', e => {
        const s = drag; if (!s) return;
        const p = e.touches[0], dx = p.clientX - s.x, dy = p.clientY - s.y, now = performance.now();
        if (!s.on) {
            if (Math.hypot(dx, dy) < 5) { if (dy > 0 && s.box && s.box.scrollTop <= 0 && e.cancelable) e.preventDefault(); return; }
            // Reading goes before shutting: only from its very top the words pull the sheet along.
            if (Math.abs(dx) > Math.abs(dy) || !s.top && (dy < 0 || s.box.scrollTop > 0)) { drag = null; return; }
            s.on = true; split.pulled = true; s.y = p.clientY;
            return;
        }
        if (e.cancelable) e.preventDefault();
        s.v = 0.6 * s.v + 0.4 * (dy - s.dy) / Math.max(1, now - s.at); s.at = now; s.dy = dy;
        heave(dy > 0 ? dy : dy / 8);
    }, { capture: true, passive: false });
    for (const n of ['touchend', 'touchcancel']) addEventListener(n, e => {
        const s = drag; drag = null;
        if (!s?.on || !split) return;
        if (e.cancelable) e.preventDefault();
        if (n === 'touchend' && (s.v > 0.5 || s.dy > 110 && s.v > -0.2)) return away(Math.max(110, Math.min(240, (innerHeight - s.dy) / Math.max(1.4, s.v))));
        heave(0, 220);
        setTimeout(() => { if (split && !drag) { split.pulled = false; settled(); } }, 240);
    }, { capture: true, passive: false });
    // The subjects above the list come when it is pulled down at its top, as in the app.
    let list = null;
    addEventListener('touchstart', e => { const r = split?.right; list = r && r.scrollTop <= 1 && e.composedPath().includes(r) ? { r, y: e.touches[0].clientY } : null; }, { capture: true, passive: true });
    addEventListener('touchmove', e => { if (list && e.touches[0].clientY - list.y > 50) { list.r.setAttribute('data-tsugi-tags', ''); list = null; } }, { capture: true, passive: true });
    let paned = false;
    // In a pane of its own width YouTube's front page gets as many columns as have room.
    const columns = () => {
        // On the whole width three, as in the app; in a narrow place as many as can still be read.
        const d = document.documentElement, n = String(innerWidth >= 860 ? innerWidth >= 1560 ? 4 : 3 : Math.max(1, Math.floor(innerWidth / 300)));
        d.toggleAttribute('data-tsugi-home', location.pathname === '/');
        const k = String(Math.max(2, Math.min(7, Math.round(innerWidth / 196))));
        if (d.style.getPropertyValue('--tsugi-shorts') !== k) d.style.setProperty('--tsugi-shorts', k);
        if (d.getAttribute('data-tsugi-cols') === n) return;
        if (n) { d.setAttribute('data-tsugi-cols', n); d.style.setProperty('--tsugi-cols', n); } else { d.removeAttribute('data-tsugi-cols'); d.style.removeProperty('--tsugi-cols'); }
    };
    globalThis.tsugiTalk = open => talkTo(open);
    globalThis.tsugiPaned = (on, w = 0) => { wide = w; if (document.documentElement.getAttribute('data-tsugi-film') === 'short') { fit(); pin(); } if (on === paned) return columns(); paned = on; document.documentElement.toggleAttribute('data-tsugi-paned', on); row(); columns(); divide(); };
    // The title opens the description, as in the app, and as soon as the finger leaves it.
    const onTitle = e => {
        if (!real(e) || !split) return false;
        const h1 = split.title.querySelector('#title,h1'), path = e.composedPath();
        return !!h1 && path.includes(h1) && !path.some(x => x instanceof HTMLAnchorElement);
    };
    let headed = null, headedAt = -1e9;
    addEventListener('touchstart', e => { headed = e.touches.length === 1 && onTitle(e) ? { x: e.touches[0].clientX, y: e.touches[0].clientY } : null; }, { capture: true, passive: true });
    addEventListener('touchmove', e => { if (headed && Math.hypot(e.touches[0].clientX - headed.x, e.touches[0].clientY - headed.y) > 10) headed = null; }, { capture: true, passive: true });
    addEventListener('touchcancel', () => { headed = null; }, true);
    addEventListener('touchend', e => { if (!headed) return; headed = null; headedAt = performance.now(); if (e.cancelable) e.preventDefault(); talkTo('about'); }, { capture: true, passive: false });
    addEventListener('click', e => { if (!onTitle(e)) return; e.preventDefault(); if (performance.now() - headedAt > 700) talkTo('about'); }, true);

    // ---- The list anew, without the page ----

    // YouTube has a way of its own of pulling the page down, with a round mark on the pictures. Tsugi
    // has one already, so YouTube doesn't hear of a finger that pulls down at the very top.
    let topmost = null;
    addEventListener('touchstart', e => { topmost = real(e) && e.touches.length === 1 && scrollY <= 1 ? { x: e.touches[0].clientX, y: e.touches[0].clientY, down: null } : null; }, { capture: true, passive: true });
    addEventListener('touchmove', e => {
        if (!topmost || !real(e)) return;
        const dx = e.touches[0].clientX - topmost.x, dy = e.touches[0].clientY - topmost.y;
        if (topmost.down === null && Math.hypot(dx, dy) > 3) { topmost.down = dy > Math.abs(dx); if (topmost.down) for (const ms of [30, 90, 200, 400, 800]) setTimeout(round, ms); }
        if (topmost.down) e.stopPropagation();
    }, { capture: true, passive: true });
    addEventListener('pointermove', e => { if (topmost?.down && e.pointerType === 'touch') e.stopPropagation(); }, { capture: true, passive: true });
    // Should the mark come all the same: a small round thing with an arrow in it, over the pictures.
    // In a pane it may stand beside the middle, and it may be left standing there.
    const round = () => {
        if (on() || scrollY > 300) return;
        for (const y of [60, 84, 108, 132, 160, 200, 240]) for (const x of [0, -24, 24]) for (let e = document.elementFromPoint(innerWidth / 2 + x, y); e && e !== document.body; e = e.parentElement) {
            const q = e.getBoundingClientRect(), c = getComputedStyle(e);
            if (q.width < 28 || q.width > 72 || Math.abs(q.width - q.height) > 3 || !/fixed|absolute/.test(c.position) || parseFloat(c.borderTopLeftRadius) < q.width * 0.3 || !e.querySelector('svg,yt-icon') || e.closest('a,button,#masthead-container,#movie_player')) continue;
            e.setAttribute('data-tsugi-round', '');
            native.postMessage({ t: 'round', name: `${e.localName}#${e.id}.${[...e.classList].join('.')}`.slice(0, 120) }).catch(() => {});
            return;
        }
    };
    const cards = () => [...document.querySelectorAll('ytd-page-manager>:not([hidden]) :is(ytd-rich-item-renderer,ytd-grid-video-renderer,ytd-video-renderer,ytd-playlist-video-renderer) a[href*="/watch?v="]')].filter(a => a.offsetParent).slice(0, 12).map(a => a.href.match(/v=([\w-]+)/)?.[1]).filter((x, i, all) => x && x !== all[i - 1]).slice(0, 6);
    globalThis.tsugiFresh = {
        // What stays as it is and goes on: the row on top and the small player.
        stays() {
            if (on() || document.documentElement.hasAttribute('data-tsugi-shorts')) return null;
            if (!entry()) return null;
            const top = document.querySelector('#masthead-container')?.getBoundingClientRect(), m = mini()?.getBoundingClientRect();
            const chips = document.querySelector('ytd-page-manager>:not([hidden]) ytd-feed-filter-chip-bar-renderer')?.getBoundingClientRect(), side = document.querySelector('ytd-mini-guide-renderer,#guide-content')?.getBoundingClientRect();
            const low = Math.max(0, top?.bottom ?? 0, chips?.height && chips.top < 120 ? chips.bottom : 0);
            return { top: low / innerWidth, left: side?.width && side.left >= 0 && side.width < innerWidth * 0.3 ? side.right / innerWidth : 0, small: m ? [m.left, m.top, m.width, m.height].map(n => n / innerWidth) : null };
        },
        // 'new' once other films stand there, 'same' if they came again, 'none' if nothing came of it.
        async go() {
            const a = entry(); if (!a) return 'none';
            const before = cards().join(), old = head1(), chosen = [...document.querySelectorAll('ytd-page-manager>:not([hidden]) yt-chip-cloud-chip-renderer')].filter(c => c.offsetParent);
            const chip = chosen.find(c => c.hasAttribute('selected') || c.classList.contains('iron-selected') || c.querySelector('[aria-selected="true"]')), name = chip && chip !== chosen[0] ? chip.textContent.trim() : '';
            let told = 0; const hear = () => { told++; };
            for (const n of ['yt-navigate-finish', 'yt-page-data-updated', 'yt-rich-grid-layout-refreshed']) document.addEventListener(n, hear);
            const wait = (ms, f) => new Promise(done => { const end = performance.now() + ms, i = setInterval(() => { if (f() || performance.now() > end) { clearInterval(i); done(f()); } }, 60); });
            const other = () => { const c = cards(); return c.length > 1 && (c.join() !== before || told > 0 && head1() !== old); };
            const tap = e => (e.querySelector('button,[role="tab"],a') ?? e).click();
            try {
                if (name) { tap(chosen[0]); await wait(900, () => cards().join() !== before); const c = [...document.querySelectorAll('ytd-page-manager>:not([hidden]) yt-chip-cloud-chip-renderer')].find(c => c.textContent.trim() === name); if (c) { const now = cards().join(); tap(c); await wait(6000, () => cards().length > 1 && cards().join() !== now); return 'new'; } }
                else a.click();
                if (await wait(7000, other)) return 'new';
                return told && cards().length > 1 ? 'same' : 'none';
            } finally { for (const n of ['yt-navigate-finish', 'yt-page-data-updated', 'yt-rich-grid-layout-refreshed']) document.removeEventListener(n, hear); scrollTo(0, 0); }
        },
    };
    const head1 = () => document.querySelector('ytd-page-manager>:not([hidden]) :is(ytd-rich-item-renderer,ytd-grid-video-renderer,ytd-video-renderer,ytd-playlist-video-renderer)');
    // YouTube's own way to where one already is brings the list anew.
    const entry = () => {
        const at = location.pathname; if (at !== '/' && !/^\/feed\//.test(at)) return null;
        const all = [...document.querySelectorAll('ytd-mini-guide-entry-renderer a[href],ytd-guide-entry-renderer a[href],ytd-masthead a#logo')];
        return all.find(a => a.pathname === at && a.origin === location.origin) ?? null;
    };

    // What stands beside the film, for the app to show, and going there.
    globalThis.tsugiNear = {
        list() {
            const seen = new Set([new URLSearchParams(location.search).get('v')]), out = [];
            for (const a of document.querySelectorAll('ytd-watch-flexy #related a[href*="/watch?v="],ytd-watch-flexy #secondary a[href*="/watch?v="]')) {
                const id = new URL(a.href).searchParams.get('v') ?? '', title = named(a);
                if (!/^[\w-]{6,20}$/.test(id) || seen.has(id) || !title) continue;
                seen.add(id);
                const card = a.closest('ytd-compact-video-renderer,yt-lockup-view-model,ytd-playlist-panel-video-renderer') ?? a;
                out.push({ id, title, length: card.textContent.match(/(?:\d{1,2}:)?\d{1,2}:\d\d/)?.[0] ?? '' });
                if (out.length === 6) break;
            }
            return out;
        },
        go(id) {
            const a = [...document.querySelectorAll('ytd-watch-flexy a[href*="/watch?v="]')].find(a => new URL(a.href).searchParams.get('v') === id);
            if (a) a.click(); else if (/^[\w-]{6,20}$/.test(id)) location.assign(`/watch?v=${id}`);
        },
    };

    // ---- The menu below, where the app has it ----

    // Each is a few lines of the same weight. What is solid in one stands out of it once the whole is filled.
    const PLACES = [
        ['ホーム', '/', 'M12 3.8 4 10.4V20c0 .4.2.6.6.6h4.8v-5.5h5.2v5.5h4.8c.4 0 .6-.2.6-.6v-9.6z', '', ''],
        ['ショート', '/shorts/', 'M17.5 10.4l-1.5-.7 1.3-.7a3.9 3.9 0 0 0-3.6-6.9L6.5 6a3.9 3.9 0 0 0 .2 7l1.5.7-1.3.7a3.9 3.9 0 0 0 3.6 6.9l7.2-3.9a3.9 3.9 0 0 0-.2-7z', 'M10.3 8.9v5.7l4.9-2.9z', ''],
        ['登録チャンネル', '/feed/subscriptions', 'M6.4 7.6h11.2a2.6 2.6 0 0 1 2.6 2.6v7.8a2.6 2.6 0 0 1-2.6 2.6H6.4a2.6 2.6 0 0 1-2.6-2.6v-7.8a2.6 2.6 0 0 1 2.6-2.6z', 'M10.2 11v6.2l5.2-3.1z', 'M7.2 4h9.6'],
        ['マイページ', '/feed/you', 'M12 3.4a8.6 8.6 0 1 0 0 17.2 8.6 8.6 0 0 0 0-17.2z', 'M12 7.1a2.8 2.8 0 1 0 0 5.6 2.8 2.8 0 0 0 0-5.6zM7.2 17.1c1-1.8 2.8-2.8 4.8-2.8s3.8 1 4.8 2.8a7 7 0 0 1-9.6 0z', ''],
    ];
    const sign = ([, , shape, solid, line]) => {
        const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
        svg.setAttribute('viewBox', '0 0 24 24');
        for (const [d, c] of [[shape, 'o'], [solid, 's'], [line, 'l']]) if (d) { const p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); p.setAttribute('d', d); p.setAttribute('class', c); svg.append(p); }
        return svg;
    };
    // It stays while one reads on.
    let foot = null;
    const footHigh = () => foot && foot.on ? 56 : 0;
    const footAt = () => { const p = location.pathname; return p === '/' ? 0 : /^\/shorts/.test(p) ? 1 : p === '/feed/subscriptions' ? 2 : /^\/(feed\/(you|library|history|playlists)|playlist)/.test(p) ? 3 : -1; };
    const footing = () => {
        const root = document.documentElement, at = footAt();
        // Not where a film has the page to itself, and not over a window of YouTube's.
        const want = !!document.querySelector('ytd-app') && !on() && !dock && !root.hasAttribute('data-tsugi-film') && at !== 1 && !document.fullscreenElement;
        if (!want) { if (foot?.on) { foot.on = false; foot.host.style.display = 'none'; root.removeAttribute('data-tsugi-foot'); } return; }
        if (!foot) {
            const host = el('div'), tree = host.attachShadow({ mode: 'closed' }), look = new CSSStyleSheet(), bar = el('nav');
            look.replaceSync(`:host{all:initial;position:fixed;left:0;right:0;bottom:0;z-index:2015;pointer-events:none}
                nav{position:relative;display:flex;justify-content:center;height:52px;pointer-events:auto;color:var(--fg);font:500 10px/1.1 -apple-system,system-ui,sans-serif}
                nav::before{content:"";position:absolute;inset:0 0 -40px;background:var(--bg);opacity:.96}
                @supports ((backdrop-filter:blur(1px)) or (-webkit-backdrop-filter:blur(1px))){nav::before{opacity:1;background:color-mix(in srgb,var(--bg) 58%,#0000);-webkit-backdrop-filter:blur(26px) saturate(1.8);backdrop-filter:blur(26px) saturate(1.8)}}
                button{all:unset;position:relative;flex:0 1 134px;min-width:44px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;cursor:pointer;-webkit-tap-highlight-color:#0000;opacity:.78;white-space:nowrap}
                button.at{opacity:1;font-weight:700}button:active{transform:scale(.94)}
                svg{width:24px;height:24px;fill:none;stroke:currentColor;stroke-width:1.7;stroke-linejoin:round;stroke-linecap:round;pointer-events:none}.s{fill:currentColor;stroke:none}.at .o{fill:currentColor}.at .s{fill:var(--bg)}
                img{display:none;width:24px;height:24px;border-radius:50%;object-fit:cover;pointer-events:none}.me img{display:block}.me svg{display:none}.me.at img{box-shadow:0 0 0 1.5px var(--bg),0 0 0 3px currentColor}
                button.new::after{content:"";position:absolute;top:7px;left:calc(50% + 9px);width:7px;height:7px;border-radius:50%;background:#f03}`);
            tree.adoptedStyleSheets = [look];
            const keys = PLACES.map((place, i) => {
                const [name, way] = place, b = el('button', '', sign(place), ...(i === 3 ? [el('img')] : []), el('span', '', name));
                b.setAttribute('aria-label', name);
                b.addEventListener('click', e => { if (!(e.isTrusted || e.bench)) return; e.preventDefault(); e.stopPropagation(); footGo(i, way); });
                return b;
            });
            bar.append(...keys); tree.append(bar);
            host.className = 'tsugi-foot';
            foot = { host, bar, keys, on: false };
        }
        if (!foot.host.isConnected) root.append(foot.host);
        if (!foot.on) { foot.on = true; foot.host.style.display = ''; setTimeout(() => keep(200)); }
        tint(foot.host);
        const v = at === 3 ? 'you' : 'on';
        if (root.getAttribute('data-tsugi-foot') !== v) root.setAttribute('data-tsugi-foot', v);
        const fresh = !!document.querySelector('ytd-guide-entry-renderer[line-end-style="dot"],ytd-guide-entry-renderer #newness-dot:not([hidden])');
        // One's own picture, where the page shows it above.
        const face = document.querySelector('ytd-masthead #avatar-btn img')?.src ?? '', me = foot.keys[3], img = me.querySelector('img');
        if (/^https:/.test(face) && img.src !== face) img.src = face;
        me.classList.toggle('me', !!face && /^https:/.test(img.src));
        foot.keys.forEach((b, i) => { b.classList.toggle('at', i === at); b.classList.toggle('new', i === 2 && fresh && at !== 2); });
    };
    const footGo = (i, way) => {
        // Where one already is: to the top.
        if (footAt() === i && scrollY > 40) return scrollTo({ top: 0, behavior: 'smooth' });
        const same = a => a.origin === location.origin && (a.pathname === way || a.pathname + '/' === way);
        const a = [...document.querySelectorAll('ytd-mini-guide-entry-renderer a[href],ytd-guide-entry-renderer a[href]')].find(same);
        if (a) a.click(); else location.assign(way);
    };
    let due = 0;
    let moved = -1e9, spent = 0;
    const all = () => { const t = performance.now(); columns(); footing(); settle(); bare(); row(); maker(); divide(); chapters(); shorts(); small(); keep(0); areas(); spent = performance.now() - t; };
    // Nothing of it while a finger moves the page, and less often where it takes longer.
    const soon = () => { due ||= setInterval(() => { if (performance.now() - moved < 200) return; clearInterval(due); due = 0; all(); }, Math.max(200, spent * 40)); };
    addEventListener('scroll', () => { moved = performance.now(); }, { capture: true, passive: true });
    // The player's clock and its buttons change all the time; that moves nothing on the page.
    // What YouTube puts together anew is given its shape before it is drawn, not a moment later.
    const SHAPED = 'ytd-feed-filter-chip-bar-renderer,#chips-wrapper,yt-chip-cloud-chip-renderer,yt-chip-cloud-renderer,ytd-masthead,ytd-topbar-menu-button-renderer', LAID = 'ytd-watch-metadata,ytd-video-owner-renderer,ytd-menu-renderer,ytd-comments,#description,#secondary,#related';
    let firm = 0, firmed = -1e9;
    const firmly = list => {
        let a = false, b = false;
        for (const m of list) for (const n of m.addedNodes ?? []) if (n.nodeType === 1) {
            if (/refresh/.test(n.localName) && /pull/.test(n.localName)) n.setAttribute('data-tsugi-round', '');
            if (!a && !on() && (n.matches(SHAPED) || m.target.matches?.(SHAPED) || n.querySelector(SHAPED))) a = true;
            if (!b && on() && n.matches(LAID)) b = true;
        }
        if (!(a || b) || firm) return;
        firm = requestAnimationFrame(() => { firm = 0; if (performance.now() - firmed < 50) return; firmed = performance.now(); if (a) { columns(); bare(); row(); } if (b) divide(); });
    };
    const outside = m => !(m.target.nodeType === 1 && m.target.closest('.ytp-chrome-bottom,.ytp-chrome-top,.ytp-caption-window-container,.ytp-tooltip,.ytp-spinner,ytd-video-preview,tp-yt-paper-tooltip'));
    new MutationObserver(list => { firmly(list); if (!due && list.some(outside)) soon(); }).observe(document, { subtree: true, childList: true, attributes: true, attributeFilter: ['class'] });
    document.addEventListener('fullscreenchange', () => { state(); tick(); divide(); });
    addEventListener('resize', () => { if (refitting) return; columns(); if (document.documentElement.getAttribute('data-tsugi-film') === 'short') { fit(); pin(); } if (dock) grow(); setTimeout(() => { keep(0); areas(); }, 300); if (split) { split.ox = split.oy = 0; } row(); divide(); });
    addEventListener('popstate', () => { if (dock) grow(); uncover(); shorts(); });
    document.addEventListener('yt-navigate-start', () => setTimeout(shorts));
    document.addEventListener('yt-navigate-finish', () => { if (dock) grow(); bare(); if (document.documentElement.getAttribute('data-tsugi-row')) document.documentElement.setAttribute('data-tsugi-row', 'on'); row(); shorts(); keep(0); settle(); divide(); areas(); setTimeout(measure, 1500); });
    setInterval(() => { if (!document.hidden && performance.now() - moved > 200) { all(); dimOut(); round(); if (dock && !on()) grow(); } }, 1000);
    bare();
    settle();
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', all, { once: true }); else soon();
    addEventListener('load', soon);
})();
