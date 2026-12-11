const pino = require('pino');

const REDACT_PATHS = [
    'req.headers.authorization',
    'req.headers.cookie',
    'req.headers["x-csrf-token"]',
    'req.headers["x-webhook-secret"]',
    'req.headers.apikey',
    'req.headers["x-api-key"]',
    'req.headers["x-evolution-hmac-sha256"]',
    'req.headers["x-hub-signature-256"]',
    'res.headers["set-cookie"]',
    'req.body.password',
    'req.body.oldPassword',
    'req.body.newPassword',
    'req.body.confirmPassword',
    'req.body.refreshToken',
    'req.body.token',
    'req.body.firebaseIdToken',
    'req.body.otp',
    'res.body.token',
    'res.body.accessToken',
    'res.body.refreshToken',
    'password'
];

const REDACT_CONFIG = {
    paths: REDACT_PATHS,
    censor: '[Redacted]'
};

/**
 * Create a Pino logger instance with consistent redaction and formatting.
 * When a custom destination stream is passed (e.g. in unit tests), transport is omitted
 * because Pino disallows combining `transport` with a custom destination stream.
 */
function createLogger(destination) {
    const options = {
        level: process.env.NODE_ENV === 'production' ? 'info' : 'debug',
        // Do not log PII (Personally Identifiable Information), webhook secrets, API keys, or passwords
        redact: REDACT_CONFIG,
        // Time formatting for readability and ISO parsing
        timestamp: pino.stdTimeFunctions.isoTime,
        formatters: {
            level: (label) => {
                return { level: label.toUpperCase() };
            },
        },
    };

    if (!destination && process.env.NODE_ENV !== 'production') {
        options.transport = {
            target: 'pino-pretty',
            options: {
                colorize: true,
                translateTime: 'SYS:standard',
                ignore: 'pid,hostname'
            }
        };
    }

    return destination ? pino(options, destination) : pino(options);
}

// Enterprise logging strategy using Pino (3x faster than Winston, 6x faster than Bunyan)
// Designed for PM2 & Docker environments where stdout/stderr aggregation is preferred
const logger = createLogger();

module.exports = logger;
module.exports.REDACT_PATHS = REDACT_PATHS;
module.exports.REDACT_CONFIG = REDACT_CONFIG;
module.exports.createLogger = createLogger;
