const express = require('express');
const router = express.Router();
const { z } = require('zod');
const catchAsync = require('../utils/catchAsync');
const db = require('../db');
const logger = require('../utils/logger');
const { checkoutLimiter } = require('../middleware/security');

let columnsEnsuredPromise = null;
async function ensureExtraServiceColumnsOnce() {
    if (String(process.env.SKIP_RUNTIME_DDL || '').toLowerCase() === 'true') {
        return;
    }
    if (!columnsEnsuredPromise) {
        columnsEnsuredPromise = Promise.all([
            db.query(`ALTER TABLE bookings ADD COLUMN IF NOT EXISTS order_type VARCHAR(50) DEFAULT 'extra_service'`),
            db.query(`ALTER TABLE bookings ADD COLUMN IF NOT EXISTS source VARCHAR(50) DEFAULT 'qareeblak_web'`),
            db.query(`ALTER TABLE bookings ADD COLUMN IF NOT EXISTS items JSONB`),
        ]).catch((err) => {
            columnsEnsuredPromise = null;
            logger.warn(`[ExtraService] DDL ensure warning: ${err.message}`);
        });
    }
    return columnsEnsuredPromise;
}

// ======================================================
// PUBLIC: Customer-Facing Extra Service Order Submission
// Allows customers (guest or logged-in) to request extra
// services (utility card charging, rides, parcels).
// Does NOT require isPartnerOrAdmin — only rate limiting.
// ======================================================

const extraServiceSchema = z.object({
    customer_name: z.string().min(1, 'اسم العميل مطلوب').max(100),
    customer_phone: z.string().min(10, 'رقم الهاتف غير صحيح').max(20),
    delivery_address: z.string().min(3, 'عنوان التوصيل مطلوب').max(300),
    pickup_address: z.string().max(300).optional().default('موقع قريبلك - أسيوط الجديدة'),
    order_type: z.enum(['extra_service']).optional().default('extra_service'),
    source: z.enum(['qareeblak_web', 'qareeblak_app', 'qareeblak_mobile']).optional().default('qareeblak_web'),
    delivery_fee: z.coerce.number().nonnegative().max(10000).optional().default(20),
    notes: z.string().max(1000).optional().nullable(),
    items: z.array(z.object({
        name_ar: z.string().min(1, 'اسم الخدمة مطلوب').max(150),
        quantity: z.coerce.number().int().min(1).max(20).default(1),
        unit_price: z.coerce.number().nonnegative().max(50000).default(0),
        total_price: z.coerce.number().nonnegative().max(100000).default(0),
        notes: z.string().max(500).optional().nullable(),
        extra_service_type: z.enum(['utility', 'ride', 'parcel']).optional(),
        utility_type: z.enum(['electricity', 'water', 'gas']).optional().nullable(),
        amount_specified: z.boolean().optional().default(false),
        charge_amount: z.coerce.number().nonnegative().max(50000).optional().nullable(),
    })).min(1, 'يجب تحديد خدمة واحدة على الأقل').max(20),
});

const validate = (schema) => (req, res, next) => {
    try {
        req.body = schema.parse(req.body);
        next();
    } catch (error) {
        const issues = error.issues || error.errors || [];
        const messages = issues.map(e => e.message).join(', ');
        return res.status(400).json({ success: false, error: messages || 'بيانات غير صالحة', details: issues });
    }
};

/**
 * POST /api/delivery/orders
 * Public endpoint for customers to submit extra service requests.
 * Saves to bookings table with order_type = 'extra_service'.
 */
router.post(['/orders', '/'], checkoutLimiter, validate(extraServiceSchema), catchAsync(async (req, res) => {
    const {
        customer_name,
        customer_phone,
        delivery_address,
        pickup_address,
        order_type,
        source,
        delivery_fee,
        notes,
        items,
    } = req.body;

    const io = req.app.get('io');

    // Compute authoritative server-side prices instead of trusting client totals
    const mappedItems = items.map(item => {
        const qty = Number(item.quantity) || 1;
        const charge = item.amount_specified && Number(item.charge_amount) > 0
            ? Number(item.charge_amount)
            : 0;
        const authoritativeTotal = charge * qty;
        return {
            name: item.name_ar,
            name_ar: item.name_ar,
            quantity: qty,
            unit_price: charge,
            total_price: authoritativeTotal,
            notes: item.notes || undefined,
            extra_service_type: item.extra_service_type,
            utility_type: item.utility_type,
            amount_specified: item.amount_specified,
            charge_amount: item.charge_amount,
        };
    });

    const authoritativeMinFee = Number(process.env.EXTRA_SERVICE_DELIVERY_FEE || 20);
    const effectiveDeliveryFee = Math.max(authoritativeMinFee, Number(delivery_fee || 0));
    const totalPrice = mappedItems.reduce((sum, i) => sum + i.total_price, 0) + effectiveDeliveryFee;
    const serviceTitle = items[0]?.name_ar || 'خدمة إضافية';

    // Ensure columns exist once per server lifecycle (avoids DDL lock contention on every request)
    await ensureExtraServiceColumnsOnce();

    // Insert into bookings table as an extra_service order
    const result = await db.query(
        `INSERT INTO bookings
            (user_name, service_name, provider_name, price, status, details, items, booking_date, order_type, source)
         VALUES ($1, $2, $3, $4, $5, $6, $7::jsonb, NOW(), $8, $9)
         RETURNING id`,
        [
            customer_name,
            serviceTitle,
            'قريبلك - خدمات إضافية',
            totalPrice,
            'pending',
            `${delivery_address} | هاتف: ${customer_phone} | ${notes || ''}`.trim().replace(/\|?\s*$/, ''),
            JSON.stringify(mappedItems),
            order_type || 'extra_service',
            source || 'qareeblak_web',
        ]
    );

    const bookingId = result.rows[0]?.id;

    logger.info(`[ExtraService] New order #${bookingId} created — ${serviceTitle} for ${customer_name} (${customer_phone})`);

    // Notify admin via socket if available
    if (io) {
        try {
            io.to('admin_room').emit('new_extra_service_order', {
                id: bookingId,
                service: serviceTitle,
                customer_name,
                customer_phone,
                delivery_address,
                notes,
            });
        } catch (_) {
            // Non-fatal — socket emit failure should not block response
        }
    }

    return res.status(201).json({
        success: true,
        id: bookingId,
        message: `تم إرسال طلب ${serviceTitle} بنجاح! سيتم التواصل معك قريباً 🚀`,
    });
}));

module.exports = router;
