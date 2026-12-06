const pool = require('../db');

class ChatRepository {
    async getConsultationById(consultationId) {
        const result = await pool.query(
            'SELECT id, customer_id, provider_id, status, order_id, created_at, updated_at FROM consultations WHERE id = $1',
            [consultationId]
        );
        return result.rows[0] || null;
    }

    async getActiveConsultation(customerId, providerId) {
        const result = await pool.query(`
            SELECT id FROM consultations 
            WHERE customer_id = $1 AND provider_id = $2 AND status = 'active'
            ORDER BY created_at DESC LIMIT 1
        `, [customerId, providerId]);
        return result.rows[0] ? result.rows[0].id : null;
    }

    async createConsultation(customerId, providerId) {
        const result = await pool.query(`
            INSERT INTO consultations (customer_id, provider_id, status)
            VALUES ($1, $2, 'active')
            RETURNING id
        `, [customerId, providerId]);
        return result.rows[0].id;
    }

    async updateConsultationTimestamp(consultationId) {
        await pool.query(
            'UPDATE consultations SET updated_at = CURRENT_TIMESTAMP WHERE id = $1',
            [consultationId]
        );
    }

    async updateConsultationStatus(consultationId, status, orderId = null, client = pool) {
        await client.query(
            'UPDATE consultations SET status = $1, order_id = $2, updated_at = CURRENT_TIMESTAMP WHERE id = $3',
            [status, orderId, consultationId]
        );
    }

    async getProviderConsultations(providerId, status, limit, lastId) {
        // Cursor-based pagination: No OFFSET - uses index on updated_at
        const conditions = ['c.provider_id = $1'];
        const params = [providerId];
        let paramIdx = 2;

        if (status) {
            conditions.push(`c.status = $${paramIdx++}`);
            params.push(status);
        }
        if (lastId) {
            conditions.push(`c.updated_at < (SELECT updated_at FROM consultations WHERE id = $${paramIdx++})`);
            params.push(lastId);
        }

        params.push(Math.min(limit, 50));
        const limitParam = `$${paramIdx}`;

        const query = `
            SELECT 
                c.id, c.customer_id, c.provider_id, c.status, c.updated_at,
                u.name as customer_name,
                u.phone as customer_phone,
                COUNT(cm_unread.id) as unread_count,
                cm_last.message as last_message,
                cm_last.created_at as last_message_time
            FROM consultations c
            LEFT JOIN users u ON c.customer_id = u.id
            LEFT JOIN LATERAL (
                SELECT id FROM chat_messages 
                WHERE consultation_id = c.id AND is_read = false AND sender_type = 'customer'
            ) cm_unread ON true
            LEFT JOIN LATERAL (
                SELECT message, created_at FROM chat_messages 
                WHERE consultation_id = c.id 
                ORDER BY created_at DESC LIMIT 1
            ) cm_last ON true
            WHERE ${conditions.join(' AND ')}
            GROUP BY c.id, u.id, cm_last.message, cm_last.created_at
            ORDER BY c.updated_at DESC
            LIMIT ${limitParam}
        `;

        const result = await pool.query(query, params);
        return result.rows;
    }

    async getMessages(consultationId, limit, lastId) {
        // Cursor-based pagination: instead of OFFSET, we use WHERE id < lastId
        // This ensures O(log N) instead of O(N) when there are thousands of messages
        let query;
        let params;

        if (lastId) {
            query = `
                SELECT 
                    cm.id, cm.consultation_id, cm.sender_id, cm.sender_type,
                    cm.message, cm.message_type, cm.image_url, cm.is_read, cm.created_at,
                    COALESCE(u.name, 'User') as sender_name
                FROM chat_messages cm
                LEFT JOIN users u ON cm.sender_id = u.id
                WHERE cm.consultation_id = $1 AND cm.id < $2
                ORDER BY cm.id DESC
                LIMIT $3
            `;
            params = [consultationId, lastId, Math.min(limit, 100)];
        } else {
            query = `
                SELECT 
                    cm.id, cm.consultation_id, cm.sender_id, cm.sender_type,
                    cm.message, cm.message_type, cm.image_url, cm.is_read, cm.created_at,
                    COALESCE(u.name, 'User') as sender_name
                FROM chat_messages cm
                LEFT JOIN users u ON cm.sender_id = u.id
                WHERE cm.consultation_id = $1
                ORDER BY cm.id DESC
                LIMIT $2
            `;
            params = [consultationId, Math.min(limit, 100)];
        }

        const result = await pool.query(query, params);
        // Reverse: return them ascending for the UI (newest last)
        return result.rows.reverse();
    }

    async saveMessage({ consultationId, senderId, senderType, message, messageType = 'text', imageUrl = null }, client = pool) {
        const result = await client.query(`
            INSERT INTO chat_messages (consultation_id, sender_id, sender_type, message, message_type, image_url)
            VALUES ($1, $2, $3, $4, $5, $6)
            RETURNING id, consultation_id, sender_id, sender_type, message, message_type, image_url, is_read, created_at
        `, [consultationId, senderId, senderType, message, messageType, imageUrl]);
        return result.rows[0];
    }

    async updateMessageContent(messageId, newContent, client = pool) {
        await client.query(
            'UPDATE chat_messages SET message = $1 WHERE id = $2',
            [newContent, messageId]
        );
    }

    async getMessageById(messageId, consultationId, messageType) {
        const result = await pool.query(
            'SELECT id, consultation_id, sender_id, sender_type, message, message_type, image_url, is_read, created_at FROM chat_messages WHERE id = $1 AND consultation_id = $2 AND message_type = $3',
            [messageId, consultationId, messageType]
        );
        return result.rows[0] || null;
    }

    async markMessagesAsRead(consultationId, userId) {
        // [FIX] IDs are VARCHAR(100), ensuring types match in the query
        const result = await pool.query(`
            UPDATE chat_messages 
            SET is_read = true 
            WHERE consultation_id = $1 AND sender_id != $2 AND is_read = false
            RETURNING id
        `, [consultationId, userId]);
        return result.rows;
    }

    async getUserInfo(userId) {
        const result = await pool.query('SELECT name, phone, email FROM users WHERE id = $1', [userId]);
        return result.rows[0] || null;
    }

    async getProviderInfo(providerId) {
        const result = await pool.query('SELECT id, name, user_id FROM providers WHERE id = $1', [providerId]);
        return result.rows[0] || null;
    }

    async createBooking(bookingData, client = pool) {
        const { customerId, providerId, customerName, providerName, totalPrice, details, items, appointmentType = null, appointmentDate = null } = bookingData;
        const result = await client.query(`
            INSERT INTO bookings (user_id, provider_id, service_id, user_name, service_name, provider_name, price, status, details, items, appointment_type, appointment_date)
            VALUES ($1, $2, NULL, $3, 'طلب من المحادثة', $4, $5, 'pending', $6, $7, $8, $9)
            RETURNING id, user_id, provider_id, service_id, user_name, service_name, provider_name, price, status, details, items, appointment_type, appointment_date, booking_date, created_at
        `, [customerId, providerId, customerName, providerName, totalPrice, details, items, appointmentType, appointmentDate]);
        return result.rows[0];
    }

    async beginTransaction() {
        const client = await pool.connect();
        await client.query('BEGIN');
        return client;
    }

    async commitTransaction(client) {
        await client.query('COMMIT');
        client.release();
    }

    async rollbackTransaction(client) {
        await client.query('ROLLBACK');
        client.release();
    }
}

module.exports = new ChatRepository();
