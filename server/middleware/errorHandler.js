const crypto = require('crypto');
const logger = require('../utils/logger');
const AppError = require('../utils/appError');

const handleJWTError = () => new AppError('رمز غير صالح، الرجاء تسجيل الدخول مجددا', 401);
const handleJWTExpiredError = () => new AppError('انتهت صلاحية الجلسة، قم بتسجيل الدخول', 401);
const handleJsonSyntaxError = () => new AppError('تنسيق بيانات JSON غير صالح', 400);
const handleMulterError = (err) => {
    if (err.code === 'LIMIT_FILE_SIZE') {
        return new AppError('حجم الملف يتجاوز الحد الأقصى المسموح به', 400);
    }
    return new AppError(err.message || 'فشل رفع الملف', 400);
};
const handleUniqueViolationPgError = () => new AppError('هذه البيانات مسجلة مسبقاً', 409);
const handleForeignKeyPgError = () => new AppError('المرجع المرتبط بهذه البيانات غير موجود', 400);
const handleNotNullPgError = () => new AppError('أحد الحقول المطلوبة مفقود', 400);
const handleInvalidSyntaxPgError = () => new AppError('معرّف أو قيمة غير صالحة', 400);

const isPgDriverError = (err) => {
    if (!err || typeof err !== 'object') return false;
    const code = String(err.code || '');
    if (/^[0-9A-Z]{5}$/.test(code) && (
        code.startsWith('22') ||
        code.startsWith('23') ||
        code.startsWith('42') ||
        code.startsWith('08') ||
        code.startsWith('53') ||
        code.startsWith('57')
    )) {
        return true;
    }
    if (err.detail || err.schema || err.table || err.column || err.constraint || err.routine) {
        return true;
    }
    return /relation ".*" does not exist|syntax error at or near/i.test(String(err.message || ''));
};

const buildRefId = (req) => {
    const raw = (req && req.id) ? String(req.id) : crypto.randomBytes(4).toString('hex');
    const cleaned = raw.replace(/[^a-zA-Z0-9-]/g, '').slice(0, 12).toUpperCase();
    return `REF-${cleaned || crypto.randomBytes(4).toString('hex').toUpperCase()}`;
};

const sendErrorDev = (err, req, res) => {
    res.status(err.statusCode || 500).json({
        status: err.status || 'error',
        error: err.message,
        refId: buildRefId(req),
        stack: err.stack,
        internalError: err
    });
};

const sendErrorProd = (err, req, res) => {
    // Operational errors carry safe Arabic messages
    if (err.isOperational) {
        return res.status(err.statusCode).json({
            status: err.status,
            error: err.message
        });
    }

    const refId = buildRefId(req);
    logger.error(
        {
            event: 'unexpected_error',
            refId,
            requestId: req.id,
            userId: req.user?.id || null,
            ip: req.ip,
            method: req.method,
            path: req.originalUrl,
            err
        },
        'Unexpected server error'
    );

    // Capture to Sentry if initialized
    try {
        const Sentry = require('@sentry/node');
        if (process.env.SENTRY_DSN) {
            Sentry.captureException(err, { tags: { refId } });
        }
    } catch (_) {
        // Sentry failed or not installed, ignore
    }

    return res.status(500).json({
        status: 'error',
        error: `حدث خطأ غير متوقع في الخادم. يرجى المحاولة لاحقاً (${refId}).`,
        refId
    });
};

module.exports = (err, req, res, next) => {
    err.statusCode = err.statusCode || 500;
    err.status = err.status || 'error';

    logger.error(
        {
            event: 'request_error',
            requestId: req.id,
            statusCode: err.statusCode,
            path: req.originalUrl,
            errName: err.name
        },
        `Request failed: ${err.message}`
    );

    if (process.env.NODE_ENV === 'development') {
        sendErrorDev(err, req, res);
    } else {
        let error = Object.assign({}, err);
        error.message = err.message;
        error.name = err.name;
        error.code = err.code;
        error.type = err.type;

        if (error.name === 'JsonWebTokenError') error = handleJWTError();
        else if (error.name === 'TokenExpiredError') error = handleJWTExpiredError();
        else if ((err instanceof SyntaxError || error.name === 'SyntaxError') && (error.type === 'entity.parse.failed' || error.status === 400)) {
            error = handleJsonSyntaxError();
        } else if (error.name === 'MulterError') {
            error = handleMulterError(error);
        } else if (error.code === '23505') {
            error = handleUniqueViolationPgError();
        } else if (error.code === '23503') {
            error = handleForeignKeyPgError();
        } else if (error.code === '23502') {
            error = handleNotNullPgError();
        } else if (error.code === '22P02') {
            error = handleInvalidSyntaxPgError();
        } else if (isPgDriverError(err)) {
            error = new Error('Database error');
            error.statusCode = 500;
            error.status = 'error';
            error.isOperational = false;
        }

        sendErrorProd(error, req, res);
    }
};
