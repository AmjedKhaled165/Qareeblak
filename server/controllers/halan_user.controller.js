const userRepo = require('../repositories/halan_user.repository');
const catchAsync = require('../utils/catchAsync');
const AppError = require('../utils/appError');
const db = require('../db');
const { hashPassword, verifyPassword } = require('../utils/password');
const adminService = require('../services/admin.service');
const { encodeEntityId } = require('../utils/obfuscate');
const { parseStrictEntityId } = require('../utils/validation');

exports.assignCourier = catchAsync(async (req, res) => {
    let { userId, supervisorId, action } = req.body;
    userId = parseStrictEntityId(userId, ['user']);
    supervisorId = parseStrictEntityId(supervisorId, ['user']);
    if (!userId || !supervisorId) throw new AppError('معرّف المستخدم أو المشرف غير صالح', 400);
    const { role } = req.user;

    if (!['owner', 'partner_owner', 'admin'].includes(role)) throw new AppError('Unauthorized', 403);

    if (action === 'add') await userRepo.assignCourier(userId, supervisorId);
    else await userRepo.unassignCourier(userId, supervisorId);

    res.json({ success: true, message: 'تم التحديث بنجاح' });
});

exports.getUsers = catchAsync(async (req, res) => {
    let { role, supervisorId } = req.query;
    if (supervisorId) {
        supervisorId = parseStrictEntityId(supervisorId, ['user']);
        if (!supervisorId) throw new AppError('معرّف المشرف غير صالح', 400);
    }
    const currentUserId = req.user.userId || req.user.id;
    const currentUserRole = req.user.role;

    const rows = await userRepo.getUsers({ role, supervisorId, currentUserId, currentUserRole });
    const users = rows.map(user => ({
        id: user.id,
        name: user.name,
        username: user.username,
        email: user.email,
        phone: user.phone,
        avatar: user.avatar,
        role: user.user_type.replace('partner_', ''),
        isAvailable: user.is_available,
        courierStatus: user.courier_status || 'متاح',
        supervisorIds: user.supervisor_ids || [],
        createdAt: user.created_at
    }));

    res.json({ success: true, data: users });
});

exports.getUser = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    const currentUserId = req.user.id || req.user.userId;
    const currentUserRole = String(req.user.user_type || req.user.role || '').toLowerCase();
    if (['courier', 'partner_courier'].includes(currentUserRole) && String(currentUserId) !== String(id)) {
        throw new AppError('غير مصرح لك بعرض بيانات مستخدم آخر', 403);
    }

    const user = await userRepo.getById(id);
    if (!user) throw new AppError('المستخدم غير موجود', 404);
    res.json({
        success: true,
        data: {
            id: user.id,
            name: user.name,
            username: user.username,
            email: user.email,
            phone: user.phone,
            avatar: user.avatar,
            cash_number: user.cash_number,
            instapay_account: user.instapay_account,
            role: user.user_type.replace('partner_', ''),
            isAvailable: user.is_available,
            courierStatus: user.courier_status || 'متاح'
        }
    });
});

async function assertCanManageTargetCourier(currentUserId, currentUserRole, targetUserId) {
    if (String(currentUserId) === String(targetUserId)) return;
    if (['owner', 'partner_owner', 'admin'].includes(currentUserRole)) return;
    if (!['supervisor', 'partner_supervisor'].includes(currentUserRole)) {
        throw new AppError('Unauthorized', 403);
    }

    const targetUser = await userRepo.getById(targetUserId);
    if (!targetUser || targetUser.user_type !== 'partner_courier') {
        throw new AppError('غير مصرح لك بتعديل حالة هذا الحساب', 403);
    }

    const supCheck = await db.query(
        'SELECT 1 FROM courier_supervisors WHERE courier_id = $1 AND supervisor_id = $2 LIMIT 1',
        [targetUserId, currentUserId]
    );
    if (supCheck.rowCount === 0) {
        throw new AppError('غير مصرح لك بتعديل حالة مندوب غير تابع لك', 403);
    }
}

exports.updateAvailability = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    const currentUserId = req.user.id || req.user.userId;
    const currentUserRole = String(req.user.user_type || req.user.role || '').toLowerCase();
    await assertCanManageTargetCourier(currentUserId, currentUserRole, id);

    const { isAvailable } = req.body;
    await userRepo.updateAvailability(id, isAvailable);

    const io = req.app.get('io');
    if (io) {
        io.emit('driver-status-changed', {
            driverId: id,
            encodedDriverId: encodeEntityId('user', id),
            status: isAvailable ? 'online' : 'offline'
        });
    }
    res.json({ success: true, message: 'تم تحديث الحالة' });
});

exports.updateCourierStatus = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    const currentUserId = req.user.id || req.user.userId;
    const currentUserRole = String(req.user.user_type || req.user.role || '').toLowerCase();
    await assertCanManageTargetCourier(currentUserId, currentUserRole, id);

    const { courierStatus } = req.body;
    await userRepo.updateCourierStatus(id, courierStatus);

    const io = req.app.get('io');
    if (io) {
        io.emit('driver-courier-status-changed', {
            driverId: id,
            encodedDriverId: encodeEntityId('user', id),
            courierStatus
        });
    }
    res.json({ success: true, message: 'تم تحديث حالة المندوب', courierStatus });
});


exports.updateProfile = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    const currentUserId = req.user.id || req.user.userId;
    const currentUserRole = req.user.role;
    const isSelf = String(currentUserId) === String(id);
    const isAdmin = ['owner', 'partner_owner', 'admin'].includes(currentUserRole);

    if (!isSelf && !isAdmin) {
        throw new AppError('غير مصرح لك بتعديل بيانات هذا المستخدم', 403);
    }

    const { name_ar, username, email, phone, avatar, oldPassword, newPassword, cash_number, instapay_account } = req.body;

    const currentUser = await userRepo.getById(id);
    if (!currentUser) throw new AppError('المستخدم غير موجود', 404);

    const updates = {};
    if (name_ar) updates.name = name_ar;
    if (username) updates.username = username;
    if (email && email !== currentUser.email) {
        throw new AppError('لا يمكن تغيير البريد الإلكتروني بعد التسجيل', 400);
    }
    if (phone) updates.phone = phone;
    if (avatar !== undefined) updates.avatar = avatar;
    if (cash_number !== undefined) updates.cash_number = cash_number;
    if (instapay_account !== undefined) updates.instapay_account = instapay_account;

    let passwordUpdated = false;
    if (newPassword) {
        if (!oldPassword) throw new AppError('يجب إدخال كلمة المرور الحالية', 400);
        const pwRecord = await userRepo.getPasswordHashById(id);
        const isMatch = await verifyPassword(oldPassword, pwRecord?.password);
        if (!isMatch) throw new AppError('كلمة المرور الحالية غير صحيحة', 400);
        updates.password = await hashPassword(newPassword);
        passwordUpdated = true;
    }

    if (Object.keys(updates).length === 0) return res.json({ success: true, message: 'لا توجد تغييرات' });

    let updated;
    try {
        updated = await userRepo.updateProfile(id, updates);
        if (passwordUpdated) {
            await db.query('UPDATE users SET token_version = COALESCE(token_version, 1) + 1 WHERE id = $1', [id]);
        }
        const { invalidateUserCache } = require('../middleware/auth');
        await invalidateUserCache(id);
    } catch (error) {
        if (error.code === '23505') {
            if (error.constraint === 'users_email_key' || error.constraint === 'users_lower_email_idx') throw new AppError('هذا البريد الإلكتروني مسجل مسبقاً', 400);
            if (error.constraint === 'users_phone_key') throw new AppError('رقم الهاتف هذا مسجل مسبقاً', 400);
            if (error.constraint === 'users_username_key' || error.constraint === 'users_lower_username_idx') throw new AppError('اسم المستخدم هذا مستخدم بالفعل', 400);
        }
        throw error;
    }

    const { password: _pw, ...safeUpdated } = updated || {};
    res.json({
        success: true,
        message: 'تم تحديث البيانات بنجاح',
        data: {
            ...safeUpdated,
            name_ar: safeUpdated.name,
            role: String(safeUpdated.user_type || '').replace('partner_', '')
        }
    });
});

exports.deleteUser = catchAsync(async (req, res) => {
    const id = parseStrictEntityId(req.params.id, ['user']);
    if (!id) throw new AppError('معرّف المستخدم غير صالح', 400);
    const { role } = req.user;

    if (!['owner', 'partner_owner', 'admin'].includes(role)) throw new AppError('Unauthorized', 403);

    const success = await userRepo.deleteUser(id);
    if (!success) throw new AppError('المستخدم غير موجود', 404);

    const { invalidateUserCache } = require('../middleware/auth');
    await invalidateUserCache(id);
    await adminService.audit(
        req.user.id,
        'delete_partner_user',
        'user',
        id,
        `Deleted partner account #${id}`,
        null,
        null,
        req.ip
    );

    const io = req.app.get('io');
    if (io) {
        const encodedId = encodeEntityId('user', id);
        io.emit('user-deleted', { id, encodedId, role: 'partner' });
        io.emit('driver-status-changed', { driverId: id, encodedDriverId: encodedId, status: 'offline' });
    }
    res.json({ success: true, message: 'تم حذف المستخدم بنجاح' });
});

exports.startDailySession = catchAsync(async (req, res) => {
    const courierId = req.user.id || req.user.userId;
    const localDateStr = new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Cairo' }).format(new Date());

    const result = await db.query(
        'INSERT INTO courier_daily_sessions (courier_id, session_date, started_at) VALUES ($1, $2, CURRENT_TIMESTAMP) ON CONFLICT (courier_id, session_date) DO NOTHING RETURNING id, courier_id, session_date, started_at',
        [courierId, localDateStr]
    );

    res.json({ success: true, message: 'Session started successfully' });
});

exports.getDailySessions = catchAsync(async (req, res) => {
    const { role } = req.user;
    if (!['owner', 'partner_owner', 'admin', 'supervisor', 'partner_supervisor'].includes(role)) {
        throw new AppError('Unauthorized', 403);
    }
    
    const rawCourierId = req.query.courierId;
    const courierId = rawCourierId ? parseStrictEntityId(rawCourierId, ['user']) : null;
    if (rawCourierId && !courierId) {
        throw new AppError('معرّف المندوب غير صالح', 400);
    }
    let query = 'SELECT id, courier_id, session_date, started_at FROM courier_daily_sessions ORDER BY session_date DESC';
    let params = [];
    
    if (courierId) {
        query = 'SELECT id, courier_id, session_date, started_at FROM courier_daily_sessions WHERE courier_id = $1 ORDER BY session_date DESC';
        params = [courierId];
    }
    
    const result = await db.query(query, params);
    res.json({ success: true, data: result.rows });
});
