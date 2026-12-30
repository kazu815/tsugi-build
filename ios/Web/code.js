// Finds the field a page wants a code in that was sent by mail, and fills it when Tsugi says so.
// Runs in Tsugi's own world, in the page itself only. Nothing is ever sent off from here.
(() => {
    'use strict';
    if (top !== self || globalThis.tsugiCode) return;
    const WORDS = /one-?time|\botp|(verif|auth|security|confirm|login|sign-?in|access|email|mail|2fa|mfa|two-?factor|pin)[\w\s-]{0,14}code|code[\w\s-]{0,10}(verif|confirm)|totp|認証(コード|番号)|確認(コード|番号)|ワンタイム|セキュリティ\s*コード|検証コード|ログイン\s*コード|パスコード/i;
    const NOT = /postal|zip|郵便|coupon|クーポン|promo|プロモ|gift|ギフト|discount|country|area|captcha|画像|card|カード|cvc|cvv|商品|招待|invite|referral/i;
    const seen = e => { const r = e.getBoundingClientRect(), s = getComputedStyle(e); return r.width > 8 && r.height > 8 && s.visibility !== 'hidden' && s.display !== 'none' && !e.disabled && !e.readOnly; };
    const about = e => [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), e.title, ...[...e.labels ?? []].map(l => l.textContent), (e.getAttribute('aria-labelledby') || '').split(/\s+/).map(i => i && document.getElementById(i)?.textContent).join(' ')].filter(Boolean).join(' ').slice(0, 400);
    const every = (root, out = []) => { for (const e of root.querySelectorAll('input')) out.push(e); for (const e of root.querySelectorAll('*')) if (e.shadowRoot) every(e.shadowRoot, out); return out; };
    // One field, or a row of them for one sign each.
    const find = () => {
        const all = every(document).filter(e => /^(text|tel|number|password|)$/.test(e.getAttribute('type') ?? '') && seen(e));
        const plain = all.filter(e => e.type !== 'password' && !NOT.test(about(e)));
        const row = plain.filter(e => e.maxLength === 1);
        if (row.length >= 4 && row.length <= 8) return row;
        const one = plain.find(e => /one-time-code/.test(e.autocomplete || e.getAttribute('autocomplete') || '')) ?? plain.find(e => WORDS.test(about(e)));
        return one ? [one] : [];
    };
    const put = (e, v) => {
        Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(e, v);
        e.dispatchEvent(new InputEvent('input', { bubbles: true, composed: true, data: v, inputType: 'insertText' }));
        e.dispatchEvent(new Event('change', { bubbles: true }));
    };
    globalThis.tsugiCode = {
        fill(code) {
            const f = find();
            if (!f.length || !/^[0-9A-Za-z]{4,8}$/.test(code) || f.length > 1 && f.length !== code.length) return false;
            f[0].focus();
            if (f.length > 1) f.forEach((e, i) => put(e, code[i])); else put(f[0], code);
            return true;
        },
    };
    let last = false, soon = 0;
    const look = () => { soon = 0; const now = find().length > 0; if (now !== last) { last = now; webkit.messageHandlers.tsugi.postMessage({ t: 'code', on: now }).catch(() => {}); } };
    const later = () => { soon ||= setTimeout(look, 500); };
    new MutationObserver(later).observe(document, { subtree: true, childList: true, attributes: true, attributeFilter: ['style', 'class', 'hidden', 'disabled'] });
    addEventListener('load', later); later();
})();
