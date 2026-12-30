// Passkeys kept by Tsugi, in the page's own world. WebKit has them only for browsers that Apple has
// registered. All this does is to carry a question to the app and its answer back; which site is
// asking, whose key it is and what gets signed is decided there. No key ever comes here.
(conf => {
    'use strict';
    if (location.protocol !== 'https:' || !isSecureContext) return;
    const { apply, defineProperty } = Reflect, { parse, stringify } = JSON;
    const send = EventTarget.prototype.dispatchEvent, hear = EventTarget.prototype.addEventListener, Note = CustomEvent, Bytes = Uint8Array, Wrong = DOMException, Fail = TypeError, detail = Object.getOwnPropertyDescriptor(CustomEvent.prototype, 'detail').get;
    const toText = b => { let s = ''; for (const x of b) s += String.fromCharCode(x); return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); };
    const toBytes = s => Bytes.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
    const bytes = (b, what) => {
        if (b instanceof ArrayBuffer) return new Bytes(b);
        if (ArrayBuffer.isView(b)) return new Bytes(b.buffer, b.byteOffset, b.byteLength);
        // A buffer from another frame of the page.
        if (Object.prototype.toString.call(b) === '[object ArrayBuffer]') return new Bytes(b);
        throw new Fail(`${what} is not a buffer source`);
    };

    const waiting = new Map();
    let count = 0;
    apply(hear, document, [`${conf.key}-back`, e => {
        const m = parse(apply(detail, e, [])), w = waiting.get(m.n);
        waiting.delete(m.n);
        if (m.ok) w?.yes(m.ok); else w?.no(new Wrong(WORDS[m.error] ?? WORDS.NotAllowedError, m.error in WORDS ? m.error : 'NotAllowedError'));
    }]);
    const WORDS = {
        NotAllowedError: 'The operation either timed out or was not allowed.', InvalidStateError: 'The authenticator was previously registered.',
        SecurityError: 'The relying party ID is not a registrable domain suffix of, nor equal to the current domain.', NotSupportedError: 'None of the requested algorithms is supported.',
    };
    const ask = (what, options, signal) => new Promise((yes, no) => {
        const n = ++count, tell = (what, more) => apply(send, document, [new Note(conf.key, { detail: stringify({ n, what, ...more }) })]);
        waiting.set(n, { yes, no });
        signal?.addEventListener('abort', () => { if (waiting.delete(n)) { tell('stop'); no(signal.reason ?? new Wrong('Aborted', 'AbortError')); } }, { once: true });
        tell(what, { options });
    });

    // What a page gets has to pass for WebKit's own: the same names, the same kinds.
    const kind = (name, under) => {
        if (typeof window[name] === 'function') return window[name];
        const c = { [name]: class extends (under ?? Object) { constructor() { throw new Fail('Illegal constructor'); } } }[name];
        defineProperty(c.prototype, Symbol.toStringTag, { value: name, configurable: true });
        defineProperty(window, name, { value: c, writable: true, configurable: true });
        return c;
    };
    const Credential_ = kind('Credential'), Key = kind('PublicKeyCredential', Credential_), Answer = kind('AuthenticatorResponse');
    const Made = kind('AuthenticatorAttestationResponse', Answer), Signed = kind('AuthenticatorAssertionResponse', Answer);
    const make = (proto, values) => {
        const o = Object.create(proto);
        for (const [k, v] of Object.entries(values)) defineProperty(o, k, { value: v, enumerable: typeof v !== 'function', configurable: true });
        return o;
    };
    const credential = (id, response, json, extensions) => make(Key.prototype, {
        id, rawId: toBytes(id).buffer, type: 'public-key', authenticatorAttachment: 'platform', response,
        getClientExtensionResults: () => ({ ...extensions }),
        toJSON: () => ({ id, rawId: id, type: 'public-key', authenticatorAttachment: 'platform', clientExtensionResults: { ...extensions }, response: json }),
    });
    const ids = list => [...list ?? []].filter(c => c?.type === 'public-key').map(c => toText(bytes(c.id, 'id')));

    const create = async (o, signal) => {
        if (!o.rp || !o.user || !o.challenge || !o.pubKeyCredParams) throw new Fail('Required member is missing');
        const user = bytes(o.user.id, 'user.id');
        if (user.length < 1 || user.length > 64) throw new Fail('user.id has to be 1 to 64 bytes long');
        const list = [...o.pubKeyCredParams].filter(p => p.type === 'public-key').map(p => +p.alg);
        const a = await ask('create', {
            challenge: toText(bytes(o.challenge, 'challenge')), rp: o.rp.id === undefined ? null : String(o.rp.id), rpName: String(o.rp.name ?? ''),
            user: toText(user), name: String(o.user.name ?? ''), shown: String(o.user.displayName ?? ''),
            algs: o.pubKeyCredParams.length ? list : [-7], but: ids(o.excludeCredentials), away: o.authenticatorSelection?.authenticatorAttachment === 'cross-platform', time: +o.timeout || 0,
        }, signal);
        const file = toBytes(a.object).buffer, data = toBytes(a.data).buffer, key = toBytes(a.key).buffer, client = toBytes(a.client).buffer;
        return credential(a.id, make(Made.prototype, {
            clientDataJSON: client, attestationObject: file,
            getAuthenticatorData: () => data.slice(0), getPublicKey: () => key.slice(0), getPublicKeyAlgorithm: () => -7, getTransports: () => ['internal'],
        }), { clientDataJSON: a.client, authenticatorData: a.data, transports: ['internal'], publicKey: a.key, publicKeyAlgorithm: -7, attestationObject: a.object }, o.extensions?.credProps ? { credProps: { rk: true } } : {});
    };
    const get = async (o, signal) => {
        if (!o.challenge) throw new Fail('Required member is missing');
        const a = await ask('get', { challenge: toText(bytes(o.challenge, 'challenge')), rp: o.rpId === undefined ? null : String(o.rpId), only: ids(o.allowCredentials), time: +o.timeout || 0 }, signal);
        return credential(a.id, make(Signed.prototype, {
            clientDataJSON: toBytes(a.client).buffer, authenticatorData: toBytes(a.data).buffer, signature: toBytes(a.sign).buffer, userHandle: toBytes(a.user).buffer,
        }), { clientDataJSON: a.client, authenticatorData: a.data, signature: a.sign, userHandle: a.user }, {});
    };

    // Everything that isn't about passkeys goes its old way.
    const box = navigator.credentials ?? (() => {
        const c = { get: async () => null, create: async () => null, store: async c => c, preventSilentAccess: async () => {} };
        defineProperty(Navigator.prototype, 'credentials', { get: () => c, enumerable: true, configurable: true });
        return c;
    })();
    const owner = Object.getPrototypeOf(box) === Object.prototype ? box : Object.getPrototypeOf(box);
    for (const [name, mine] of [['create', create], ['get', get]]) {
        const real = owner[name];
        defineProperty(owner, name, {
            writable: true, enumerable: true, configurable: true,
            value: new Proxy(typeof real === 'function' ? real : async () => null, {
                apply: (f, self, args) => {
                    const o = args[0];
                    if (!o?.publicKey) return apply(f, self, args);
                    return (async () => {
                        if (o.signal?.aborted) throw o.signal.reason;
                        // Offered among a field's suggestions: Tsugi can't do that and doesn't pretend to.
                        if (o.mediation === 'conditional') throw new Fail('Conditional mediation is not supported');
                        return mine(o.publicKey, o.signal);
                    })();
                },
            }),
        });
    }
    const say = (name, f) => defineProperty(Key, name, { value: f, writable: true, enumerable: true, configurable: true });
    say('isUserVerifyingPlatformAuthenticatorAvailable', async () => true);
    say('isConditionalMediationAvailable', async () => false);
    say('getClientCapabilities', async () => ({ conditionalCreate: false, conditionalGet: false, hybridTransport: false, passkeyPlatformAuthenticator: true, relatedOrigins: false, userVerifyingPlatformAuthenticator: true }));
    const some = list => list?.map(c => ({ ...c, id: toBytes(c.id).buffer }));
    say('parseCreationOptionsFromJSON', o => ({ ...o, challenge: toBytes(o.challenge).buffer, user: { ...o.user, id: toBytes(o.user.id).buffer }, ...o.excludeCredentials && { excludeCredentials: some(o.excludeCredentials) } }));
    say('parseRequestOptionsFromJSON', o => ({ ...o, challenge: toBytes(o.challenge).buffer, ...o.allowCredentials && { allowCredentials: some(o.allowCredentials) } }));
})(/*PASS*/{});
