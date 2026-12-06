const deliveryService = require('../services/delivery.service');
const deliveryRepo = require('../repositories/delivery.repository');
const catchAsync = require('../utils/catchAsync');
const AppError = require('../utils/appError');
const db = require('../db');
const { obfuscateOrder, encodeEntityId, decodeEntityId } = require('../utils/obfuscate');
const { parseStrictEntityId, clampPagination } = require('../utils/validation');

function parseItems(rawItems) {
    if (!rawItems) return [];
    if (Array.isArray(rawItems)) return rawItems;
    if (typeof rawItems === 'string') {
        try {
            const parsed = JSON.parse(rawItems);
            return Array.isArray(parsed) ? parsed : [];
        } catch (_) {
            return [];
        }
    }
    return [];
}

function normalizeDigits(value) {
    return String(value || '').replace(/\D/g, '');
}

function normalizeTrackingStatus(value) {
    const raw = String(value || '').trim().toLowerCase();
    const map = {
        'تم استلام الطلب': 'pending',
        'pending': 'pending',
        'new': 'pending',

        'جاري التحضير': 'confirmed',
        'confirmed': 'confirmed',
        'accepted': 'confirmed',
        'assigned': 'assigned',
        'processing': 'confirmed',

        'تم التحضير': 'ready_for_pickup',
        'جاهز للاستلام': 'ready_for_pickup',
        'ready': 'ready_for_pickup',
        'ready_for_pickup': 'ready_for_pickup',
        'completed': 'ready_for_pickup',

        'تم الاستلام من المطعم': 'in_transit',
        'جاري التوصيل': 'in_transit',
        'picked_up': 'in_transit',
        'in_transit': 'in_transit',

        'تم التوصيل': 'delivered',
        'delivered': 'delivered',

        'ملغي': 'cancelled',
        'cancelled': 'cancelled',
        'canceled': 'cancelled',
        'rejected': 'cancelled'
    };

    return map[raw] || raw || 'pending';
}

function getAggregateTrackingStatus(statuses) {
    const normalized = (Array.isArray(statuses) ? statuses : [])
        .map((s) => normalizeTrackingStatus(s))
        .filter(Boolean);

    if (normalized.length === 0) return 'pending';
    if (normalized.every((s) => s === 'cancelled')) return 'cancelled';

    const weight = {
        pending: 1,
        assigned: 2,
        confirmed: 3,
        ready_for_pickup: 4,
        in_transit: 5,
        delivered: 6,
        cancelled: 0
    };

    const activeStatuses = normalized.filter(s => s !== 'cancelled');
    if (activeStatuses.length === 0) return 'cancelled';

    const allHaveStatusOrHigher = (level) => {
        return activeStatuses.every(s => (weight[s] || 0) >= level);
    };
    const anyHaveStatusOrHigher = (level) => {
        return activeStatuses.some(s => (weight[s] || 0) >= level);
    };

    if (allHaveStatusOrHigher(weight.delivered)) return 'delivered';
    if (allHaveStatusOrHigher(weight.in_transit)) return 'in_transit';
    if (allHaveStatusOrHigher(weight.ready_for_pickup)) return 'ready_for_pickup';
    if (anyHaveStatusOrHigher(weight.confirmed)) return 'confirmed';
    if (anyHaveStatusOrHigher(weight.assigned)) return 'assigned';
    
    return 'pending';
}

exports.getCustomerOrdersPublic = catchAsync(async (req, res) => {
    if (!req.user) {
        throw new AppError('يرجى تسجيل الدخول لعرض الطلبات', 401);
    }

    const { phone, userId: rawUserId } = req.body || {};
    const normalizedPhone = normalizeDigits(phone);

    const { decodeEntityId } = require('../utils/obfuscate');
    const userId = rawUserId ? (decodeEntityId('user', rawUserId) || rawUserId) : null;

    const privilegedRoles = ['admin', 'owner', 'partner_owner', 'partner_supervisor'];
    const isPrivileged = privilegedRoles.includes(String(req.user.user_type || req.user.role || '').toLowerCase());

    if (!isPrivileged) {
        if (userId && String(userId) !== String(req.user.id)) {
            throw new AppError('غير مصرح لك بعرض طلبات هذا المستخدم', 403);
        }
        const ownPhone = normalizeDigits(req.user.phone || '');
        if (normalizedPhone && (!ownPhone || normalizedPhone !== ownPhone)) {
            throw new AppError('غير مصرح لك بعرض طلبات هذا الرقم', 403);
        }
    }

    const effectiveUserId = userId || (!isPrivileged ? req.user.id : null);

    if (!normalizedPhone && !effectiveUserId) {
        throw new AppError('رقم الهاتف أو معرف المستخدم مطلوب', 400);
    }

    const conditions = [];
    const params = [];

    if (effectiveUserId) {
        params.push(Number(effectiveUserId));
        conditions.push(`b.user_id = $${params.length}`);
    }

    if (normalizedPhone && (isPrivileged || normalizedPhone === normalizeDigits(req.user.phone || ''))) {
        params.push(normalizedPhone);
        const phoneIdx = params.length;
        conditions.push(`(
            regexp_replace(COALESCE(u.phone, ''), '\\D', '', 'g') = $${phoneIdx}
            OR regexp_replace(COALESCE(b.details, ''), '\\D', '', 'g') LIKE '%' || $${phoneIdx} || '%'
        )`);
    }

    const query = `
        SELECT
            b.id,
            b.parent_order_id,
            b.status,
            b.items,
            b.price,
            b.booking_date,
            b.created_at,
            b.details,
            b.provider_name,
            COALESCE(u.name, b.user_name, 'عميل') AS customer_name,
            u.phone AS customer_phone
        FROM bookings b
        LEFT JOIN users u ON u.id = b.user_id
        LEFT JOIN providers p ON p.id = b.provider_id
        WHERE (${conditions.join(' OR ')})
          AND (p.category IS NULL OR p.category NOT IN ('صيانة وسباكة', 'دكتور وممرض', 'ملاعب', 'خدمات سيارات'))
        ORDER BY COALESCE(b.booking_date, b.created_at) DESC, b.id DESC
        LIMIT 100
    `;

    const result = await db.query(query, params);
    const rows = result.rows || [];

    const grouped = new Map();
    for (const row of rows) {
        const key = row.parent_order_id ? `P${row.parent_order_id}` : String(row.id);
        const items = parseItems(row.items);
        const existing = grouped.get(key);

        if (!existing) {
            grouped.set(key, {
                id: key,
                customer_name: row.customer_name || 'عميل',
                customer_phone: row.customer_phone || phone || '',
                delivery_address: row.details || 'غير متاح',
                statuses: [row.status || 'pending'],
                items,
                delivery_fee: 0,
                created_at: row.booking_date || row.created_at || new Date().toISOString(),
                total_price: Number(row.price || 0),
                is_parent: !!row.parent_order_id
            });
        } else {
            existing.items = [...existing.items, ...items];
            existing.total_price = Number(existing.total_price || 0) + Number(row.price || 0);
            if (row.status) existing.statuses.push(row.status);
        }
    }
    const { encodeEntityId } = require('../utils/obfuscate');
    const ordersWithEncryptedId = Array.from(grouped.values()).map(order => {
        const { statuses, ...orderWithoutStatuses } = order;
        orderWithoutStatuses.status = getAggregateTrackingStatus(statuses);

        let encryptedId;
        if (order.is_parent) {
            const numericId = String(order.id).startsWith('P') ? String(order.id).slice(1) : String(order.id);
            encryptedId = encodeEntityId('parent_order', numericId);
        } else {
            encryptedId = encodeEntityId('booking', order.id);
        }
        return {
            ...orderWithoutStatuses,
            id: encryptedId,
            display_id: order.is_parent ? String(order.id).slice(1) : order.id,
            order_number: String(order.id)
        };
    });

    res.status(200).json({ success: true, orders: ordersWithEncryptedId });
});

exports.trackOrderPublic = catchAsync(async (req, res) => {
    const rawId = String(req.params.id || '');

    // Try to decode as encrypted ID first
    let decodedParentId = decodeEntityId('parent_order', rawId);
    let decodedBookingId = decodeEntityId('booking', rawId);
    let decodedOrderId = decodeEntityId('order', rawId);

    const isCapabilityToken = Boolean(
        req._verifiedByTrackingCode ||
        decodedParentId !== null ||
        decodedBookingId !== null ||
        decodedOrderId !== null
    );

    if (!isCapabilityToken && !req.user) {
        throw new AppError('يرجى تسجيل الدخول أو استخدام رابط التتبع المشفر', 401);
    }

    // Legacy: support P{id} prefix for backward compatibility (requires authenticated owner/staff)
    if (decodedParentId === null && rawId.toUpperCase().startsWith('P')) {
        const legacyParentId = Number(rawId.slice(1));
        if (Number.isInteger(legacyParentId) && legacyParentId > 0) {
            decodedParentId = legacyParentId;
        }
    }

    // Allow plain integers for notifications backward compatibility
    if (decodedParentId === null && decodedBookingId === null && decodedOrderId === null && /^\d+$/.test(rawId)) {
        const fallbackId = Number(rawId);
        const fallbackCheck = await db.query(
            `SELECT id, parent_order_id, halan_order_id FROM bookings WHERE id = $1 OR parent_order_id = $1 OR halan_order_id::TEXT = $2 LIMIT 1`, 
            [fallbackId, String(fallbackId)]
        );
        if (fallbackCheck.rows.length > 0) {
            const row = fallbackCheck.rows[0];
            if (row.parent_order_id === fallbackId) {
                decodedParentId = fallbackId;
            } else if (String(row.halan_order_id) === String(fallbackId)) {
                decodedOrderId = fallbackId;
            } else {
                decodedBookingId = fallbackId;
            }
        } else {
            decodedBookingId = fallbackId;
        }
    }
    if (decodedOrderId !== null || decodedParentId !== null) {
        let whereClause = '';
        let params = [];
        let entityType = '';
        let entityId = null;

        if (decodedOrderId !== null) {
            whereClause = 'b.halan_order_id::TEXT = $1';
            params = [String(decodedOrderId)];
            entityType = 'order';
            entityId = decodedOrderId;
        } else {
            whereClause = 'b.parent_order_id = $1';
            params = [decodedParentId];
            entityType = 'parent_order';
            entityId = decodedParentId;
        }

        const result = await db.query(
            `SELECT b.id, b.user_id, b.provider_id, b.parent_order_id, b.status,
                    CASE 
                        WHEN d.status IN ('pending', 'assigned') THEN COALESCE(b.status, d.status)
                        ELSE COALESCE(d.status, b.status)
                    END AS effective_status,
                    p.status AS parent_status,
                    b.items, b.price, b.provider_name,
                    b.booking_date, b.created_at, b.details,
                    b.halan_order_id,
                    d.courier_id,
                    d.delivery_address,
                    d.notes,
                    d.delivery_fee,
                    c.name AS courier_name,
                    c.phone AS courier_phone,
                    c.cash_number AS courier_cash_number,
                    c.instapay_account AS courier_instapay_account,
                    COALESCE(u.name, b.user_name, 'عميل') AS customer_name,
                    u.phone AS customer_phone
             FROM bookings b
             LEFT JOIN users u ON u.id = b.user_id
             LEFT JOIN delivery_orders d ON CAST(b.halan_order_id AS TEXT) = CAST(d.id AS TEXT)
             LEFT JOIN parent_orders p ON p.id = b.parent_order_id
             LEFT JOIN users c ON c.id = d.courier_id
             WHERE ${whereClause}
             ORDER BY b.id ASC`,
            params
        );

        if (result.rows.length === 0) throw new AppError('الطلب غير موجود', 404);

        if (!isCapabilityToken) {
            const staffRoles = ['admin', 'owner', 'partner_owner', 'partner_supervisor', 'partner_courier', 'courier'];
            const isStaff = req.user && staffRoles.includes(req.user.user_type);
            const isOwner = req.user && result.rows.some((r) => r.user_id && String(r.user_id) === String(req.user.id));
            if (!isStaff && !isOwner) {
                throw new AppError('غير مصرح لك بتتبع هذا الطلب', 403);
            }
        }

        const first = result.rows[0];
        const subOrders = result.rows.map((r) => ({
            id: r.id,
            display_id: r.id,
            provider_name: r.provider_name,
            status: r.effective_status || r.status,
            price: Number(r.price || 0),
            items: parseItems(r.items),
            courier_id: r.courier_id ? encodeEntityId('user', r.courier_id) : undefined,
            courier_name: r.courier_name || undefined,
            courier_phone: r.courier_phone || undefined,
            courier_cash_number: r.courier_cash_number || undefined,
            courier_instapay_account: r.courier_instapay_account || undefined
        }));

        const aggregateStatus = getAggregateTrackingStatus(subOrders.map((s) => s.status));
        const parentStatus = normalizeTrackingStatus(first.parent_status || first.status || 'pending');
        const effectiveParentStatus = parentStatus === 'cancelled' ? 'cancelled' : aggregateStatus;

        const order = {
            id: encodeEntityId(entityType, entityId),
            order_number: String(entityId),
            customer_name: first.customer_name || 'عميل',
            customer_phone: first.customer_phone || '',
            delivery_address: first.delivery_address || first.details || 'غير متاح',
            pickup_address: '',
            status: effectiveParentStatus,
            items: subOrders.flatMap((s) => s.items),
            delivery_fee: Number(first.delivery_fee || 0),
            notes: first.notes || '',
            created_at: first.booking_date || first.created_at,
            total_price: subOrders.reduce((sum, s) => sum + Number(s.price || 0), 0),
            is_parent: true,
            halan_order_id: first.halan_order_id || undefined,
            courier_id: first.courier_id || undefined,
            courier_name: first.courier_name || undefined,
            courier_phone: first.courier_phone || undefined,
            courier_cash_number: first.courier_cash_number || undefined,
            courier_instapay_account: first.courier_instapay_account || undefined,
            sub_orders: subOrders
        };

        const encryptedId = encodeEntityId(entityType, entityId);
        const encryptedResponse = {
            ...obfuscateOrder(order),
            display_id: entityId,
            id: encryptedId,
            order_number: encryptedId,
            encoded_halan_order_id: first.halan_order_id ? encodeEntityId('order', first.halan_order_id) : undefined,
        };

        return res.status(200).json({ success: true, order: encryptedResponse });
    }

    const bookingId = decodedBookingId;
    if (bookingId === null || !Number.isInteger(bookingId) || bookingId <= 0) {
        throw new AppError('معرف الطلب غير صالح', 400);
    }

    const result = await db.query(
        `SELECT b.id, b.user_id, b.provider_id, b.parent_order_id, b.status,
            CASE 
                WHEN d.status IN ('pending', 'assigned') THEN COALESCE(b.status, d.status)
                ELSE COALESCE(d.status, b.status)
            END AS effective_status,
            b.items, b.price, b.provider_name,
            b.booking_date, b.created_at, b.details,
            b.halan_order_id,
            d.courier_id,
            d.delivery_address,
            d.notes,
            d.delivery_fee,
            c.name AS courier_name,
            c.phone AS courier_phone,
            c.cash_number AS courier_cash_number,
            c.instapay_account AS courier_instapay_account,
            COALESCE(u.name, b.user_name, 'عميل') AS customer_name,
            u.phone AS customer_phone
         FROM bookings b
         LEFT JOIN users u ON u.id = b.user_id
         LEFT JOIN delivery_orders d ON CAST(b.halan_order_id AS TEXT) = CAST(d.id AS TEXT)
         LEFT JOIN users c ON c.id = d.courier_id
         WHERE b.id = $1
         LIMIT 1`,
        [bookingId]
    );

    const booking = result.rows[0];
    if (!booking) throw new AppError('الطلب غير موجود', 404);

    if (!isCapabilityToken) {
        const staffRoles = ['admin', 'owner', 'partner_owner', 'partner_supervisor', 'partner_courier', 'courier'];
        const isStaff = req.user && staffRoles.includes(req.user.user_type);
        const isOwner = req.user && booking.user_id && String(booking.user_id) === String(req.user.id);
        if (!isStaff && !isOwner) {
            throw new AppError('غير مصرح لك بتتبع هذا الطلب', 403);
        }
    }

    const order = {
        id: booking.id,
        order_number: String(booking.id),
        customer_name: booking.customer_name || 'عميل',
        customer_phone: booking.customer_phone || '',
        delivery_address: booking.delivery_address || booking.details || 'غير متاح',
        pickup_address: '',
        status: normalizeTrackingStatus(booking.effective_status || booking.status || 'pending'),
        items: parseItems(booking.items),
        delivery_fee: Number(booking.delivery_fee || 0),
        notes: booking.notes || '',
        created_at: booking.booking_date || booking.created_at,
        total_price: Number(booking.price || 0),
        is_parent: false,
        provider_name: booking.provider_name,
        halan_order_id: booking.halan_order_id || undefined,
        courier_id: booking.courier_id || undefined,
        courier_name: booking.courier_name || undefined,
        courier_phone: booking.courier_phone || undefined,
        courier_cash_number: booking.courier_cash_number || undefined,
        courier_instapay_account: booking.courier_instapay_account || undefined
    };

    const obfuscatedBooking = obfuscateOrder(order);
    return res.status(200).json({
        success: true,
        order: {
            ...obfuscatedBooking,
            display_id: booking.id,
            encoded_halan_order_id: booking.halan_order_id ? encodeEntityId('order', booking.halan_order_id) : undefined,
        }
    });
});

exports.trackOrderByCode = catchAsync(async (req, res) => {
    const { code } = req.params;
    if (!code || code.length !== 7) {
        throw new AppError('كود التتبع غير صالح', 400);
    }

    // Look up delivery_orders by tracking_code (case-insensitive)
    const dResult = await db.query(
        `SELECT id FROM delivery_orders WHERE LOWER(tracking_code) = LOWER($1) LIMIT 1`,
        [code]
    );
    if (dResult.rows.length === 0) {
        throw new AppError('الطلب غير موجود', 404);
    }
    const deliveryId = dResult.rows[0].id;

    // Find the associated booking by halan_order_id (cast to text to match VARCHAR)
    const bResult = await db.query(
        `SELECT b.id, b.parent_order_id FROM bookings b WHERE b.halan_order_id::TEXT = $1 LIMIT 1`,
        [String(deliveryId)]
    );

    if (bResult.rows.length > 0) {
        const booking = bResult.rows[0];
        // Pass the correct identifier to trackOrderPublic using encrypted ID
        if (booking.parent_order_id) {
            req.params.id = encodeEntityId('parent_order', booking.parent_order_id);
        } else {
            req.params.id = String(booking.id);
        }
    } else {
        req.params.id = String(deliveryId);
    }

    req._verifiedByTrackingCode = true;
    return exports.trackOrderPublic(req, res);
});

async function verifyPublicOrderMutationAccess(req, deliveryOrderId) {
    if (!deliveryOrderId) return;
    const ownerRes = await db.query(
        `SELECT DISTINCT uid FROM (
            SELECT customer_id AS uid FROM delivery_orders WHERE id = $1
            UNION
            SELECT user_id AS uid FROM bookings WHERE halan_order_id::TEXT = CAST($1 AS TEXT)
         ) AS owners
         WHERE uid IS NOT NULL`,
        [deliveryOrderId]
    );
    const ownerIds = ownerRes.rows.map((r) => String(r.uid));
    if (ownerIds.length === 0) return; // Truly guest order protected by AES capability ID

    if (!req.user) {
        throw new AppError('يرجى تسجيل الدخول لتعديل هذا الطلب', 401);
    }
    const staffRoles = ['admin', 'owner', 'partner_owner', 'partner_supervisor'];
    if (staffRoles.includes(req.user.user_type)) return;
    if (!ownerIds.includes(String(req.user.id))) {
        throw new AppError('غير مصرح لك بتعديل هذا الطلب', 403);
    }
}

async function resolveDeliveryOrderId(rawId) {
    const { decodeEntityId } = require('../utils/obfuscate');
    
    const orderId = decodeEntityId('order', rawId);
    if (orderId !== null) return orderId;

    const parentId = decodeEntityId('parent_order', rawId);
    if (parentId !== null) {
        const res = await db.query(`SELECT halan_order_id FROM bookings WHERE parent_order_id = $1 LIMIT 1`, [parentId]);
        if (res.rows.length > 0) return res.rows[0].halan_order_id;
    }

    const bookingId = decodeEntityId('booking', rawId);
    if (bookingId !== null) {
        const res = await db.query(`SELECT halan_order_id FROM bookings WHERE id = $1 LIMIT 1`, [bookingId]);
        if (res.rows.length > 0) return res.rows[0].halan_order_id;
    }

    // Do NOT allow raw integer IDs on public endpoints to prevent IDOR attacks.
    throw new AppError('معرف الطلب غير صالح', 400);
}

exports.customerCancel = catchAsync(async (req, res) => {
    const io = req.app.get('io');
    const id = await resolveDeliveryOrderId(req.params.id);
    await verifyPublicOrderMutationAccess(req, id);
    const order = await deliveryService.customerCancel(id, req.body || {}, io);
    return res.status(200).json({ success: true, message: 'تم إلغاء الطلب بنجاح', order });
});

exports.customerRemoveItem = catchAsync(async (req, res) => {
    const io = req.app.get('io');
    const { decodeEntityId } = require('../utils/obfuscate');
    const id = await resolveDeliveryOrderId(req.params.id);
    await verifyPublicOrderMutationAccess(req, id);
    const itemIndex = Number(req.body?.itemIndex);
    
    const bookingIdHash = req.body?.bookingId;
    const bookingId = bookingIdHash ? (decodeEntityId('booking', bookingIdHash) || bookingIdHash) : null;
    const quantityToRemove = req.body?.quantityToRemove ? Number(req.body.quantityToRemove) : undefined;

    const order = await deliveryService.customerRemoveItem(id, itemIndex, bookingId, quantityToRemove, io);
    return res.status(200).json({ success: true, message: 'تم تعديل/حذف المنتج بنجاح', order });
});

exports.customerAddItemsBulk = catchAsync(async (req, res) => {
    const io = req.app.get('io');
    const { decodeEntityId } = require('../utils/obfuscate');
    const id = await resolveDeliveryOrderId(req.params.id);
    await verifyPublicOrderMutationAccess(req, id);
    const { items = [], providerId: rawProviderId = null } = req.body || {};
    
    const providerId = rawProviderId ? (decodeEntityId('provider', rawProviderId) || decodeEntityId('user', rawProviderId) || rawProviderId) : null;

    const result = await deliveryService.customerAddItemsBulk(id, items, providerId, io);
    return res.status(200).json({ success: true, message: 'تمت إضافة المنتجات بنجاح', ...result });
});

exports.getOrders = catchAsync(async (req, res, next) => {
    const { page, limit } = clampPagination(req.query, { defaultLimit: 50, maxLimit: 100 });
    const result = await deliveryService.getOrders(req.user, { ...req.query, page, limit });
    const records = result.records || [];
    const hasMore = result.hasMore !== undefined ? result.hasMore : (records.length === limit);

    const obfuscated = records.map(o => obfuscateOrder(o));

    res.status(200).json({
        success: true,
        data: obfuscated,
        pagination: {
            total: records.length,
            page,
            limit,
            totalPages: hasMore ? page + 1 : page,
            hasMore,
            nextLastId: result.nextLastId || null
        }
    });
});

exports.getCourierHistory = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = String(req.user.role || req.user.type || '').toLowerCase();

    if (!['courier', 'partner_courier', 'admin', 'owner', 'partner_owner'].includes(role)) {
        throw new AppError('غير مصرح لك بعرض سجل المندوب', 403);
    }

    const period = String(req.query.period || 'today').toLowerCase();
    const customDate = req.query.customDate;
    const data = await deliveryService.getCourierHistory(userId, role, period, req.query.courierId, customDate);

    res.status(200).json({ success: true, data });
});

exports.getOrder = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = req.user.role || req.user.type;

    const id = decodeEntityId('order', req.params.id) || decodeEntityId('booking', req.params.id) || req.params.id;

    const order = await deliveryRepo.getOrderByIdSecure(id, { userId, role });
    if (!order) throw new AppError('الطلب غير موجود أو غير مصرح لك بمشاهدته', 404);


    const obfuscatedOrder = obfuscateOrder(order);

    res.status(200).json({ success: true, data: obfuscatedOrder });
});

exports.createOrder = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = req.user.role || req.user.type;
    const io = req.app.get('io');
    const { decodeEntityId } = require('../utils/obfuscate');

    if (req.body.courierId) {
        const decodedCourier = decodeEntityId('user', req.body.courierId);
        if (decodedCourier) req.body.courierId = decodedCourier;
    }

    if (Array.isArray(req.body.products)) {
        req.body.products.forEach(p => {
            if (p.providerId) {
                const decodedProvider = decodeEntityId('provider', p.providerId) || decodeEntityId('user', p.providerId);
                if (decodedProvider) p.providerId = decodedProvider;
            }
        });
    }
    
    if (Array.isArray(req.body.items)) {
        req.body.items.forEach(p => {
            if (p.providerId) {
                const decodedProvider = decodeEntityId('provider', p.providerId) || decodeEntityId('user', p.providerId);
                if (decodedProvider) p.providerId = decodedProvider;
            }
        });
    }

    const order = await deliveryService.createOrder(userId, role, req.body, io);
    res.status(201).json({ success: true, data: order });
});

exports.updateStatus = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = req.user.role || req.user.type;
    const id = decodeEntityId('order', req.params.id) || decodeEntityId('booking', req.params.id) || req.params.id;
    const io = req.app.get('io');

    await deliveryService.updateStatus(id, userId, role, req.body, io);
    res.status(200).json({ success: true, message: 'تم تحديث حالة الطلب بنجاح' });
});

exports.assignCourier = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = req.user.role || req.user.type;
    const id = decodeEntityId('order', req.params.id) || decodeEntityId('booking', req.params.id) || req.params.id;
    const io = req.app.get('io');

    const order = await deliveryService.assignCourier(id, userId, role, req.body, io);
    res.status(200).json({ success: true, message: 'تم تعيين المندوب بنجاح', data: order });
});

exports.updateCourierPricing = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = req.user.role || req.user.type;
    const id = decodeEntityId('order', req.params.id) || decodeEntityId('booking', req.params.id) || req.params.id;
    const io = req.app.get('io');

    const order = await deliveryService.updateCourierPricing(id, userId, role, req.body, io);
    res.status(200).json({ success: true, message: 'تم حفظ التعديلات بنجاح', data: order });
});

exports.updateOrderMeta = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = req.user.role || req.user.type;
    const id = decodeEntityId('order', req.params.id) || decodeEntityId('booking', req.params.id) || req.params.id;
    const io = req.app.get('io');

    const order = await deliveryService.updateOrderMeta(id, userId, role, req.body, io);
    res.status(200).json({ success: true, message: 'تم تحديث بيانات الطلب', data: order });
});

exports.softDelete = catchAsync(async (req, res, next) => {
    const role = String(req.user?.user_type || req.user?.role || '').toLowerCase();
    if (!['owner', 'partner_owner', 'supervisor', 'partner_supervisor', 'admin'].includes(role)) {
        return next(new AppError('غير مصرح لك بحذف الطلبات', 403));
    }

    const id = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!id) {
        return next(new AppError('معرّف الطلب غير صالح', 400));
    }
    
    const currentOrder = await deliveryRepo.getOrderById(id);
    if (!currentOrder) {
        return next(new AppError('الطلب غير موجود', 404));
    }

    if (role.includes('supervisor') && currentOrder.supervisor_id && String(currentOrder.supervisor_id) !== String(req.user.id)) {
        return next(new AppError('غير مصرح لك بحذف طلب تابع لمشرف آخر', 403));
    }

    const normalizedSource = String(currentOrder.source || '').trim().toLowerCase();
    if (normalizedSource === 'qareeblak') {
        return next(new AppError('لا يمكن حذف الطلبات الواردة من تطبيق قريبلك', 400));
    }

    const normalizedStatus = String(currentOrder.status || '').trim().toLowerCase();
    if (['delivered', 'تم التوصيل'].includes(normalizedStatus)) {
        return next(new AppError('لا يمكن حذف طلب تم توصيله', 400));
    }

    await deliveryRepo.softDelete(id);
    res.status(200).json({ success: true, message: 'تم حذف الطلب بنجاح' });
});

exports.autoAssign = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = String(req.user?.user_type || req.user?.role || '').toLowerCase();
    if (!['owner', 'partner_owner', 'supervisor', 'partner_supervisor', 'admin'].includes(role)) {
        return next(new AppError('غير مصرح لك بالتعيين التلقائي للطلبات', 403));
    }
    const id = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!id) {
        return next(new AppError('معرّف الطلب غير صالح', 400));
    }
    const currentOrder = await deliveryRepo.getOrderByIdSecure(id, { userId, role });
    if (!currentOrder) {
        return next(new AppError('الطلب غير موجود أو غير مصرح لك بالوصول إليه', 404));
    }
    const { performAutoAssign } = require('../utils/driver-assignment');
    const io = req.app.get('io');

    const result = await performAutoAssign(id, userId, io);
    res.status(200).json({ success: true, message: `تم تعيين الطلب للمسؤول ${result ? result.name : ''}`, supervisor: result });
});

exports.publishOrder = catchAsync(async (req, res, next) => {
    const userId = req.user.id || req.user.userId;
    const role = String(req.user?.user_type || req.user?.role || '').toLowerCase();
    if (!['owner', 'partner_owner', 'supervisor', 'partner_supervisor', 'admin'].includes(role)) {
        return next(new AppError('غير مصرح لك بنشر الطلبات', 403));
    }
    const id = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!id) {
        return next(new AppError('معرّف الطلب غير صالح', 400));
    }
    const io = req.app.get('io');

    const order = await deliveryService.publishOrder(id, userId, role, io);
    res.status(200).json({ success: true, message: 'تم نشر الطلب للمناديب', data: order });
});

exports.updateOrder = catchAsync(async (req, res, next) => {
    const role = String(req.user?.user_type || req.user?.role || '').toLowerCase();
    const userId = req.user.id || req.user.userId;
    const allowedRoles = ['owner', 'partner_owner', 'supervisor', 'partner_supervisor', 'courier', 'partner_courier', 'admin'];
    if (!allowedRoles.includes(role)) {
        return next(new AppError('غير مصرح لك بتعديل بيانات الطلب', 403));
    }
    const { decodeEntityId } = require('../utils/obfuscate');
    const parseOptUserId = (val) => {
        if (!val) return null;
        const decoded = decodeEntityId('user', String(val));
        if (decoded !== null) return decoded;
        const parsed = parseInt(String(val), 10);
        return Number.isInteger(parsed) && parsed > 0 ? parsed : null;
    };

    const isCourier = ['courier', 'partner_courier'].includes(role);
    if (isCourier) {
        const forbiddenForCourier = [
            'supervisor_id', 'supervisorId', 'source',
            'customer_name', 'customerName', 'customer_phone', 'customerPhone',
            'delivery_address', 'deliveryAddress', 'pickup_address', 'pickupAddress',
            'items', 'products', 'order_type', 'orderType'
        ];
        if (forbiddenForCourier.some((field) => req.body[field] !== undefined)) {
            return next(new AppError('غير مصرح للمندوب بتعديل بيانات العميل أو المنتجات', 403));
        }
        const incomingCourierId = req.body.courier_id !== undefined ? req.body.courier_id : req.body.courierId;
        if (incomingCourierId !== undefined) {
            const parsedCid = parseOptUserId(incomingCourierId);
            if (!parsedCid || String(parsedCid) !== String(userId)) {
                return next(new AppError('غير مصرح للمندوب بتعيين الطلب لمندوب آخر', 403));
            }
        }
    }

    const safeData = {};
    if (req.body.status !== undefined) safeData.status = String(req.body.status);
    
    const courierId = req.body.courier_id !== undefined ? req.body.courier_id : req.body.courierId;
    if (courierId !== undefined) safeData.courier_id = parseOptUserId(courierId);
    
    const supervisorId = req.body.supervisor_id !== undefined ? req.body.supervisor_id : req.body.supervisorId;
    if (supervisorId !== undefined) safeData.supervisor_id = parseOptUserId(supervisorId);
    
    if (req.body.source !== undefined) safeData.source = req.body.source;

    const pickupAddress = req.body.pickup_address !== undefined ? req.body.pickup_address : req.body.pickupAddress;
    if (pickupAddress !== undefined) safeData.pickup_address = String(pickupAddress);
    
    const deliveryFee = req.body.delivery_fee !== undefined ? req.body.delivery_fee : req.body.deliveryFee;
    if (deliveryFee !== undefined) {
        const parsedFee = Number(deliveryFee);
        if (!Number.isFinite(parsedFee) || parsedFee < 0) {
            return next(new AppError('سعر التوصيل غير صالح', 400));
        }
        safeData.delivery_fee = parsedFee;
    }

    const customerName = req.body.customer_name !== undefined ? req.body.customer_name : req.body.customerName;
    if (customerName !== undefined) safeData.customer_name = String(customerName);

    const customerPhone = req.body.customer_phone !== undefined ? req.body.customer_phone : req.body.customerPhone;
    if (customerPhone !== undefined) safeData.customer_phone = String(customerPhone);

    const deliveryAddress = req.body.delivery_address !== undefined ? req.body.delivery_address : req.body.deliveryAddress;
    if (deliveryAddress !== undefined) safeData.delivery_address = String(deliveryAddress);

    if (req.body.notes !== undefined) safeData.notes = String(req.body.notes);

    if (req.body.items !== undefined) {
        safeData.items = typeof req.body.items === 'string' ? req.body.items : JSON.stringify(req.body.items);
    }

    if (Object.keys(safeData).length === 0) {
        return next(new AppError('لا توجد بيانات صالحة للتحديث', 400));
    }

    const editFields = ['items', 'delivery_fee', 'customer_name', 'customer_phone', 'delivery_address', 'notes'];
    const hasEdits = editFields.some(field => safeData[field] !== undefined);
    
    if (hasEdits) {
        safeData.is_modified_by_courier = true;
        safeData.courier_modified_at = new Date().toISOString();
    }

    const id = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!id) {
        return next(new AppError('معرّف الطلب غير صالح', 400));
    }

    const io = req.app.get('io');
    const updatedOrder = await deliveryService.updateOrder(
        id,
        userId,
        role,
        safeData,
        io
    );

    res.status(200).json({
        success: true,
        data: updatedOrder
    });
});
