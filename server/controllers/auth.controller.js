const authService = require('../services/auth.service');
const catchAsync = require('../utils/catchAsync');
const logger = require('../utils/logger');

const crypto = require('crypto');

// [SECURITY ROTATION] Cookies lifetimes align with JWT lifetimes
const COOKIE_DOMAIN = process.env.COOKIE_DOMAIN || (process.env.NODE_ENV === 'production' ? '.qareeblak.com' : undefined);
const IS_PROD = process.env.NODE_ENV === 'production';

const BASE_COOKIE_OPTIONS = {
    httpOnly: true, // Prevents JavaScript access (Immune to XSS)
    secure: IS_PROD, // Only sent over HTTPS in production
    sameSite: 'Lax', // Protects against CSRF on cross-origin form POSTs
    domain: COOKIE_DOMAIN,
    path: '/',
};

const REFRESH_COOKIE_OPTIONS = {
    ...BASE_COOKIE_OPTIONS,
    path: '/api/auth',
    maxAge: 7 * 24 * 60 * 60 * 1000 // 7 days (Refresh Token)
};

const ACCESS_COOKIE_OPTIONS = {
    ...BASE_COOKIE_OPTIONS,
    maxAge: 15 * 60 * 1000 // 15 minutes (Access Token)
};

// [SECURITY] CSRF Cookie Option - MUST BE httpOnly: false for client to read and send in header
const CSRF_COOKIE_OPTIONS = {
    ...BASE_COOKIE_OPTIONS,
    httpOnly: false, // Client-side JS needs to read this for Double-Submit Pattern
    maxAge: 24 * 60 * 60 * 1000 // 24 hours
};

const setAuthCookies = (res, accessToken, refreshToken) => {
    const csrfToken = crypto.randomBytes(32).toString('hex');
    res.cookie('accessToken', accessToken, ACCESS_COOKIE_OPTIONS);
    res.cookie('refreshToken', refreshToken, REFRESH_COOKIE_OPTIONS);
    res.cookie('csrfToken', csrfToken, CSRF_COOKIE_OPTIONS);
    return csrfToken;
};

exports.sendRegisterOtp = catchAsync(async (req, res, next) => {
    const { email } = req.body;
    if (!email) return res.status(400).json({ success: false, error: 'البريد الإلكتروني مطلوب' });

    await authService.sendRegisterOtp(email);
    
    logger.info(`Registration OTP sent to: ${email}`);
    res.status(200).json({
        success: true,
        message: 'تم إرسال رمز التحقق إلى بريدك الإلكتروني'
    });
});

exports.register = catchAsync(async (req, res, next) => {
    const { user, accessToken, refreshToken } = await authService.registerUser(req.body);
    setAuthCookies(res, accessToken, refreshToken);

    const { obfuscateUser } = require('../utils/obfuscate');
    logger.info(`User registered successfully: ${user.email}`);
    res.status(201).json({
        success: true,
        message: 'تم التسجيل بنجاح',
        token: accessToken,
        refreshToken,
        user: obfuscateUser(user)
    });
});

exports.login = catchAsync(async (req, res, next) => {
    const { identifier, email, password } = req.body;
    const loginIdentifier = (identifier || email || '').trim();

    const { user, accessToken, refreshToken } = await authService.loginUser(loginIdentifier, password, { ip: req.ip });
    setAuthCookies(res, accessToken, refreshToken);

    const { obfuscateUser } = require('../utils/obfuscate');
    const { createNotification } = require('../routes/notifications');
    logger.info(`User logged in: ${user.email}`);

    // Trigger notification
    const io = req.app.get('io');
    createNotification(
        user.id,
        'تم تسجيل الدخول إلى حسابك بنجاح للتو. إذا لم تكن أنت، يرجى تغيير كلمة المرور.',
        'system',
        null,
        io,
        'تسجيل دخول جديد'
    ).catch(e => logger.error('Failed to create login notification:', e));

    res.status(200).json({
        success: true,
        message: 'تم تسجيل الدخول بنجاح',
        token: accessToken,
        refreshToken,
        user: obfuscateUser(user)
    });
});

exports.guestLogin = catchAsync(async (req, res, next) => {
    const { user, accessToken, refreshToken } = await authService.guestLogin();
    setAuthCookies(res, accessToken, refreshToken);

    const { obfuscateUser } = require('../utils/obfuscate');
    logger.info(`Guest logged in: ${user.email}`);
    res.status(200).json({
        success: true,
        message: 'تم الدخول كزائر بنجاح',
        token: accessToken,
        refreshToken,
        user: obfuscateUser(user)
    });
});

exports.getMe = catchAsync(async (req, res, next) => {
    const { obfuscateUser } = require('../utils/obfuscate');
    res.status(200).json(obfuscateUser(req.user));
});

exports.submitProviderRequest = catchAsync(async (req, res, next) => {
    await authService.submitProviderRequest(req.body);
    logger.info(`Provider request submitted: ${req.body.email}`);
    res.status(201).json({
        message: 'تم تقديم طلبك بنجاح! سيتم مراجعته من الإدارة.',
        status: 'pending'
    });
});

exports.getRequests = catchAsync(async (req, res, next) => {
    const requests = await authService.getAllRequests();
    res.status(200).json(requests);
});

exports.approveRequest = catchAsync(async (req, res, next) => {
    const { decodeEntityId } = require('../utils/obfuscate');
    const adminService = require('../services/admin.service');
    const id = decodeEntityId('user', req.params.id) || req.params.id;
    await authService.approveRequest(id);
    await adminService.audit(req.user.id, 'approve_provider_request', 'request', id, `Approved provider request #${id}`, null, { status: 'approved' }, req.ip);
    logger.info({ event: 'admin_approve_provider', adminId: req.user.id, requestIdParam: id, ip: req.ip }, 'Provider request approved');
    res.status(200).json({ message: 'تم قبول الطلب بنجاح' });
});

exports.rejectRequest = catchAsync(async (req, res, next) => {
    const { decodeEntityId } = require('../utils/obfuscate');
    const adminService = require('../services/admin.service');
    const id = decodeEntityId('user', req.params.id) || req.params.id;
    await authService.rejectRequest(id);
    await adminService.audit(req.user.id, 'reject_provider_request', 'request', id, `Rejected provider request #${id}`, null, { status: 'rejected' }, req.ip);
    logger.info({ event: 'admin_reject_provider', adminId: req.user.id, requestIdParam: id, ip: req.ip }, 'Provider request rejected');
    res.status(200).json({ message: 'تم رفض الطلب' });
});

exports.updateProfile = catchAsync(async (req, res, next) => {
    const updatedUser = await authService.updateProfile(req.user.id, req.body);
    
    // Sync to providers table if applicable
    const userType = String(req.user.user_type || '').toLowerCase();
    if (['provider', 'partner', 'restaurant', 'pharmacy', 'maintenance', 'doctor', 'playground', 'market', 'library'].includes(userType)) {
        const providerRepo = require('../repositories/provider.repository');
        try {
            const providerId = await providerRepo.getProviderIdByUserId(req.user.id);
            if (providerId) {
                await providerRepo.updateProvider(providerId, req.body);
                
                // Invalidate cache
                const { invalidatePattern } = require('../utils/redis-cache');
                if (invalidatePattern) {
                    await invalidatePattern('route:*providers*');
                    await invalidatePattern('providers:list:*');
                }
            }
        } catch (err) {
            logger.warn(`Failed to sync profile update to provider record for user ${req.user.id}: ${err.message}`);
        }
    }

    const { obfuscateUser } = require('../utils/obfuscate');
    logger.info(`User profile updated: ${req.user.id}`);
    res.status(200).json({
        success: true,
        message: 'تم تحديث البيانات بنجاح',
        user: obfuscateUser(updatedUser)
    });
});

exports.forgotPassword = catchAsync(async (req, res, next) => {
    await authService.forgotPassword(req.body.email);
    res.status(200).json({
        success: true,
        message: 'إذا كان البريد الإلكتروني مسجلاً، فستتلقى رمز استعادة كلمة المرور قريباً.'
    });
});

exports.resetPassword = catchAsync(async (req, res, next) => {
    const { token, newPassword, email } = req.body;
    await authService.resetPassword(token, newPassword, { email, ip: req.ip });
    res.status(200).json({
        success: true,
        message: 'تم إعادة تعيين كلمة المرور بنجاح. يمكنك الآن تسجيل الدخول.'
    });
});

exports.googleSync = catchAsync(async (req, res, next) => {
    const { name, email, googleUid, avatar, firebaseIdToken } = req.body;
    const normalizedEmail = String(email || '').trim().toLowerCase();
    if (!normalizedEmail || !firebaseIdToken) {
        return res.status(400).json({ success: false, error: 'البيانات غير مكتملة.' });
    }

    let verifiedName = name;
    let verifiedUid = googleUid;
    let verifiedAvatar = avatar;

    try {
        const { admin, initializeFirebase } = require('../utils/firebase');
        if (admin.apps.length === 0) {
            initializeFirebase();
        }
        if (!admin || admin.apps.length === 0) {
            return res.status(503).json({ success: false, error: 'خدمة جوجل غير مفعلة حالياً.' });
        }

        const decodedToken = await admin.auth().verifyIdToken(firebaseIdToken);
        const decodedEmail = String(decodedToken.email || '').trim().toLowerCase();
        if (!decodedEmail || decodedEmail !== normalizedEmail) {
            return res.status(401).json({ success: false, error: 'بريد غير متطابق.' });
        }
        if (decodedToken.email_verified !== true) {
            return res.status(401).json({ success: false, error: 'البريد الإلكتروني غير مؤكد لدى Google.' });
        }
        verifiedName = decodedToken.name || verifiedName;
        verifiedUid = decodedToken.uid || verifiedUid;
        verifiedAvatar = decodedToken.picture || verifiedAvatar;
    } catch (error) {
        logger.warn({ event: 'google_sync_failed', ip: req.ip, errMessage: error.message }, 'Google token verification failed');
        return res.status(401).json({ success: false, error: 'فشل التحقق.' });
    }

    const { user, accessToken, refreshToken } = await authService.googleSync({
        name: verifiedName,
        email: normalizedEmail,
        googleUid: verifiedUid,
        avatar: verifiedAvatar
    });
    setAuthCookies(res, accessToken, refreshToken);

    const { obfuscateUser } = require('../utils/obfuscate');
    res.status(200).json({
        success: true,
        message: 'تم تسجيل الدخول بنجاح',
        token: accessToken,
        refreshToken,
        user: obfuscateUser(user),
        phoneRequired: !user?.phone
    });
});

exports.logout = async (req, res) => {
    try {
        const incomingRefresh = req.cookies?.refreshToken || req.body?.refreshToken;
        const incomingAccess = req.cookies?.accessToken || req.headers.authorization?.split(' ')[1];
        if (incomingRefresh || incomingAccess) {
            await authService.revokeTokensOnLogout(incomingAccess, incomingRefresh);
        }
    } catch (_) {
        // Logout must still clear cookies cleanly
    }

    res.clearCookie('accessToken', { ...BASE_COOKIE_OPTIONS, httpOnly: true });
    res.clearCookie('refreshToken', { ...BASE_COOKIE_OPTIONS, httpOnly: true, path: '/api/auth' });
    res.clearCookie('csrfToken', { ...BASE_COOKIE_OPTIONS, httpOnly: false });
    res.status(200).json({ success: true, message: 'تم تسجيل الخروج بنجاح' });
};

exports.refreshToken = catchAsync(async (req, res, next) => {
    const incomingRefreshToken = req.cookies?.refreshToken || req.body?.refreshToken;
    if (!incomingRefreshToken) return res.status(401).json({ success: false, error: 'انتهت الجلسة' });

    const tokens = await authService.refreshToken(incomingRefreshToken);
    setAuthCookies(res, tokens.accessToken, tokens.refreshToken);

    // [SECURITY ROTATION] Return new tokens in body for browser & mobile sync
    res.status(200).json({
        success: true,
        token: tokens.accessToken,
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
    });
});

