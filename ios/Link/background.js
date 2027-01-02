// A link that another app opens comes to Safari as a new tab. Its very first address goes to Tsugi, and
// the tab is closed again. Whatever is opened from within Safari, or later in that tab, stays in Safari,
// so nobody is sent off twice, and nothing is done while one signs in or pays.
const api = globalThis.browser ?? globalThis.chrome;
const fresh = new Map(), SOON = 1500;
const STAY = /^https?:\/\/([^/]*\.)?(accounts|login|signin|auth|oauth|id|sso|pay|payment|checkout|3ds[^./]*|acs)\.|^https?:\/\/[^?#]*\/(log-?in|sign-?in|oauth2?|authorize|auth|sso|saml|checkout|payment|3ds)(\/|$|\?|#)/i;

const sends = url => /^https?:\/\/[^/]/i.test(url) && !STAY.test(url);
const on = async () => (await api.storage.local.get({ on: true })).on !== false;

api.tabs.onCreated.addListener(t => {
    if (t.openerTabId === undefined || t.openerTabId === null) fresh.set(t.id, Date.now());
    if (fresh.size > 40) fresh.delete(fresh.keys().next().value);
});
api.tabs.onRemoved.addListener(id => fresh.delete(id));

const pass = async (tab, url) => {
    const at = fresh.get(tab);
    if (!/^https?:/i.test(url)) return;
    fresh.delete(tab);
    if (at === undefined || Date.now() - at > SOON || !sends(url) || !await on()) return;
    let r = null;
    try { r = await api.runtime.sendNativeMessage('com.kazu815.renewer', { open: url }); } catch { /* not there: the page stays */ }
    if (r?.done) return api.tabs.remove(tab);
    // Safari asks then whether Tsugi may be opened.
    if (r) await api.tabs.update(tab, { url: 'tsugi://open?url=' + encodeURIComponent(url) });
};
api.webNavigation.onBeforeNavigate.addListener(e => { if (e.frameId === 0) pass(e.tabId, e.url); });
