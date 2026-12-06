const pool = require('../db');
const vault = require('../utils/vault');

class AdminRepository {
    async getDashboardStats() {
        const stats = await pool.query(`
            SELECT 
                (SELECT COUNT(*) FROM users) as total_users,
                (SELECT COUNT(*) FROM providers) as total_providers,
                (SELECT COUNT(*) FROM bookings) as total_bookings,
                (SELECT SUM(price) FROM bookings WHERE status = 'completed') as total_revenue,
                (SELECT COUNT(*) FROM complaints WHERE status = 'pending') as pending_complaints
        `);

        // [BI] Orders Per Hour (Last 24h)
        const hourlyOrders = await pool.query(`
            SELECT 
                TO_CHAR(created_at, 'YYYY-MM-DD HH24:00') as hour,
                COUNT(*) as count
            FROM bookings
            WHERE created_at > NOW() - INTERVAL '24 hours'
            GROUP BY hour
            ORDER BY hour ASC
        `);

        // [BI] Top 5 Providers by Revenue (Last 30 Days)
        const topProviders = await pool.query(`
            SELECT 
                p.id, p.name,
                COUNT(b.id) as total_orders,
                SUM(b.price) as total_revenue
            FROM providers p
            JOIN bookings b ON p.id = b.provider_id
            WHERE b.status = 'completed' AND b.created_at > NOW() - INTERVAL '30 days'
            GROUP BY p.id, p.name
            ORDER BY total_revenue DESC
            LIMIT 5
        `);

        // [BI] User Retention (Quick Cohort: Did users return?)
        const retention = await pool.query(`
            WITH first_orders AS (
                SELECT user_id, MIN(created_at) as first_order_date
                FROM bookings
                GROUP BY user_id
            ),
            returning_users AS (
                SELECT DISTINCT b.user_id
                FROM bookings b
                JOIN first_orders fo ON b.user_id = fo.user_id
                WHERE b.created_at > fo.first_order_date
            )
            SELECT 
                (SELECT COUNT(*) FROM first_orders) as total_customers,
                (SELECT COUNT(*) FROM returning_users) as total_returning
        `);

        // [BI] Heatmap Data (Orders per Area)
        const heatmap = await pool.query(`
            SELECT 
                SUBSTRING(details FROM 'Area: (.*)') as area,
                COUNT(*) as weight
            FROM bookings
            WHERE details LIKE '%Area:%'
            GROUP BY area
            HAVING SUBSTRING(details FROM 'Area: (.*)') IS NOT NULL
            ORDER BY weight DESC
            LIMIT 10
        `);

        const statusResult = await pool.query(`SELECT status, COUNT(*) as count FROM bookings GROUP BY status`);

        return {
            summary: stats.rows[0],
            bookingStats: statusResult.rows,
            hourlyOrders: hourlyOrders.rows,
            topProviders: topProviders.rows,
            retention: retention.rows[0],
            heatmap: heatmap.rows
        };
    }

    async getOrders({ status, type, search, limit, lastId, page = 1, dateFrom, dateTo }) {
        const params = [];
        const conditions = [];

        // Keyset Pagination: O(log N)
        if (lastId) {
            params.push(lastId);
            conditions.push(`b.id < $${params.length}`);
        }
        if (status) {
            params.push(status);
            conditions.push(`b.status = $${params.length}`);
        }
        if (type) {
            params.push(type);
            conditions.push(`b.order_type = $${params.length}`);
        }
        if (dateFrom) {
            params.push(dateFrom);
            conditions.push(`b.created_at >= $${params.length}`);
        }
        if (dateTo) {
            params.push(dateTo);
            conditions.push(`b.created_at <= $${params.length}`);
        }
        if (search) {
            params.push(`%${search}%`);
            const idx = params.length;
            conditions.push(`(cu.name ILIKE $${idx} OR cu.phone ILIKE $${idx} OR CAST(b.id AS TEXT) ILIKE $${idx})`);
        }

        const whereClause = conditions.length > 0 ? 'WHERE ' + conditions.join(' AND ') : '';

        const safeLimit = Math.min(Math.max(Number(limit) || 25, 1), 100);
        params.push(safeLimit);
        const limitIdx = params.length;

        let offsetClause = '';
        if (!lastId && Number(page) > 1) {
            params.push((Number(page) - 1) * safeLimit);
            offsetClause = `OFFSET $${params.length}`;
        }

        const result = await pool.query(`
            SELECT b.id, b.status, b.price, b.created_at, b.order_type,
                cu.name as customer_name, cu.phone as customer_phone,
                pu.name as provider_name
            FROM bookings b
            LEFT JOIN users cu ON b.user_id = cu.id
            LEFT JOIN providers pu ON b.provider_id = pu.id
            ${whereClause}
            ORDER BY b.id DESC
            LIMIT $${limitIdx}
            ${offsetClause}
        `, params);

        const rows = result.rows;
        return {
            records: rows,
            nextLastId: rows.length > 0 ? rows[rows.length - 1].id : null,
            hasMore: rows.length === safeLimit
        };
    }

    async getUsers({ type, search, banned, limit, lastId, offset = 0 }) {
        const filterParams = [];
        const filterConditions = [];

        if (type) {
            filterParams.push(type);
            filterConditions.push(`u.user_type = $${filterParams.length}`);
        }
        if (banned === 'true') {
            filterConditions.push('u.is_banned = true');
        }
        if (search) {
            filterParams.push(`%${search}%`);
            const idx = filterParams.length;
            filterConditions.push(`(u.name ILIKE $${idx} OR u.email ILIKE $${idx} OR u.phone ILIKE $${idx})`);
        }

        const filterWhere = filterConditions.length > 0 ? 'WHERE ' + filterConditions.join(' AND ') : '';
        const countRes = await pool.query(`SELECT COUNT(*)::int AS total FROM users u ${filterWhere}`, filterParams);
        const total = countRes.rows[0]?.total ?? 0;

        const params = [...filterParams];
        const conditions = [...filterConditions];

        if (lastId) {
            params.push(lastId);
            conditions.push(`u.id < $${params.length}`);
        }

        const whereClause = conditions.length > 0 ? 'WHERE ' + conditions.join(' AND ') : '';
        const safeLimit = Math.min(Math.max(Number(limit) || 25, 1), 100);
        params.push(safeLimit);
        const limitIdx = params.length;

        let offsetClause = '';
        if (!lastId && Number(offset) > 0) {
            params.push(Number(offset));
            offsetClause = `OFFSET $${params.length}`;
        }

        const result = await pool.query(`
            SELECT u.id, u.name, u.email, u.phone, u.user_type, u.is_banned, u.created_at,
                   (SELECT COUNT(*) FROM bookings WHERE user_id = u.id) as total_bookings
            FROM users u
            ${whereClause}
            ORDER BY u.id DESC
            LIMIT $${limitIdx}
            ${offsetClause}
        `, params);

        return {
            records: result.rows,
            total,
            nextLastId: result.rows.length > 0 ? result.rows[result.rows.length - 1].id : null,
            hasMore: result.rows.length === safeLimit
        };
    }

    async banUser(id, isBanned) {
        // [AUDIT] Bump token_version to revoke active JWTs immediately upon ban status change
        await pool.query(
            'UPDATE users SET is_banned = $1, token_version = COALESCE(token_version, 1) + 1 WHERE id = $2',
            [isBanned, id]
        );
    }

    async logAction(data) {
        await pool.query(
            `INSERT INTO audit_actions (admin_id, action, entity_type, entity_id, details, old_value, new_value, ip_address, created_at)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW())`,
            [data.adminId, data.action, data.entityType, data.entityId, data.details,
            data.oldValue ? JSON.stringify(data.oldValue) : null,
            data.newValue ? JSON.stringify(data.newValue) : null, data.ip]
        );
    }

    async getAuditLogs({ action, userId, dateFrom, limit, lastId, offset = 0 }) {
        const filterParams = [];
        const filterConditions = [];

        if (action) {
            filterParams.push(action);
            filterConditions.push(`a.action = $${filterParams.length}`);
        }
        if (userId) {
            filterParams.push(userId);
            filterConditions.push(`a.admin_id = $${filterParams.length}`);
        }
        if (dateFrom) {
            filterParams.push(dateFrom);
            filterConditions.push(`a.created_at >= $${filterParams.length}`);
        }

        const filterWhere = filterConditions.length > 0 ? 'WHERE ' + filterConditions.join(' AND ') : '';
        const countRes = await pool.query(`SELECT COUNT(*)::int AS total FROM audit_actions a ${filterWhere}`, filterParams);
        const total = countRes.rows[0]?.total ?? 0;

        const params = [...filterParams];
        const conditions = [...filterConditions];

        if (lastId) {
            params.push(lastId);
            conditions.push(`a.id < $${params.length}`);
        }

        const whereClause = conditions.length > 0 ? 'WHERE ' + conditions.join(' AND ') : '';
        const safeLimit = Math.min(Math.max(Number(limit) || 30, 1), 100);
        params.push(safeLimit);
        const limitIdx = params.length;

        let offsetClause = '';
        if (!lastId && Number(offset) > 0) {
            params.push(Number(offset));
            offsetClause = `OFFSET $${params.length}`;
        }

        const result = await pool.query(`
            SELECT a.id, a.admin_id, a.action, a.entity_type, a.entity_id,
                   a.details, a.old_value, a.new_value, a.ip_address, a.created_at,
                   u.name as admin_name
            FROM audit_actions a
            LEFT JOIN users u ON a.admin_id = u.id
            ${whereClause}
            ORDER BY a.id DESC
            LIMIT $${limitIdx}
            ${offsetClause}
        `, params);

        return {
            records: result.rows,
            total,
            nextLastId: result.rows.length > 0 ? result.rows[result.rows.length - 1].id : null,
            hasMore: result.rows.length === safeLimit
        };
    }

    async getProvidersPerformance({ limit = 50, lastId }) {
        const params = [limit];
        let where = '';
        if (lastId) {
            params.push(lastId);
            where = 'WHERE p.id < $2';
        }

        const result = await pool.query(`
            SELECT 
                p.id, p.id AS provider_id, p.name, p.category, p.phone,
                COUNT(b.id) as order_count,
                COALESCE(SUM(b.price), 0) as total_revenue,
                MAX(b.created_at) as last_order_at
            FROM providers p
            LEFT JOIN bookings b ON p.id = b.provider_id
            ${where}
            GROUP BY p.id, p.name, p.category, p.phone
            ORDER BY p.id DESC
            LIMIT $1
        `, params);

        return {
            records: result.rows,
            nextLastId: result.rows.length > 0 ? result.rows[result.rows.length - 1].id : null,
            hasMore: result.rows.length === limit
        };
    }

    async getProviderDetailedOrders(providerId, { limit = 50, lastId }) {
        const params = [providerId, limit];
        let where = 'WHERE b.provider_id = $1';

        if (lastId) {
            params.push(lastId);
            where += ' AND b.id < $3';
        }

        const result = await pool.query(`
            SELECT 
                b.id, 
                b.user_name as "customerName", 
                u.phone as "customerPhone",
                b.service_name as "orderTitle",
                b.items, 
                b.price, 
                b.discount_amount,
                b.status, 
                b.booking_date as "date",
                b.parent_order_id as "parentOrderId"
            FROM bookings b
            LEFT JOIN users u ON b.user_id = u.id
            ${where}
            ORDER BY b.id DESC
            LIMIT $2
        `, params);

        return {
            records: result.rows,
            pagination: {
                nextLastId: result.rows.length > 0 ? result.rows[result.rows.length - 1].id : null,
                hasMore: result.rows.length === limit
            }
        };
    }

    // 💸 NO MERCY FINANCE
    async getFinanceSummary() {
        const result = await pool.query(`
            SELECT 
                COALESCE(SUM(price), 0) as total_gross_value,
                COALESCE(SUM(commission_amount), 0) as total_platform_commission,
                COALESCE(SUM(net_provider_amount), 0) as total_provider_earnings,
                COALESCE((SELECT SUM(amount) FROM payouts WHERE status = 'completed'), 0) as total_payouts_made,
                COALESCE((SELECT COUNT(*) FROM bookings WHERE status = 'completed' AND is_paid_to_provider = false), 0) as unpaid_bookings_count
            FROM bookings 
            WHERE status = 'completed'
        `);
        return result.rows[0];
    }

    async getProviderFinanceReport(providerId) {
        const result = await pool.query(`
            SELECT 
                p.id, p.name, p.commission_rate,
                COALESCE(SUM(b.price), 0) as lifetime_revenue,
                COALESCE(SUM(b.commission_amount), 0) as lifetime_commission,
                COALESCE(SUM(b.net_provider_amount), 0) as lifetime_earnings,
                COALESCE((SELECT SUM(net_provider_amount) FROM bookings WHERE provider_id = $1 AND status = 'completed' AND is_paid_to_provider = false), 0) as current_unpaid_balance
            FROM providers p
            LEFT JOIN bookings b ON p.id = b.provider_id AND b.status = 'completed'
            WHERE p.id = $1
            GROUP BY p.id, p.name, p.commission_rate
        `, [providerId]);
        return result.rows[0];
    }

    async createPayout(providerId, amount, method, reference) {
        const client = await pool.connect();
        try {
            await client.query('BEGIN');

            // [FINANCIAL INTEGRITY] Lock eligible unpaid booking rows (Postgres forbids FOR UPDATE with aggregate SUM)
            const lockedRowsRes = await client.query(`
                SELECT id, net_provider_amount
                FROM bookings
                WHERE provider_id = $1 AND status = 'completed' AND is_paid_to_provider = false
                FOR UPDATE
            `, [providerId]);

            const unpaidBalance = lockedRowsRes.rows.reduce(
                (sum, row) => sum + Number(row.net_provider_amount || 0),
                0
            );
            const lockedBookingIds = lockedRowsRes.rows.map((row) => row.id);

            if (amount > unpaidBalance) {
                throw new Error(`مبلغ الصرف (${amount}) يتجاوز الرصيد المتاح (${unpaidBalance}) للمقدم #${providerId}`);
            }

            const payoutResult = await client.query(`
                INSERT INTO payouts (provider_id, amount, payout_method, reference_number, status, processed_at)
                VALUES ($1, $2, $3, $4, 'completed', NOW())
                RETURNING id
            `, [providerId, amount, method, reference]);

            const payoutId = payoutResult.rows[0].id;

            if (lockedBookingIds.length > 0) {
                await client.query(`
                    UPDATE bookings 
                    SET is_paid_to_provider = true, payout_id = $1
                    WHERE id = ANY($2)
                `, [payoutId, lockedBookingIds]);
            }

            await client.query('COMMIT');
            return payoutId;
        } catch (error) {
            await client.query('ROLLBACK');
            throw error;
        } finally {
            client.release();
        }
    }

    async getPayouts(limit = 50) {
        const result = await pool.query(`
            SELECT pay.id, pay.provider_id, pay.amount, pay.status, pay.payout_method,
                   pay.reference_number, pay.processed_at, pay.created_at,
                   p.name as provider_name 
            FROM payouts pay
            JOIN providers p ON pay.provider_id = p.id
            ORDER BY pay.created_at DESC
            LIMIT $1
        `, [limit]);
        return result.rows;
    }

    /**
     * Get a single booking (order) with full join data for admin detail view.
     * Joins delivery_orders to resolve delivery_address and delivery_fee when available.
     */
    async getOrderWithDetails(id) {
        const result = await pool.query(`
            SELECT 
                b.id,
                b.status,
                b.price,
                b.delivery_fee,
                b.notes,
                b.items,
                b.details,
                b.order_type,
                b.created_at,
                b.updated_at,
                b.halan_order_id,
                cu.name  AS customer_name,
                cu.phone AS customer_phone,
                pu.name  AS provider_name,
                pu.phone AS provider_phone,
                dord.delivery_address,
                dord.pickup_address,
                dord.courier_id,
                uc.name  AS courier_name,
                uc.phone AS courier_phone,
                COALESCE(dord.delivery_fee, b.delivery_fee, 0) AS delivery_fee,
                po.address_info AS parent_address_info
            FROM bookings b
            LEFT JOIN users  cu ON b.user_id    = cu.id
            LEFT JOIN providers pu ON b.provider_id = pu.id
            LEFT JOIN delivery_orders dord ON CAST(dord.id AS TEXT) = CAST(b.halan_order_id AS TEXT)
            LEFT JOIN users  uc ON dord.courier_id = uc.id
            LEFT JOIN parent_orders po ON b.parent_order_id = po.id
            WHERE b.id = $1
            LIMIT 1
        `, [id]);

        if (!result.rows[0]) return null;

        const row = result.rows[0];

        // Parse items if stored as JSON string
        if (row.items && typeof row.items === 'string') {
            try { row.items = JSON.parse(row.items); } catch { row.items = []; }
        }
        if (!Array.isArray(row.items)) row.items = [];

        // Resolve delivery_address fallback: try parsing from 'details' text field
        if (!row.delivery_address && row.details) {
            const match = String(row.details).match(/العنوان[:\s]+([^\n|]+)/);
            if (match) row.delivery_address = match[1].trim();
        }
        // Handle placeholder address values like 'n/a', 'N/A', 'no address', 'بدون عنوان'
        const PLACEHOLDER_ADDRESSES = new Set(['n/a', 'na', 'no address', 'بدون عنوان']);
        if (row.delivery_address && PLACEHOLDER_ADDRESSES.has(String(row.delivery_address).trim().toLowerCase())) {
            row.delivery_address = '';
            if (row.details) {
                const match = String(row.details).match(/العنوان[:\s]+([^\n|]+)/);
                if (match) row.delivery_address = match[1].trim();
            }
        }

        // Final fallback: try parent_order address_info
        if (!row.delivery_address && row.parent_address_info) {
            try {
                const raw = row.parent_address_info;
                const parsed = typeof raw === 'string'
                    ? (raw.trim().startsWith('{') ? JSON.parse(raw) : JSON.parse(vault.decrypt(raw) || 'null'))
                    : raw;
                if (parsed) {
                    row.delivery_address = parsed.address || parsed.area || parsed.street || parsed.details || parsed.fullAddress || '';
                }
            } catch {}
        }

        return row;
    }

    /**
     * Get items array for a booking (separate from the main row for the details endpoint).
     * Items are stored as JSONB in bookings.items column.
     */
    async getBookingItems(id) {
        const result = await pool.query(
            `SELECT items FROM bookings WHERE id = $1 LIMIT 1`,
            [id]
        );
        if (!result.rows[0]) return [];
        const raw = result.rows[0].items;
        if (!raw) return [];
        if (Array.isArray(raw)) return raw;
        try { return JSON.parse(raw); } catch { return []; }
    }

    /**
     * Generic update for bookings table. Only updates provided keys (whitelist enforced).
     */
    async updateBooking(id, updates) {
        const ALLOWED = new Set(['status', 'price', 'delivery_fee', 'notes', 'items', 'courier_id', 'provider_id']);
        const fields = Object.keys(updates).filter(k => ALLOWED.has(k));
        if (fields.length === 0) return;

        const setClauses = fields.map((f, i) => `${f} = $${i + 2}`).join(', ');
        const values = fields.map(f => {
            const v = updates[f];
            // Serialize arrays/objects to JSON for JSONB columns
            return (f === 'items' && typeof v !== 'string') ? JSON.stringify(v) : v;
        });

        await pool.query(
            `UPDATE bookings SET ${setClauses}, updated_at = NOW() WHERE id = $1`,
            [id, ...values]
        );
    }

    /**
     * Replace the full items array on a booking atomically.
     */
    async replaceBookingItems(id, items) {
        await pool.query(
            `UPDATE bookings SET items = $1::jsonb, updated_at = NOW() WHERE id = $2`,
            [JSON.stringify(items), id]
        );
    }

    /**
     * Update user profile fields.
     */
    async updateUser(id, updates) {
        const ALLOWED = new Set(['name', 'phone', 'email', 'user_type', 'password']);
        const fields = Object.keys(updates).filter(k => ALLOWED.has(k));
        if (fields.length === 0) return;

        const setClauses = fields.map((f, i) => `${f} = $${i + 2}`).join(', ');
        const values = fields.map(f => updates[f]);

        await pool.query(
            `UPDATE users SET ${setClauses} WHERE id = $1`,
            [id, ...values]
        );
    }

    /**
     * Get a single user's full profile (with booking stats).
     */
    async getUserDetailed(id) {
        const result = await pool.query(`
            SELECT 
                u.*,
                (SELECT COUNT(*) FROM bookings WHERE user_id = u.id) as total_bookings,
                (SELECT COUNT(*) FROM bookings WHERE user_id = u.id AND status = 'completed') as completed_bookings
            FROM users u
            WHERE u.id = $1
            LIMIT 1
        `, [id]);
        return result.rows[0] || null;
    }

    /**
     * Get couriers available for assignment (used in the reassign dropdown).
     */
    async getAvailableCouriers() {
        const result = await pool.query(`
            SELECT 
                u.id, u.name, u.phone,
                COALESCE(u.name, u.email) AS name_ar,
                TRUE as is_available,
                (SELECT COUNT(*) FROM delivery_orders dord 
                 WHERE dord.courier_id = u.id AND dord.status NOT IN ('delivered', 'cancelled')
                ) as active_orders
            FROM users u
            WHERE u.user_type IN ('partner_courier', 'courier')
              AND COALESCE(u.is_banned, false) = false
            ORDER BY u.name ASC
        `);
        return { couriers: result.rows };
    }
}

module.exports = new AdminRepository();

