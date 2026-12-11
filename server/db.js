const { Pool } = require('pg');
const os = require('os');
const logger = require('./utils/logger');
const { dbQueryDurationSeconds } = require('./utils/metrics');
const chaos = require('./utils/resilience');

// NOTE: dotenv is already loaded in index.js before this module is required.

if (process.env.DATABASE_URL) {
    // Force to 127.0.0.1 to avoid LAN IP resolution issues (dev only)
    if (process.env.NODE_ENV !== 'production' && (process.env.DATABASE_URL.includes('localhost') || process.env.DATABASE_URL.includes('192.168.1.2'))) {
        process.env.DATABASE_URL = process.env.DATABASE_URL.replace(/@localhost/g, '@127.0.0.1').replace(/@192\.168\.1\.2/g, '@127.0.0.1');
    }
} else {
    logger.error('🔥 FATAL ERROR: DATABASE_URL IS MISSING. SERVER REFUSES TO START.');
    process.exit(1);
}

const databaseUrl = process.env.DATABASE_URL;

// Detect environments that require TLS for DB traffic while permitting plain TCP
// on internal Coolify Docker Postgres when DB_SSL=false.
function resolveDbSslConfig(url, env = process.env) {
    const rawUrl = String(url || '');
    const isProd = env.NODE_ENV === 'production';
    const dbSslFlag = String(env.DB_SSL || '').trim().toLowerCase();
    const forceSslFromEnv = ['true', '1', 'yes'].includes(dbSslFlag);
    const disableSslFromEnv = ['false', '0', 'no'].includes(dbSslFlag);
    const hasSslModeRequire = /sslmode=require/i.test(rawUrl);
    const isManagedCloudDb =
        rawUrl.includes('neon.tech') ||
        rawUrl.includes('supabase') ||
        rawUrl.includes('postgres.database.azure.com') ||
        rawUrl.includes('aivencloud.com') ||
        rawUrl.includes('rds.amazonaws.com');

    const shouldUseSsl =
        hasSslModeRequire ||
        isManagedCloudDb ||
        forceSslFromEnv ||
        (isProd && !disableSslFromEnv);

    if (!shouldUseSsl) return false;
    return {
        rejectUnauthorized: env.DB_SSL_STRICT === 'true' || isManagedCloudDb,
        ca: env.DB_CA_CERT || undefined,
    };
}

const isProduction = process.env.NODE_ENV === 'production';
const allowDegradedStartup = process.env.ALLOW_DB_DEGRADED_STARTUP === 'true';
const sslConfig = resolveDbSslConfig(databaseUrl, process.env);

// Safety mechanism for multi-core scaling (PM2 Cluster)
const totalCpus = os.cpus().length || 4;
// Limit PM2 instances to not exceed max DB connection limit (default 100 on standard PostgreSQL)
const MAX_POSTGRES_CONNECTIONS = process.env.DB_MAX_CONNECTIONS || 90;
const poolMaxPerInstance = isProduction ? Math.floor(MAX_POSTGRES_CONNECTIONS / totalCpus) : 20;

// Strip unsupported params from connection string to avoid conflicts with pool ssl config
// pg doesn't support: sslmode, channel_binding, uselibpqcompat — strip them all
const cleanDatabaseUrl = databaseUrl
    .replace(/[?&]sslmode=[^&]*/g, '')
    .replace(/[?&]channel_binding=[^&]*/g, '')
    .replace(/[?&]uselibpqcompat=[^&]*/g, '')
    // Clean up any dangling ? or & left after stripping
    .replace(/\?&/, '?')
    .replace(/[?&]$/, '');

const DB_QUERY_TIMEOUT_MS = Number(process.env.DB_QUERY_TIMEOUT_MS || 15000);
const DB_STATEMENT_TIMEOUT_MS = Number(process.env.DB_STATEMENT_TIMEOUT_MS || 15000);
const DB_IDLE_IN_TX_TIMEOUT_MS = Number(process.env.DB_IDLE_IN_TX_TIMEOUT_MS || 15000);

const pool = new Pool({
    connectionString: cleanDatabaseUrl,
    min: 2, // Keep at least 2 connections alive to avoid cold start on initial queries
    max: Math.max(poolMaxPerInstance, 5), // Ensure at least 5 connections per instance even on huge machines
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: 5000,
    query_timeout: DB_QUERY_TIMEOUT_MS,
    statement_timeout: DB_STATEMENT_TIMEOUT_MS,
    idle_in_transaction_session_timeout: DB_IDLE_IN_TX_TIMEOUT_MS,
    maxUses: 7500, // Close idle connections after usage to prevent memory leaks
    ssl: sslConfig
});

pool.resolveDbSslConfig = resolveDbSslConfig;

// 📊 [Big Tech Tier] Database Instrumentation
const originalQuery = pool.query;
pool.query = async function (text, params) {
    await chaos.inject(); // Simulation point
    const start = Date.now();
    try {
        const result = await originalQuery.call(this, text, params);
        const duration = (Date.now() - start) / 1000;
        dbQueryDurationSeconds.observe({ query_type: 'pool_query' }, duration);
        return result;
    } catch (err) {
        throw err;
    }
};

// Immediately test connection with retries to avoid cold-start race failures.
const delay = (ms) => new Promise(resolve => setTimeout(resolve, ms));
const verifyDatabaseConnection = async () => {
    const isProd = process.env.NODE_ENV === 'production';
    const attempts = isProd ? 5 : 3;
    const initialDelayMs = Number(process.env.DB_INITIAL_CONNECT_DELAY_MS || (isProd ? 2000 : 1000));
    let connected = false;

    if (initialDelayMs > 0) {
        await delay(initialDelayMs);
    }

    for (let i = 1; i <= attempts; i++) {
        try {
            const client = await pool.connect();
            logger.info('✅ Connected to PostgreSQL database pool');
            client.release();
            connected = true;
            return;
        } catch (err) {
            logger.error(`❌ Database connection error (attempt ${i}/${attempts}):`, err.message);
            if (i < attempts) {
                await delay(2000);
            }
        }
    }

    if (isProd && !allowDegradedStartup && !connected) {
        logger.error('🔥 PRODUCTION FATAL: Exiting after DB connection retries failed');
        process.exit(1);
    } else {
        logger.warn('⚠️ Degraded startup: server will stay alive despite DB connection failures.');
    }
};

verifyDatabaseConnection();

// Handle idle client errors
pool.on('error', (err, client) => {
    logger.error('Unexpected error on idle client', err);
});

// Keep-alive ping to prevent connection sleep (useful for serverless DBs and preventing firewall timeouts)
setInterval(() => {
    pool.query('SELECT 1').catch(err => {
        logger.error('Keep-alive ping failed:', err.message);
    });
}, 60000); // Ping every 60 seconds

module.exports = pool;
