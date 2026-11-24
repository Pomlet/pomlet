(function installPasskeys(native) {
    'use strict';

    // Preserve a browser's own WebAuthn implementation when one is available.
    if (typeof globalThis.PublicKeyCredential === 'function') return;

    const define = Object.defineProperty;
    const stringify = JSON.stringify;
    const parse = JSON.parse;
    const encode = globalThis.btoa.bind(globalThis);
    const decode = globalThis.atob.bind(globalThis);
    const Uint8 = Uint8Array;
    const isView = ArrayBuffer.isView;
    const Buffer = ArrayBuffer;
    const Exception = DOMException;
    const Abort = globalThis.AbortSignal;
    const later = globalThis.setTimeout.bind(globalThis);
    const clear = globalThis.clearTimeout.bind(globalThis);
    const existing = navigator.credentials;
    const originalGet = existing && typeof existing.get === 'function' ? existing.get.bind(existing) : null;
    const originalCreate = existing && typeof existing.create === 'function' ? existing.create.bind(existing) : null;
    let active = null;
    let capabilityRequest = null;

    const fail = (name) => new Exception('Credential operation could not be completed', name);
    function toBase64(value) {
        let bytes;
        if (value instanceof Buffer) bytes = new Uint8(value);
        else if (isView(value)) bytes = new Uint8(value.buffer, value.byteOffset, value.byteLength);
        else throw new TypeError('Expected a BufferSource');
        if (bytes.length > 65536) throw new TypeError('Credential field is too large');
        let text = '';
        for (let offset = 0; offset < bytes.length; offset += 8192)
            text += String.fromCharCode(...bytes.subarray(offset, offset + 8192));
        return encode(text).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
    }
    function fromBase64(value) {
        if (typeof value !== 'string' || value.length > 1048576 || !/^[A-Za-z0-9_-]*$/.test(value))
            throw new TypeError('Invalid base64url credential field');
        const text = decode(value.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - value.length % 4) % 4));
        return Uint8.from(text, ch => ch.charCodeAt(0)).buffer;
    }
    function jsonValue(value, depth = 0) {
        if (depth > 16) throw new TypeError('Credential options are too deeply nested');
        if (value instanceof Buffer || isView(value)) return toBase64(value);
        if (Array.isArray(value)) return value.map(item => jsonValue(item, depth + 1));
        if (value && typeof value === 'object') {
            const result = Object.create(null);
            for (const key of Object.keys(value)) result[key] = jsonValue(value[key], depth + 1);
            return result;
        }
        return value;
    }
    function encodeOptions(publicKey, operation) {
        if (!publicKey || typeof publicKey !== 'object') throw new TypeError('Missing publicKey options');
        const result = jsonValue(publicKey);
        result.challenge = toBase64(publicKey.challenge);
        if (!result.challenge) throw new TypeError('Empty challenge');
        if (operation === 'create') {
            if (!publicKey.user || !publicKey.rp || !Array.isArray(publicKey.pubKeyCredParams))
                throw new TypeError('Invalid credential creation options');
            result.user.id = toBase64(publicKey.user.id);
        }
        const field = operation === 'create' ? 'excludeCredentials' : 'allowCredentials';
        if (publicKey[field] !== undefined) {
            if (!Array.isArray(publicKey[field])) throw new TypeError('Invalid credential descriptors');
            result[field] = publicKey[field].map(item => ({...jsonValue(item), id: toBase64(item.id)}));
        }
        return stringify(result);
    }
    function replyValue(reply) {
        if (!reply || !reply.ok) throw fail(reply && reply.error || 'OperationError');
        try { return parse(reply.json); }
        catch (_) { throw fail('OperationError'); }
    }
    function capabilities() {
        if (!capabilityRequest) {
            capabilityRequest = (async () => {
                try { return replyValue(await native('capabilities', '{}').promise); }
                catch (_) { return {}; }
            })().finally(() => { capabilityRequest = null; });
        }
        return capabilityRequest;
    }
    function extensionResults(value) {
        const result = jsonValue(value || {});
        if (result.prf && result.prf.results) {
            for (const key of ['first', 'second'])
                if (result.prf.results[key] !== undefined) result.prf.results[key] = fromBase64(result.prf.results[key]);
        }
        if (result.largeBlob && result.largeBlob.blob !== undefined)
            result.largeBlob.blob = fromBase64(result.largeBlob.blob);
        return result;
    }

    class PortalPublicKeyCredential {
        constructor(value, operation) {
            if (!value || value.type !== 'public-key' || typeof value.id !== 'string' || !value.response)
                throw fail('OperationError');
            this.id = value.id;
            this.type = 'public-key';
            this.rawId = fromBase64(value.rawId);
            this.authenticatorAttachment = value.authenticatorAttachment || null;
            this.response = {clientDataJSON: fromBase64(value.response.clientDataJSON)};
            if (operation === 'get') {
                this.response.authenticatorData = fromBase64(value.response.authenticatorData);
                this.response.signature = fromBase64(value.response.signature);
                this.response.userHandle = value.response.userHandle == null ? null : fromBase64(value.response.userHandle);
            } else {
                this.response.attestationObject = fromBase64(value.response.attestationObject);
                this.response.getTransports = () => [...(value.response.transports || [])];
                this.response.getPublicKey = () => value.response.publicKey == null ? null : fromBase64(value.response.publicKey);
                this.response.getPublicKeyAlgorithm = () => value.response.publicKeyAlgorithm;
                this.response.getAuthenticatorData = () => {
                    if (!value.response.authenticatorData) throw fail('NotSupportedError');
                    return fromBase64(value.response.authenticatorData);
                };
            }
            this.getClientExtensionResults = () => extensionResults(value.clientExtensionResults);
            this.toJSON = () => parse(stringify(value));
        }
        static async isUserVerifyingPlatformAuthenticatorAvailable() {
            return (await capabilities()).userVerifyingPlatformAuthenticator === true;
        }
        static async isConditionalMediationAvailable() {
            return false;
        }
        static async getClientCapabilities() {
            return {...await capabilities(), conditionalCreate: false, conditionalGet: false, relatedOrigins: false};
        }
        static parseRequestOptionsFromJSON(value) { return decodeOptions(value, 'get'); }
        static parseCreationOptionsFromJSON(value) { return decodeOptions(value, 'create'); }
    }
    define(PortalPublicKeyCredential.prototype, Symbol.toStringTag, {value: 'PublicKeyCredential'});

    function decodeOptions(value, operation) {
        const result = parse(stringify(value));
        result.challenge = fromBase64(result.challenge);
        if (operation === 'create') result.user.id = fromBase64(result.user.id);
        const field = operation === 'create' ? 'excludeCredentials' : 'allowCredentials';
        if (result[field]) result[field] = result[field].map(item => ({...item, id: fromBase64(item.id)}));
        return result;
    }
    async function perform(operation, options) {
        const signal = options.signal;
        if (signal !== undefined && (!Abort || !(signal instanceof Abort))) throw new TypeError('Invalid AbortSignal');
        if (signal && signal.aborted) throw fail('AbortError');
        if (options.mediation === 'conditional') throw fail('NotSupportedError');
        const json = encodeOptions(options.publicKey, operation);
        if (json.length > 65536) throw new TypeError('Credential options are too large');
        if (active) throw fail('NotAllowedError');
        const request = native(operation, json);
        let timer, abort;
        const pending = {id: request.id};
        active = pending;
        try {
            const cancel = () => {
                try { native('cancel', '{}', request.id); }
                catch (_) { /* A navigated document can no longer call its bridge. */ }
            };
            const deadline = new Promise((_, reject) => {
                abort = () => {
                    cancel();
                    reject(fail('AbortError'));
                };
                if (signal) signal.addEventListener('abort', abort, {once: true});
                if (signal && signal.aborted) abort();
                const timeout = Number(options.publicKey.timeout);
                timer = later(() => {
                    cancel();
                    reject(fail('NotAllowedError'));
                }, Number.isFinite(timeout) && timeout > 0 ? Math.min(timeout, 120000) : 120000);
            });
            const reply = await Promise.race([request.promise, deadline]);
            return new PortalPublicKeyCredential(replyValue(reply), operation);
        } finally {
            clear(timer);
            if (signal && abort) signal.removeEventListener('abort', abort);
            if (active === pending) active = null;
        }
    }
    const credentials = existing || {};
    define(credentials, 'get', {configurable: true, writable: true, value: function get(options = {}) {
        if (options.publicKey === undefined)
            return originalGet ? originalGet(options) : Promise.reject(fail('NotSupportedError'));
        return perform('get', options);
    }});
    define(credentials, 'create', {configurable: true, writable: true, value: function create(options = {}) {
        if (options.publicKey === undefined)
            return originalCreate ? originalCreate(options) : Promise.reject(fail('NotSupportedError'));
        return perform('create', options);
    }});
    if (!existing) define(navigator, 'credentials', {configurable: true, value: credentials});
    define(globalThis, 'PublicKeyCredential', {configurable: true, writable: true, value: PortalPublicKeyCredential});
})
