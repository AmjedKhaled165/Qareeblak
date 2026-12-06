const adminService = require('../services/admin.service');
const adminRepo = require('../repositories/admin.repository');
const catchAsync = require('../utils/catchAsync');
const AppError = require('../utils/appError');
const logger = require('../utils/logger');
const { encodeEntityId } = require('../utils/obfuscate');
const { parseStrictEntityId, clampPagination } = require('../utils/validation');

exports.getStats = catchAsync(async (req, res) => {
    const stats = await adminRepo.getDashboardStats();
    res.json(stats);
});

exports.getOrders = catchAsync(async (req, res) => {
    const { limit } = clampPagination(req.query, { defaultLimit: 25, maxLimit: 100 });
    const result = await adminService.getOrdersWithPagination({ ...req.query, limit });
    const { obfuscateOrder } = require('../utils/obfuscate');
    res.json({
        orders: result.records.map(obfuscateOrder),
        pagination: {
            nextLastId: result.nextLastId,
            limit,
            hasMore: result.hasMore
        }
    });
});

exports.getOrderDetail = catchAsync(async (req, res) => {
    const { obfuscateOrder } = require('../utils/obfuscate');
    const orderId = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!orderId) throw new AppError('معرّف الطلب غير صالح', 400);
    const order = await adminRepo.getOrderWithDetails(orderId);
    if (!order) throw new AppError('الطلب غير موجود', 404);
    const items = await adminRepo.getBookingItems(orderId);
    res.json(obfuscateOrder({ ...order, items }));
});

exports.forceEditOrder = catchAsync(async (req, res) => {
    const orderId = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!orderId) throw new AppError('معرّف الطلب غير صالح', 400);
    const success = await adminService.forceEditOrder(req.user.id, orderId, req.body, req.ip);
    if (!success) throw new AppError('الطلب غير موجود', 404);
    res.json({ message: 'تم تعديل الطلب بنجاح ✅' });
});

exports.reassignOrder = catchAsync(async (req, res) => {
    const orderId = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!orderId) throw new AppError('معرّف الطلب غير صالح', 400);
    const payload = { ...req.body };

    if (Object.prototype.hasOwnProperty.call(payload, 'courier_id') && payload.courier_id !== null && payload.courier_id !== '') {
        const cid = parseStrictEntityId(payload.courier_id, ['user']);
        if (!cid) throw new AppError('معرّف المندوب غير صالح', 400);
        payload.courier_id = cid;
    }
    if (Object.prototype.hasOwnProperty.call(payload, 'provider_id') && payload.provider_id !== null && payload.provider_id !== '') {
        const pid = parseStrictEntityId(payload.provider_id, ['provider']);
        if (!pid) throw new AppError('معرّف مقدم الخدمة غير صالح', 400);
        payload.provider_id = pid;
    }

    const success = await adminService.reassign(req.user.id, orderId, payload, req.ip);
    if (!success) throw new AppError('الطلب غير موجود', 404);

    const io = req.app.get('io');
    if (io) {
        const numericOrderId = Number(orderId) || orderId;
        const encodedOrderId = encodeEntityId('order', orderId);
        io.emit('order_updated', {
            orderId: req.params.id,
            numericOrderId,
            encodedOrderId,
            type: 'reassign'
        });
        io.emit('order-updated', {
            orderId: numericOrderId,
            encodedOrderId,
            type: 'reassign'
        });
    }

    res.json({ message: 'تم إعادة التعيين بنجاح ✅' });
});

exports.forceStatus = catchAsync(async (req, res) => {
    const orderId = parseStrictEntityId(req.params.id, ['order', 'booking']);
    if (!orderId) throw new AppError('معرّف الطلب غير صالح', 400);
    const success = await adminService.forceStatus(req.user.id, orderId, req.body, req.ip);
    if (!success) throw new AppError('الطلب غير موجود', 404);

    const io = req.app.get('io');
    if (io) {
        const numericOrderId = Number(orderId) || orderId;
        const encodedOrderId = encodeEntityId('order', orderId);
        io.emit('order_updated', {
            orderId: req.params.id,
            numericOrderId,
            encodedOrderId,
            type: 'status_change',
            newStatus: req.body.status,
            status: req.body.status
        });
        io.emit('order-updated', {
            orderId: numericOrderId,
            encodedOrderId,
            type: 'status_change',
            status: req.body.status,
            newStatus: req.body.status
        });
    }

    res.json({ message: 'تم تغيير الحالة بنجاح ✅' });
});

exports.getUsers = catchAsync(async (req, res) => {
    const { type, search, banned, lastId } = req.query;
    const { page: safePage, limit: safeLimit, offset } = clampPagination(req.query, { defaultLimit: 25, maxLimit: 100 });
    const { obfuscateUser } = require('../utils/obfuscate');
    const decodedLastId = lastId ? parseStrictEntityId(lastId, ['user']) : null;

    const result = await adminRepo.getUsers({ type, search, banned, limit: safeLimit, offset, lastId: decodedLastId });
    const total = Number(result.total ?? result.records.length);
    res.json({
        users: result.records.map(obfuscateUser),
        pagination: {
            page: safePage,
            limit: safeLimit,
            total,
            totalPages: Math.max(Math.ceil(total / safeLimit), 1),
            nextLastId: result.nextLastId,
            hasMore: result.hasMore
        }
    });
});

exports.getUserProfile = catchAsync(async (req, res) => {
    const { obfuscateUser } = require('../utils/obfuscate');
    const userId = parseStrictEntityId(req.params.id, ['user']);
    if (!userId) throw new AppError('معرّف المستخدم غير صالح', 400);
    const user = await adminRepo.getUserDetailed(userId);
    if (!user) throw new AppError('المستخدم غير موجود', 404);
    delete user.password;
    res.json(obfuscateUser(user));
});

exports.banUser = catchAsync(async (req, res) => {
    const { invalidateUserCache } = require('../middleware/auth');
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    const { isBanned, reason } = req.body;
    if (String(id) === String(req.user.id)) {
        throw new AppError('لا يمكنك حظر حسابك الخاص', 400);
    }
    const target = await adminRepo.getUserDetailed(id);
    if (!target) throw new AppError('المستخدم غير موجود', 404);
    if (target.user_type === 'owner' && req.user.user_type !== 'owner') {
        throw new AppError('لا يمكن تعديل حالة حساب المالك الأعلى', 403);
    }
    await adminRepo.banUser(id, isBanned);
    if (isBanned) {
        const db = require('../db');
        await db.query('UPDATE users SET token_version = COALESCE(token_version, 1) + 1 WHERE id = $1', [id]);
    }
    await invalidateUserCache(id);
    await adminService.audit(req.user.id, isBanned ? 'ban' : 'unban', 'user', id, `${isBanned ? 'Banned' : 'Unbanned'} user #${id}. Reason: ${reason || 'N/A'}`, null, { isBanned, reason }, req.ip);
    res.json({ message: `User ${isBanned ? 'banned' : 'unbanned'} successfully` });
});

exports.editUser = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    const old = await adminRepo.getUserDetailed(id);
    if (!old) throw new AppError('المستخدم غير موجود', 404);
    const { password: _oldPassword, ...safeOld } = old;

    await adminRepo.updateUser(id, req.body);
    await adminService.audit(req.user.id, 'edit_profile', 'user', id, `Edited user #${id} profile`, safeOld, req.body, req.ip);
    res.json({ message: 'تم تحديث بيانات المستخدم ✅' });
});

exports.resetPassword = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    await adminService.resetPassword(req.user.id, id, req.body.newPassword, req.ip);
    res.json({ message: 'تم إعادة تعيين كلمة المرور ✅' });
});

exports.getAvailableCouriers = catchAsync(async (req, res) => {
    const { obfuscateUser } = require('../utils/obfuscate');
    const data = await adminRepo.getAvailableCouriers();
    const couriers = Array.isArray(data) ? data : (data?.couriers || []);
    res.json(couriers.map(obfuscateUser));
});

exports.getAuditLogs = catchAsync(async (req, res) => {
    const { page = 1, limit = 30, action, userId, dateFrom, lastId } = req.query;
    const safePage = Math.max(parseInt(page, 10) || 1, 1);
    const safeLimit = Math.min(Math.max(parseInt(limit, 10) || 30, 1), 100);
    const offset = (safePage - 1) * safeLimit;

    try {
        const result = await adminRepo.getAuditLogs({
            action,
            userId,
            dateFrom,
            limit: safeLimit,
            offset,
            lastId: lastId ? parseInt(String(lastId), 10) || null : null
        });
        const total = Number(result.total ?? result.records.length);
        res.json({
            logs: result.records,
            pagination: {
                page: safePage,
                limit: safeLimit,
                total,
                totalPages: Math.max(Math.ceil(total / safeLimit), 1),
                nextLastId: result.nextLastId,
                hasMore: result.hasMore
            }
        });
    } catch (error) {
        // HIGH-01: Do NOT read raw log files through the API — path traversal risk + JSON parse crash
        // Return empty result gracefully; ops team should fix the DB audit table separately
        logger.error(`[Admin] Audit log DB query failed: ${error.message}`);
        res.json({ logs: [], pagination: { page: 1, limit: safeLimit, total: 0, totalPages: 0 } });
    }
});

exports.getProvidersPerformance = catchAsync(async (req, res) => {
    const { limit = '50', lastId } = req.query;
    const { obfuscateUser } = require('../utils/obfuscate');
    const safeLimit = Math.min(Math.max(parseInt(limit, 10) || 50, 1), 100);
    const result = await adminRepo.getProvidersPerformance({
        limit: safeLimit,
        lastId: lastId ? (parseInt(lastId, 10) || null) : null
    });

    res.json({
        success: true,
        data: result.records.map(r => ({
            ...r,
            provider_id: require('../utils/obfuscate').encodeEntityId('provider', r.provider_id ?? r.id)
        })),
        pagination: {
            nextLastId: result.pagination?.nextLastId ?? result.nextLastId ?? null,
            hasMore: result.pagination?.hasMore ?? result.hasMore ?? false
        }
    });
});

exports.getProviderDetailedReport = catchAsync(async (req, res) => {
    const { obfuscateOrder } = require('../utils/obfuscate');
    const id = parseStrictEntityId(req.params.id, ['provider']);
    if (!id) throw new AppError('معرّف مقدم الخدمة غير صالح', 400);
    const { lastId } = req.query;
    const { limit: safeLimit } = clampPagination(req.query, { defaultLimit: 50, maxLimit: 100 });
    const parsedLastId = lastId ? parseStrictEntityId(lastId) : null;

    const result = await adminRepo.getProviderDetailedOrders(id, {
        limit: safeLimit,
        lastId: parsedLastId
    });

    res.json({
        success: true,
        providerId: req.params.id,
        orders: result.records.map(obfuscateOrder),
        pagination: {
            nextLastId: result.pagination?.nextLastId ?? result.nextLastId ?? null,
            hasMore: result.pagination?.hasMore ?? result.hasMore ?? false
        }
    });
});

// 💸 FINANCIAL CONTROLLERS (NO MERCY)
exports.getFinanceSummary = catchAsync(async (req, res) => {
    const summary = await adminRepo.getFinanceSummary();
    res.json({ success: true, data: summary });
});

exports.getProviderFinanceReport = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['provider']);
    if (!id) throw new AppError('معرّف مقدم الخدمة غير صالح', 400);
    const report = await adminRepo.getProviderFinanceReport(id);
    if (!report) throw new AppError('مقدم الخدمة غير موجود', 404);
    res.json({ success: true, data: report });
});

exports.createPayout = catchAsync(async (req, res) => {
    const { providerId: rawProviderId, amount, method, reference } = req.body;
    const numAmount = Number(amount);
    if (!rawProviderId || !Number.isFinite(numAmount) || numAmount <= 0) {
        throw new AppError('يرجى تحديد مقدم الخدمة ومبلغ صرف موجب صحيح', 400);
    }

    const providerId = parseStrictEntityId(rawProviderId, ['provider']);
    if (!providerId) throw new AppError('معرّف مقدم الخدمة غير صالح', 400);
    const payoutId = await adminRepo.createPayout(providerId, numAmount, method, reference);
    
    // Audit log for the payout
    await adminService.audit(req.user.id, 'create_payout', 'provider', providerId, 
        `Processed payout of ${amount} to provider #${providerId}. Ref: ${reference}`, 
        null, { amount, method, reference, payoutId }, req.ip);

    res.json({ success: true, message: 'تم تسجيل عملية الصرف بنجاح ✅', payoutId });
});

exports.getPayouts = catchAsync(async (req, res) => {
    const safeLimit = Math.min(Math.max(parseInt(req.query.limit, 10) || 50, 1), 100);
    const payouts = await adminRepo.getPayouts(safeLimit);
    res.json({ success: true, data: payouts });
});
