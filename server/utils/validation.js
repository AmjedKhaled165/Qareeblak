const { z } = require('zod');
const logger = require('./logger');
const { decodeEntityId } = require('./obfuscate');

/**
 * Strictly parses an entity ID (either obfuscated token for one of `entityTypes`,
 * or a positive safe integer). Returns null for malformed or SQL-injection strings.
 */
function parseStrictEntityId(raw, entityTypes = []) {
    if (raw === undefined || raw === null) return null;
    const str = String(raw).trim();
    if (!str) return null;

    if (Array.isArray(entityTypes)) {
        for (const type of entityTypes) {
            const decoded = decodeEntityId(type, str);
            if (decoded !== null && Number.isSafeInteger(Number(decoded)) && Number(decoded) > 0) {
                return Number(decoded);
            }
        }
    }

    if (!/^\d+$/.test(str)) return null;
    const parsed = Number(str);
    return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : null;
}

/**
 * Clamps pagination query parameters safely before SQL LIMIT/OFFSET binding.
 */
function clampPagination(query = {}, { defaultLimit = 50, maxLimit = 100 } = {}) {
    const rawLimit = Number.parseInt(String(query?.limit ?? ''), 10);
    const rawPage = Number.parseInt(String(query?.page ?? ''), 10);
    const limit = Number.isFinite(rawLimit) && rawLimit > 0
        ? Math.min(rawLimit, maxLimit)
        : defaultLimit;
    const page = Number.isFinite(rawPage) && rawPage > 0 ? rawPage : 1;
    const offset = (page - 1) * limit;
    return { page, limit, offset };
}

/**
 * Enterprise Validation Service
 * Ensures the system never processes "garbage" data.
 * Patterns used by Stripe and Amazon for API reliability.
 */
class ValidationManager {
    /**
     * Middleware to validate request body
     */
    validateBody(schema) {
        return (req, res, next) => {
            try {
                schema.parse(req.body);
                next();
            } catch (err) {
                logger.warn(`Validation failed for ${req.originalUrl}:`, err.errors);
                return res.status(400).json({
                    error: 'بيانات غير صالحة',
                    details: err.errors.map(e => ({ path: e.path, message: e.message }))
                });
            }
        };
    }

    /**
     * Standard Schemas
     */
    get schemas() {
        return {
            id: z.number().positive(),
            phone: z.string().regex(/^01[0125][0-9]{8}$/, 'رقم هاتف مصري غير صحيح'),
            email: z.string().email(),
            pagination: z.object({
                page: z.number().default(1),
                limit: z.number().max(100).default(20)
            })
        };
    }
}

const validationManager = new ValidationManager();
validationManager.parseStrictEntityId = parseStrictEntityId;
validationManager.clampPagination = clampPagination;
module.exports = validationManager;
