const test = require('node:test');
const assert = require('node:assert/strict');
const nodeCrypto = require('crypto');
const bcrypt = require('bcryptjs');

// Ensure env vars needed by module initializers are present for unit tests
process.env.JWT_SECRET = process.env.JWT_SECRET || 'unit-test-jwt-secret-key-min-32-chars';
process.env.DATABASE_URL = process.env.DATABASE_URL || 'postgresql://unit:test@127.0.0.1:5432/qareeblak_test';

const {
    BCRYPT_ROUNDS,
    hashPassword,
    verifyPassword,
    needsRehash,
    hashTokenSha256,
    verifyTokenSha256,
} = require('../utils/password');

const {
    isAdmin,
    isPartnerOwnerOrAdmin,
    isSupervisorOrHigher,
} = require('../middleware/auth');

const {
    csrfProtection,
    securityHeaders,
} = require('../middleware/security');

const { getAllowedCorsOrigins } = require('../middleware/config');
const { validateImageMagicBytes, optimizeBuffer } = require('../middleware/upload');
const xssSanitizer = require('../middleware/xss');
const errorHandler = require('../middleware/errorHandler');
const BaseRepository = require('../utils/BaseRepository');
const AppError = require('../utils/appError');
const db = require('../db');
const { client: redisClient } = require('../utils/redis');

test.after(async () => {
    try { await db.end(); } catch (_) {}
    try { if (redisClient) redisClient.disconnect(); } catch (_) {}
});

const { registerSchema, resetPasswordSchema } = require('../validations/auth.validation');
const {
    createDeliveryOrderSchema,
    updateDeliveryOrderSchema,
    courierPricingSchema,
} = require('../validations/delivery.validation');
const {
    banUserSchema,
    createPayoutSchema,
    forceEditOrderSchema,
} = require('../validations/admin.validation');
const { updateCourierStatusSchema } = require('../validations/halan_user.validation');

function createMockRes() {
    const headers = {};
    const res = {
        statusCode: 200,
        body: null,
        headers,
        setHeader(name, value) {
            headers[String(name).toLowerCase()] = value;
        },
        getHeader(name) {
            return headers[String(name).toLowerCase()];
        },
        removeHeader(name) {
            delete headers[String(name).toLowerCase()];
        },
        status(code) {
            this.statusCode = code;
            return this;
        },
        json(payload) {
            this.body = payload;
            return this;
        },
    };
    return res;
}

// =====================================================================
// 1. Password & Token Cryptography (Controls #05, #03, #27)
// =====================================================================
test('password utility enforces bcrypt >= 12 rounds and rejects non-bcrypt hashes', async () => {
    assert.equal(BCRYPT_ROUNDS, 12);

    const hashed = await hashPassword('StrongPass!2026');
    assert.match(hashed, /^\$2[aby]\$12\$/);
    assert.equal(await verifyPassword('StrongPass!2026', hashed), true);
    assert.equal(await verifyPassword('WrongPass!2026', hashed), false);

    // Reject plaintext or unknown hash formats (no plaintext fallback)
    assert.equal(await verifyPassword('plaintext123', 'plaintext123'), false);
    assert.equal(await verifyPassword('password', ''), false);

    // Detect legacy cost-10 hashes for transparent upgrade
    const cost10Hash = await bcrypt.hash('StrongPass!2026', 10);
    assert.equal(needsRehash(cost10Hash), true);
    assert.equal(needsRehash(hashed), false);
});

test('SHA-256 OTP/reset token hashing verifies constantly and detects tampering', () => {
    const digest = hashTokenSha256('492817');
    assert.equal(digest.length, 64);
    assert.equal(verifyTokenSha256('492817', digest), true);
    assert.equal(verifyTokenSha256('492818', digest), false);
    assert.equal(verifyTokenSha256('492817', 'short'), false);
});

// =====================================================================
// 2. Role-Based Access Control (Controls #06, #07)
// =====================================================================
test('RBAC guards isolate admin vs partner_owner vs supervisor vs courier', () => {
    // partner_owner must NOT access global Admin routes
    const res1 = createMockRes();
    let nextCalled = false;
    isAdmin({ user: { id: 10, user_type: 'partner_owner' }, ip: '127.0.0.1', originalUrl: '/api/admin/stats' }, res1, () => { nextCalled = true; });
    assert.equal(nextCalled, false);
    assert.equal(res1.statusCode, 403);

    // admin & owner ARE allowed by isAdmin
    for (const role of ['admin', 'owner']) {
        const resOk = createMockRes();
        let allowed = false;
        isAdmin({ user: { id: 1, user_type: role }, ip: '127.0.0.1', originalUrl: '/api/admin/stats' }, resOk, () => { allowed = true; });
        assert.equal(allowed, true);
    }

    // partner_owner IS allowed by isPartnerOwnerOrAdmin
    const resOwner = createMockRes();
    let ownerAllowed = false;
    isPartnerOwnerOrAdmin({ user: { id: 10, user_type: 'partner_owner' }, ip: '127.0.0.1', originalUrl: '/api/halan/users' }, resOwner, () => { ownerAllowed = true; });
    assert.equal(ownerAllowed, true);

    // partner_courier must NOT pass isSupervisorOrHigher
    const resCourier = createMockRes();
    let courierAllowed = false;
    isSupervisorOrHigher({ user: { id: 22, user_type: 'partner_courier' }, ip: '127.0.0.1', originalUrl: '/api/halan/orders/1' }, resCourier, () => { courierAllowed = true; });
    assert.equal(courierAllowed, false);
    assert.equal(resCourier.statusCode, 403);

    // partner_supervisor DOES pass isSupervisorOrHigher
    const resSup = createMockRes();
    let supAllowed = false;
    isSupervisorOrHigher({ user: { id: 21, user_type: 'partner_supervisor' }, ip: '127.0.0.1', originalUrl: '/api/halan/orders/1' }, resSup, () => { supAllowed = true; });
    assert.equal(supAllowed, true);
});

// =====================================================================
// 3. CSRF Protection & Security Headers (Controls #15, #16)
// =====================================================================
test('csrfProtection blocks missing/mismatched tokens and allows valid cookie+header, GET, or Bearer', () => {
    // Missing CSRF
    const resMissing = createMockRes();
    let nextMissing = false;
    csrfProtection({ method: 'POST', headers: {}, cookies: {}, originalUrl: '/api/bookings', ip: '127.0.0.1' }, resMissing, () => { nextMissing = true; });
    assert.equal(nextMissing, false);
    assert.equal(resMissing.statusCode, 403);

    // Mismatched CSRF
    const resMismatch = createMockRes();
    let nextMismatch = false;
    csrfProtection({
        method: 'PUT',
        headers: { 'x-csrf-token': 'aaaa1111bbbb2222' },
        cookies: { csrfToken: 'cccc3333dddd4444' },
        originalUrl: '/api/halan/orders/5',
        ip: '127.0.0.1',
    }, resMismatch, () => { nextMismatch = true; });
    assert.equal(nextMismatch, false);
    assert.equal(resMismatch.statusCode, 403);

    // Matching CSRF
    const resMatch = createMockRes();
    let nextMatch = false;
    csrfProtection({
        method: 'DELETE',
        headers: { 'x-csrf-token': 'valid-csrf-token-123456' },
        cookies: { csrfToken: 'valid-csrf-token-123456' },
        originalUrl: '/api/halan/orders/5',
        ip: '127.0.0.1',
    }, resMatch, () => { nextMatch = true; });
    assert.equal(nextMatch, true);

    // Safe GET & Mobile Bearer auth bypass
    let getAllowed = false;
    csrfProtection({ method: 'GET', headers: {}, cookies: {} }, createMockRes(), () => { getAllowed = true; });
    assert.equal(getAllowed, true);

    let bearerAllowed = false;
    csrfProtection({ method: 'POST', headers: { authorization: 'Bearer test.jwt.token' }, cookies: {} }, createMockRes(), () => { bearerAllowed = true; });
    assert.equal(bearerAllowed, true);
});

test('securityHeaders attaches Permissions-Policy, X-Content-Type-Options, and strict CSP directives', async () => {
    const req = { method: 'GET', headers: {} };
    const res = createMockRes();
    await new Promise((resolve) => securityHeaders(req, res, resolve));

    assert.equal(res.getHeader('permissions-policy'), 'camera=(), microphone=(), geolocation=(self)');
    assert.equal(res.getHeader('x-content-type-options'), 'nosniff');
    const csp = res.getHeader('content-security-policy');
    assert.ok(csp && csp.includes("object-src 'none'"));
    assert.ok(csp.includes("frame-ancestors 'none'"));
});

// =====================================================================
// 4. CORS Origins Policy (Control #16)
// =====================================================================
test('getAllowedCorsOrigins excludes localhost in production by default and respects opt-in', () => {
    const prevEnv = process.env.NODE_ENV;
    const prevAllowLocal = process.env.ALLOW_LOCALHOST_CORS;
    const prevOrigins = process.env.CORS_ORIGINS;
    try {
        process.env.NODE_ENV = 'production';
        delete process.env.ALLOW_LOCALHOST_CORS;
        delete process.env.CORS_ORIGINS;

        const prodOrigins = getAllowedCorsOrigins();
        assert.equal(prodOrigins.includes('https://qareeblak.com'), true);
        assert.equal(prodOrigins.some((o) => o.includes('localhost')), false);

        process.env.ALLOW_LOCALHOST_CORS = 'true';
        const prodWithLocal = getAllowedCorsOrigins();
        assert.equal(prodWithLocal.some((o) => o.includes('localhost')), true);
    } finally {
        process.env.NODE_ENV = prevEnv;
        if (prevAllowLocal === undefined) delete process.env.ALLOW_LOCALHOST_CORS;
        else process.env.ALLOW_LOCALHOST_CORS = prevAllowLocal;
        if (prevOrigins === undefined) delete process.env.CORS_ORIGINS;
        else process.env.CORS_ORIGINS = prevOrigins;
    }
});

// =====================================================================
// 5. Image Upload Magic Bytes & Fail-Closed Handling (Control #13)
// =====================================================================
test('validateImageMagicBytes accepts JPEG/PNG/WEBP/AVIF and rejects SVG/HTML polyglots', async () => {
    assert.equal(validateImageMagicBytes(Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 1, 2, 3, 4, 5, 6, 7])), true);
    assert.equal(validateImageMagicBytes(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13])), true);
    assert.equal(validateImageMagicBytes(Buffer.from('RIFF\x00\x00\x00\x00WEBP', 'binary')), true);
    assert.equal(validateImageMagicBytes(Buffer.from('\x00\x00\x00\x1cftypavif\x00\x00', 'binary')), true);

    const maliciousSvg = Buffer.from('<svg onload="alert(1)"><script>alert(1)</script></svg>');
    assert.equal(validateImageMagicBytes(maliciousSvg), false);

    // optimizeBuffer must fail closed with HTTP 400 AppError instead of calling next() with no args
    const req = { file: { buffer: maliciousSvg, originalname: 'exploit.jpg', mimetype: 'image/jpeg' } };
    let capturedErr = null;
    await new Promise((resolve) => {
        optimizeBuffer(req, createMockRes(), (err) => {
            capturedErr = err || null;
            resolve();
        });
    });
    assert.ok(capturedErr instanceof AppError);
    assert.equal(capturedErr.statusCode, 400);
});

// =====================================================================
// 6. XSS Sanitizer & Error Masking (Controls #12, #18)
// =====================================================================
test('xssSanitizer strips script tags while preserving passwords and WhatsApp webhook payloads', () => {
    const req = {
        originalUrl: '/api/providers/profile',
        body: {
            name: '<script>alert(1)</script>متجر النور',
            password: 'P@ss<123>word!',
            newPassword: 'N3w<P@ss>!',
        },
        query: { search: '<img src=x onerror=alert(1)>' },
        params: { id: '<svg onload=alert(1)>12</svg>' },
    };
    let nextCalled = false;
    xssSanitizer(req, createMockRes(), () => { nextCalled = true; });
    assert.equal(nextCalled, true);
    assert.equal(req.body.name.includes('<script>'), false);
    assert.equal(req.body.password, 'P@ss<123>word!');
    assert.equal(req.body.newPassword, 'N3w<P@ss>!');
    assert.equal(req.query.search.includes('onerror'), false);
    assert.equal(req.params.id.includes('<svg'), false);

    const webhookReq = {
        originalUrl: '/api/whatsapp/webhook',
        body: { raw: '<keep>' },
    };
    xssSanitizer(webhookReq, createMockRes(), () => {});
    assert.equal(webhookReq.body.raw, '<keep>');
});

test('errorHandler masks internal 500 errors in production and maps invalid JSON/PG syntax to 400', () => {
    const prevEnv = process.env.NODE_ENV;
    try {
        process.env.NODE_ENV = 'production';

        const internalErr = new Error('password authentication failed for user postgres');
        const res500 = createMockRes();
        errorHandler(internalErr, { id: 'req1234', method: 'GET', originalUrl: '/api/test', ip: '127.0.0.1' }, res500, () => {});
        assert.equal(res500.statusCode, 500);
        assert.match(res500.body.refId, /^REF-/);
        assert.equal(res500.body.error.includes('postgres'), false);
        assert.equal(res500.body.stack, undefined);

        const jsonErr = new SyntaxError('Unexpected token } in JSON');
        jsonErr.status = 400;
        jsonErr.body = '{bad';
        const res400 = createMockRes();
        errorHandler(jsonErr, { id: 'req400', method: 'POST', originalUrl: '/api/auth/login', ip: '127.0.0.1' }, res400, () => {});
        assert.equal(res400.statusCode, 400);
    } finally {
        process.env.NODE_ENV = prevEnv;
    }
});

// =====================================================================
// 7. SQL Allowlist & Zod Schemas (Controls #10, #11, #14)
// =====================================================================
test('BaseRepository rejects invalid or injected SQL table identifiers', () => {
    assert.throws(() => new BaseRepository('users; DROP TABLE users--', 'u:'));
    assert.doesNotThrow(() => new BaseRepository('delivery_orders', 'order:'));
});

test('Zod validation schemas enforce strict contracts while preserving Web/Flutter compatibility', () => {
    // Weak password rejected
    assert.throws(() => registerSchema.parse({
        name: 'Test User',
        email: 'user@example.com',
        password: 'password123',
        phone: '01012345678',
    }));

    // Flutter reset-password payload without email remains valid
    const parsedReset = resetPasswordSchema.parse({
        token: '492817',
        newPassword: 'StrongPass!2026',
    });
    assert.equal(parsedReset.token, '492817');

    // Negative delivery fee or invalid quantity rejected
    assert.throws(() => createDeliveryOrderSchema.parse({
        customerName: 'Ali',
        customerPhone: '01012345678',
        deliveryAddress: 'Assiut',
        deliveryFee: -10,
    }));
    assert.throws(() => courierPricingSchema.parse({ deliveryFee: -5 }));
    assert.throws(() => createPayoutSchema.parse({ providerId: 1, amount: -50 }));
    assert.throws(() => forceEditOrderSchema.parse({ price: -1 }));
    assert.throws(() => banUserSchema.parse({ isBanned: 'yes' }));

    // Both Web and Flutter courier statuses are accepted; invalid statuses rejected
    assert.equal(updateCourierStatusSchema.parse({ courierStatus: 'شبه متاح' }).courierStatus, 'شبه متاح');
    assert.equal(updateCourierStatusSchema.parse({ courierStatus: 'في استراحة' }).courierStatus, 'في استراحة');
    assert.throws(() => updateCourierStatusSchema.parse({ courierStatus: 'arbitrary_hacked_status' }));

    // Web snake_case courier order update remains valid
    const parsedUpdate = updateDeliveryOrderSchema.parse({
        status: 'assigned',
        courier_id: 42,
        courier_name: 'مندوب سريع',
        delivery_fee: 25,
    });
    assert.equal(parsedUpdate.status, 'assigned');
    assert.equal(parsedUpdate.courier_id, 42);
    assert.equal(parsedUpdate.delivery_fee, 25);
});

// =====================================================================
// 8. Database SSL Selection (Coolify Internal vs. Neon Standby)
// =====================================================================
test('resolveDbSslConfig supports internal Coolify Postgres with DB_SSL=false while enforcing strict SSL on Neon', () => {
    const internalUrl = 'postgresql://qareeblak:pass@postgres:5432/qareeblak';
    const neonUrl = 'postgresql://neondb_owner:pass@ep-winter-king.neon.tech/neondb';

    // Internal Docker/Coolify Postgres with DB_SSL=false in production -> plain TCP (false)
    assert.equal(
        db.resolveDbSslConfig(internalUrl, { NODE_ENV: 'production', DB_SSL: 'false' }),
        false
    );

    // Production without DB_SSL=false -> SSL enabled
    assert.deepEqual(
        db.resolveDbSslConfig(internalUrl, { NODE_ENV: 'production' }),
        { rejectUnauthorized: false, ca: undefined }
    );

    // Failover back to Neon with DB_SSL=false -> strict SSL still automatically enforced
    assert.deepEqual(
        db.resolveDbSslConfig(neonUrl, { NODE_ENV: 'production', DB_SSL: 'false' }),
        { rejectUnauthorized: true, ca: undefined }
    );

    // Explicit sslmode=require in URL -> SSL enabled even in dev with DB_SSL=false
    assert.deepEqual(
        db.resolveDbSslConfig(`${internalUrl}?sslmode=require`, { NODE_ENV: 'development', DB_SSL: 'false' }),
        { rejectUnauthorized: false, ca: undefined }
    );
});

// =====================================================================
// 9. Evolution API v2 WhatsApp Webhook Auth & Media Normalization
// =====================================================================
test('verifyEvolutionWebhook accepts HMAC-SHA256 and shared secret headers while rejecting forged/missing credentials', () => {
    const whatsapp = require('../routes/whatsapp');
    const prevSecret = process.env.EVOLUTION_WEBHOOK_SECRET;
    const prevEnv = process.env.NODE_ENV;

    try {
        process.env.NODE_ENV = 'production';
        process.env.EVOLUTION_WEBHOOK_SECRET = 'test_evolution_secret_12345';

        const payload = { event: 'messages.upsert', data: { key: { id: 'msg1' } } };
        const rawBody = Buffer.from(JSON.stringify(payload));
        const digest = nodeCrypto
            .createHmac('sha256', process.env.EVOLUTION_WEBHOOK_SECRET)
            .update(rawBody)
            .digest('hex');

        // HMAC with sha256= prefix
        assert.equal(
            whatsapp.verifyEvolutionWebhook({
                headers: { 'x-evolution-hmac-sha256': `sha256=${digest}` },
                rawBody,
                body: payload,
            }),
            true
        );

        // Bare HMAC hex on x-hub-signature-256
        assert.equal(
            whatsapp.verifyEvolutionWebhook({
                headers: { 'x-hub-signature-256': digest },
                rawBody,
                body: payload,
            }),
            true
        );

        // Evolution v2 custom header x-webhook-secret and apikey
        assert.equal(
            whatsapp.verifyEvolutionWebhook({
                headers: { 'x-webhook-secret': 'test_evolution_secret_12345' },
                rawBody,
                body: payload,
            }),
            true
        );
        assert.equal(
            whatsapp.verifyEvolutionWebhook({
                headers: { apikey: 'test_evolution_secret_12345' },
                rawBody,
                body: payload,
            }),
            true
        );

        // Reject wrong secret, wrong HMAC, or missing headers
        assert.equal(
            whatsapp.verifyEvolutionWebhook({
                headers: { 'x-webhook-secret': 'wrong_secret' },
                rawBody,
                body: payload,
            }),
            false
        );
        assert.equal(
            whatsapp.verifyEvolutionWebhook({
                headers: { 'x-evolution-hmac-sha256': 'sha256=deadbeef' },
                rawBody,
                body: payload,
            }),
            false
        );
        assert.equal(
            whatsapp.verifyEvolutionWebhook({ headers: {}, rawBody, body: payload }),
            false
        );

        // Reject missing EVOLUTION_WEBHOOK_SECRET in production
        delete process.env.EVOLUTION_WEBHOOK_SECRET;
        assert.equal(
            whatsapp.verifyEvolutionWebhook({
                headers: { 'x-webhook-secret': 'anything' },
                rawBody,
                body: payload,
            }),
            false
        );
    } finally {
        if (prevSecret === undefined) delete process.env.EVOLUTION_WEBHOOK_SECRET;
        else process.env.EVOLUTION_WEBHOOK_SECRET = prevSecret;
        if (prevEnv === undefined) delete process.env.NODE_ENV;
        else process.env.NODE_ENV = prevEnv;
    }
});

test('parseIncomingWebhookMessage normalizes text, image, document, video, audio, and location payloads', () => {
    const whatsapp = require('../routes/whatsapp');

    const textMsg = whatsapp.parseIncomingWebhookMessage({
        key: { remoteJid: '201012345678@s.whatsapp.net', fromMe: false, id: 'm1' },
        pushName: 'Ahmed',
        message: { extendedTextMessage: { text: 'السلام عليكم' } },
    });
    assert.equal(textMsg.type, 'text');
    assert.equal(textMsg.text, 'السلام عليكم');
    assert.equal(textMsg.senderPhone, '201012345678');
    assert.equal(textMsg.fromMe, false);

    const imgMsg = whatsapp.parseIncomingWebhookMessage({
        key: { remoteJid: '201012345678@s.whatsapp.net', fromMe: false, id: 'm2' },
        base64: 'AAAABBBB',
        message: {
            ephemeralMessage: {
                message: {
                    imageMessage: { caption: 'روشتة', mimetype: 'image/jpeg' },
                },
            },
        },
    });
    assert.equal(imgMsg.type, 'image');
    assert.equal(imgMsg.caption, 'روشتة');
    assert.equal(imgMsg.mimetype, 'image/jpeg');
    assert.equal(imgMsg.hasBase64, true);
    assert.equal(imgMsg.base64Length, 8);

    const docMsg = whatsapp.parseIncomingWebhookMessage({
        key: { remoteJid: '201012345678@s.whatsapp.net', fromMe: true, id: 'm3' },
        message: {
            documentWithCaptionMessage: {
                message: {
                    documentMessage: {
                        fileName: 'invoice.pdf',
                        mimetype: 'application/pdf',
                        caption: 'فاتورة الطلب',
                    },
                },
            },
        },
    });
    assert.equal(docMsg.type, 'document');
    assert.equal(docMsg.fileName, 'invoice.pdf');
    assert.equal(docMsg.mimetype, 'application/pdf');
    assert.equal(docMsg.caption, 'فاتورة الطلب');
    assert.equal(docMsg.fromMe, true);

    const vidMsg = whatsapp.parseIncomingWebhookMessage({
        key: { remoteJid: '201012345678@s.whatsapp.net', fromMe: false, id: 'm4' },
        message: { videoMessage: { caption: 'فيديو', mimetype: 'video/mp4', seconds: 12 } },
    });
    assert.equal(vidMsg.type, 'video');
    assert.equal(vidMsg.seconds, 12);

    const audioMsg = whatsapp.parseIncomingWebhookMessage({
        key: { remoteJid: '201012345678@s.whatsapp.net', fromMe: false, id: 'm5' },
        message: { audioMessage: { mimetype: 'audio/ogg; codecs=opus', ptt: true, seconds: 5 } },
    });
    assert.equal(audioMsg.type, 'audio');
    assert.equal(audioMsg.ptt, true);
    assert.equal(audioMsg.seconds, 5);

    const locMsg = whatsapp.parseIncomingWebhookMessage({
        key: { remoteJid: '201012345678@s.whatsapp.net', fromMe: false, id: 'm6' },
        message: {
            locationMessage: {
                degreesLatitude: 27.18096,
                degreesLongitude: 31.18368,
                name: 'أسيوط',
                address: 'شارع الجمهورية',
            },
        },
    });
    assert.equal(locMsg.type, 'location');
    assert.equal(locMsg.latitude, 27.18096);
    assert.equal(locMsg.longitude, 31.18368);
    assert.equal(locMsg.name, 'أسيوط');
});

// =====================================================================
// 10. Pino & pino-http Log Redaction (Webhook Secrets & API Keys)
// =====================================================================
test('Pino logger and pino-http redact webhook secrets, API keys, signatures, auth headers, and cookies', () => {
    const { Writable } = require('stream');
    const { EventEmitter } = require('events');
    const pinoHttp = require('pino-http');
    const logger = require('../utils/logger');

    const chunks = [];
    const memoryStream = new Writable({
        write(chunk, _encoding, callback) {
            chunks.push(chunk.toString('utf8'));
            callback();
        },
    });

    const testLogger = logger.createLogger(memoryStream);
    const secrets = {
        webhookSecret: 'super_secret_webhook_val_123',
        apikey: 'super_secret_evolution_apikey_456',
        xApiKey: 'super_secret_x_api_key_789',
        hmacSig: 'sha256=super_secret_hmac_abc',
        hubSig: 'sha256=super_secret_hub_sig_def',
        auth: 'Bearer super_secret_jwt_token_ghi',
        cookie: 'token=super_secret_cookie_jkl',
        setCookie: 'token=super_secret_set_cookie_mno',
    };

    testLogger.info(
        {
            req: {
                method: 'POST',
                url: '/api/whatsapp/webhook',
                headers: {
                    'x-webhook-secret': secrets.webhookSecret,
                    apikey: secrets.apikey,
                    'x-api-key': secrets.xApiKey,
                    'x-evolution-hmac-sha256': secrets.hmacSig,
                    'x-hub-signature-256': secrets.hubSig,
                    authorization: secrets.auth,
                    cookie: secrets.cookie,
                    host: 'api.qareeblak.com',
                },
            },
            res: {
                statusCode: 200,
                headers: {
                    'set-cookie': [secrets.setCookie],
                },
            },
        },
        'Direct request log test'
    );

    // Also exercise pino-http inheriting the shared logger config
    const httpMiddleware = pinoHttp({ logger: testLogger });
    const mockReq = {
        method: 'POST',
        url: '/api/whatsapp/webhook',
        headers: {
            'x-webhook-secret': secrets.webhookSecret,
            apikey: secrets.apikey,
            authorization: secrets.auth,
            host: 'api.qareeblak.com',
        },
        socket: { remoteAddress: '127.0.0.1' },
    };
    const mockRes = new EventEmitter();
    mockRes.statusCode = 200;
    mockRes.getHeaders = () => ({ 'set-cookie': [secrets.setCookie] });
    mockRes.getHeader = (name) => mockRes.getHeaders()[String(name).toLowerCase()];

    let nextCalled = false;
    httpMiddleware(mockReq, mockRes, () => {
        nextCalled = true;
    });
    assert.equal(nextCalled, true);
    mockRes.emit('finish');

    const output = chunks.join('');
    assert.ok(output.includes('[Redacted]'), 'Expected [Redacted] placeholder in Pino output');

    for (const [key, secretValue] of Object.entries(secrets)) {
        assert.equal(
            output.includes(secretValue),
            false,
            `Plaintext secret "${key}" leaked into Pino logs`
        );
    }

    const lines = output.trim().split(/\r?\n/).map((line) => JSON.parse(line));
    assert.ok(lines.length >= 2, 'Expected both direct and pino-http log lines');

    const directEntry = lines[0];
    assert.equal(directEntry.req.headers['x-webhook-secret'], '[Redacted]');
    assert.equal(directEntry.req.headers.apikey, '[Redacted]');
    assert.equal(directEntry.req.headers['x-api-key'], '[Redacted]');
    assert.equal(directEntry.req.headers['x-evolution-hmac-sha256'], '[Redacted]');
    assert.equal(directEntry.req.headers['x-hub-signature-256'], '[Redacted]');
    assert.equal(directEntry.req.headers.authorization, '[Redacted]');
    assert.equal(directEntry.req.headers.cookie, '[Redacted]');
    assert.equal(directEntry.res.headers['set-cookie'], '[Redacted]');

    const httpEntry = lines[1];
    assert.equal(httpEntry.req.headers['x-webhook-secret'], '[Redacted]');
    assert.equal(httpEntry.req.headers.apikey, '[Redacted]');
    assert.equal(httpEntry.req.headers.authorization, '[Redacted]');
    assert.equal(httpEntry.res.headers['set-cookie'], '[Redacted]');
});
