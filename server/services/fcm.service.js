const db = require('../db');
const logger = require('../utils/logger');
const { admin, initializeFirebase, isFirebaseAdminReady } = require('../utils/firebase');

const ALLOWED_PLATFORMS = new Set(['android', 'ios', 'web']);
const STALE_TOKEN_ERROR_CODES = new Set([
    'messaging/registration-token-not-registered',
    'messaging/invalid-registration-token',
]);

class FCMService {
    constructor() {
        this._tableInitPromise = null;
    }

    isConfigured() {
        if (!isFirebaseAdminReady()) {
            initializeFirebase();
        }
        return isFirebaseAdminReady();
    }

    async ensureTable() {
        if (String(process.env.SKIP_RUNTIME_DDL || '').toLowerCase() === 'true') {
            return;
        }
        if (!this._tableInitPromise) {
            this._tableInitPromise = (async () => {
                await db.query(`
                    CREATE TABLE IF NOT EXISTS fcm_tokens (
                        id SERIAL PRIMARY KEY,
                        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                        token TEXT NOT NULL UNIQUE,
                        platform VARCHAR(20) NOT NULL DEFAULT 'android',
                        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                    );
                `);
                await db.query(`
                    CREATE INDEX IF NOT EXISTS idx_fcm_tokens_user_id ON fcm_tokens(user_id);
                `);
            })().catch((err) => {
                this._tableInitPromise = null;
                throw err;
            });
        }
        return this._tableInitPromise;
    }

    async registerToken(userId, token, platform = 'android') {
        const cleanToken = String(token || '').trim();
        if (!userId || !cleanToken) {
            throw new Error('userId and token are required');
        }
        const safePlatform = ALLOWED_PLATFORMS.has(String(platform || '').toLowerCase())
            ? String(platform).toLowerCase()
            : 'android';

        await this.ensureTable();
        await db.query(
            `INSERT INTO fcm_tokens (user_id, token, platform, updated_at)
             VALUES ($1, $2, $3, NOW())
             ON CONFLICT (token)
             DO UPDATE SET
                user_id = EXCLUDED.user_id,
                platform = EXCLUDED.platform,
                updated_at = NOW()`,
            [userId, cleanToken, safePlatform]
        );
        return true;
    }

    async removeToken(token, userId = null) {
        const cleanToken = String(token || '').trim();
        if (!cleanToken) return false;
        await this.ensureTable();

        if (userId) {
            await db.query('DELETE FROM fcm_tokens WHERE token = $1 AND user_id = $2', [cleanToken, userId]);
        } else {
            await db.query('DELETE FROM fcm_tokens WHERE token = $1', [cleanToken]);
        }
        return true;
    }

    async getUserTokens(userId) {
        await this.ensureTable();
        const res = await db.query('SELECT token FROM fcm_tokens WHERE user_id = $1', [userId]);
        return res.rows.map((r) => r.token).filter(Boolean);
    }

    async sendToUser(userId, { title, body, data = {} } = {}) {
        if (!this.isConfigured()) {
            logger.warn('[FCM] Firebase Admin SDK is not initialized with credentials; skipping FCM push.');
            return { success: false, reason: 'fcm_not_configured' };
        }

        const tokens = await this.getUserTokens(userId);
        if (tokens.length === 0) {
            return { success: true, sent: 0 };
        }

        const safeData = {};
        if (data && typeof data === 'object') {
            for (const [key, val] of Object.entries(data)) {
                if (val !== undefined && val !== null) {
                    safeData[String(key)] = String(val);
                }
            }
        }

        const message = {
            tokens,
            notification: {
                title: String(title || 'إشعار جديد'),
                body: String(body || ''),
            },
            data: safeData,
            android: {
                priority: 'high',
                notification: {
                    channelId: 'qareeblak_high_importance',
                    sound: 'default',
                },
            },
            apns: {
                payload: {
                    aps: {
                        sound: 'default',
                    },
                },
            },
        };

        try {
            const response = await admin.messaging().sendEachForMulticast(message);
            if (response.failureCount > 0) {
                const cleanupPromises = [];
                response.responses.forEach((resp, idx) => {
                    if (!resp.success && STALE_TOKEN_ERROR_CODES.has(resp.error?.code)) {
                        cleanupPromises.push(this.removeToken(tokens[idx]).catch(() => {}));
                    }
                });
                if (cleanupPromises.length > 0) {
                    await Promise.all(cleanupPromises);
                }
            }

            logger.info(`[FCM] Dispatched push to User #${userId}: sent=${response.successCount}, failed=${response.failureCount}`);
            return {
                success: true,
                sent: response.successCount,
                failed: response.failureCount,
            };
        } catch (error) {
            logger.error(`[FCM] sendEachForMulticast failed for User #${userId}: ${error.message}`);
            return { success: false, error: 'FCM_DISPATCH_FAILED' };
        }
    }

    async sendPushToUser(userId, payload = {}) {
        return this.sendToUser(userId, {
            title: payload.notification?.title || payload.title,
            body: payload.notification?.body || payload.body,
            data: payload.data || {},
        });
    }

    async sendOrderStatusUpdate(userId, orderId, status) {
        return this.sendToUser(userId, {
            title: 'تحديث حالة الطلب',
            body: `طلبك رقم #${orderId} أصبح الآن: ${status}`,
            data: {
                orderId: String(orderId),
                type: 'ORDER_UPDATE',
                click_action: 'FLUTTER_NOTIFICATION_CLICK',
            },
        });
    }
}

module.exports = new FCMService();
