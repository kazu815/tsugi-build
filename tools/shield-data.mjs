// node tools/shield-data.mjs FOLDER: fetches the filter lists and uBlock Origin's scriptlets.
// The app does the same by itself later (Browser/Shield/Renewal.swift).
import fs from 'node:fs';
import path from 'node:path';
import '../ios/Web/assemble.js';

const out = process.argv[2];
const scripts = new URL('../ios/Web/', import.meta.url);
fs.mkdirSync(out, { recursive: true });

const get = async urls => {
    let last;
    for (const url of urls) {
        for (let i = 0; i < 4; i++) {
            if (i) await new Promise(done => setTimeout(done, 1500 * 2 ** i));
            try {
                const r = await fetch(url);
                if (r.ok) return await r.text();
                last = `${r.status}`;
            } catch (e) { last = e.cause?.code ?? e.message; }
        }
    }
    throw new Error(`${urls.at(-1)}: ${last}`);
};

// A list may be spread over several files next to it.
const whole = async (urls, seen = new Set()) => {
    const text = await get(urls);
    const lines = await Promise.all(text.split('\n').map(async line => {
        const name = /^!#include\s+([\w.-]+)\s*$/.exec(line)?.[1];
        if (!name || seen.has(name)) return line;
        seen.add(name);
        return whole(urls.map(u => new URL(name, u).href), seen);
    }));
    return lines.join('\n');
};

const lists = JSON.parse(fs.readFileSync(new URL('lists.json', scripts)));
await Promise.all(lists.map(async l => {
    const text = l.own ? fs.readFileSync(new URL(l.file, scripts), 'utf8') : await whole(l.urls);
    if (!l.own && text.split('\n').length < 300) throw new Error(`${l.file} is too short`);
    fs.writeFileSync(path.join(out, l.file), text);
}));
fs.copyFileSync(new URL('lists.json', scripts), path.join(out, 'lists.json'));
fs.writeFileSync(path.join(out, 'stamp.txt'), `${Math.floor(Date.now() / 1000)}`);

const base = 'https://raw.githubusercontent.com/gorhill/uBlock/master/src/';
const files = {};
const follow = async name => {
    if (files[name] !== undefined) return;
    files[name] = '';
    files[name] = await get([base + name]);
    await Promise.all(JSON.parse(tsugiImports(name, files[name])).map(follow));
};
await Promise.all(['js/resources/scriptlets.js', 'js/redirect-resources.js'].map(follow));
fs.writeFileSync(path.join(out, 'resources.json'), tsugiAssemble(files));
for (const f of fs.readdirSync(out)) console.log(f, fs.statSync(path.join(out, f)).size);
