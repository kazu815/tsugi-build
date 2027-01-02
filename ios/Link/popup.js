const api = globalThis.browser ?? globalThis.chrome, box = document.getElementById('on');
api.storage.local.get({ on: true }).then(s => { box.checked = s.on !== false; });
box.addEventListener('change', () => api.storage.local.set({ on: box.checked }));
document.getElementById('now').addEventListener('click', async () => {
    const [t] = await api.tabs.query({ active: true, currentWindow: true });
    if (!/^https?:\/\//i.test(t?.url ?? '')) return;
    let r = null;
    try { r = await api.runtime.sendNativeMessage('com.kazu815.renewer', { open: t.url }); } catch { /* the other way then */ }
    if (!r?.done) await api.tabs.update(t.id, { url: 'tsugi://open?url=' + encodeURIComponent(t.url) });
    window.close();
});
