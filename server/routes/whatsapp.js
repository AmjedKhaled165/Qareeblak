// WhatsApp Integration via Evolution API
// Handles webhook events and sends order invoices

const express = require('express');
const router = express.Router();
const pool = require('../db');
const logger = require('../utils/logger');
const crypto = require('crypto');
const { z } = require('zod');

// ============ CONFIGURATION ============
// Update these values with your Evolution API settings
// Update these values via your .env file
const EVOLUTION_API_URL = process.env.EVOLUTION_API_URL;
const EVOLUTION_API_KEY = process.env.EVOLUTION_API_KEY;
const EVOLUTION_INSTANCE = process.env.EVOLUTION_INSTANCE || 'whatsappbot';
const EVOLUTION_WEBHOOK_SECRET = process.env.EVOLUTION_WEBHOOK_SECRET;

// CRIT-03: SSRF Prevention — Validate Evolution API URL at startup
if (EVOLUTION_API_URL) {
    try {
        const parsed = new URL(EVOLUTION_API_URL);
        const BLOCKED_HOSTS = ['169.254.169.254', '::1', 'localhost', '127.0.0.1', '0.0.0.0'];
        const isBlocked = BLOCKED_HOSTS.some(b => parsed.hostname === b || parsed.hostname.startsWith(b));
        if (isBlocked && process.env.NODE_ENV === 'production') {
            logger.error(`FATAL: EVOLUTION_API_URL points to blocked internal host: ${parsed.hostname}`);
            process.exit(1);
        }
        // Allow HTTP for internal Docker container names (no dots = container hostname, not public URL)
        const isInternalDockerHost = !parsed.hostname.includes('.');
        if (process.env.NODE_ENV === 'production' && parsed.protocol !== 'https:' && !isInternalDockerHost) {
            logger.error('FATAL: EVOLUTION_API_URL must use HTTPS in production');
            process.exit(1);
        }
    } catch (e) {
        logger.error(`FATAL: Invalid EVOLUTION_API_URL: ${e.message}`);
        process.exit(1);
    }
}

if (!EVOLUTION_API_KEY && process.env.NODE_ENV === 'production') {
    logger.error('⚠️ CRITICAL: EVOLUTION_API_KEY is missing in production!');
}

const { verifyToken, isAdmin } = require('../middleware/auth');

// ============ HELPER FUNCTIONS ============

/**
 * Format phone number for WhatsApp (Egypt format)
 * Converts 01xxxxxxxxx to 201xxxxxxxxx@s.whatsapp.net
 */
function formatWhatsAppNumber(phone) {
    if (!phone) return null;

    // Remove all non-digits
    let cleaned = phone.replace(/\D/g, '');

    // Add Egypt country code if missing
    if (cleaned.startsWith('0')) {
        cleaned = '2' + cleaned;
    } else if (!cleaned.startsWith('20')) {
        cleaned = '20' + cleaned;
    }

    return cleaned;
}

function extractPhoneCandidates(rawText) {
    if (!rawText) return [];

    const normalized = String(rawText);
    const matches = normalized.match(/(?:\+?2)?01\d{9}|\b20\d{10}\b/g) || [];
    return matches.map((p) => p.replace(/\D/g, ''));
}

function resolveCustomerPhone(order) {
    const direct = [
        order.customer_phone,
        order.phone,
        order.customerPhone
    ].map((v) => (v == null ? '' : String(v).trim())).filter(Boolean);

    if (direct.length > 0) {
        return direct[0];
    }

    const textSources = [
        order.notes,
        order.delivery_address,
        order.pickup_address,
        order.customer_name
    ];

    for (const source of textSources) {
        const candidates = extractPhoneCandidates(source);
        if (candidates.length > 0) {
            return candidates[0];
        }
    }

    return null;
}

/**
 * Format date in Arabic
 */
function formatArabicDate(date) {
    return new Date(date).toLocaleString('ar-EG', {
        year: 'numeric',
        month: 'numeric',
        day: 'numeric',
        hour: 'numeric',
        minute: 'numeric',
        second: 'numeric'
    });
}

/**
 * Generate invoice message for WhatsApp
 */
function generateInvoiceMessage(order, courier, items) {
    const itemsList = items.map(item => {
        const price = Number(item.price || item.unit_price || 0);
        const qty = Number(item.quantity || 1);
        const total = (price * qty).toFixed(2);
        return `- ${item.name || item.product_name || 'منتج'} (x${qty}): ${total} ج.م`;
    }).join('\n');

    const itemsTotal = items.reduce((sum, item) => {
        return sum + (Number(item.price || item.unit_price || 0) * Number(item.quantity || 1));
    }, 0);

    const deliveryFee = Number(order.delivery_fee || 0);
    const grandTotal = itemsTotal + deliveryFee;

    const message = `🧾 *فاتورة طلب - اطلب حالا*
------------------------------
👤 *العميل:* ${order.customer_name}
📱 *رقم الهاتف:* ${order.customer_phone}
📍 *العنوان:* ${order.delivery_address}
------------------------------
🛒 *الأصناف:*
${itemsList}

🚚 *خدمة التوصيل:* ${deliveryFee.toFixed(2)} EGP
------------------------------
💰 *الإجمالي:* ${grandTotal.toFixed(2)} EGP
------------------------------
🏍️ *المندوب:* ${courier?.name || 'غير معروف'}
📱 *رقم المندوب:* ${courier?.phone || 'غير متوفر'}
⏰ *وقت التوصيل:* ${formatArabicDate(new Date())}
------------------------------
        شكراً لاستخدامكم تطبيق اطلب حالا! 🌹`;

    return message;
}

function getEvolutionConfig() {
    return {
        apiUrl: process.env.EVOLUTION_API_URL || EVOLUTION_API_URL,
        apiKey: process.env.EVOLUTION_API_KEY || EVOLUTION_API_KEY,
        instance: process.env.EVOLUTION_INSTANCE || EVOLUTION_INSTANCE || 'whatsappbot',
    };
}

/**
 * Shared Evolution API v2 HTTP helper with timeout & safe error handling
 */
async function callEvolutionApi(endpointPath, payload, { method = 'POST' } = {}) {
    const { apiUrl, apiKey } = getEvolutionConfig();
    if (!apiUrl || !apiKey) {
        logger.error('WhatsApp config missing: EVOLUTION_API_URL or EVOLUTION_API_KEY is not set');
        return { success: false, error: 'WhatsApp config missing' };
    }

    const baseUrl = String(apiUrl).replace(/\/+$/, '');
    const targetUrl = `${baseUrl}${endpointPath}`;

    try {
        const headers = { apikey: apiKey };
        const options = {
            method,
            headers,
            signal: AbortSignal.timeout(20000),
        };

        if (method !== 'GET' && payload !== undefined) {
            headers['Content-Type'] = 'application/json';
            options.body = JSON.stringify(payload);
        }

        const response = await fetch(targetUrl, options);
        const rawText = await response.text();
        let data = rawText;
        try {
            data = rawText ? JSON.parse(rawText) : {};
        } catch {
            // Keep rawText if non-JSON
        }

        if (response.ok) {
            return { success: true, data };
        }

        logger.error({ status: response.status, endpointPath }, 'Evolution API request failed');
        return { success: false, status: response.status, error: data || response.statusText };
    } catch (error) {
        logger.error({ err: error, endpointPath }, 'Evolution API network error');
        return { success: false, error: error.message };
    }
}

/**
 * Send text WhatsApp message via Evolution API v2
 */
async function sendTextMessage(phone, text) {
    const formattedPhone = formatWhatsAppNumber(phone);
    if (!formattedPhone) {
        logger.error('Invalid phone number for sendTextMessage');
        return { success: false, error: 'Invalid phone number' };
    }
    if (!text || !String(text).trim()) {
        return { success: false, error: 'Message text is required' };
    }

    const { instance } = getEvolutionConfig();
    const result = await callEvolutionApi(`/message/sendText/${instance}`, {
        number: formattedPhone,
        text: String(text),
    });

    if (result.success) {
        logger.info({ phone: formattedPhone }, 'WhatsApp text message sent successfully');
    }
    return result;
}

/**
 * Backward-compatible alias for sending WhatsApp text messages
 */
async function sendWhatsAppMessage(phone, message) {
    return sendTextMessage(phone, message);
}

/**
 * Send image, video, or document via Evolution API v2 (URL or base64)
 */
async function sendMediaMessage(phone, { mediatype, media, caption, fileName, mimetype } = {}) {
    const formattedPhone = formatWhatsAppNumber(phone);
    if (!formattedPhone) {
        return { success: false, error: 'Invalid phone number' };
    }
    if (!['image', 'video', 'document'].includes(mediatype)) {
        return { success: false, error: 'Invalid mediatype (must be image, video, or document)' };
    }
    if (!media || !String(media).trim()) {
        return { success: false, error: 'Media URL or base64 is required' };
    }

    const { instance } = getEvolutionConfig();
    const payload = {
        number: formattedPhone,
        mediatype,
        media: String(media),
    };
    if (caption) payload.caption = String(caption);
    if (fileName) payload.fileName = String(fileName);
    if (mimetype) payload.mimetype = String(mimetype);

    const result = await callEvolutionApi(`/message/sendMedia/${instance}`, payload);
    if (result.success) {
        logger.info({ phone: formattedPhone, mediatype, fileName: fileName || null }, 'WhatsApp media message sent');
    }
    return result;
}

/**
 * Send WhatsApp audio / voice note via Evolution API v2
 */
async function sendAudioMessage(phone, audioUrlOrBase64) {
    const formattedPhone = formatWhatsAppNumber(phone);
    if (!formattedPhone) {
        return { success: false, error: 'Invalid phone number' };
    }
    if (!audioUrlOrBase64 || !String(audioUrlOrBase64).trim()) {
        return { success: false, error: 'Audio URL or base64 is required' };
    }

    const { instance } = getEvolutionConfig();
    const result = await callEvolutionApi(`/message/sendWhatsAppAudio/${instance}`, {
        number: formattedPhone,
        audio: String(audioUrlOrBase64),
    });
    if (result.success) {
        logger.info({ phone: formattedPhone }, 'WhatsApp audio message sent');
    }
    return result;
}

/**
 * Send WhatsApp location pin via Evolution API v2
 */
async function sendLocationMessage(phone, { name, address, latitude, longitude } = {}) {
    const formattedPhone = formatWhatsAppNumber(phone);
    if (!formattedPhone) {
        return { success: false, error: 'Invalid phone number' };
    }
    const lat = Number(latitude);
    const lng = Number(longitude);
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
        return { success: false, error: 'Valid latitude and longitude are required' };
    }

    const { instance } = getEvolutionConfig();
    const result = await callEvolutionApi(`/message/sendLocation/${instance}`, {
        number: formattedPhone,
        name: name ? String(name) : '',
        address: address ? String(address) : '',
        latitude: lat,
        longitude: lng,
    });
    if (result.success) {
        logger.info({ phone: formattedPhone }, 'WhatsApp location message sent');
    }
    return result;
}

/**
 * Fallback helper to download base64 media from Evolution API v2 when webhook omits inline base64
 */
async function fetchMediaBase64(messageKey, { convertToMp4 = false } = {}) {
    if (!messageKey || typeof messageKey !== 'object' || !messageKey.id) {
        return { success: false, error: 'Valid messageKey with id is required' };
    }
    const { instance } = getEvolutionConfig();
    return callEvolutionApi(`/chat/getBase64FromMediaMessage/${instance}`, {
        message: { key: messageKey },
        convertToMp4: Boolean(convertToMp4),
    });
}

/**
 * Send order invoice to customer via WhatsApp
 */
async function sendOrderInvoice(orderId) {
    try {
        const { decodeEntityId } = require('../utils/obfuscate');
        const resolvedOrderId =
            decodeEntityId('order', String(orderId)) ||
            decodeEntityId('booking', String(orderId)) ||
            orderId;

        // Get order details with courier info
        const orderResult = await pool.query(`
            SELECT o.id, o.order_number, o.customer_name, o.customer_phone,
                   o.pickup_address, o.delivery_address, o.status, o.notes,
                   o.delivery_fee, o.items, o.tracking_code, o.created_at,
                   c.name as courier_name,
                   c.phone as courier_phone
            FROM delivery_orders o
            LEFT JOIN users c ON o.courier_id = c.id
            WHERE o.id = $1
        `, [resolvedOrderId]);

        if (orderResult.rows.length === 0) {
            logger.error('Order not found:', orderId);
            return { success: false, error: 'Order not found' };
        }

        const order = orderResult.rows[0];

        // Parse items
        let items = [];
        if (typeof order.items === 'string') {
            try {
                items = JSON.parse(order.items);
            } catch (e) {
                items = [];
            }
        } else if (Array.isArray(order.items)) {
            items = order.items;
        }

        // Generate and send invoice
        const courier = {
            name: order.courier_name,
            phone: order.courier_phone
        };

        const customerPhone = resolveCustomerPhone(order);
        if (!customerPhone) {
            logger.error(`Cannot send invoice for order #${orderId}: customer phone not found in order fields`);
            return { success: false, error: 'Customer phone not found' };
        }

        order.customer_phone = customerPhone;

        const invoiceMessage = generateInvoiceMessage(order, courier, items);

        // Send to customer
        const result = await sendWhatsAppMessage(customerPhone, invoiceMessage);

        // Log the invoice sending
        if (result.success) {
            logger.info(`📧 Invoice sent for order #${orderId} to ${customerPhone}`);
        } else {
            logger.error(`Invoice send failed for order #${orderId}:`, result.error);
        }

        return result;
    } catch (error) {
        logger.error('Error sending invoice:', error);
        return { success: false, error: error.message };
    }
}

function safeConstantTimeEqual(a, b) {
    if (typeof a !== 'string' || typeof b !== 'string') return false;
    const bufA = Buffer.from(a, 'utf8');
    const bufB = Buffer.from(b, 'utf8');
    if (bufA.length === 0 || bufA.length !== bufB.length) return false;
    return crypto.timingSafeEqual(bufA, bufB);
}

// CRIT-01: Webhook Verification (HMAC-SHA256 + Evolution v2 Shared Secret Header)
function verifyEvolutionWebhook(req) {
    const webhookSecret = process.env.EVOLUTION_WEBHOOK_SECRET;
    if (!webhookSecret) {
        if (process.env.NODE_ENV === 'production') {
            logger.error('FATAL: EVOLUTION_WEBHOOK_SECRET not set in production. Rejecting all webhooks.');
            return false;
        }
        logger.warn('[Webhook] No EVOLUTION_WEBHOOK_SECRET set — skipping signature check (dev only)');
        return true;
    }

    const headers = req?.headers || {};
    const signatureRaw = headers['x-evolution-hmac-sha256'] || headers['x-hub-signature-256'];
    if (signatureRaw) {
        const signature = String(Array.isArray(signatureRaw) ? signatureRaw[0] : signatureRaw).trim().toLowerCase();
        const rawBody = req.rawBody ? req.rawBody : Buffer.from(JSON.stringify(req.body || {}));
        const digestHex = crypto.createHmac('sha256', webhookSecret)
            .update(rawBody)
            .digest('hex')
            .toLowerCase();
        return safeConstantTimeEqual(signature, `sha256=${digestHex}`) ||
            safeConstantTimeEqual(signature, digestHex);
    }

    const headerSecretRaw = headers['x-webhook-secret'] || headers['apikey'];
    if (headerSecretRaw) {
        const headerSecret = String(Array.isArray(headerSecretRaw) ? headerSecretRaw[0] : headerSecretRaw).trim();
        return safeConstantTimeEqual(headerSecret, webhookSecret);
    }

    return false;
}

/**
 * Unwrap Evolution API v2 / Baileys message envelopes and normalize all media/text/location types
 */
function parseIncomingWebhookMessage(data) {
    const item = Array.isArray(data) ? (data[0] || {}) : (data || {});
    const key = item.key || {};
    const remoteJid = key.remoteJid || null;
    const senderPhone = remoteJid ? String(remoteJid).split('@')[0].replace(/\D/g, '') : null;

    let msg = item.message || {};
    for (let depth = 0; depth < 4; depth += 1) {
        if (msg.ephemeralMessage?.message) {
            msg = msg.ephemeralMessage.message;
        } else if (msg.viewOnceMessage?.message) {
            msg = msg.viewOnceMessage.message;
        } else if (msg.viewOnceMessageV2?.message) {
            msg = msg.viewOnceMessageV2.message;
        } else if (msg.viewOnceMessageV2Extension?.message) {
            msg = msg.viewOnceMessageV2Extension.message;
        } else {
            break;
        }
    }

    const base64 = typeof item.base64 === 'string' && item.base64.length > 0
        ? item.base64
        : (typeof msg.base64 === 'string' && msg.base64.length > 0 ? msg.base64 : null);

    const parsed = {
        type: 'unknown',
        messageId: key.id || null,
        remoteJid,
        senderPhone,
        fromMe: Boolean(key.fromMe),
        pushName: item.pushName || null,
        timestamp: item.messageTimestamp || null,
        text: null,
        caption: null,
        fileName: null,
        mimetype: null,
        url: null,
        ptt: false,
        seconds: null,
        latitude: null,
        longitude: null,
        name: null,
        address: null,
        base64,
        hasBase64: Boolean(base64),
        base64Length: base64 ? base64.length : 0,
    };

    if (typeof msg.conversation === 'string') {
        parsed.type = 'text';
        parsed.text = msg.conversation;
    } else if (msg.extendedTextMessage) {
        parsed.type = 'text';
        parsed.text = msg.extendedTextMessage.text || '';
    } else if (msg.imageMessage) {
        parsed.type = 'image';
        parsed.caption = msg.imageMessage.caption || null;
        parsed.mimetype = msg.imageMessage.mimetype || null;
        parsed.fileName = msg.imageMessage.fileName || null;
        parsed.url = msg.imageMessage.url || null;
    } else if (msg.documentWithCaptionMessage || msg.documentMessage) {
        const doc = msg.documentWithCaptionMessage?.message?.documentMessage ||
            msg.documentWithCaptionMessage?.documentMessage ||
            msg.documentMessage ||
            {};
        parsed.type = 'document';
        parsed.caption = doc.caption || null;
        parsed.fileName = doc.fileName || doc.title || null;
        parsed.mimetype = doc.mimetype || null;
        parsed.url = doc.url || null;
    } else if (msg.videoMessage) {
        parsed.type = 'video';
        parsed.caption = msg.videoMessage.caption || null;
        parsed.mimetype = msg.videoMessage.mimetype || null;
        parsed.fileName = msg.videoMessage.fileName || null;
        parsed.url = msg.videoMessage.url || null;
        parsed.seconds = msg.videoMessage.seconds ?? null;
    } else if (msg.audioMessage) {
        parsed.type = 'audio';
        parsed.mimetype = msg.audioMessage.mimetype || null;
        parsed.seconds = msg.audioMessage.seconds ?? null;
        parsed.ptt = Boolean(msg.audioMessage.ptt);
        parsed.url = msg.audioMessage.url || null;
    } else if (msg.locationMessage || msg.liveLocationMessage) {
        const loc = msg.locationMessage || msg.liveLocationMessage;
        parsed.type = 'location';
        parsed.latitude = loc.degreesLatitude ?? null;
        parsed.longitude = loc.degreesLongitude ?? null;
        parsed.name = loc.name || null;
        parsed.address = loc.address || null;
        parsed.caption = loc.caption || null;
    } else if (item.messageType) {
        parsed.type = String(item.messageType);
    }

    return parsed;
}

router.post('/webhook', async (req, res) => {
    // CRIT-01: Always validate webhook origin before processing
    if (!verifyEvolutionWebhook(req)) {
        logger.warn(`[Webhook] Rejected forged webhook from IP: ${req.ip}`);
        return res.status(401).json({ error: 'Invalid webhook signature' });
    }

    try {
        const payload = req.body || {};
        const normalizedEvent = String(payload.event || '')
            .trim()
            .toLowerCase()
            .replace(/_/g, '.');

        switch (normalizedEvent) {
            case 'messages.upsert': {
                const items = Array.isArray(payload.data) ? payload.data : [payload.data];
                for (const entry of items) {
                    if (!entry) continue;
                    const msg = parseIncomingWebhookMessage(entry);
                    logger.info({
                        event: normalizedEvent,
                        type: msg.type,
                        messageId: msg.messageId,
                        senderPhone: msg.senderPhone,
                        fromMe: msg.fromMe,
                        fileName: msg.fileName,
                        mimetype: msg.mimetype,
                        hasBase64: msg.hasBase64,
                        base64Length: msg.base64Length,
                    }, 'WhatsApp incoming message parsed');
                }
                break;
            }

            case 'messages.update':
                logger.info({
                    event: normalizedEvent,
                    count: Array.isArray(payload.data) ? payload.data.length : 1,
                }, 'WhatsApp message status updated');
                break;

            case 'connection.update':
                logger.info({
                    event: normalizedEvent,
                    state: payload.data?.state || null,
                    statusReason: payload.data?.statusReason ?? null,
                }, 'WhatsApp connection state updated');
                break;

            case 'qrcode.updated':
                logger.info({
                    event: normalizedEvent,
                    hasQr: Boolean(payload.data?.qrcode || payload.data?.base64),
                }, 'WhatsApp QR code updated');
                break;

            default:
                logger.info({ event: normalizedEvent || payload.event || 'unknown' }, 'Unhandled Evolution API event');
        }

        res.json({ success: true, received: true });
    } catch (error) {
        logger.error({ err: error, requestId: req.id }, 'Webhook error');
        res.status(500).json({ success: false, error: 'تعذر معالجة إشعار الويب هوك' });
    }
});

// ============ ADMIN MESSAGING ENDPOINTS (Evolution API v2) ============

const sendTextSchema = z.object({
    phone: z.string().trim().min(7).max(30),
    text: z.string().trim().min(1).max(4096),
});

const sendMediaSchema = z.object({
    phone: z.string().trim().min(7).max(30),
    mediatype: z.enum(['image', 'video', 'document']),
    media: z.string().trim().min(1),
    caption: z.string().max(1024).optional(),
    fileName: z.string().max(255).optional(),
    mimetype: z.string().max(120).optional(),
});

const sendAudioSchema = z.object({
    phone: z.string().trim().min(7).max(30),
    audio: z.string().trim().min(1),
});

const sendLocationSchema = z.object({
    phone: z.string().trim().min(7).max(30),
    latitude: z.number().finite().min(-90).max(90),
    longitude: z.number().finite().min(-180).max(180),
    name: z.string().max(200).optional(),
    address: z.string().max(400).optional(),
});

const fetchMediaSchema = z.object({
    messageKey: z.object({
        id: z.string().trim().min(1),
        remoteJid: z.string().optional(),
        fromMe: z.boolean().optional(),
    }).passthrough(),
    convertToMp4: z.boolean().optional(),
});

router.post('/send-text', verifyToken, isAdmin, async (req, res) => {
    const parsed = sendTextSchema.safeParse(req.body);
    if (!parsed.success) {
        return res.status(400).json({ success: false, error: 'بيانات الرسالة النصية غير صالحة' });
    }
    const result = await sendTextMessage(parsed.data.phone, parsed.data.text);
    if (!result.success) {
        return res.status(502).json({ success: false, error: 'تعذر إرسال الرسالة عبر واتساب' });
    }
    res.json({ success: true, data: result.data });
});

router.post('/send-media', verifyToken, isAdmin, async (req, res) => {
    const parsed = sendMediaSchema.safeParse(req.body);
    if (!parsed.success) {
        return res.status(400).json({ success: false, error: 'بيانات الوسائط غير صالحة' });
    }
    const result = await sendMediaMessage(parsed.data.phone, parsed.data);
    if (!result.success) {
        return res.status(502).json({ success: false, error: 'تعذر إرسال الملف أو الصورة عبر واتساب' });
    }
    res.json({ success: true, data: result.data });
});

router.post('/send-audio', verifyToken, isAdmin, async (req, res) => {
    const parsed = sendAudioSchema.safeParse(req.body);
    if (!parsed.success) {
        return res.status(400).json({ success: false, error: 'بيانات الرسالة الصوتية غير صالحة' });
    }
    const result = await sendAudioMessage(parsed.data.phone, parsed.data.audio);
    if (!result.success) {
        return res.status(502).json({ success: false, error: 'تعذر إرسال المقطع الصوتي عبر واتساب' });
    }
    res.json({ success: true, data: result.data });
});

router.post('/send-location', verifyToken, isAdmin, async (req, res) => {
    const parsed = sendLocationSchema.safeParse(req.body);
    if (!parsed.success) {
        return res.status(400).json({ success: false, error: 'بيانات الموقع الجغرافي غير صالحة' });
    }
    const result = await sendLocationMessage(parsed.data.phone, parsed.data);
    if (!result.success) {
        return res.status(502).json({ success: false, error: 'تعذر إرسال الموقع عبر واتساب' });
    }
    res.json({ success: true, data: result.data });
});

router.post('/fetch-media', verifyToken, isAdmin, async (req, res) => {
    const parsed = fetchMediaSchema.safeParse(req.body);
    if (!parsed.success) {
        return res.status(400).json({ success: false, error: 'معرف الرسالة غير صالح' });
    }
    const result = await fetchMediaBase64(parsed.data.messageKey, {
        convertToMp4: parsed.data.convertToMp4,
    });
    if (!result.success) {
        return res.status(502).json({ success: false, error: 'تعذر جلب محتوى الوسائط من واتساب' });
    }
    res.json({ success: true, data: result.data });
});

// ============ MANUAL TEST ENDPOINT ============
// Test sending an invoice manually (Admin Only)

router.post('/send-invoice/:orderId', verifyToken, isAdmin, async (req, res) => {
    try {
        const { orderId } = req.params;
        const result = await sendOrderInvoice(orderId);
        if (!result?.success) {
            return res.status(502).json({ success: false, error: 'تعذر إرسال الفاتورة عبر واتساب' });
        }
        res.json({ success: true, message: 'تم إرسال الفاتورة بنجاح' });
    } catch (error) {
        logger.error({ err: error, requestId: req.id, userId: req.user?.id }, 'Send invoice error');
        res.status(500).json({ success: false, error: 'حدث خطأ أثناء إرسال الفاتورة' });
    }
});

// ============ CHECK CONNECTION STATUS ============

router.get('/status', verifyToken, isAdmin, async (req, res) => {
    const { instance } = getEvolutionConfig();
    const result = await callEvolutionApi(`/instance/connectionState/${instance}`, undefined, { method: 'GET' });
    if (!result.success) {
        return res.status(502).json({ success: false, error: 'تعذر الاتصال بخدمة واتساب حالياً' });
    }
    res.json({ success: true, status: result.data });
});

// Export functions for use in other routes & tests
module.exports = router;
module.exports.sendOrderInvoice = sendOrderInvoice;
module.exports.sendWhatsAppMessage = sendWhatsAppMessage;
module.exports.sendTextMessage = sendTextMessage;
module.exports.sendMediaMessage = sendMediaMessage;
module.exports.sendAudioMessage = sendAudioMessage;
module.exports.sendLocationMessage = sendLocationMessage;
module.exports.fetchMediaBase64 = fetchMediaBase64;
module.exports.verifyEvolutionWebhook = verifyEvolutionWebhook;
module.exports.parseIncomingWebhookMessage = parseIncomingWebhookMessage;
