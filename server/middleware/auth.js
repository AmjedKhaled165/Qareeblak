const jwt = require('jsonwebtoken');
const db = require('../db');
const { client: redisClient } = require('../utils/redis');
const CircuitBreaker = require('opossum');
const logger = require('../utils/logger');

// 🚨 CRITICAL: Crash on missing secret (Security Hardening)
const JWT_SECRET = process.env.JWT_ACCESS_SECRET || process.env.JWT_SECRET;
const JWT_REFRESH_SECRET = process.env.JWT_REFRESH_SECRET || process.env.JWT_SECRET;

// 🔑 [Big Tech] Secrets Rotation Pool
// Primary secret is first in the list. Verification checks all.
const envPool = process.env.JWT_SECRET_POOL
    ? process.env.JWT_SECRET_POOL.split(',').map(s => s.trim()).filter(Boolean)
    : [];
const SECRET_POOL = Array.from(new Set([JWT_SECRET, ...envPool].filter(Boolean)));

if (!JWT_SECRET) {
    logger.error('🔥 FATAL ERROR: JWT_ACCESS_SECRET IS MISSING. SERVER REFUSES TO START.');
    process.exit(1);
}

/**
 * Validates a JWT against the secret pool (Zero-Downtime Rotation)
 */
function verifyJWT(token, type = 'access') {
    const pool = type === 'access' ? SECRET_POOL : [JWT_REFRESH_SECRET];
    let lastErr = null;

    for (const secret of pool) {
        try {
            return jwt.verify(token, secret);
        } catch (err) {
            lastErr = err;
            if (err.name === 'JsonWebTokenError' && err.message === 'invalid signature') continue;
            break; // Expired or other error - stop pool check
        }
    }
    throw lastErr;
}

// Cache TTL for user session data (60 seconds)
// Short enough to reflect bans quickly, long enough to dramatically cut DB queries
const USER_CACHE_TTL = 60;

// ==========================================
// THUNDERING HERD PROTECTION (Circuit Breaker)
// ==========================================
// If Redis dies, 10,000 requests will hit the DB concurrently, bringing down Postgres.
// We intercept DB fallback requests with a Circuit Breaker.
const AUTH_USER_COLUMNS = 'id, name, email, user_type, phone, avatar, is_banned, token_version, cancellation_count';
const dbQueryBreaker = new CircuitBreaker(
    async (userId) => {
        return await db.query(
            `SELECT ${AUTH_USER_COLUMNS} FROM users WHERE id = $1`,
            [userId]
        );
    },
    {
        timeout: 3000, // 3 seconds timeout per DB query
        errorThresholdPercentage: 50, // When 50% of requests fail, open the circuit
        resetTimeout: 10000, // After 10 seconds, try a probe request
        volumeThreshold: 20 // Only trigger if we get 20 requests in 10 seconds
    }
);

dbQueryBreaker.on('open', () => logger.warn('🔥 DB CIRCUIT OPEN: Redis is down and DB is struggling! Rejecting auth requests to save Postgres.'));
dbQueryBreaker.on('halfOpen', () => logger.info('⚙️ DB CIRCUIT HALF-OPEN: Testing if Postgres has recovered...'));
dbQueryBreaker.on('close', () => logger.info('✅ DB CIRCUIT CLOSED: Postgres recovered, auth traffic flowing normally.'));
dbQueryBreaker.on('fallback', () => {
    logger.error('🛡️ DB FALLBACK ACTIVATED: Returning 503 Service Unavailable to shed load.');
    throw new Error('SERVICE_UNAVAILABLE'); // Caught by middleware and returns 503
});

/**
 * Get user from Redis cache or database.
 * Caches result in Redis to avoid per-request DB lookups (major performance win at scale).
 * @param {number} userId
 * @returns {Promise<object|null>} user object or null
 */
async function getUserWithCache(userId) {
    const cacheKey = `user_session:${userId}`;

    // 1. Try Redis cache first
    if (redisClient && redisClient.status === 'ready') {
        try {
            const cached = await redisClient.get(cacheKey);
            if (cached) {
                return JSON.parse(cached);
            }
        } catch (cacheErr) {
            // Cache error is non-fatal - fall through to DB
        }
    }

    // 2. Cache miss — query the database WITH CIRCUIT BREAKER
    let result;
    try {
        result = await dbQueryBreaker.fire(userId);
    } catch (cbErr) {
        if (cbErr.message === 'SERVICE_UNAVAILABLE' || cbErr.code === 'EOPENBREAKER') {
            throw cbErr; // Allow route middleware to catch and return 503
        }
        return null;
    }

    if (result.rows.length === 0) return null;

    const user = result.rows[0];

    // Backward-compatible defaults for environments with partial migrations.
    if (user.token_version === undefined || user.token_version === null) {
        user.token_version = 1;
    }
    if (user.cancellation_count === undefined || user.cancellation_count === null) {
        user.cancellation_count = 0;
    }
    if (!user.role || user.role === 'user') {
        user.role = user.user_type;
    }

    // 3. Store in cache (non-fatal if Redis is down)
    if (redisClient && redisClient.status === 'ready') {
        try {
            await redisClient.set(cacheKey, JSON.stringify(user), 'EX', USER_CACHE_TTL);
        } catch (cacheErr) {
            // Non-fatal - continue without caching
        }
    }

    return user;
}

/**
 * Invalidate a user's auth cache (call this when user is banned/updated).
 * @param {number} userId
 */
async function invalidateUserCache(userId) {
    if (redisClient && redisClient.status === 'ready') {
        try {
            await redisClient.del(`user_session:${userId}`);
        } catch (err) { /* non-fatal */ }
    }
}

/**
 * Middleware to verify JWT token and attach user to request.
 * Uses Redis caching to avoid per-request DB queries under load.
 */
const verifyToken = async (req, res, next) => {
    const authHeader = req.headers.authorization;
    let token = null;

    if (authHeader && authHeader.startsWith('Bearer ')) {
        token = authHeader.split(' ')[1];
    } else if (req.cookies && req.cookies.accessToken) {
        // [SECURITY] Support for HttpOnly cookies (Protection against XSS)
        token = req.cookies.accessToken;
    }

    if (!token) {
        logger.warn({
            event: 'auth_rejected',
            reason: 'missing_token',
            ip: req.ip,
            path: req.originalUrl,
            requestId: req.id
        }, 'Unauthenticated request blocked');
        return res.status(401).json({ error: 'غير مصرح - يرجى تسجيل الدخول' });
    }

    try {
        const decoded = verifyJWT(token, 'access');

        // SECURITY PATCH: Prevents using Refresh Tokens as Access Tokens
        if (decoded.type === 'refresh') {
            return res.status(401).json({ error: 'Refresh token cannot be used to access API endpoints' });
        }

        // Fetch user (from cache or DB)
        const user = await getUserWithCache(decoded.id);

        if (!user) {
            return res.status(401).json({ error: 'المستخدم غير موجود أو تم حذفه' });
        }

        // Security: Instantly kick out banned users
        // (cache TTL is 60s so ban propagates within 1 minute)
        if (user.is_banned) {
            await invalidateUserCache(decoded.id); // Clear cache so re-check is instant next time
            return res.status(403).json({ error: 'لقد تم حظر حسابك لمخالفة القوانين' });
        }

        // Check for Token Revocation (Enterprise Requirement — require v when user.token_version exists)
        if (user.token_version !== undefined && user.token_version !== null && decoded.v !== user.token_version) {
            logger.warn({
                event: 'auth_rejected',
                reason: 'token_version_mismatch',
                userId: user.id,
                ip: req.ip,
                path: req.originalUrl,
                requestId: req.id
            }, 'Rejected revoked JWT session');
            return res.status(401).json({ error: 'انتهت صلاحية هذه الجلسة - يرجى تسجيل الدخول من جديد (Session Revoked)' });
        }

        req.user = user;
        next();
    } catch (error) {
        if (error.message === 'SERVICE_UNAVAILABLE' || error.code === 'EOPENBREAKER') {
            return res.status(503).json({ error: 'الخدمة تواجه ضغطاً كبيراً، يرجى المحاولة بعد قليل (حماية النظام)' });
        }
        if (error.name === 'TokenExpiredError') {
            return res.status(401).json({ error: 'انتهت صلاحية الجلسة - يرجى إعادة تسجيل الدخول' });
        }
        return res.status(401).json({ error: 'جلسة غير صالحة - يرجى إعادة تسجيل الدخول' });
    }
};

/**
 * Middleware to check if user has admin privileges
 */
const isAdmin = (req, res, next) => {
    const adminTypes = ['admin', 'owner'];
    if (!req.user || !adminTypes.includes(req.user.user_type)) {
        logger.warn({
            event: 'access_denied',
            guard: 'isAdmin',
            userId: req.user?.id || null,
            role: req.user?.user_type || null,
            ip: req.ip,
            path: req.originalUrl,
            requestId: req.id
        }, 'Unauthorized admin route access attempt');
        return res.status(403).json({ error: 'غير مصرح - تتطلب صلاحيات مسئول' });
    }
    next();
};

/**
 * Middleware for partner-owner management endpoints that also permit platform admins
 */
const isPartnerOwnerOrAdmin = (req, res, next) => {
    const allowed = ['admin', 'owner', 'partner_owner'];
    if (!req.user || !allowed.includes(req.user.user_type)) {
        logger.warn({
            event: 'access_denied',
            guard: 'isPartnerOwnerOrAdmin',
            userId: req.user?.id || null,
            role: req.user?.user_type || null,
            ip: req.ip,
            path: req.originalUrl,
            requestId: req.id
        }, 'Unauthorized partner-owner route access attempt');
        return res.status(403).json({ error: 'غير مصرح - تتطلب صلاحيات المالك أو الإدارة' });
    }
    next();
};

/**
 * Middleware to check if user is a Partner Supervisor, Partner Owner, Admin, or Owner
 */
const isSupervisorOrHigher = (req, res, next) => {
    const allowed = ['partner_owner', 'partner_supervisor', 'supervisor', 'admin', 'owner'];
    if (!req.user || !allowed.includes(req.user.user_type)) {
        logger.warn({
            event: 'access_denied',
            guard: 'isSupervisorOrHigher',
            userId: req.user?.id || null,
            role: req.user?.user_type || null,
            ip: req.ip,
            path: req.originalUrl,
            requestId: req.id
        }, 'Unauthorized supervisor/owner route access attempt');
        return res.status(403).json({ error: 'غير مصرح - تتطلب صلاحيات مشرف أو أعلى' });
    }
    next();
};

/**
 * Middleware to check if user is a provider or admin
 */
const isProviderOrAdmin = (req, res, next) => {
    const type = req.user?.user_type;
    const allowedTypes = ['provider', 'admin', 'partner_owner', 'partner_supervisor'];
    if (!req.user || !allowedTypes.includes(type)) {
        return res.status(403).json({ error: 'غير مصرح - للمقدمين فقط' });
    }
    next();
};

/**
 * Middleware to check if user is a Halan Partner, Courier, or Admin
 */
const isPartnerOrAdmin = (req, res, next) => {
    const type = req.user?.user_type;
    const partnerTypes = ['partner_owner', 'partner_supervisor', 'partner_courier', 'courier', 'admin', 'owner'];

    if (!req.user || !partnerTypes.includes(type)) {
        return res.status(403).json({ error: 'غير مصرح - خاص بشركاء التوصيل' });
    }
    next();
};

/**
 * Enterprise Socket.io Authentication Middleware
 * Uses caching like HTTP middleware for consistent performance.
 */
const verifySocketToken = async (socket, next) => {
    try {
        let token = socket.handshake.auth.token || socket.handshake.headers['authorization']?.split(' ')[1];
        if (!token && socket.handshake.headers?.cookie) {
            const cookies = socket.handshake.headers.cookie.split(';').map((c) => c.trim());
            const accessCookie = cookies.find((c) => c.startsWith('accessToken='));
            if (accessCookie) {
                token = accessCookie.substring('accessToken='.length);
            }
        }
        if (!token) return next(new Error('Authentication error: Token missing'));

        const decoded = verifyJWT(token, 'access');

        // SECURITY PATCH: Prevents using Refresh Tokens as Access Tokens
        if (decoded.type === 'refresh') {
            return next(new Error('Authentication error: Refresh token not allowed'));
        }

        const user = await getUserWithCache(decoded.id);

        if (!user || user.is_banned) {
            return next(new Error('Authentication error: Invalid or banned user'));
        }

        // Check for Token Revocation
        if (user.token_version != null && decoded.v !== user.token_version) {
            return next(new Error('Authentication error: Session revoked'));
        }

        socket.user = user;
        next();
    } catch (error) {
        next(new Error('Authentication error: Invalid Token'));
    }
};

/**
 * Optional Auth middleware: attaches req.user if token is valid, proceeds without error if unauthenticated
 */
const optionalAuth = async (req, res, next) => {
    const authHeader = req.headers.authorization;
    let token = null;

    if (authHeader && authHeader.startsWith('Bearer ')) {
        token = authHeader.split(' ')[1];
    } else if (req.cookies && req.cookies.accessToken) {
        token = req.cookies.accessToken;
    }

    if (!token) {
        req.user = null;
        return next();
    }

    try {
        const decoded = verifyJWT(token, 'access');
        if (decoded && decoded.type !== 'refresh') {
            const user = await getUserWithCache(decoded.id);
            if (user && !user.is_banned && (user.token_version == null || decoded.v === user.token_version)) {
                req.user = user;
            }
        }
    } catch (_) {}
    next();
};

module.exports = {
    verifyToken,
    optionalAuth,
    isAdmin,
    isPartnerOwnerOrAdmin,
    isSupervisorOrHigher,
    isProviderOrAdmin,
    isPartnerOrAdmin,
    verifySocketToken,
    invalidateUserCache, // Export so ban/update routes can call it
};
