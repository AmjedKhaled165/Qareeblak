const db = require('../db');
const logger = require('../utils/logger');
const { client: redisClient } = require('../utils/redis');
const { encodeEntityId, decodeEntityId } = require('../utils/obfuscate');

const ADMIN_ROLES = new Set(['admin', 'owner', 'partner_owner']);
const MANAGER_ROLES = new Set(['admin', 'owner', 'partner_owner', 'partner_supervisor', 'supervisor']);
const PARTNER_ROLES = new Set(['admin', 'owner', 'partner_owner', 'partner_supervisor', 'supervisor', 'partner_courier', 'courier']);

function extractRawId(val, keys = ['id', 'driverId', 'courierId', 'userId', 'providerId', 'orderId', 'consultationId']) {
    if (val === undefined || val === null) return null;
    if (typeof val === 'object') {
        for (const k of keys) {
            if (val[k] !== undefined && val[k] !== null && String(val[k]).trim() !== '') {
                return val[k];
            }
        }
        return null;
    }
    return val;
}

function resolveNumericId(entity, rawValue) {
    if (rawValue === undefined || rawValue === null) return null;
    const rawStr = String(rawValue).trim();
    if (!rawStr) return null;
    if (/^\d+$/.test(rawStr)) return Number(rawStr);
    const decoded = decodeEntityId(entity, rawStr);
    return decoded !== null ? decoded : null;
}

async function getConsultationAccess(user, consultationId) {
    if (!user?.id || !consultationId) return { allowed: false, isProvider: false };
    if (String(user.user_type || '').toLowerCase() === 'admin') {
        return { allowed: true, isProvider: false, isAdmin: true };
    }
    const cid = resolveNumericId('consultation', consultationId);
    if (!cid) return { allowed: false, isProvider: false };
    const res = await db.query(
        `SELECT c.customer_id, c.provider_id, p.user_id AS provider_user_id
         FROM consultations c
         LEFT JOIN providers p ON c.provider_id = p.id
         WHERE c.id = $1
         LIMIT 1`,
        [cid]
    );
    if (res.rows.length === 0) return { allowed: false, isProvider: false };
    const row = res.rows[0];
    const isCustomer = row.customer_id && String(row.customer_id) === String(user.id);
    const isProvider = row.provider_user_id && String(row.provider_user_id) === String(user.id);
    return { allowed: Boolean(isCustomer || isProvider), isProvider: Boolean(isProvider), row, cid };
}

async function canAccessProviderRoom(user, providerId) {
    if (!user?.id || !providerId) return false;
    if (MANAGER_ROLES.has(String(user.user_type || '').toLowerCase())) return true;
    const pid = resolveNumericId('provider', providerId);
    if (!pid) return false;
    const res = await db.query('SELECT id FROM providers WHERE id = $1 AND user_id = $2 LIMIT 1', [pid, user.id]);
    return res.rows.length > 0;
}

async function canTrackDriver(user, driverId) {
    if (!user?.id || !driverId) return false;
    if (MANAGER_ROLES.has(String(user.user_type || '').toLowerCase())) return true;
    if (String(driverId) === String(user.id)) return true;
    const res = await db.query(
        `SELECT 1 FROM bookings b
         LEFT JOIN delivery_orders d ON CAST(b.halan_order_id AS TEXT) = CAST(d.id AS TEXT)
         WHERE b.user_id = $1 AND d.courier_id = $2 AND COALESCE(d.status, b.status) NOT IN ('delivered', 'cancelled')
         LIMIT 1`,
        [user.id, driverId]
    );
    return res.rows.length > 0;
}

async function canJoinOrderTracking(user, rawOrderId) {
    if (!user?.id || !rawOrderId) return false;
    if (PARTNER_ROLES.has(String(user.user_type || '').toLowerCase())) return true;
    // Capability token (AES-encrypted order/parent/booking ID) OR ownership check on numeric ID
    if (
        decodeEntityId('order', String(rawOrderId)) !== null ||
        decodeEntityId('parent_order', String(rawOrderId)) !== null ||
        decodeEntityId('booking', String(rawOrderId)) !== null
    ) {
        return true;
    }
    if (/^\d+$/.test(String(rawOrderId))) {
        const oid = Number(rawOrderId);
        const res = await db.query(
            `SELECT 1 FROM bookings b
             LEFT JOIN providers p ON b.provider_id = p.id
             WHERE (b.id = $1 OR b.parent_order_id = $1 OR b.halan_order_id::TEXT = $2)
               AND (b.user_id = $3 OR p.user_id = $3)
             LIMIT 1`,
            [oid, String(oid), user.id]
        );
        return res.rows.length > 0;
    }
    return false;
}

// In-memory state for driver locations
const driverLocations = new Map();
const driverStatuses = new Map();
const driverSockets = new Map();
const lastDbUpdateTimes = new Map();

async function setRedisDriverLocation(driverId, locationData) {
    try {
        if (redisClient && redisClient.status === 'ready') {
            await redisClient.hset('driver_locations', String(driverId), JSON.stringify(locationData));
            await redisClient.expire('driver_locations', 86400); // 24 hours TTL
        }
    } catch (e) {
        logger.warn('Failed to set driver location in Redis: ' + e.message);
    }
}

async function setRedisDriverStatus(driverId, status) {
    try {
        if (redisClient && redisClient.status === 'ready') {
            await redisClient.hset('driver_statuses', String(driverId), status);
            await redisClient.expire('driver_statuses', 86400); // 24 hours TTL
        }
    } catch (e) {
        logger.warn('Failed to set driver status in Redis: ' + e.message);
    }
}

async function deleteRedisDriver(driverId) {
    try {
        if (redisClient && redisClient.status === 'ready') {
            await redisClient.hdel('driver_locations', String(driverId));
            await redisClient.hdel('driver_statuses', String(driverId));
        }
    } catch (e) {
        logger.warn('Failed to delete driver from Redis: ' + e.message);
    }
}


/**
 * Register all Socket.io handlers
 * @param {Server} io - Socket.io Server instance
 */
module.exports = function registerSocketHandlers(io) {
    // Only clear locations older than 24 hours (not on every startup)
    const clearStaleLocations = async () => {
        try {
            logger.info('Clearing driver locations older than 24 hours...');
            const result = await db.query(`
                UPDATE users 
                SET latitude = NULL, longitude = NULL, is_available = false 
                WHERE user_type = 'partner_courier' 
                AND last_location_update < NOW() - INTERVAL '24 hours'
            `);
            logger.info(`Cleared ${result.rowCount} stale driver locations`);
        } catch (error) {
            if (error?.code === '42P01') {
                logger.warn('Skipping stale driver cleanup on first run: core tables are not ready yet.');
            } else {
                logger.error('Failed to clear stale driver locations:', error.stack || error.message || error);
            }
        }
    };

    // Clear stale locations on startup
    clearStaleLocations();

    // Run cleanup every hour
    setInterval(clearStaleLocations, 60 * 60 * 1000);

    io.on('connection', (socket) => {
        logger.info('Client connected:', socket.id);
        if (socket.user?.id) {
            socket.join(`user-${socket.user.id}`);
            if (ADMIN_ROLES.has(String(socket.user?.user_type || '').toLowerCase())) {
                socket.join('admin');
                socket.join('admin_room');
            }
        }

        // ========== CHAT HANDLERS ==========
        // Join a consultation chat room (with participant check)
        socket.on('join-consultation', async (rawConsultationId) => {
            try {
                const consultationId = extractRawId(rawConsultationId, ['consultationId', 'id']);
                const access = await getConsultationAccess(socket.user, consultationId);
                if (!access.allowed) {
                    socket.emit('message_error', { error: 'غير مصرح لك بدخول هذه المحادثة' });
                    return;
                }
                const canonicalCid = access.cid || consultationId;
                const canonicalRoom = `chat-${canonicalCid}`;
                socket.join(canonicalRoom);
                if (String(consultationId) !== String(canonicalCid)) {
                    socket.join(`chat-${consultationId}`);
                }
                logger.info(`Client joined chat: ${canonicalRoom}`);
            } catch (err) {
                logger.error('[Chat] join-consultation error:', err?.message || err);
            }
        });

        // Leave a consultation chat room
        socket.on('leave-consultation', (rawConsultationId) => {
            const consultationId = extractRawId(rawConsultationId, ['consultationId', 'id']);
            if (!consultationId) return;
            const cid = resolveNumericId('consultation', consultationId);
            socket.leave(`chat-${consultationId}`);
            if (cid) socket.leave(`chat-${cid}`);
            logger.info(`Client left chat: chat-${cid || consultationId}`);
        });

        // ========== ADMIN & MANAGERS TRACKING ==========
        socket.on('join-admin', () => {
            const role = String(socket.user?.user_type || '').toLowerCase();
            if (!ADMIN_ROLES.has(role)) {
                socket.emit('error', { error: 'غير مصرح لك بالوصول لغرفة الإدارة' });
                return;
            }
            socket.join('admin');
            socket.join('admin_room');
            logger.info(`Admin joined admin rooms: ${socket.id}`);
        });

        socket.on('leave-admin', () => {
            socket.leave('admin');
            socket.leave('admin_room');
            logger.info(`Client left admin rooms: ${socket.id}`);
        });

        socket.on('leave-managers', () => {
            socket.leave('managers');
            logger.info(`Client left managers room: ${socket.id}`);
        });

        // Send message via Socket.io
        socket.on('send_message', async (data = {}) => {
            try {
                const { consultationId, message, imageUrl, senderType, senderName } = data;
                const actorId = socket.user?.id;
                logger.info('[Chat] Received send_message event:', { consultationId, actorId, senderType });

                if (!consultationId) {
                    logger.error('[Chat] Missing consultationId in send_message');
                    socket.emit('message_error', { error: 'معرف المحادثة مفقود' });
                    return;
                }

                const access = await getConsultationAccess(socket.user, consultationId);
                if (!access.allowed) {
                    socket.emit('message_error', { error: 'غير مصرح لك بالإرسال في هذه المحادثة' });
                    return;
                }

                if (!message && !imageUrl) {
                    logger.error('[Chat] No message or image in send_message');
                    socket.emit('message_error', { error: 'الرسالة أو الصورة مطلوبة' });
                    return;
                }

                // 🛡️ [Security] Disintermediation Protection (Direct Deal Prevention & Auto-Masking)
                const { sanitizeChatMessage } = require('../utils/chat-security');
                const { sanitizedMessage: filteredMessage, isMasked: hasDisintermediationAttempt } = sanitizeChatMessage(message);

                const safeSenderType = access.isProvider ? (senderType === 'provider' ? 'provider' : 'pharmacist') : 'customer';

                // Store message in database using verified socket.user.id
                const result = await db.query(`
                    INSERT INTO chat_messages (consultation_id, sender_id, sender_type, message, image_url)
                    VALUES ($1, $2, $3, $4, $5)
                    RETURNING id, consultation_id, sender_id, sender_type, message, message_type, image_url, is_read, created_at
                `, [access.cid || consultationId, actorId, safeSenderType, filteredMessage || null, imageUrl || null]);

                // Update consultation updated_at
                await db.query(
                    'UPDATE consultations SET updated_at = NOW() WHERE id = $1',
                    [access.cid || consultationId]
                );

                const savedMessage = {
                    ...result.rows[0],
                    sender_name: socket.user?.name || senderName || 'مستخدم',
                    disintermediation_warning: hasDisintermediationAttempt
                };

                const canonicalCid = access.cid || consultationId;

                logger.info('[Chat] Message saved:', savedMessage.id);

                // Broadcast to all users in the consultation room (canonical numeric room)
                io.to(`chat-${canonicalCid}`).emit('new-message', savedMessage);
                logger.info('[Chat] Message broadcast to room: chat-' + canonicalCid);

                // Send confirmation to sender
                socket.emit('message_sent', { 
                    success: true, 
                    messageId: savedMessage.id,
                    warning: hasDisintermediationAttempt ? 'تم حجب أرقام التليفونات لضمان سريان ضمان المنصة وحقوقك المالية' : null 
                });
            } catch (error) {
                logger.error('[Chat] Error in send_message:', error.message);
                socket.emit('message_error', { error: 'حدث خطأ في إرسال الرسالة' });
            }
        });

        // -------------------------------------------------------------
        // 📜 [Service Offer System] In-Chat Offer Creation & Acceptance
        // -------------------------------------------------------------
        socket.on('send_service_offer', async (data = {}) => {
            try {
                const { consultationId, serviceName, estimatedPrice, appointmentDate, notes } = data;
                const senderName = data.senderName || data.providerName;
                const actorId = socket.user?.id;
                logger.info('[Chat] Received send_service_offer:', { consultationId, actorId, serviceName, estimatedPrice });

                if (!consultationId || !serviceName || !estimatedPrice) {
                    socket.emit('message_error', { error: 'تفاصيل العرض غير مكتملة (اسم الخدمة والسعر مطلوبين)' });
                    return;
                }

                const access = await getConsultationAccess(socket.user, consultationId);
                if (!access.allowed || (!access.isProvider && !access.isAdmin)) {
                    socket.emit('message_error', { error: 'فقط مقدم الخدمة المصرح له يمكنه إرسال عرض السعر' });
                    return;
                }

                const canonicalCid = access.cid || consultationId;
                const offerPayload = JSON.stringify({
                    type: 'SERVICE_OFFER',
                    status: 'PENDING',
                    serviceName,
                    estimatedPrice: parseFloat(estimatedPrice),
                    appointmentDate: appointmentDate || null,
                    notes: notes || '',
                    createdAt: new Date().toISOString()
                });

                const result = await db.query(`
                    INSERT INTO chat_messages (consultation_id, sender_id, sender_type, message, image_url)
                    VALUES ($1, $2, 'provider', $3, NULL)
                    RETURNING id, consultation_id, sender_id, sender_type, message, message_type, image_url, is_read, created_at
                `, [canonicalCid, actorId, `OFFER_PAYLOAD:${offerPayload}`]);

                const savedOffer = {
                    ...result.rows[0],
                    sender_name: socket.user?.name || senderName || 'مقدم الخدمة',
                    offer: JSON.parse(offerPayload)
                };

                io.to(`chat-${canonicalCid}`).emit('new-service-offer', savedOffer);
                socket.emit('message_sent', { success: true, offerId: savedOffer.id });
            } catch (error) {
                logger.error('[Chat] Error in send_service_offer:', error.message);
                socket.emit('message_error', { error: 'حدث خطأ أثناء إرسال عرض السعر' });
            }
        });

        socket.on('accept_service_offer', async (data = {}) => {
            try {
                const { consultationId, messageId } = data;
                const actorId = socket.user?.id;
                logger.info('[Chat] Received accept_service_offer:', { consultationId, messageId, actorId });

                const access = await getConsultationAccess(socket.user, consultationId);
                if (!access.allowed || access.isProvider) {
                    socket.emit('message_error', { error: 'فقط العميل صاحب الاستشارة يمكنه قبول العرض' });
                    return;
                }

                const canonicalCid = access.cid || consultationId;
                const msgRes = await db.query(
                    'SELECT id, message, sender_type FROM chat_messages WHERE id = $1 AND consultation_id = $2 LIMIT 1',
                    [messageId, canonicalCid]
                );
                if (msgRes.rows.length === 0) {
                    socket.emit('message_error', { error: 'العرض غير موجود' });
                    return;
                }

                const msgRow = msgRes.rows[0];
                const rawMsg = String(msgRow.message || '');
                if (!rawMsg.startsWith('OFFER_PAYLOAD:') || !['provider', 'pharmacist'].includes(String(msgRow.sender_type || '').toLowerCase())) {
                    socket.emit('message_error', { error: 'الرسالة المحددة ليست عرض خدمة صالحاً' });
                    return;
                }

                const parsed = JSON.parse(rawMsg.slice('OFFER_PAYLOAD:'.length));
                if (parsed.status === 'ACCEPTED') {
                    socket.emit('message_error', { error: 'تم قبول هذا العرض مسبقاً' });
                    return;
                }
                const offerPrice = Number(parsed.estimatedPrice ?? parsed.price);
                if (!Number.isFinite(offerPrice) || offerPrice <= 0) {
                    socket.emit('message_error', { error: 'سعر العرض المسجل غير صالح' });
                    return;
                }
                const offerServiceName = String(parsed.serviceName || 'خدمة من الاستشارة').trim();

                const provRes = await db.query('SELECT name FROM providers WHERE id = $1 LIMIT 1', [access.row.provider_id]);
                const providerName = provRes.rows[0]?.name || 'مقدم خدمة';

                // Persist into real bookings table (orders table does not exist)
                const bookingResult = await db.query(`
                    INSERT INTO bookings (user_id, provider_id, user_name, service_name, provider_name, price, status, booking_date)
                    VALUES ($1, $2, $3, $4, $5, $6, 'confirmed', NOW())
                    RETURNING id
                `, [actorId, access.row.provider_id, socket.user?.name || 'عميل', offerServiceName, providerName, offerPrice]);

                const createdBooking = bookingResult.rows[0];

                // Update chat message status
                await db.query(`
                    UPDATE chat_messages 
                    SET message = REPLACE(message, '"status":"PENDING"', '"status":"ACCEPTED"')
                    WHERE id = $1
                `, [messageId]);

                io.to(`chat-${canonicalCid}`).emit('service-offer-accepted', {
                    consultationId: String(canonicalCid),
                    messageId,
                    orderId: createdBooking?.id,
                    encodedBookingId: createdBooking?.id ? encodeEntityId('booking', createdBooking.id) : null,
                    status: 'CONFIRMED',
                    message: '🛡️ تم تأكيد الطلب رسمياً وسريان ضمان المنصة لمدة 14 يوماً!'
                });
            } catch (error) {
                logger.error('[Chat] Error in accept_service_offer:', error.message);
                socket.emit('message_error', { error: 'حدث خطأ أثناء تأكيد العرض' });
            }
        });

        // Typing indicator
        socket.on('typing', (data = {}) => {
            try {
                const { consultationId, userName, userType } = data || {};
                if (!consultationId) return;
                const cid = resolveNumericId('consultation', consultationId);
                const canonicalRoom = cid ? `chat-${cid}` : `chat-${consultationId}`;
                const rawRoom = `chat-${consultationId}`;
                if (!socket.rooms.has(canonicalRoom) && !socket.rooms.has(rawRoom)) return;
                const userId = socket.user?.id;
                const resolvedType = userType || (String(socket.user?.user_type || '').toLowerCase() === 'provider' ? 'pharmacist' : 'customer');
                const targetRoom = socket.rooms.has(canonicalRoom) ? canonicalRoom : rawRoom;
                socket.to(targetRoom).emit('user-typing', {
                    userId,
                    encodedUserId: userId ? encodeEntityId('user', userId) : null,
                    userName: socket.user?.name || userName || 'مستخدم',
                    userType: resolvedType,
                    consultationId: String(cid || consultationId),
                });
            } catch (error) {
                logger.error('[Chat] Error broadcasting typing event:', error?.message || error);
            }
        });

        // Stop typing indicator
        socket.on('stop-typing', (data = {}) => {
            try {
                const { consultationId } = data || {};
                if (!consultationId) return;
                const cid = resolveNumericId('consultation', consultationId);
                const canonicalRoom = cid ? `chat-${cid}` : `chat-${consultationId}`;
                const rawRoom = `chat-${consultationId}`;
                if (!socket.rooms.has(canonicalRoom) && !socket.rooms.has(rawRoom)) return;
                const userId = socket.user?.id;
                const targetRoom = socket.rooms.has(canonicalRoom) ? canonicalRoom : rawRoom;
                socket.to(targetRoom).emit('user-stop-typing', {
                    userId,
                    encodedUserId: userId ? encodeEntityId('user', userId) : null,
                    consultationId: String(cid || consultationId),
                });
            } catch (error) {
                logger.error('[Chat] Error broadcasting stop-typing event:', error?.message || error);
            }
        });

        // Pharmacist online status
        socket.on('pharmacist-online', async (rawProviderId) => {
            try {
                const extracted = extractRawId(rawProviderId, ['providerId', 'id']);
                const pid = resolveNumericId('provider', extracted);
                if (!pid || !(await canAccessProviderRoom(socket.user, pid))) return;
                socket.providerId = pid;
                socket.join(`provider-${pid}`);
                io.emit('pharmacist-status', {
                    providerId: String(pid),
                    encodedProviderId: encodeEntityId('provider', pid),
                    status: 'online',
                    isOnline: true,
                });
                logger.info(`Pharmacist ${pid} is now online`);
            } catch (error) {
                logger.error('[Chat] Error setting pharmacist online:', error?.message || error);
            }
        });

        socket.on('pharmacist-offline', async (rawProviderId) => {
            try {
                const extracted = extractRawId(rawProviderId, ['providerId', 'id']);
                const pid = resolveNumericId('provider', extracted);
                if (!pid || !(await canAccessProviderRoom(socket.user, pid))) return;
                socket.leave(`provider-${pid}`);
                if (socket.providerId === pid) {
                    socket.providerId = null;
                }
                io.emit('pharmacist-status', {
                    providerId: String(pid),
                    encodedProviderId: encodeEntityId('provider', pid),
                    status: 'offline',
                    isOnline: false,
                });
                logger.info(`Pharmacist ${pid} is now offline`);
            } catch (error) {
                logger.error('[Chat] Error setting pharmacist offline:', error?.message || error);
            }
        });

        // ========== DRIVER LOCATION HANDLERS ==========

        // Driver sends location update
        socket.on('sendLocation', async (data = {}) => {
            const role = String(socket.user?.user_type || '').toLowerCase();
            if (!PARTNER_ROLES.has(role)) return;

            const latitude = data.latitude ?? data.lat;
            const longitude = data.longitude ?? data.lng;
            if (latitude === undefined || latitude === null || longitude === undefined || longitude === null) return;
            const { orderId, orderIds, heading, speed, accuracy } = data;
            const requestedCourierId = resolveNumericId('user', data.courierId || data.driverId);
            const courierId = (MANAGER_ROLES.has(role) && requestedCourierId) ? requestedCourierId : socket.user?.id;

            if (courierId) {
                const sid = String(courierId);
                const encodedDriverId = encodeEntityId('user', courierId);
                socket.driverId = courierId;

                if (!driverSockets.has(sid)) {
                    driverSockets.set(sid, new Set());
                }
                driverSockets.get(sid).add(socket.id);

                const timestamp = new Date().toISOString();
                const existingLoc = driverLocations.get(sid);
                const driverName = data.name || (existingLoc ? existingLoc.name : socket.user?.name || null);

                const locationData = {
                    driverId: courierId,
                    encodedDriverId,
                    latitude,
                    longitude,
                    heading: heading || 0,
                    speed: speed || 0,
                    accuracy: accuracy || 0,
                    timestamp,
                    name: driverName
                };

                driverLocations.set(sid, locationData);
                await setRedisDriverLocation(courierId, locationData);

                if (driverStatuses.get(sid) !== 'online') {
                    driverStatuses.set(sid, 'online');
                    await setRedisDriverStatus(courierId, 'online');
                    io.emit('driver-status-changed', {
                        driverId: courierId,
                        encodedDriverId,
                        status: 'online'
                    });
                }

                const targetOrderRooms = new Set();
                const rawOrderList = [
                    ...(Array.isArray(orderIds) ? orderIds : []),
                    ...(orderId ? [orderId] : []),
                ];
                for (const rawOrd of rawOrderList) {
                    const strOrd = String(rawOrd || '').trim();
                    if (!strOrd) continue;
                    targetOrderRooms.add(`order-${strOrd}`);
                    const numericOrd =
                        resolveNumericId('order', strOrd) ||
                        resolveNumericId('booking', strOrd) ||
                        resolveNumericId('parent_order', strOrd);
                    if (numericOrd) {
                        targetOrderRooms.add(`order-${numericOrd}`);
                        targetOrderRooms.add(`order-${encodeEntityId('order', numericOrd)}`);
                    }
                }

                const broadcastLocation = (nameOverride) => {
                    const locUpdate = {
                        driverId: courierId,
                        encodedDriverId,
                        name: nameOverride || driverName,
                        latitude, longitude, heading: heading || 0, speed: speed || 0,
                        accuracy: accuracy || 0, timestamp
                    };

                    let emitter = io.to('managers').to(`driver-${courierId}`);
                    for (const ordRoom of targetOrderRooms) {
                        emitter = emitter.to(ordRoom);
                    }
                    emitter.emit('updateLocation', locUpdate);
                };

                if (!driverName) {
                    try {
                        const res = await db.query('SELECT name FROM users WHERE id = $1', [courierId]);
                        if (res.rows.length > 0 && res.rows[0].name) {
                            const name = res.rows[0].name;
                            const current = driverLocations.get(sid);
                            if (current) {
                                const updatedLoc = { ...current, name };
                                driverLocations.set(sid, updatedLoc);
                                await setRedisDriverLocation(courierId, updatedLoc);
                                broadcastLocation(name);
                            }
                        }
                    } catch (err) {
                        logger.error('Error fetching name for driver:', err?.message || err);
                    }
                }

                broadcastLocation();

                // Persist to database, but throttled to at most once every 30 seconds to prevent table bloat & write amplification
                const nowMs = Date.now();
                const lastUpdate = lastDbUpdateTimes.get(sid) || 0;
                if (nowMs - lastUpdate > 30000) {
                    lastDbUpdateTimes.set(sid, nowMs);
                    try {
                        await db.query(
                            'UPDATE users SET latitude = $1, longitude = $2, last_location_update = NOW() WHERE id = $3',
                            [latitude, longitude, courierId]
                        );
                    } catch (err) {
                        logger.error('Error persisting location:', err?.message || err);
                    }
                }

                logger.info(`Location from driver: ${courierId} (${driverName || 'NO NAME'}) at (${latitude}, ${longitude})`);
            }
        });

        // Driver becomes online
        socket.on('driver-online', async (rawDriverPayload) => {
            const role = String(socket.user?.user_type || '').toLowerCase();
            if (!PARTNER_ROLES.has(role)) return;

            const extracted = extractRawId(rawDriverPayload, ['driverId', 'courierId', 'id']);
            const requestedId = resolveNumericId('user', extracted);
            const driverId = (MANAGER_ROLES.has(role) && requestedId) ? requestedId : socket.user?.id;
            if (!driverId) return;

            const sid = String(driverId);
            const encodedDriverId = encodeEntityId('user', driverId);
            socket.driverId = driverId;
            driverStatuses.set(sid, 'online');
            await setRedisDriverStatus(driverId, 'online');
            logger.info(`Driver ${driverId} is now online`);
            io.emit('driver-status-changed', { driverId, encodedDriverId, status: 'online' });

            if (driverLocations.has(sid)) {
                io.to(`driver-${driverId}`).emit('updateLocation', {
                    ...driverLocations.get(sid),
                    encodedDriverId,
                });
            } else {
                try {
                    if (redisClient && redisClient.status === 'ready') {
                        const locStr = await redisClient.hget('driver_locations', sid);
                        if (locStr) {
                            const loc = { ...JSON.parse(locStr), encodedDriverId };
                            driverLocations.set(sid, loc);
                            io.to(`driver-${driverId}`).emit('updateLocation', loc);
                        }
                    }
                } catch (_) {}
            }
        });

        // Manager or assigned customer joins to track a driver
        socket.on('join-driver-tracking', async (rawDriverPayload) => {
            const rawDriverId = extractRawId(rawDriverPayload, ['driverId', 'courierId', 'id']);
            const driverId = resolveNumericId('user', rawDriverId) || rawDriverId;
            if (!(await canTrackDriver(socket.user, driverId))) {
                socket.emit('error', { error: 'غير مصرح لك بتتبع هذا المندوب' });
                return;
            }
            socket.join(`driver-${driverId}`);
            logger.info(`Client joined tracking for driver: ${driverId}`);

            const sid = String(driverId);
            const encodedDriverId = /^\d+$/.test(sid) ? encodeEntityId('user', driverId) : sid;
            if (driverStatuses.has(sid)) {
                socket.emit('driver-status-changed', {
                    driverId,
                    encodedDriverId,
                    status: driverStatuses.get(sid),
                });
            } else {
                try {
                    if (redisClient && redisClient.status === 'ready') {
                        const status = await redisClient.hget('driver_statuses', sid);
                        if (status) {
                            socket.emit('driver-status-changed', { driverId, encodedDriverId, status });
                        }
                    }
                } catch (_) {}
            }

            if (driverLocations.has(sid)) {
                socket.emit('updateLocation', {
                    ...driverLocations.get(sid),
                    encodedDriverId,
                });
            } else {
                try {
                    if (redisClient && redisClient.status === 'ready') {
                        const locStr = await redisClient.hget('driver_locations', sid);
                        if (locStr) {
                            socket.emit('updateLocation', {
                                ...JSON.parse(locStr),
                                encodedDriverId,
                            });
                        }
                    }
                } catch (_) {}
            }
        });

        socket.on('leave-driver-tracking', (rawDriverPayload) => {
            const rawDriverId = extractRawId(rawDriverPayload, ['driverId', 'courierId', 'id']);
            if (!rawDriverId) return;
            const driverId = resolveNumericId('user', rawDriverId) || rawDriverId;
            socket.leave(`driver-${driverId}`);
            if (String(driverId) !== String(rawDriverId)) {
                socket.leave(`driver-${rawDriverId}`);
            }
            logger.info(`Client left tracking for driver: ${driverId}`);
        });

        // Manager joins to track ALL drivers (Fleet Map)
        socket.on('join-managers', async () => {
            if (!MANAGER_ROLES.has(String(socket.user?.user_type || '').toLowerCase())) {
                socket.emit('error', { error: 'غير مصرح لك بمتابعة الأسطول' });
                return;
            }
            socket.join('managers');
            logger.info('Manager joined global fleet tracking');

            // Send local in-memory locations first
            driverLocations.forEach((location, driverId) => {
                socket.emit('updateLocation', {
                    ...location,
                    driverId,
                    encodedDriverId: location.encodedDriverId || (/^\d+$/.test(String(driverId)) ? encodeEntityId('user', driverId) : String(driverId)),
                });
            });

            // Fetch other driver locations from Redis (horizontal scale sync)
            try {
                if (redisClient && redisClient.status === 'ready') {
                    const allLocations = await redisClient.hgetall('driver_locations');
                    if (allLocations) {
                        Object.entries(allLocations).forEach(([dId, locStr]) => {
                            if (!driverLocations.has(dId)) {
                                try {
                                    const parsed = JSON.parse(locStr);
                                    socket.emit('updateLocation', {
                                        ...parsed,
                                        encodedDriverId: parsed.encodedDriverId || (/^\d+$/.test(String(dId)) ? encodeEntityId('user', dId) : String(dId)),
                                    });
                                } catch (_) {}
                            }
                        });
                    }
                }
            } catch (err) {
                logger.warn('Failed to sync global locations from Redis on join-managers: ' + err.message);
            }
        });

        // Customer joins order tracking
        socket.on('join-tracking', async (rawOrderPayload) => {
            const orderId = extractRawId(rawOrderPayload, ['orderId', 'id']);
            if (!(await canJoinOrderTracking(socket.user, orderId))) {
                socket.emit('error', { error: 'غير مصرح لك بتتبع هذا الطلب' });
                return;
            }
            const rawStr = String(orderId).trim();
            const joinedRooms = new Set([`order-${rawStr}`]);

            const decodedOrder = decodeEntityId('order', rawStr);
            const decodedParent = decodeEntityId('parent_order', rawStr);
            const decodedBooking = decodeEntityId('booking', rawStr);
            const plainNum = /^\d+$/.test(rawStr) ? Number(rawStr) : null;
            const numericId = decodedOrder || decodedParent || decodedBooking || plainNum;

            if (numericId) {
                joinedRooms.add(`order-${numericId}`);
                try {
                    const linkedRes = await db.query(
                        `SELECT DISTINCT halan_order_id
                         FROM bookings
                         WHERE (id = $1 OR parent_order_id = $1)
                           AND halan_order_id IS NOT NULL
                         LIMIT 5`,
                        [numericId]
                    );
                    for (const row of linkedRes.rows) {
                        if (row.halan_order_id) {
                            joinedRooms.add(`order-${row.halan_order_id}`);
                            joinedRooms.add(`order-${encodeEntityId('order', row.halan_order_id)}`);
                        }
                    }
                } catch (err) {
                    logger.warn('Failed to resolve linked halan_order_id for tracking room:', err?.message || err);
                }
            }

            if (!socket.trackingRoomsMap) {
                socket.trackingRoomsMap = new Map();
            }
            socket.trackingRoomsMap.set(rawStr, joinedRooms);
            for (const r of joinedRooms) {
                socket.join(r);
            }
            logger.info(`Client joined order tracking rooms: ${Array.from(joinedRooms).join(', ')}`);
        });

        socket.on('leave-tracking', (rawOrderPayload) => {
            const orderId = extractRawId(rawOrderPayload, ['orderId', 'id']);
            if (!orderId) return;
            const rawStr = String(orderId).trim();
            const tracked = socket.trackingRoomsMap?.get(rawStr);
            if (tracked) {
                for (const r of tracked) {
                    socket.leave(r);
                }
                socket.trackingRoomsMap.delete(rawStr);
            }
            socket.leave(`order-${rawStr}`);
            logger.info(`Client left order tracking: order-${rawStr}`);
        });

        // ==========================================
        // TARGETED USER ROOMS (To prevent broadcast storms)
        // ==========================================
        socket.on('user-join', ({ userType } = {}) => {
            if (socket.user?.id) {
                socket.join(`user-${socket.user.id}`);
                if (ADMIN_ROLES.has(String(socket.user.user_type || '').toLowerCase())) {
                    socket.join('admin');
                    socket.join('admin_room');
                }
                logger.info(`Client joined user room: user-${socket.user.id} (${userType || socket.user.user_type || 'unknown'})`);
            }
        });

        // Driver explicitly logs out
        socket.on('driver-logout', async (rawDriverPayload) => {
            const role = String(socket.user?.user_type || '').toLowerCase();
            if (!PARTNER_ROLES.has(role)) return;

            const rawDriverId = extractRawId(rawDriverPayload, ['driverId', 'courierId', 'id']);
            const requestedId = resolveNumericId('user', rawDriverId);
            const driverId = (MANAGER_ROLES.has(role) && requestedId) ? requestedId : socket.user?.id;
            if (driverId) {
                const sid = String(driverId);
                const encodedDriverId = encodeEntityId('user', driverId);
                logger.info(`Driver ${driverId} logged out, clearing location`);

                if (driverSockets.has(sid)) {
                    driverSockets.delete(sid);
                }

                driverLocations.delete(sid);
                driverStatuses.set(sid, 'offline');
                lastDbUpdateTimes.delete(sid);
                await deleteRedisDriver(driverId);

                db.query(
                    'UPDATE users SET latitude = NULL, longitude = NULL, last_location_update = NULL WHERE id = $1',
                    [driverId]
                ).catch(err => logger.error('Error clearing location on logout:', err?.message || err));

                io.to('managers').emit('driver-offline', { driverId, encodedDriverId });
                io.emit('driver-status-changed', { driverId, encodedDriverId, status: 'offline' });
            }
        });

        socket.on('disconnect', async () => {
            logger.info('Client disconnected:', socket.id);
            if (socket.providerId) {
                const pid = socket.providerId;
                io.emit('pharmacist-status', {
                    providerId: String(pid),
                    encodedProviderId: encodeEntityId('provider', pid),
                    status: 'offline',
                    isOnline: false,
                });
            }
            if (socket.driverId) {
                const driverId = socket.driverId;
                const sid = String(driverId);
                const encodedDriverId = encodeEntityId('user', driverId);

                if (driverSockets.has(sid)) {
                    const sockets = driverSockets.get(sid);
                    sockets.delete(socket.id);

                    if (sockets.size === 0) {
                        driverSockets.delete(sid);
                        driverStatuses.set(sid, 'offline');
                        lastDbUpdateTimes.delete(sid);
                        await setRedisDriverStatus(driverId, 'offline');
                        io.to('managers').emit('driver-status-changed', { driverId, encodedDriverId, status: 'offline' });
                        io.emit('driver-status-changed', { driverId, encodedDriverId, status: 'offline' });
                        logger.info(`Driver ${driverId} is now offline (no more sockets) - location preserved`);
                    } else {
                        logger.info(`Driver ${driverId} disconnected one socket but remains online (${sockets.size} left)`);
                    }
                }
            }
        });
    });
};
