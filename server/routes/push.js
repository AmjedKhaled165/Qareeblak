const express = require('express');
const router = express.Router();
const { z } = require('zod');
const webPushService = require('../services/web-push.service');
const fcmService = require('../services/fcm.service');
const { verifyToken } = require('../middleware/auth');
const logger = require('../utils/logger');

const subscribeSchema = z.object({
    subscription: z.object({
        endpoint: z.string().url().max(1000),
        keys: z.object({
            p256dh: z.string().min(10).max(500),
            auth: z.string().min(5).max(500),
        }),
    }),
    userAgent: z.string().max(400).optional().nullable(),
});

const unsubscribeSchema = z.object({
    endpoint: z.string().url().max(1000),
});

// ==========================================
// GET /api/push/vapid-key
// Get the VAPID public key for the frontend to subscribe
// ==========================================
router.get('/vapid-key', (req, res) => {
    if (!webPushService.isConfigured()) {
        return res.status(503).json({ error: 'Web Push is not configured on the server' });
    }
    res.json({ publicKey: webPushService.getVapidPublicKey() });
});

// ==========================================
// POST /api/push/subscribe
// Save a push subscription for the logged-in user
// ==========================================
router.post('/subscribe', verifyToken, async (req, res) => {
    try {
        const parsed = subscribeSchema.safeParse(req.body);
        if (!parsed.success) {
            return res.status(400).json({ error: 'Invalid subscription object' });
        }
        const { subscription, userAgent } = parsed.data;
        const userId = req.user.id;

        const success = await webPushService.saveSubscription(userId, subscription, userAgent);
        if (success) {
            res.status(201).json({ success: true, message: 'Subscription saved' });
        } else {
            res.status(500).json({ error: 'Failed to save subscription' });
        }
    } catch (error) {
        logger.error(`[PushAPI] Subscribe error: ${error.message}`);
        res.status(500).json({ error: 'Internal server error' });
    }
});

// ==========================================
// DELETE /api/push/unsubscribe
// Remove a push subscription
// ==========================================
router.delete('/unsubscribe', verifyToken, async (req, res) => {
    try {
        const parsed = unsubscribeSchema.safeParse(req.body);
        if (!parsed.success) {
            return res.status(400).json({ error: 'Endpoint is required' });
        }

        const success = await webPushService.removeSubscription(parsed.data.endpoint, req.user.id);
        if (success) {
            res.json({ success: true, message: 'Subscription removed' });
        } else {
            res.status(500).json({ error: 'Failed to remove subscription' });
        }
    } catch (error) {
        logger.error(`[PushAPI] Unsubscribe error: ${error.message}`);
        res.status(500).json({ error: 'Internal server error' });
    }
});

// ==========================================
// POST /api/push/test
// Test push notification (Development only)
// ==========================================
router.post('/test', verifyToken, async (req, res) => {
    if (process.env.NODE_ENV !== 'development') {
        return res.status(404).json({ error: 'Not found' });
    }
    try {
        const userId = req.user.id;
        const title = String(req.body?.title || 'Test Push').slice(0, 120);
        const body = String(req.body?.body || 'This is a test notification from Qareeblak.').slice(0, 500);

        const result = await webPushService.sendNotification(userId, title, body);

        if (result.success) {
            res.json({ success: true, message: `Sent ${result.sent} notifications` });
        } else {
            res.status(500).json({ error: 'فشل إرسال إشعار الاختبار' });
        }
    } catch (error) {
        logger.error({ err: error, userId: req.user?.id }, 'Test push error');
        res.status(500).json({ error: 'Internal server error' });
    }
});

// ==========================================
// POST /api/push/fcm-token
// Save/refresh a mobile FCM device token for the logged-in user
// ==========================================
router.post('/fcm-token', verifyToken, async (req, res) => {
    try {
        const userId = req.user.id;
        const cleanToken = String(req.body?.token || '').trim();
        const platform = String(req.body?.platform || 'android').trim().toLowerCase();

        if (cleanToken.length < 10) {
            return res.status(400).json({ success: false, error: 'رمز FCM غير صالح' });
        }

        await fcmService.registerToken(userId, cleanToken, platform);
        res.status(201).json({ success: true, message: 'تم تسجيل جهاز الإشعارات بنجاح' });
    } catch (error) {
        logger.error(`[PushAPI] FCM token registration error: ${error.message}`);
        res.status(500).json({ success: false, error: 'فشل تسجيل رمز الإشعارات' });
    }
});

// ==========================================
// DELETE /api/push/fcm-token
// Remove a mobile FCM device token on logout/revocation
// ==========================================
router.delete('/fcm-token', verifyToken, async (req, res) => {
    try {
        const userId = req.user.id;
        const cleanToken = String(req.body?.token || req.query?.token || '').trim();

        if (!cleanToken) {
            return res.status(400).json({ success: false, error: 'رمز الإشعارات مطلوب' });
        }

        await fcmService.removeToken(cleanToken, userId);
        res.json({ success: true, message: 'تم إلغاء تسجيل جهاز الإشعارات' });
    } catch (error) {
        logger.error(`[PushAPI] FCM token removal error: ${error.message}`);
        res.status(500).json({ success: false, error: 'فشل حذف رمز الإشعارات' });
    }
});

module.exports = router;
