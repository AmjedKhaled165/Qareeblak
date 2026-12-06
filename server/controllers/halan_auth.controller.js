const pool = require('../db');
const jwt = require('jsonwebtoken');
const catchAsync = require('../utils/catchAsync');
const AppError = require('../utils/appError');
const logger = require('../utils/logger');
const { encodeEntityId } = require('../utils/obfuscate');
const { hashPassword, verifyPassword, needsRehash } = require('../utils/password');
const adminService = require('../services/admin.service');

const JWT_SECRET = process.env.JWT_ACCESS_SECRET || process.env.JWT_SECRET;

if (!JWT_SECRET && process.env.NODE_ENV === 'production') {
    throw new Error('JWT_ACCESS_SECRET or JWT_SECRET is required but not set in environment!');
}

async function findHalanUserByIdentifier(identifier) {
    const normalized = identifier.trim();

    try {
        // Preferred path when username column exists.
        return await pool.query(
            `SELECT id, name, username, email, phone, avatar, cash_number, instapay_account,
                    user_type, password, is_banned, is_available, courier_status, token_version
             FROM users
             WHERE (
                LOWER(username) = LOWER($1)
                OR LOWER(email) = LOWER($1)
                OR phone = $1
                OR regexp_replace(COALESCE(phone, ''), '\\D', '', 'g') = regexp_replace($1, '\\D', '', 'g')
             )
             AND LOWER(COALESCE(user_type, '')) IN ('partner_owner', 'partner_supervisor', 'partner_courier', 'owner', 'supervisor', 'courier')`,
            [normalized]
        );
    } catch (error) {
        // Fallback for legacy backups where users.username does not exist.
        if (error && error.code === '42703') {
            return pool.query(
                `SELECT id, name, NULL::text AS username, email, phone, avatar, cash_number, instapay_account,
                        user_type, password, is_banned, is_available, courier_status, token_version
                 FROM users
                 WHERE (
                    LOWER(email) = LOWER($1)
                    OR phone = $1
                    OR regexp_replace(COALESCE(phone, ''), '\\D', '', 'g') = regexp_replace($1, '\\D', '', 'g')
                 )
                 AND LOWER(COALESCE(user_type, '')) IN ('partner_owner', 'partner_supervisor', 'partner_courier', 'owner', 'supervisor', 'courier')`,
                [normalized]
            );
        }
        throw error;
    }
}

function toCanonicalPartnerType(rawType) {
    const type = String(rawType || '').toLowerCase();
    if (type === 'partner_owner' || type === 'owner') return 'partner_owner';
    if (type === 'partner_supervisor' || type === 'supervisor') return 'partner_supervisor';
    if (type === 'partner_courier' || type === 'courier') return 'partner_courier';
    return null;
}

function toRoleLabel(canonicalType) {
    if (canonicalType === 'partner_owner') return 'owner';
    if (canonicalType === 'partner_supervisor') return 'supervisor';
    if (canonicalType === 'partner_courier') return 'courier';
    return null;
}

exports.login = catchAsync(async (req, res) => {
    const { identifier, password } = req.body;

    const result = await findHalanUserByIdentifier(identifier);

    if (result.rows.length === 0) {
        logger.warn({ event: 'halan_login_failed', reason: 'user_not_found', ip: req.ip }, 'Failed partner login');
        throw new AppError('اسم المستخدم أو كلمة المرور غير صحيحة', 401);
    }

    const user = result.rows[0];

    // [SECURITY] Block banned users
    if (user.is_banned) {
        logger.warn({ event: 'halan_login_blocked_banned', userId: user.id, ip: req.ip }, 'Banned partner login blocked');
        throw new AppError('لقد تم حظر حسابك لمخالفة القوانين', 403);
    }

    const rawPassword = String(user.password || '');
    const incomingPassword = password.trim();
    const validPassword = await verifyPassword(incomingPassword, rawPassword);

    if (!validPassword) {
        logger.warn({ event: 'halan_login_failed', reason: 'invalid_password', userId: user.id, ip: req.ip }, 'Failed partner login');
        throw new AppError('اسم المستخدم أو كلمة المرور غير صحيحة', 401);
    }

    const canonicalUserType = toCanonicalPartnerType(user.user_type);
    if (!canonicalUserType) throw new AppError('نوع الحساب غير مدعوم للدخول', 403);

    const updates = [];
    const params = [];

    if (needsRehash(rawPassword)) {
        const upgradedHash = await hashPassword(incomingPassword);
        params.push(upgradedHash);
        updates.push(`password = $${params.length}`);
    }

    if (String(user.user_type) !== canonicalUserType) {
        params.push(canonicalUserType);
        updates.push(`user_type = $${params.length}`);
    }

    if (updates.length > 0) {
        params.push(user.id);
        await pool.query(
            `UPDATE users SET ${updates.join(', ')} WHERE id = $${params.length}`,
            params
        );
    }

    const role = canonicalUserType;
    const roleNormalized = toRoleLabel(canonicalUserType);
    const username = user.username || user.email || user.phone || null;

    const token = jwt.sign(
        { id: user.id, role, type: 'access', username, v: user.token_version ?? 1 },
        JWT_SECRET,
        { expiresIn: process.env.HALAN_JWT_EXPIRES_IN || '7d' }
    );

    res.json({
        success: true,
        data: {
            user: {
                display_id: user.id,
                id: encodeEntityId('user', user.id),
                username,
                name_ar: user.name,
                email: user.email,
                phone: user.phone,
                avatar: user.avatar,
                cash_number: user.cash_number,
                instapay_account: user.instapay_account,
                role: roleNormalized,
                rawRole: role
            },
            token
        }
    });
});

exports.getMe = catchAsync(async (req, res) => {
    // req.user is populated by verifyToken (without Halan-specific columns)
    const user = req.user;
    let extra = {};
    try {
        const extraRes = await pool.query(
            'SELECT username, cash_number, instapay_account FROM users WHERE id = $1 LIMIT 1',
            [user.id]
        );
        if (extraRes.rows[0]) extra = extraRes.rows[0];
    } catch (error) {
        if (error && error.code === '42703') {
            try {
                const fallbackRes = await pool.query(
                    'SELECT cash_number, instapay_account FROM users WHERE id = $1 LIMIT 1',
                    [user.id]
                );
                if (fallbackRes.rows[0]) extra = fallbackRes.rows[0];
            } catch (_) {}
        }
    }

    const role = user.user_type;
    const roleNormalized = String(role).replace(/^partner_/, '');
    const username = extra.username ?? user.username ?? user.email ?? user.phone ?? null;

    res.json({
        success: true,
        data: {
            display_id: user.id,
            id: encodeEntityId('user', user.id),
            username,
            name_ar: user.name,
            email: user.email,
            phone: user.phone,
            avatar: user.avatar,
            cash_number: extra.cash_number ?? user.cash_number ?? null,
            instapay_account: extra.instapay_account ?? user.instapay_account ?? null,
            role: roleNormalized,
            rawRole: role
        }
    });
});

exports.registerMember = catchAsync(async (req, res) => {
    let { name, username, email, phone, password, role, supervisorId } = req.body;
    
    if (supervisorId) {
        supervisorId = encodeEntityId ? (require('../utils/obfuscate').decodeEntityId('user', supervisorId) || supervisorId) : supervisorId;
    }

    // Auth check: Use req.user from verifyToken
    if (!['partner_owner', 'admin', 'owner'].includes(req.user.user_type)) {
        throw new AppError('يسمح للمالك أو المدير فقط بإضافة مستخدمين', 403);
    }

    const hashedPassword = await hashPassword(password);
    const userType = `partner_${role}`;

    let result;
    try {
        result = await pool.query(
            `INSERT INTO users (name, username, email, phone, password, user_type)
             VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
            [name, username || null, email || null, phone || null, hashedPassword, userType]
        );
    } catch (error) {
        if (error.code === '23505') {
            if (error.constraint === 'users_email_key' || error.constraint === 'users_lower_email_idx') throw new AppError('هذا البريد الإلكتروني مسجل مسبقاً', 400);
            if (error.constraint === 'users_phone_key') throw new AppError('رقم الهاتف هذا مسجل مسبقاً', 400);
            if (error.constraint === 'users_username_key' || error.constraint === 'users_lower_username_idx') throw new AppError('اسم المستخدم هذا مستخدم بالفعل، يرجى اختيار اسم آخر', 400);
        }
        // Legacy schema fallback where users.username does not exist.
        if (error && error.code === '42703') {
            result = await pool.query(
                `INSERT INTO users (name, email, phone, password, user_type)
                 VALUES ($1, $2, $3, $4, $5) RETURNING id`,
                [name, email || null, phone || null, hashedPassword, userType]
            );
        } else {
            throw error;
        }
    }

    const newUserId = result.rows[0].id;

    if (role === 'courier' && supervisorId) {
        await pool.query(
            `INSERT INTO courier_supervisors (courier_id, supervisor_id) VALUES ($1, $2)`,
            [newUserId, supervisorId]
        );
    }

    await adminService.audit(
        req.user.id,
        'create_partner_member',
        'user',
        newUserId,
        `Created ${userType} #${newUserId}`,
        null,
        { role: userType, supervisorId: supervisorId || null },
        req.ip
    );

    res.status(201).json({
        success: true,
        message: 'تم إضافة المستخدم بنجاح',
        userId: newUserId
    });
});
