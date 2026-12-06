const xss = require('xss');

const SENSITIVE_PASSWORD_KEYS = new Set([
    'password',
    'newPassword',
    'oldPassword',
    'confirmPassword',
]);

/**
 * Middleware to sanitize all incoming request data (body, query, params)
 * Prevents Cross-Site Scripting (XSS) by cleaning HTML tags while preserving passwords and raw webhooks.
 */
const xssSanitizer = (req, res, next) => {
    if (req.originalUrl && req.originalUrl.startsWith('/api/whatsapp/webhook')) {
        return next();
    }

    const sanitize = (data) => {
        if (typeof data === 'string') {
            return xss(data);
        }
        if (Array.isArray(data)) {
            return data.map((item) => sanitize(item));
        }
        if (typeof data === 'object' && data !== null) {
            for (const key of Object.keys(data)) {
                if (SENSITIVE_PASSWORD_KEYS.has(key)) continue;
                data[key] = sanitize(data[key]);
            }
        }
        return data;
    };

    if (req.body) req.body = sanitize(req.body);
    if (req.query) req.query = sanitize(req.query);
    if (req.params) req.params = sanitize(req.params);

    next();
};

module.exports = xssSanitizer;
