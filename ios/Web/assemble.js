// Makes resources.json out of uBlock Origin's own source files: the scriptlets the filter lists
// call by name and the harmless stand-ins for ad scripts. Runs in Node when the app is built and
// in a bare JavaScriptCore on the iPad when the lists are renewed. It has no way to reach
// anything: it takes texts and returns a text.
//
// files: { "js/resources/scriptlets.js": "...", "web_accessible_resources/noop.js": "...", ... }
globalThis.tsugiAssemble = (files) => {
    const START = 'js/resources/scriptlets.js';
    const STAND_INS = 'js/redirect-resources.js';
    const loaded = {};

    const join = (from, to) => {
        const parts = from.split('/').slice(0, -1);
        for (const p of to.split('/')) {
            if (p === '..') parts.pop(); else if (p !== '.') parts.push(p);
        }
        return parts.join('/');
    };

    // Modules as functions: neither side here loads ES modules from texts.
    const load = path => {
        if (loaded[path]) return loaded[path];
        const out = loaded[path] = {};
        let code = files[path];
        if (code === undefined) throw new Error('missing ' + path);
        const names = [];
        code = code
            .replace(/^import\s+([\w$]+)\s+from\s*'([^']+)';?/gm, (_, n, p) => `const ${n} = $req('${join(path, p)}').default;`)
            .replace(/^import\s*\{([^}]*)\}\s*from\s*'([^']+)';?/gm, (_, n, p) => `const {${n.replace(/\s+as\s+/g, ': ')}} = $req('${join(path, p)}');`)
            .replace(/^import\s*'([^']+)';?/gm, (_, p) => `$req('${join(path, p)}');`)
            .replace(/^export\s+default\s+/gm, '$exp.default = ')
            .replace(/^export\s*\{([^}]*)\};?/gm, (_, n) => {
                for (const one of n.split(',')) {
                    const [a, b] = one.trim().split(/\s+as\s+/);
                    if (a) names.push([b || a, a]);
                }
                return '';
            })
            .replace(/^export\s+((?:async\s+)?function\*?|const|let|class)\s+([\w$]+)/gm, (_, k, n) => { names.push([n, n]); return `${k} ${n}`; });
        code += '\n' + names.map(([b, a]) => `$exp.${b} = ${a};`).join('\n');
        new Function('$req', '$exp', code)(load, out);
        return out;
    };

    const all = [];
    for (const s of load(START).builtinScriptlets) {
        const helper = s.name.endsWith('.fn');
        all.push({
            name: s.name,
            aliases: s.aliases || [],
            kind: helper ? 'fn/javascript' : 'application/javascript',
            text: s.fn.toString(),
            dependencies: s.dependencies || [],
            trusted: s.requiresTrust === true,
        });
    }
    const kinds = { js: 'application/javascript', html: 'text/html', css: 'text/css', txt: 'text/plain', xml: 'text/xml', json: 'application/json' };
    for (const [name, details] of load(STAND_INS).default) {
        const text = files['web_accessible_resources/' + name];
        const kind = kinds[name.split('.').pop()];
        if (text === undefined || !kind || details.requiresTrust) continue;
        all.push({ name, aliases: [details.alias || []].flat(), kind, text, dependencies: [], trusted: false });
    }
    return JSON.stringify(all);
};

// Which other files a file asks for, so that whoever fetches them knows.
globalThis.tsugiImports = (path, code) => {
    const dir = path.split('/').slice(0, -1);
    const found = [];
    for (const m of code.matchAll(/^(?:import|\})[^'\n]*'(\.[^']+)';?/gm)) {
        const parts = [...dir];
        for (const p of m[1].split('/')) {
            if (p === '..') parts.pop(); else if (p !== '.') parts.push(p);
        }
        found.push(parts.join('/'));
    }
    if (path === 'js/redirect-resources.js') {
        for (const m of code.matchAll(/^\s*\[ '([\w.-]+\.(?:js|html|css|txt|xml|json))'/gm)) found.push('web_accessible_resources/' + m[1]);
    }
    return JSON.stringify(found);
};
