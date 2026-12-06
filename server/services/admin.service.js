const adminRepo = require('../repositories/admin.repository');
const { invalidateUserCache } = require('../middleware/auth');
const logger = require('../utils/logger');
const { hashPassword } = require('../utils/password');

class AdminService {
    async audit(adminId, action, entityType, entityId, details, oldValue, newValue, ip) {
        try {
            await adminRepo.logAction({ adminId, action, entityType, entityId, details, oldValue, newValue, ip });
        } catch (err) {
            logger.error({ err }, '[Audit] Failed to log action');
        }
    }

    async getOrdersWithPagination(query) {
        const { lastId, page, dateFrom, dateTo, limit = 25, status, type, search, sort = 'created_at', order = 'DESC' } = query;
        const safeLimit = Math.min(Math.max(parseInt(limit, 10) || 25, 1), 100);
        const safePage = page ? Math.max(parseInt(page, 10) || 1, 1) : 1;

        const allowedSorts = ['created_at', 'price', 'id', 'status'];
        const sortCol = allowedSorts.includes(sort) ? `b.${sort}` : 'b.created_at';
        const sortOrder = order === 'ASC' ? 'ASC' : 'DESC';

        const { decodeEntityId } = require('../utils/obfuscate');
        const decodedLastId = lastId
            ? (decodeEntityId('order', String(lastId)) || parseInt(String(lastId), 10) || null)
            : null;

        return await adminRepo.getOrders({
            status, type, search, sortCol, sortOrder,
            dateFrom, dateTo,
            limit: safeLimit,
            page: safePage,
            lastId: decodedLastId
        });
    }

    async forceEditOrder(adminId, id, body, ip) {
        const old = await adminRepo.getOrderWithDetails(id);
        if (!old) return null;

        const { price, delivery_fee, notes, items } = body;
        const updates = {};
        if (price !== undefined) updates.price = price;
        if (delivery_fee !== undefined) updates.delivery_fee = delivery_fee;
        if (notes !== undefined) updates.notes = notes;

        if (Object.keys(updates).length > 0) {
            await adminRepo.updateBooking(id, updates);
        }

        if (items && Array.isArray(items)) {
            await adminRepo.replaceBookingItems(id, items);
        }

        await this.audit(adminId, 'force_edit', 'order', id, `Force edited order #${id}`, old, body, ip);
        return true;
    }

    async reassign(adminId, id, body, ip) {
        const old = await adminRepo.getOrderWithDetails(id);
        if (!old) return null;

        await adminRepo.updateBooking(id, body);
        await this.audit(adminId, 'reassign', 'order', id, `Reassigned order #${id}`, old, body, ip);
        return true;
    }

    async forceStatus(adminId, id, body, ip) {
        const { status, reason } = body;
        const old = await adminRepo.getOrderWithDetails(id);
        if (!old) return null;

        await adminRepo.updateBooking(id, { status });
        await this.audit(adminId, 'force_status', 'order', id, `Force status: ${old.status} → ${status}. Reason: ${reason || 'N/A'}`, old, body, ip);
        return true;
    }

    async resetPassword(adminId, targetUserId, newPassword, ip) {
        const hashed = await hashPassword(newPassword);
        const db = require('../db');
        await db.query(
            'UPDATE users SET password = $1, token_version = COALESCE(token_version, 1) + 1 WHERE id = $2',
            [hashed, targetUserId]
        );
        await invalidateUserCache(targetUserId);
        await this.audit(adminId, 'reset_password', 'user', targetUserId, `Reset password and revoked sessions for user #${targetUserId}`, null, null, ip);
    }
}

module.exports = new AdminService();
