const bcrypt = require('bcryptjs');
const crypto = require('crypto');

const BCRYPT_ROUNDS = 12;

/**
 * Hashes a password with bcrypt cost >= 12.
 * Never logs or mutates the input password.
 */
async function hashPassword(plainPassword) {
    if (typeof plainPassword !== 'string' || plainPassword.length === 0) {
        throw new Error('Password must be a non-empty string');
    }
    return bcrypt.hash(plainPassword, BCRYPT_ROUNDS);
}

/**
 * Verifies a plaintext password against a stored bcrypt hash.
 * Rejects non-bcrypt hashes (plaintext fallback is strictly disallowed).
 */
async function verifyPassword(plainPassword, storedHash) {
    if (typeof plainPassword !== 'string' || typeof storedHash !== 'string') {
        return false;
    }
    if (!storedHash.startsWith('$2a$') && !storedHash.startsWith('$2b$') && !storedHash.startsWith('$2y$')) {
        return false;
    }
    return bcrypt.compare(plainPassword, storedHash);
}

/**
 * Returns true if the stored bcrypt hash uses fewer than BCRYPT_ROUNDS (12) rounds.
 */
function needsRehash(storedHash) {
    if (typeof storedHash !== 'string') return false;
    const match = /^\$2[aby]\$(\d{2})\$/.exec(storedHash);
    if (!match) return false;
    const rounds = parseInt(match[1], 10);
    return Number.isFinite(rounds) && rounds < BCRYPT_ROUNDS;
}

/**
 * Deterministically hashes an OTP or short-lived reset token with SHA-256
 * before persistence in DB or Redis.
 */
function hashTokenSha256(rawToken) {
    return crypto.createHash('sha256').update(String(rawToken)).digest('hex');
}

/**
 * Constant-time comparison between a raw OTP/token and a stored SHA-256 hex digest.
 */
function verifyTokenSha256(rawToken, storedDigest) {
    if (typeof rawToken !== 'string' || typeof storedDigest !== 'string') return false;
    const candidate = hashTokenSha256(rawToken);
    const a = Buffer.from(candidate, 'utf8');
    const b = Buffer.from(storedDigest, 'utf8');
    if (a.length !== b.length) return false;
    return crypto.timingSafeEqual(a, b);
}

module.exports = {
    BCRYPT_ROUNDS,
    hashPassword,
    verifyPassword,
    needsRehash,
    hashTokenSha256,
    verifyTokenSha256,
};
