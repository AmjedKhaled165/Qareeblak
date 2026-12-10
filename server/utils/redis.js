const Redis = require('ioredis');
const logger = require('./logger');

const normalizeRedisUrl = (url) => {
    if (url.includes('upstash.io') && url.startsWith('redis://')) {
        return url.replace(/^redis:\/\//, 'rediss://');
    }
    return url;
};

let redisUrl = normalizeRedisUrl(process.env.REDIS_URL || 'redis://localhost:6379');
const MAX_REDIS_RETRIES = Number(process.env.REDIS_MAX_RETRIES || 5);
const RECONNECT_LOG_INTERVAL_MS = 60000;
let _etimedoutCount = 0;

if (process.env.REDIS_URL && process.env.REDIS_URL !== redisUrl) {
    logger.warn('⚠️  Auto-corrected Upstash REDIS_URL to use rediss:// (TLS required by Upstash)');
}

// تكوين Redis مع دعم SSL و Timeout للـ Upstash أو أي Redis سحابي
// Detect Upstash quota-exceeded — stop all retries immediately to avoid wasting the daily budget.
let _quotaExceeded = false;
let _redisDisabled = false;
let _lastReconnectLogAt = 0;

const getRedisConnectionOptions = (url = redisUrl, overrides = {}) => {
    const isTlsRedis = /^rediss:\/\//i.test(url);
    let redisHost = null;
    try {
        redisHost = new URL(url).hostname;
    } catch (_) {
        redisHost = null;
    }

    return {
        ...(isTlsRedis ? {
            tls: {
                rejectUnauthorized: process.env.REDIS_TLS_REJECT_UNAUTHORIZED !== 'false',
                ...(redisHost ? { servername: redisHost } : {}),
            }
        } : {}),
        connectTimeout: Number(process.env.REDIS_CONNECT_TIMEOUT_MS || 5000),
        commandTimeout: 5000,
        keepAlive: 10000,
        maxRetriesPerRequest: null,
        ...overrides,
    };
};

const client = new Redis(redisUrl, getRedisConnectionOptions(redisUrl, {
    retryStrategy(times) {
        if (_quotaExceeded || _redisDisabled) return null; // abort immediately on quota/fatal state
        if (times > MAX_REDIS_RETRIES) {
            _redisDisabled = true;
            logger.error(`🚫 Redis disabled after ${MAX_REDIS_RETRIES} failed reconnect attempts. Running without Redis.`);
            return null;
        }
        // Exponential backoff: 1s, 2s, 4s, 8s ... capped at 10s
        const delay = Math.min(1000 * Math.pow(2, times - 1), 10000);
        return delay;
    },
    lazyConnect: true,
}));

client.on('error', (err) => {
    // Upstash daily quota exhausted → stop all retries immediately
    if (err.message && err.message.includes('max requests limit exceeded')) {
        if (!_quotaExceeded) {
            _quotaExceeded = true;
            logger.error('🚫 Upstash Redis daily quota exceeded. Disabling Redis until quota resets (midnight UTC).');
            client.disconnect();
        }
        return;
    }
    if (err.message && /WRONGPASS|NOAUTH|invalid password|ENOTFOUND/i.test(err.message)) {
        _redisDisabled = true;
        logger.error(`🚫 Redis configuration/auth error detected (${err.message}). Redis disabled until next deploy/restart.`);
        client.disconnect();
        return;
    }
    // ETIMEDOUT usually means quota limit or persistent network failure — stop fast
    if (err.message && err.message.includes('ETIMEDOUT')) {
        _etimedoutCount++;
        if (_etimedoutCount >= 3 && !_redisDisabled) {
            _redisDisabled = true;
            logger.error('🚫 Redis ETIMEDOUT 3 times in a row. Redis disabled — check Upstash quota or URL.');
            client.disconnect();
        }
        return;
    }
    if (!client._warnedOnce) {
        client._warnedOnce = true;
        logger.warn(`Redis unavailable (${err.message}) - caching and real-time adapter disabled.`);
    }
});

client.on('ready', () => {
    client._warnedOnce = false;
    logger.info('✅ Connected to Redis');
});

client.on('connect', () => {
    logger.info('🔌 Redis connection established');
});

client.on('reconnecting', () => {
    const now = Date.now();
    if (now - _lastReconnectLogAt >= RECONNECT_LOG_INTERVAL_MS) {
        _lastReconnectLogAt = now;
        logger.info('🔄 Reconnecting to Redis...');
    }
});

/**
 * Attempts to connect to Redis.
 * @returns {Promise<boolean>} true if connected successfully, false otherwise
 */
const connectRedis = async () => {
    try {
        if (!process.env.REDIS_URL || !process.env.REDIS_URL.trim()) {
            _redisDisabled = true;
            logger.info('REDIS_URL not configured — running without Redis.');
            return false;
        }
        if (_redisDisabled) return false;
        await client.connect();
        return true;
    } catch (error) {
        // Quota exceeded is a temporary condition — do NOT crash the process
        if (error.message && error.message.includes('max requests limit exceeded')) {
            _quotaExceeded = true;
            logger.error('🚫 Upstash Redis daily quota exceeded on connect. Running without Redis until quota resets.');
            return false;
        }
        logger.warn('Redis unavailable - caching, queue adapter, and background jobs disabled.');
        return false;
    }
};

const isQuotaExceeded = () => _quotaExceeded;

module.exports = { client, connectRedis, isQuotaExceeded, getRedisConnectionOptions, normalizeRedisUrl };
