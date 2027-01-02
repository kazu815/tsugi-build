// What Safari's side hands over, and what it leaves: node link.mjs
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const code = readFileSync(new URL('../../ios/Link/background.js', import.meta.url), 'utf8');
let bad = 0;
const ok = (what, is, shown = '') => { if (!is) bad++; console.log(`  ${is ? 'OK' : 'NG'}  ${what} ${is ? '' : JSON.stringify(shown)}`); };
const safari = (answer, on = true) => {
    const did = [], l = {}, ev = n => ({ addListener: f => { l[n] = f; } });
    let now = 1000;
    const browser = { tabs: { onCreated: ev('made'), onRemoved: ev('gone'), remove: async id => did.push(['shut', id]), update: async (id, o) => did.push(['to', id, o.url]) }, webNavigation: { onBeforeNavigate: ev('go') },
        storage: { local: { get: async () => ({ on }) } }, runtime: { sendNativeMessage: async (_, m) => { did.push(['asked', m.open]); if (answer === null) throw new Error('none'); return { done: answer }; } } };
    vm.runInNewContext(code, { browser, Date: { now: () => now }, Map, encodeURIComponent });
    return { did, l, wait: ms => { now += ms; }, async go(tab, url, frame = 0) { l.go({ tabId: tab, frameId: frame, url }); await new Promise(r => setTimeout(r, 5)); } };
};
const A = 'https://example.com/a?b=1&c=あ';
let s = safari(true); s.l.made({ id: 1 }); await s.go(1, A); ok('外から来たリンクをTsugiに渡し、Safariのタブを閉じる', JSON.stringify(s.did) === JSON.stringify([['asked', A], ['shut', 1]]), s.did);
await s.go(1, 'https://example.com/b'); ok('そのあと同じタブで進んだページは渡さない', s.did.length === 2, s.did);
s = safari(false); s.l.made({ id: 1 }); await s.go(1, A); ok('直接開けない時は、Safariに開いてもらう', s.did[1]?.[2] === 'tsugi://open?url=' + encodeURIComponent(A), s.did);
await s.go(1, 'tsugi://open?url=x'); await s.go(1, A); ok('戻っても、もう一度は飛ばない', s.did.length === 2, s.did);
s = safari(null); s.l.made({ id: 1 }); await s.go(1, A); ok('Tsugiがない時は、そのままSafariで見る', s.did.length === 1, s.did);
s = safari(true); s.l.made({ id: 2, openerTabId: 1 }); await s.go(2, A); ok('Safariのページが開いたタブは渡さない', s.did.length === 0, s.did);
s = safari(true); s.l.made({ id: 3 }); s.wait(4000); await s.go(3, A); ok('自分で開いた新しいタブで探した時は渡さない', s.did.length === 0, s.did);
s = safari(true); s.l.made({ id: 4 }); await s.go(4, A, 7); ok('ページの中の枠は数えない', s.did.length === 0, s.did);
for (const u of ['https://accounts.google.com/o/oauth2/auth?x=1', 'https://shop.example/checkout/1', 'https://login.example.jp/', 'https://example.com/signin?next=/', 'https://3ds.bank.example/step']) { s = safari(true); s.l.made({ id: 5 }); await s.go(5, u); ok(`ログインや支払いは渡さない ${u.slice(8, 34)}`, s.did.length === 0, s.did); }
for (const u of ['https://example.com/blog/login-tips', 'https://example.com/news?next=/login', 'https://payday.example/']) { s = safari(true); s.l.made({ id: 6 }); await s.go(6, u); ok(`ふつうのページは渡す ${u.slice(8, 40)}`, s.did.length === 2, s.did); }
s = safari(true); s.l.made({ id: 7 }); await s.go(7, 'about:blank'); await s.go(7, 'file:///x'); await s.go(7, A); ok('http以外は渡さず、次の本物を渡す', s.did.length === 2, s.did);
s = safari(true, false); s.l.made({ id: 8 }); await s.go(8, A); ok('オフの時は何もしない', s.did.length === 0, s.did);
console.log(`  ${bad} failed`);
