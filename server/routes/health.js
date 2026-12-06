const express = require('express');
const router = express.Router();
const db = require('../db');
const { client: redisClient } = require('../utils/redis');
const logger = require('../utils/logger');

/**
 * @route GET /health
 * @desc Check system health for monitoring/load balancing
 */
router.get('/', async (req, res) => {
    const isProd = process.env.NODE_ENV === 'production';
    const healthToken = process.env.METRICS_SCRAPE_TOKEN;
    const hasDetailedAccess = !isProd || (healthToken && req.headers['x-health-token'] === healthToken);

    const healthcheck = {
        uptime: hasDetailedAccess ? process.uptime() : undefined,
        message: 'OK',
        timestamp: Date.now(),
        ...(hasDetailedAccess ? {
            checks: {
                database: 'unknown',
                redis: 'unknown',
                queue: 'unknown',
                halanUsers: 'unknown'
            }
        } : {})
    };

    try {
        const dbStart = Date.now();
        await db.query('SELECT 1');

        if (!hasDetailedAccess) {
            let redisStatus = 'degraded';
            if (redisClient.status === 'ready') {
                await redisClient.ping();
                redisStatus = 'healthy';
            }
            return res.status(200).json({
                status: 'healthy',
                database: 'healthy',
                redis: redisStatus,
                timestamp: healthcheck.timestamp
            });
        }

        healthcheck.checks.database = `healthy (${Date.now() - dbStart}ms)`;

        try {
            const halanUsersResult = await db.query(`
                SELECT COUNT(*) as count FROM users 
                WHERE user_type IN ('partner_owner', 'partner_supervisor', 'partner_courier')
            `);
            const halanUserCount = parseInt(halanUsersResult.rows[0]?.count || 0, 10);
            healthcheck.checks.halanUsers = `${halanUserCount} users`;
        } catch (e) {
            healthcheck.checks.halanUsers = 'error';
            logger.warn({ err: e }, '[Healthcheck] halanUsers check failed');
        }

        const redisStart = Date.now();
        const { isQuotaExceeded } = require('../utils/redis');

        if (redisClient.status === 'ready') {
            await redisClient.ping();
            healthcheck.checks.redis = `healthy (${Date.now() - redisStart}ms)${isQuotaExceeded() ? ' [DEGRADED: Quota Exceeded]' : ''}`;
        } else {
            healthcheck.checks.redis = `unhealthy (${redisClient.status})`;
        }

        try {
            const { notificationQueue, maintenanceQueue } = require('../utils/queues');
            const queues = [];

            if (notificationQueue) {
                const nCounts = await notificationQueue.getJobCounts();
                queues.push(`notifications(w:${nCounts.waiting}, a:${nCounts.active}, f:${nCounts.failed})`);
            }
            if (maintenanceQueue) {
                const mCounts = await maintenanceQueue.getJobCounts();
                queues.push(`maintenance(w:${mCounts.waiting}, a:${mCounts.active})`);
            }

            healthcheck.checks.queue = queues.length > 0 ? queues.join(' | ') : 'disabled';
        } catch (e) {
            healthcheck.checks.queue = 'error';
            logger.warn({ err: e }, '[Healthcheck] queue check failed');
        }

        return res.status(200).json(healthcheck);
    } catch (error) {
        logger.error({ err: error }, 'Healthcheck failing');
        if (!hasDetailedAccess) {
            return res.status(503).json({
                status: 'unhealthy',
                timestamp: Date.now()
            });
        }
        healthcheck.message = 'Service degraded';
        return res.status(503).json(healthcheck);
    }
});

module.exports = router;
