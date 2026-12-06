const crypto = require('crypto');
const { rateLimit } = require('express-rate-limit');
const RedisStore = require('rate-limit-redis').default;
const helmet = require('helmet');
const logger = require('../utils/logger');
const { client: redisClient } = require('../utils/redis');

let hasWarnedMemoryFallback = false;

// 1. DYNAMIC RATE LIMITERS
// ==========================================

// ==========================================
// 1. ELITE TIERED RATE LIMITERS (Sliding Window)
// ==========================================

class DynamicRedisStore {
    constructor(prefix = 'rl:') {
        this.prefix = prefix;
        this._options = null;
        this._redisStore = null;
        this._memory = new Map();
    }

    init(options) {
        this._options = options;
        if (this._redisStore) {
            this._redisStore.init(options);
        }
    }

    _getActiveRedisStore() {
        if (!redisClient || redisClient.status !== 'ready') {
            return null;
        }
        if (!this._redisStore) {
            const store = new RedisStore({
                prefix: this.prefix,
                sendCommand: async (...args) => {
                    const [command, ...rest] = args;
                    if (Array.isArray(command)) {
                        return redisClient.call(command[0], ...command.slice(1));
                    }
                    return redisClient.call(command, ...rest);
                },
            });
            if (this._options) {
                store.init(this._options);
            }
            this._redisStore = store;
        }
        return this._redisStore;
    }

    _incrementMemory(key) {
        const windowMs = Number(this._options?.windowMs || 60000);
        const now = Date.now();
        if (this._memory.size > 5000) {
            for (const [k, v] of this._memory.entries()) {
                if (!v || v.resetMs <= now) {
                    this._memory.delete(k);
                }
            }
            if (this._memory.size > 10000) {
                this._memory.clear();
            }
        }
        const existing = this._memory.get(key);
        if (!existing || existing.resetMs <= now) {
            const entry = { totalHits: 1, resetMs: now + windowMs };
            this._memory.set(key, entry);
            return { totalHits: entry.totalHits, resetTime: new Date(entry.resetMs) };
        }
        existing.totalHits += 1;
        return { totalHits: existing.totalHits, resetTime: new Date(existing.resetMs) };
    }

    async increment(key) {
        const redisStore = this._getActiveRedisStore();
        if (redisStore) {
            try {
                return await redisStore.increment(key);
            } catch (err) {
                logger.warn(`[RateLimiter] Redis increment failed, falling back to memory: ${err.message}`);
            }
        }
        if (!hasWarnedMemoryFallback) {
            hasWarnedMemoryFallback = true;
            logger.warn('🚨 [RateLimiter] Redis not ready yet; using temporary local MemoryStore until Redis connects.');
        }
        return this._incrementMemory(key);
    }

    async decrement(key) {
        const redisStore = this._getActiveRedisStore();
        if (redisStore) {
            try {
                await redisStore.decrement(key);
                return;
            } catch (_) {}
        }
        const existing = this._memory.get(key);
        if (existing && existing.totalHits > 0) existing.totalHits -= 1;
    }

    async resetKey(key) {
        const redisStore = this._getActiveRedisStore();
        if (redisStore) {
            try {
                await redisStore.resetKey(key);
            } catch (_) {}
        }
        this._memory.delete(key);
    }
}

const createStore = (prefix) => new DynamicRedisStore(prefix);

// Normalize IP keys safely for IPv6 and proxy scenarios.
const getIpKey = (req) => req.ip || req.socket?.remoteAddress || '127.0.0.1';

// A. Low-Trust / Public Rate Limiter (IP Based)
// Prevents high-velocity scanning/probing
const publicLimiter = rateLimit({
    store: createStore('rl:public:'),
    windowMs: 5 * 60 * 1000, // 5 minutes
    max: 1500, // Increased for NAT/Corporate networks
    message: { error: '⚠️ نشاط غير طبيعي من عنوانك. يرجى المحاولة لاحقاً.' },
    standardHeaders: true,
    legacyHeaders: false,
    validate: { ip: false, xForwardedForHeader: false },
});

// B. Strict Auth Limiter (Prevents Brute Force)
const authLimiter = rateLimit({
    store: createStore('rl:auth:'),
    windowMs: 15 * 60 * 1000, // 15 minutes
    max: 20, // 20 attempts per IP
    keyGenerator: (req) => `rl_auth_${getIpKey(req)}`,
    validate: { keyGeneratorIpFallback: false, ip: false, xForwardedForHeader: false },
    message: { error: '❌ تم حظر هاتفك لكثرة محاولات الدخول الفاشلة. انتظر 15 دقيقة.' },
    standardHeaders: true,
    legacyHeaders: false,
});

// C. Checkout & Payment Limiter (User + IP Based)
// Prevents high-concurrency race condition attempts & carding bots
const checkoutLimiter = rateLimit({
    store: createStore('rl:checkout:'),
    windowMs: 1 * 60 * 1000, // 1 minute
    max: 5, // Allow 5 retries per minute to accommodate payment failures
    keyGenerator: (req) => `rl_checkout_${req.user?.id || getIpKey(req)}`,
    validate: { keyGeneratorIpFallback: false, ip: false, xForwardedForHeader: false },
    message: { error: '🔔 أنت تقوم بإنشاء طلبات بسرعة كبيرة. يرجى الانتظار دقيقة.' },
    standardHeaders: true,
    legacyHeaders: false,
});

// D. Chat/Message Limiter (User Based)
const chatLimiter = rateLimit({
    store: createStore('rl:chat:'),
    windowMs: 60 * 1000,
    max: 15,
    keyGenerator: (req) => `rl_chat_${req.user?.id || getIpKey(req)}`,
    validate: { keyGeneratorIpFallback: false, ip: false, xForwardedForHeader: false },
    message: { error: '💬 أنت ترسل رسائل بسرعة كبيرة جداً.' },
    standardHeaders: true,
    legacyHeaders: false,
    skip: (req) => req.method === 'GET',
});

// E. Order/Booking Limiter
const orderLimiter = rateLimit({
    store: createStore('rl:order:'),
    windowMs: 1 * 60 * 1000,
    max: 5, // Allow slightly more for order creation
    keyGenerator: (req) => `rl_order_${req.user?.id || getIpKey(req)}`,
    validate: { keyGeneratorIpFallback: false, ip: false, xForwardedForHeader: false },
    message: { error: '⚠️ أنت تقوم بإنشاء طلبات بسرعة كبيرة. يرجى الانتظار دقيقة.' },
    standardHeaders: true,
    legacyHeaders: false,
});

// F. Guest Login Limiter (Very Strict — prevents DB flooding with fake guest accounts)
const guestLoginLimiter = rateLimit({
    store: createStore('rl:guest:'),
    windowMs: 60 * 60 * 1000, // 1 hour window
    max: 3, // Max 3 guest accounts per IP per hour
    keyGenerator: (req) => `rl_guest_${getIpKey(req)}`,
    validate: { keyGeneratorIpFallback: false, ip: false, xForwardedForHeader: false },
    message: { error: 'تم الوصول إلى الحد الأقصى لتسجيل الدخول كزائر. يرجى المحاولة لاحقاً أو إنشاء حساب حقيقي.' },
    standardHeaders: true,
    legacyHeaders: false,
});

// ==========================================
// 2. HELMET CSP CONFIGURATION (Enterprise strict)
// ==========================================
// Dynamic CSP based on environment
const connectSrcDirective = process.env.NODE_ENV === 'production'
    ? [
        "'self'",
        'https://qareeblak.com',
        'https://www.qareeblak.com',
        'https://api.qareeblak.com',
        'https://wa.qareeblak.com',
        'wss://qareeblak.com',
        'wss://www.qareeblak.com',
        'wss://api.qareeblak.com'
    ]
    : ["'self'", "ws://localhost:*", "ws://127.0.0.1:*", "http://localhost:*", "http://127.0.0.1:*"];

// Allow additional domains from env var (e.g. ALLOWED_ORIGINS="https://api.example.com,wss://api.example.com")
if (process.env.ALLOWED_ORIGINS) {
    process.env.ALLOWED_ORIGINS.split(',').forEach(origin => connectSrcDirective.push(origin.trim()));
}

const baseSecurityHeaders = helmet({
    contentSecurityPolicy: {
        directives: {
            defaultSrc: ["'self'"],
            scriptSrc: ["'self'", "'unsafe-inline'", "'unsafe-eval'", "https://unpkg.com", "https://cdnjs.cloudflare.com"],
            styleSrc: ["'self'", "'unsafe-inline'", "https://fonts.googleapis.com", "https://unpkg.com"],
            fontSrc: ["'self'", "https://fonts.gstatic.com"],
            imgSrc: ["'self'", "data:", "https://*.tile.openstreetmap.org", "https://unpkg.com", "https://res.cloudinary.com"],
            connectSrc: connectSrcDirective,
            objectSrc: ["'none'"],
            baseUri: ["'self'"],
            frameAncestors: ["'none'"],
            formAction: ["'self'"],
        },
    },
    hsts: process.env.NODE_ENV === 'production'
        ? { maxAge: 31536000, includeSubDomains: true, preload: true }
        : false,
    referrerPolicy: { policy: 'strict-origin-when-cross-origin' },
    crossOriginEmbedderPolicy: false,
    crossOriginResourcePolicy: { policy: "cross-origin" }
});

const securityHeaders = (req, res, next) => {
    res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=(self)');
    return baseSecurityHeaders(req, res, next);
};

// ==========================================
// 3. XSS SANITIZER (uses custom middleware/xss.js)
// ==========================================
const xssSanitizer = require('./xss');

const csrfProtection = (req, res, next) => {
    // 1. Skip safe methods
    if (['GET', 'HEAD', 'OPTIONS'].includes(req.method)) return next();

    // 1.5 If using Bearer auth, skip CSRF (token-based auth is not vulnerable to CSRF)
    const authHeader = req.headers.authorization;
    if (authHeader && authHeader.startsWith('Bearer ')) {
        return next();
    }

    // 2. Double-Submit Cookie Check with timing-safe comparison
    const csrfHeader = String(req.headers['x-csrf-token'] || '');
    const csrfCookie = String(req.cookies?.csrfToken || '');

    let tokensMatch = false;
    if (csrfHeader.length > 0 && csrfCookie.length > 0) {
        const headerBuf = Buffer.from(csrfHeader, 'utf8');
        const cookieBuf = Buffer.from(csrfCookie, 'utf8');
        if (headerBuf.length === cookieBuf.length) {
            tokensMatch = crypto.timingSafeEqual(headerBuf, cookieBuf);
        }
    }

    if (!tokensMatch) {
        logger.warn(`🚨 [CSRF Protection] Blocked ${req.method} request to ${req.originalUrl} from ${req.ip}. Header: ${!!csrfHeader}, Cookie: ${!!csrfCookie}`);
        return res.status(403).json({ 
            error: 'حماية النظام: طلب غير مصرح به (CSRF). يرجى تحديث الصفحة والمحاولة مرة أخرى.' 
        });
    }
    next();
};

module.exports = {
    globalLimiter: publicLimiter,
    publicLimiter,
    authLimiter,
    chatLimiter,
    checkoutLimiter,
    orderLimiter,
    guestLoginLimiter,
    securityHeaders,
    xssSanitizer,
    csrfProtection
};
