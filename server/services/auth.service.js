const jwt = require('jsonwebtoken');
const crypto = require('crypto');
const db = require('../db');
const AppError = require('../utils/appError');
const logger = require('../utils/logger');
const { sendMail } = require('../utils/mailer');
const {
    hashPassword,
    verifyPassword,
    needsRehash,
    hashTokenSha256,
    verifyTokenSha256,
} = require('../utils/password');

const LOGIN_MAX_ATTEMPTS = 5;
const LOGIN_LOCK_SECONDS = 15 * 60;
const OTP_MAX_ATTEMPTS = 5;
const memoryLoginAttempts = new Map();

function getLockKey(identifier) {
    return `auth:login:lock:${hashTokenSha256(String(identifier || '').trim().toLowerCase())}`;
}

function getAttemptsKey(identifier) {
    return `auth:login:attempts:${hashTokenSha256(String(identifier || '').trim().toLowerCase())}`;
}

// SECURITY: Use separate secrets for access vs refresh tokens
const JWT_ACCESS_SECRET = process.env.JWT_ACCESS_SECRET || process.env.JWT_SECRET;
const JWT_REFRESH_SECRET = process.env.JWT_REFRESH_SECRET || process.env.JWT_SECRET;

if (!JWT_ACCESS_SECRET) {
    logger.error('🔥 FATAL ERROR: JWT_ACCESS_SECRET IS MISSING. SERVER REFUSES TO START.');
    process.exit(1);
}

const { client: redisClient } = require('../utils/redis');

// NOTE: in-memory registrationOtps Map has been removed in favor of Redis for scalability.

class AuthService {
    async _assertNotLocked(identifier) {
        const lockKey = getLockKey(identifier);
        if (redisClient && redisClient.status === 'ready') {
            try {
                const ttl = await redisClient.ttl(lockKey);
                if (ttl > 0) {
                    throw new AppError('تم إيقاف محاولات الدخول مؤقتاً بسبب تكرار المحاولات الخاطئة. حاول بعد 15 دقيقة.', 429);
                }
            } catch (err) {
                if (err instanceof AppError) throw err;
            }
        }
        const mem = memoryLoginAttempts.get(lockKey);
        if (mem && mem.lockedUntil > Date.now()) {
            throw new AppError('تم إيقاف محاولات الدخول مؤقتاً بسبب تكرار المحاولات الخاطئة. حاول بعد 15 دقيقة.', 429);
        }
    }

    async _recordFailedLogin(identifier, ip) {
        const lockKey = getLockKey(identifier);
        const attemptsKey = getAttemptsKey(identifier);
        let attempts = 0;

        if (redisClient && redisClient.status === 'ready') {
            try {
                attempts = await redisClient.incr(attemptsKey);
                if (attempts === 1) {
                    await redisClient.expire(attemptsKey, LOGIN_LOCK_SECONDS);
                }
                if (attempts >= LOGIN_MAX_ATTEMPTS) {
                    await redisClient.set(lockKey, '1', 'EX', LOGIN_LOCK_SECONDS);
                    logger.warn({ event: 'login_lockout', identifierHash: hashTokenSha256(identifier), ip }, 'Account temporarily locked due to failed logins');
                }
                return;
            } catch (_) {}
        }

        const existing = memoryLoginAttempts.get(lockKey) || { count: 0, lockedUntil: 0, updatedAt: Date.now() };
        if (Date.now() - existing.updatedAt > LOGIN_LOCK_SECONDS * 1000) {
            existing.count = 0;
        }
        existing.count += 1;
        existing.updatedAt = Date.now();
        if (existing.count >= LOGIN_MAX_ATTEMPTS) {
            existing.lockedUntil = Date.now() + LOGIN_LOCK_SECONDS * 1000;
            logger.warn({ event: 'login_lockout', identifierHash: hashTokenSha256(identifier), ip }, 'Account temporarily locked (in-memory)');
        }
        if (memoryLoginAttempts.size > 5000) memoryLoginAttempts.clear();
        memoryLoginAttempts.set(lockKey, existing);
    }

    async _clearFailedLogin(identifier) {
        const lockKey = getLockKey(identifier);
        const attemptsKey = getAttemptsKey(identifier);
        memoryLoginAttempts.delete(lockKey);
        if (redisClient && redisClient.status === 'ready') {
            try {
                await redisClient.del(lockKey, attemptsKey);
            } catch (_) {}
        }
    }

    generateTokens(user, isGuest = false) {
        const jti = crypto.randomUUID();
        // [SECURITY ROTATION] Access tokens: 15 minutes
        const accessToken = jwt.sign(
            { id: user.id, email: user.email, type: user.user_type, isGuest, v: user.token_version || 1, jti },
            JWT_ACCESS_SECRET,
            { expiresIn: '15m' }
        );

        // [SECURITY ROTATION] Refresh tokens: 7 days
        const refreshJti = crypto.randomUUID();
        const refreshToken = jwt.sign(
            { id: user.id, email: user.email, type: 'refresh', v: user.token_version || 1, jti: refreshJti },
            JWT_REFRESH_SECRET,
            { expiresIn: '7d' }
        );

        return { accessToken, refreshToken, token: accessToken };
    }

    async sendRegisterOtp(rawEmail) {
        const email = String(rawEmail || '').trim().toLowerCase();
        const existingUser = await db.query('SELECT id FROM users WHERE LOWER(email) = LOWER($1)', [email]);
        if (existingUser.rows.length > 0) {
            throw new AppError('البريد الإلكتروني مسجل مسبقاً', 400);
        }

        // Generate secure 6-digit OTP code and store ONLY its SHA-256 hash
        const otpCode = crypto.randomInt(100000, 1000000).toString();
        const otpHash = hashTokenSha256(otpCode);

        const otpKey = `otp:reg:${email}`;
        const otpAttemptsKey = `otp:reg:attempts:${email}`;
        if (redisClient && redisClient.status === 'ready') {
            try {
                await redisClient.set(otpKey, otpHash, 'EX', 600); // Expires in 10 minutes
                await redisClient.del(otpAttemptsKey);
            } catch (redisErr) {
                logger.error(`Failed to store OTP in Redis for ${email}: ${redisErr.message}`);
                throw new AppError('فشل نظام أكواد التحقق، يرجى المحاولة لاحقاً', 500);
            }
        } else {
            logger.error(`Redis unavailable for OTP storage: ${email}`);
            throw new AppError('خدمة التسجيل غير متاحة حالياً بسبب عطل فني (Redis)', 503);
        }

        // Send OTP via reusable mailer utility
        try {
            const sent = await sendMail({
                to: email,
                subject: 'رمز التحقق لتسجيل حساب جديد 🚀',
                html: `
                    <div style="font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; text-align: center; padding: 40px 20px; background-color: #f8fafc; direction: rtl;">
                        <div style="max-width: 600px; margin: 0 auto; background-color: #ffffff; border-radius: 24px; box-shadow: 0 10px 40px rgba(0,0,0,0.06); overflow: hidden; border: 1px solid #e2e8f0;">
                            <div style="background: linear-gradient(135deg, #4f46e5, #7c3aed); padding: 40px 20px; color: white;">
                                <h1 style="margin: 0; font-size: 32px; font-weight: 800; letter-spacing: -0.5px;">مرحباً بك في أسرة قريبلك! 💙</h1>
                            </div>
                            <div style="padding: 40px 30px;">
                                <p style="color: #475569; font-size: 18px; margin-bottom: 30px; line-height: 1.6; font-weight: 500;">شكراً لانضمامك لأكبر منصة خدمات في أسيوط الجديدة. لتأكيد حسابك، يرجى استخدام رمز التحقق التالي:</p>
                                <div style="background-color: #f1f5f9; padding: 25px 40px; border-radius: 16px; border: 2px dashed #818cf8; display: inline-block; margin: 10px 0;">
                                    <h2 style="margin: 0; color: #4f46e5; font-size: 46px; letter-spacing: 16px; font-weight: 900; text-shadow: 1px 1px 0px rgba(79,70,229,0.2);">${otpCode}</h2>
                                </div>
                                <p style="color: #64748b; font-size: 15px; margin-top: 35px; line-height: 1.5;">هذا الرمز صالح لمدة <strong style="color: #4f46e5;">10 دقائق</strong> فقط.<br>إذا لم تقم بطلب هذا الرمز، يرجى تجاهل هذه الرسالة.</p>
                            </div>
                            <div style="background-color: #f8fafc; padding: 20px; color: #94a3b8; font-size: 13px; border-top: 1px solid #f1f5f9;">
                                © ${new Date().getFullYear()} قريبلك - كل الحقوق محفوظة.
                            </div>
                        </div>
                    </div>
                `
            });
            if (!sent && process.env.NODE_ENV === 'development') {
                logger.warn(`[DEV OTP] SMTP not configured. Dev OTP for ${email}: ${otpCode}`);
            }
        } catch (error) {
            logger.error({ err: error }, `[OTP] Failed to send registration email to ${email}`);
        }

        return true;
    }

    async registerUser({ name, email: rawEmail, password, phone, otp }) {
        const email = String(rawEmail || '').trim().toLowerCase();
        if (!otp) {
            throw new AppError('رمز التحقق (OTP) مطلوب لإنشاء الحساب', 400);
        }

        const otpKey = `otp:reg:${email}`;
        const otpAttemptsKey = `otp:reg:attempts:${email}`;
        let storedOtpHash;

        if (redisClient && redisClient.status === 'ready') {
            try {
                storedOtpHash = await redisClient.get(otpKey);
            } catch (redisErr) {
                logger.error(`Failed to get OTP from Redis for ${email}: ${redisErr.message}`);
                throw new AppError('حدث خطأ في النظام، يرجى المحاولة لاحقاً', 500);
            }
        } else {
            throw new AppError('نظام التحقق غير متاح حالياً، يرجى المحاولة لاحقاً', 503);
        }

        if (!storedOtpHash) {
            throw new AppError('رمز التحقق غير صحيح أو منتهي الصلاحية', 400);
        }

        if (!verifyTokenSha256(String(otp).trim(), String(storedOtpHash))) {
            try {
                const wrong = await redisClient.incr(otpAttemptsKey);
                if (wrong === 1) await redisClient.expire(otpAttemptsKey, 600);
                if (wrong >= OTP_MAX_ATTEMPTS) {
                    await redisClient.del(otpKey, otpAttemptsKey);
                }
            } catch (_) {}
            throw new AppError('رمز التحقق غير صحيح', 400);
        }

        // Clean up OTP immediately after successful verification
        try {
            await redisClient.del(otpKey, otpAttemptsKey);
        } catch (delErr) {
            logger.warn(`Failed to delete used OTP for ${email}: ${delErr.message}`);
        }

        const existingUser = await db.query('SELECT id FROM users WHERE LOWER(email) = LOWER($1)', [email]);
        if (existingUser.rows.length > 0) {
            throw new AppError('البريد الإلكتروني مسجل مسبقاً', 400);
        }

        let result;
        try {
            const hashedPassword = await hashPassword(password);
            // Force user_type to 'customer' to prevent mass assignment (privilege escalation)
            result = await db.query(
                'INSERT INTO users (name, email, password, user_type, phone) VALUES ($1, $2, $3, $4, $5) RETURNING id, name, email, user_type, phone',
                [name, email, hashedPassword, 'customer', phone]
            );
        } catch (error) {
            if (error.code === '23505') {
                if (error.constraint === 'users_email_key' || error.constraint === 'users_lower_email_idx') throw new AppError('هذا البريد الإلكتروني مسجل مسبقاً', 400);
                if (error.constraint === 'users_phone_key') throw new AppError('رقم الهاتف هذا مسجل مسبقاً', 400);
                if (error.constraint === 'users_username_key' || error.constraint === 'users_lower_username_idx') throw new AppError('اسم المستخدم هذا مسجل مسبقاً', 400);
            }
            throw error;
        }

        const user = result.rows[0];

        // Auto-create wallet for the new user (required for useWallet checkout flow)
        try {
            await db.query(
                'INSERT INTO wallets (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING',
                [user.id]
            );
        } catch (walletErr) {
            logger.warn(`Failed to auto-create wallet for user #${user.id}: ${walletErr.message}`);
        }

        const tokens = this.generateTokens(user);

        return { user, ...tokens };
    }

    async loginUser(identifier, password, { ip = null } = {}) {
        const normalizedIdentifier = String(identifier || '').trim();
        await this._assertNotLocked(normalizedIdentifier);

        let result;

        const USER_LOGIN_COLS = 'id, name, email, password, user_type, phone, avatar, is_banned, token_version, cancellation_count';
        try {
            result = await db.query(
                `SELECT ${USER_LOGIN_COLS} FROM users
                 WHERE LOWER(email) = LOWER($1)
                    OR LOWER(username) = LOWER($1)
                    OR phone = $1`,
                [normalizedIdentifier]
            );
        } catch (error) {
            // Legacy fallback if username/phone columns are missing.
            if (error && error.code === '42703') {
                try {
                    result = await db.query(
                        `SELECT ${USER_LOGIN_COLS} FROM users
                         WHERE LOWER(email) = LOWER($1)
                            OR phone = $1`,
                        [normalizedIdentifier]
                    );
                } catch (legacyErr) {
                    if (legacyErr && legacyErr.code === '42703') {
                        result = await db.query(
                            `SELECT ${USER_LOGIN_COLS} FROM users
                             WHERE LOWER(email) = LOWER($1)`,
                            [normalizedIdentifier]
                        );
                    } else {
                        throw legacyErr;
                    }
                }
            } else {
                throw error;
            }
        }

        if (result.rows.length === 0) {
            await this._recordFailedLogin(normalizedIdentifier, ip);
            logger.warn({ event: 'login_failed', reason: 'user_not_found', ip }, 'Failed login attempt');
            throw new AppError('بيانات الدخول غير صحيحة', 401);
        }

        const user = result.rows[0];

        // Security: Prevent login for banned users
        if (user.is_banned) {
            logger.warn({ event: 'login_blocked_banned', userId: user.id, ip }, 'Banned user attempted login');
            throw new AppError('تم حظر حسابك لمخالفة القوانين، يرجى التواصل مع الإدارة', 403);
        }

        const isValidPassword = await verifyPassword(password, user.password);
        if (!isValidPassword) {
            await this._recordFailedLogin(normalizedIdentifier, ip);
            logger.warn({ event: 'login_failed', reason: 'invalid_password', userId: user.id, ip }, 'Failed login attempt');
            throw new AppError('بيانات الدخول غير صحيحة', 401);
        }

        await this._clearFailedLogin(normalizedIdentifier);

        // Transparently upgrade hashes with < 12 bcrypt rounds
        if (needsRehash(user.password)) {
            try {
                const upgraded = await hashPassword(password);
                await db.query('UPDATE users SET password = $1 WHERE id = $2', [upgraded, user.id]);
            } catch (rehashErr) {
                logger.warn({ err: rehashErr, userId: user.id }, 'Transparent password rehash failed');
            }
        }

        const tokens = this.generateTokens(user);

        return {
            user: {
                id: user.id,
                name: user.name,
                email: user.email,
                type: user.user_type,
                phone: user.phone,
                avatar: user.avatar
            },
            ...tokens
        };
    }

    async guestLogin() {
        // Use cryptographically secure random ID to prevent collision under load
        const guestUuid = crypto.randomUUID();
        const email = `guest_${guestUuid.replace(/-/g, '')}@qareeblak.com`;
        const tempPassword = crypto.randomBytes(24).toString('hex'); // Secure & unguessable
        const hashedPassword = await hashPassword(tempPassword);
        const name = `زائر ${guestUuid.slice(0, 6)}`;

        const result = await db.query(
            'INSERT INTO users (name, email, password, user_type) VALUES ($1, $2, $3, $4) RETURNING id, name, email, user_type',
            [name, email, hashedPassword, 'customer']
        );

        const user = result.rows[0];
        const tokens = this.generateTokens(user, true);

        return { user: { id: user.id, name: user.name, email: user.email, type: user.user_type, isGuest: true }, ...tokens };
    }

    async forgotPassword(rawEmail) {
        const email = String(rawEmail || '').trim().toLowerCase();
        const userRes = await db.query('SELECT id, name FROM users WHERE LOWER(email) = LOWER($1)', [email]);
        if (userRes.rows.length === 0) {
            return true;
        }

        const userId = userRes.rows[0].id;
        const userName = userRes.rows[0].name || 'عميلنا العزيز';
        const token = crypto.randomInt(100000, 1000000).toString();
        const tokenHash = hashTokenSha256(token);
        const expiresAt = new Date(Date.now() + 15 * 60 * 1000); // Strictly <= 15 minutes

        await db.query('DELETE FROM password_reset_tokens WHERE user_id = $1', [userId]);

        await db.query(
            'INSERT INTO password_reset_tokens (user_id, token, expires_at) VALUES ($1, $2, $3)',
            [userId, tokenHash, expiresAt]
        );

        try {
            const sent = await sendMail({
                to: email,
                subject: 'استعادة كلمة المرور 🔑',
                html: `
                    <div style="font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; text-align: center; padding: 40px 20px; background-color: #f8fafc; direction: rtl;">
                        <div style="max-width: 600px; margin: 0 auto; background-color: #ffffff; border-radius: 24px; box-shadow: 0 10px 40px rgba(0,0,0,0.06); overflow: hidden; border: 1px solid #e2e8f0;">
                            <div style="background: linear-gradient(135deg, #dc2626, #ef4444); padding: 40px 20px; color: white;">
                                <h1 style="margin: 0; font-size: 28px; font-weight: 800;">استعادة كلمة المرور 🔑</h1>
                            </div>
                            <div style="padding: 40px 30px;">
                                <p style="color: #475569; font-size: 18px; margin-bottom: 10px; line-height: 1.6; font-weight: 500;">مرحباً ${userName}،</p>
                                <p style="color: #475569; font-size: 16px; margin-bottom: 30px; line-height: 1.6;">لقد تلقينا طلباً لاستعادة كلمة المرور الخاصة بحسابك. استخدم الرمز التالي:</p>
                                <div style="background-color: #fef2f2; padding: 25px 40px; border-radius: 16px; border: 2px dashed #f87171; display: inline-block; margin: 10px 0;">
                                    <h2 style="margin: 0; color: #dc2626; font-size: 46px; letter-spacing: 16px; font-weight: 900;">${token}</h2>
                                </div>
                                <p style="color: #64748b; font-size: 15px; margin-top: 35px; line-height: 1.5;">هذا الرمز صالح لمدة <strong style="color: #dc2626;">15 دقيقة</strong> فقط.<br>إذا لم تقم بطلب استعادة كلمة المرور، يرجى تجاهل هذه الرسالة.</p>
                            </div>
                            <div style="background-color: #f8fafc; padding: 20px; color: #94a3b8; font-size: 13px; border-top: 1px solid #f1f5f9;">
                                © ${new Date().getFullYear()} قريبلك - كل الحقوق محفوظة.
                            </div>
                        </div>
                    </div>
                `
            });
            if (!sent && process.env.NODE_ENV === 'development') {
                logger.warn(`[DEV PasswordReset] SMTP not configured. Reset OTP for user #${userId}: ${token}`);
            }
        } catch (error) {
            logger.error({ err: error, userId }, '[PasswordReset] Failed to send reset email');
        }

        logger.info({ event: 'password_reset_issued', userId }, 'Password reset token issued');
        return true;
    }

    async resetPassword(token, newPassword, { email = null, ip = null } = {}) {
        const cleanToken = String(token || '').trim();
        const tokenHash = hashTokenSha256(cleanToken);
        const normalizedEmail = email ? String(email).trim().toLowerCase() : null;
        const resetAttemptKey = `auth:reset:attempts:${normalizedEmail || hashTokenSha256(ip || 'anon')}`;

        if (redisClient && redisClient.status === 'ready') {
            try {
                const tries = Number(await redisClient.get(resetAttemptKey)) || 0;
                if (tries >= OTP_MAX_ATTEMPTS) {
                    throw new AppError('تم تجاوز عدد محاولات التحقق المسموح بها. يرجى طلب رمز جديد.', 429);
                }
            } catch (err) {
                if (err instanceof AppError) throw err;
            }
        }

        const hashedPassword = await hashPassword(newPassword);
        const client = await db.connect();
        let userId;
        try {
            await client.query('BEGIN');

            let consumeRes;
            if (normalizedEmail) {
                consumeRes = await client.query(
                    `DELETE FROM password_reset_tokens prt
                     USING users u
                     WHERE prt.user_id = u.id
                       AND LOWER(u.email) = LOWER($1)
                       AND prt.token = $2
                       AND prt.expires_at > NOW()
                     RETURNING prt.user_id`,
                    [normalizedEmail, tokenHash]
                );
            } else {
                consumeRes = await client.query(
                    `DELETE FROM password_reset_tokens
                     WHERE token = $1 AND expires_at > NOW()
                     RETURNING user_id`,
                    [tokenHash]
                );
            }

            if (consumeRes.rows.length === 0) {
                await client.query('ROLLBACK');
                if (redisClient && redisClient.status === 'ready') {
                    try {
                        const wrong = await redisClient.incr(resetAttemptKey);
                        if (wrong === 1) await redisClient.expire(resetAttemptKey, 900);
                    } catch (_) {}
                }
                throw new AppError('الرمز غير صحيح أو منتهي الصلاحية', 400);
            }

            userId = consumeRes.rows[0].user_id;
            await client.query('DELETE FROM password_reset_tokens WHERE user_id = $1', [userId]);
            await client.query(
                'UPDATE users SET password = $1, token_version = COALESCE(token_version, 1) + 1 WHERE id = $2',
                [hashedPassword, userId]
            );
            await client.query('COMMIT');
        } catch (err) {
            try { await client.query('ROLLBACK'); } catch (_) {}
            throw err;
        } finally {
            client.release();
        }

        if (redisClient && redisClient.status === 'ready') {
            try { await redisClient.del(resetAttemptKey); } catch (_) {}
        }

        const { invalidateUserCache } = require('../middleware/auth');
        await invalidateUserCache(userId);

        logger.info({ event: 'password_reset_completed', userId, ip }, 'Password changed and all sessions revoked');
        return true;
    }

    async updateProfile(userId, data) {
        const { name, email, phone, avatar, oldPassword, newPassword } = data;
        const userResult = await db.query('SELECT id, name, email, password, user_type, phone, avatar, is_banned, token_version FROM users WHERE id = $1', [userId]);

        if (userResult.rows.length === 0) {
            throw new AppError('المستخدم غير موجود', 404);
        }
        const currentUser = userResult.rows[0];

        // Prepare update
        const fields = [];
        const params = [];
        let i = 1;

        if (name) {
            fields.push(`name = $${i++}`);
            params.push(name);
        }

        if (phone) {
            fields.push(`phone = $${i++}`);
            params.push(phone);
        }

        if (avatar !== undefined) {
            fields.push(`avatar = $${i++}`);
            params.push(avatar);
        }

        if (email && email !== currentUser.email) {
            throw new AppError('لا يمكن تغيير البريد الإلكتروني بعد التسجيل', 400);
        }

        if (newPassword) {
            if (!oldPassword) throw new AppError('يجب إدخال كلمة المرور الحالية', 400);

            const isMatch = await verifyPassword(oldPassword, currentUser.password);
            if (!isMatch) throw new AppError('كلمة المرور الحالية غير صحيحة', 400);

            const hashedPassword = await hashPassword(newPassword);
            fields.push(`password = $${i++}`);
            params.push(hashedPassword);
            fields.push(`token_version = COALESCE(token_version, 1) + 1`);
        }

        if (fields.length === 0) {
            const { password: _pw, ...safeUser } = currentUser;
            return safeUser;
        }

        params.push(userId);
        const query = `UPDATE users SET ${fields.join(', ')} WHERE id = $${i} RETURNING id, name, email, phone, avatar, user_type`;

        let result;
        try {
            result = await db.query(query, params);
        } catch (error) {
            if (error.code === '23505') {
                if (error.constraint === 'users_email_key' || error.constraint === 'users_lower_email_idx') throw new AppError('هذا البريد الإلكتروني مسجل مسبقاً لمدير أو مستخدم آخر', 400);
                if (error.constraint === 'users_phone_key') throw new AppError('رقم الهاتف هذا مسجل مسبقاً لمدير أو مستخدم آخر', 400);
                if (error.constraint === 'users_username_key' || error.constraint === 'users_lower_username_idx') throw new AppError('اسم المستخدم هذا مستخدم بالفعل', 400);
            }
            throw error;
        }
        
        // Invalidate Redis session cache to reflect updates immediately
        const { invalidateUserCache } = require('../middleware/auth');
        await invalidateUserCache(userId);
        
        return result.rows[0];
    }

    async submitProviderRequest({ name, email, password, phone, category, location }) {
        const existingUser = await db.query('SELECT id, user_type FROM users WHERE email = $1', [email]);
        if (existingUser.rows.length > 0) {
            const user = existingUser.rows[0];
            if (user.user_type === 'admin' || user.user_type === 'owner') {
                throw new AppError('لا يمكن استخدام هذا البريد الإلكتروني.', 400);
            }
            const existingProvider = await db.query('SELECT id FROM providers WHERE user_id = $1', [user.id]);
            if (existingProvider.rows.length > 0) {
                throw new AppError('الحساب موجود مسبقاً ولديه ملف مقدم خدمة. يمكنك تسجيل الدخول.', 400);
            }
        }

        const existing = await db.query('SELECT id, status FROM requests WHERE email = $1', [email]);
        if (existing.rows.length > 0) {
            const status = existing.rows[0].status;
            if (status === 'pending') {
                throw new AppError('طلبك قيد المراجعة من الإدارة. يرجى الانتظار.', 400);
            } else if (status === 'approved') {
                const providerExists = await db.query('SELECT id FROM providers WHERE email = $1', [email]);
                if (providerExists.rows.length > 0) {
                    throw new AppError('تم قبول طلبك مسبقاً. يمكنك تسجيل الدخول مباشرة.', 400);
                }
                await db.query('DELETE FROM requests WHERE email = $1', [email]);
            } else if (status === 'rejected') {
                await db.query('DELETE FROM requests WHERE email = $1', [email]);
            }
        }

        const hashedPassword = await hashPassword(password);
        await db.query(
            `INSERT INTO requests (name, email, password, phone, category, location, status) 
             VALUES ($1, $2, $3, $4, $5, $6, 'pending')`,
            [name, email, hashedPassword, phone, category, location]
        );
    }

    async getAllRequests() {
        const result = await db.query(
            `SELECT id, name, email, phone, category, location, status, submitted_at as date 
             FROM requests 
             ORDER BY submitted_at DESC`
        );
        return result.rows;
    }

    async approveRequest(id) {
        const requestResult = await db.query('SELECT id, name, email, password, phone, category, location, status FROM requests WHERE id = $1', [id]);
        if (requestResult.rows.length === 0) {
            throw new AppError('الطلب غير موجود', 404);
        }

        const request = requestResult.rows[0];
        if (request.status !== 'pending') {
            throw new AppError('تم معالجة هذا الطلب مسبقاً', 400);
        }

        const checkUser = await db.query('SELECT id FROM users WHERE email = $1', [request.email]);
        let userId;

        if (checkUser.rows.length > 0) {
            userId = checkUser.rows[0].id;
            await db.query("UPDATE users SET user_type = 'provider' WHERE id = $1", [userId]);
        } else {
            const userResult = await db.query(
                `INSERT INTO users (name, email, password, user_type) 
                 VALUES ($1, $2, $3, 'provider') 
                 RETURNING id`,
                [request.name, request.email, request.password]
            );
            userId = userResult.rows[0].id;
        }

        await db.query(
            `INSERT INTO providers (user_id, name, email, category, location, phone, is_approved) 
             VALUES ($1, $2, $3, $4, $5, $6, TRUE)`,
            [userId, request.name, request.email, request.category, request.location, request.phone]
        );

        await db.query("UPDATE requests SET status = 'approved' WHERE id = $1", [id]);
    }

    async rejectRequest(id) {
        const requestResult = await db.query('SELECT id, name, email, password, phone, category, location, status FROM requests WHERE id = $1', [id]);
        if (requestResult.rows.length === 0) {
            throw new AppError('الطلب غير موجود', 404);
        }

        if (requestResult.rows[0].status !== 'pending') {
            throw new AppError('تم معالجة هذا الطلب مسبقاً', 400);
        }

        // Delete the request completely as requested by the user
        await db.query("DELETE FROM requests WHERE id = $1", [id]);
    }

    /**
     * Google OAuth Sync — Idempotent upsert.
     * If a user with this email exists, return them.
     * If not, create a new customer account.
     * Never changes password of existing accounts (safe).
     */
    async googleSync({ name, email, googleUid, avatar }) {
        try {
            const normalizedEmail = String(email || '').trim().toLowerCase();
            if (!normalizedEmail) {
                throw new AppError('البريد الإلكتروني مطلوب لتسجيل الدخول.', 400);
            }

            // First, block banned users & privileged/partner accounts from Google OAuth takeover
            // Use case-insensitive lookup so existing accounts match cleanly after migrating Firebase projects.
            const existingCheck = await db.query(
                'SELECT id, user_type, is_banned FROM users WHERE LOWER(email) = LOWER($1) LIMIT 1',
                [normalizedEmail]
            );

            let user;
            if (existingCheck.rows.length > 0) {
                const existing = existingCheck.rows[0];
                if (existing.is_banned) {
                    throw new AppError('لقد تم حظر حسابك لمخالفة القوانين', 403);
                }
                const blockedTypes = ['admin', 'owner', 'partner_owner', 'partner_supervisor', 'partner_courier', 'courier'];
                if (blockedTypes.includes(String(existing.user_type || '').toLowerCase())) {
                    throw new AppError('لا يمكن تسجيل الدخول بهذا الحساب عبر جوجل للأمان. يرجى استخدام كلمة المرور.', 403);
                }

                const updateRes = await db.query(
                    `UPDATE users
                     SET avatar = COALESCE(users.avatar, $1),
                         name = COALESCE(users.name, $2)
                     WHERE id = $3
                     RETURNING id, name, email, user_type, phone, avatar`,
                    [avatar || null, name || 'مستخدم جوجل', existing.id]
                );
                user = updateRes.rows[0];
            } else {
                const placeholder = await hashPassword(crypto.randomBytes(32).toString('hex'));

                // Atomic Upsert: Safe under concurrency pressure.
                const query = `
                    INSERT INTO users (name, email, password, user_type, avatar)
                    VALUES ($1, $2, $3, 'customer', $4)
                    ON CONFLICT (email) 
                    DO UPDATE SET 
                        avatar = COALESCE(users.avatar, EXCLUDED.avatar),
                        name = COALESCE(users.name, EXCLUDED.name)
                    RETURNING id, name, email, user_type, phone, avatar;
                `;
                const result = await db.query(query, [
                    name || 'مستخدم جوجل',
                    normalizedEmail,
                    placeholder,
                    avatar || null
                ]);
                user = result.rows[0];
            }

            const tokens = this.generateTokens(user);

            return {
                user: {
                    id: user.id,
                    name: user.name,
                    email: user.email,
                    type: user.user_type,
                    phone: user.phone,
                    avatar: user.avatar,
                },
                ...tokens
            };
        } catch (error) {
            logger.error(`[GoogleSync] Error: ${error.message}`);
            if (error instanceof AppError) {
                throw error;
            }
            throw new AppError('فشل تسجيل الدخول باستخدام جوجل، حاول لاحقاً', 500);
        }
    }

    async refreshToken(refreshTokenString) {
        try {
            // [SECURITY FIX] Use REFRESH secret for verification, not ACCESS secret
            const decoded = jwt.verify(refreshTokenString, JWT_REFRESH_SECRET);
            if (decoded.type !== 'refresh') throw new AppError('Invalid token type', 401);

            if (decoded.jti && redisClient && redisClient.status === 'ready') {
                try {
                    const alreadyUsed = await redisClient.get(`auth:rt:used:${decoded.jti}`);
                    if (alreadyUsed) {
                        logger.warn({ event: 'refresh_token_reuse_blocked', userId: decoded.id }, 'Blocked replayed refresh token');
                        await db.query('UPDATE users SET token_version = COALESCE(token_version, 1) + 1 WHERE id = $1', [decoded.id]);
                        const { invalidateUserCache } = require('../middleware/auth');
                        await invalidateUserCache(decoded.id);
                        throw new AppError('تم رصد محاولة إعادة استخدام جلسة قديمة. يرجى تسجيل الدخول مجدداً.', 401);
                    }
                    await redisClient.set(`auth:rt:used:${decoded.jti}`, '1', 'EX', 7 * 24 * 60 * 60);
                } catch (err) {
                    if (err instanceof AppError) throw err;
                }
            }

            const userResult = await db.query('SELECT id, email, user_type, is_banned, token_version FROM users WHERE id = $1', [decoded.id]);
            if (userResult.rows.length === 0) throw new AppError('المستخدم غير موجود', 404);

            const user = userResult.rows[0];
            if (user.is_banned) throw new AppError('تم حظر حسابك لمخالفة القوانين', 403);

            // [SECURITY FIX] Strict token_version match when user.token_version exists
            if (user.token_version !== undefined && user.token_version !== null && decoded.v !== user.token_version) {
                throw new AppError('لقد انتهت صلاحية هذه الجلسة. يرجى تسجيل الدخول مجدداً.', 401);
            }

            // [SECURITY ROTATION] Issue new short-lived access token and a NEW refresh token
            return this.generateTokens(user);
        } catch (err) {
            if (err instanceof AppError) throw err;
            if (err.name === 'TokenExpiredError') {
                throw new AppError('انتهت صلاحية جلسة التحديث. يرجى تسجيل الدخول مجدداً.', 401);
            }
            throw new AppError('جلسة منتهية أو توكن غير صالح. يرجى تسجيل الدخول.', 401);
        }
    }

    async revokeTokensOnLogout(_accessToken, refreshTokenString) {
        if (refreshTokenString) {
            try {
                const decoded = jwt.verify(refreshTokenString, JWT_REFRESH_SECRET);
                if (decoded?.jti && redisClient && redisClient.status === 'ready') {
                    await redisClient.set(`auth:rt:used:${decoded.jti}`, '1', 'EX', 7 * 24 * 60 * 60);
                }
                if (decoded?.id) {
                    const { invalidateUserCache } = require('../middleware/auth');
                    await invalidateUserCache(decoded.id);
                }
            } catch (_) {}
        }
    }

    /**
     * Invalidate all existing JWTs by incrementing the user's token_version.
     * Effectively logs out user from all devices instantly.
     */
    async logoutAllDevices(userId) {
        await db.query('UPDATE users SET token_version = COALESCE(token_version, 1) + 1 WHERE id = $1', [userId]);
        const { invalidateUserCache } = require('../middleware/auth');
        await invalidateUserCache(userId);
        return true;
    }
}

module.exports = new AuthService();
