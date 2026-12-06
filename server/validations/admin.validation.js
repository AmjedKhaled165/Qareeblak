const { z } = require('zod');

const banUserSchema = z.object({
    isBanned: z.boolean(),
    reason: z.string().max(500).optional()
}).strict();

const editUserSchema = z.object({
    name: z.string().min(2).max(100).optional(),
    phone: z.string().min(8).max(20).optional(),
    email: z.string().email().max(150).optional()
}).strict();

const resetPasswordSchema = z.object({
    newPassword: z.string()
        .min(8, 'كلمة المرور يجب أن تكون 8 أحرف على الأقل')
        .max(128)
        .regex(/[A-Z]/, 'يجب أن تحتوي على حرف كابيتال واحد على الأقل')
        .regex(/[a-z]/, 'يجب أن تحتوي على حرف صغير واحد على الأقل')
        .regex(/[0-9]/, 'يجب أن تحتوي على رقم واحد على الأقل')
        .regex(/[^A-Za-z0-9]/, 'يجب أن تحتوي على رمز أو علامة خاصة واحدة على الأقل')
}).strict();

const createPayoutSchema = z.object({
    providerId: z.union([z.number().int().positive(), z.string().min(1).max(128)]),
    amount: z.coerce.number().positive('المبلغ يجب أن يكون أكبر من صفر').max(10_000_000),
    method: z.string().max(50).optional(),
    notes: z.string().max(500).optional().nullable()
}).strict();

const forceEditOrderSchema = z.object({
    price: z.number().nonnegative().max(1_000_000).optional(),
    delivery_fee: z.number().nonnegative().max(100_000).optional(),
    notes: z.string().max(1000).optional(),
    items: z.array(z.object({
        name: z.string().min(1).max(200),
        quantity: z.number().int().positive().max(100),
        price: z.number().nonnegative().max(100_000)
    })).max(100).optional()
}).strict();

const reassignOrderSchema = z.object({
    courier_id: z.union([z.number().int().positive(), z.string().min(1).max(128)]).optional().nullable(),
    provider_id: z.union([z.number().int().positive(), z.string().min(1).max(128)]).optional().nullable()
}).strict();

const forceStatusSchema = z.object({
    status: z.string().min(1).max(50),
    reason: z.string().max(500).optional()
}).strict();

const validate = (schema, target = 'body') => (req, res, next) => {
    try {
        req[target] = schema.parse(req[target]);
        next();
    } catch (error) {
        return res.status(400).json({ success: false, error: 'بيانات غير صالحة', details: error.issues || error.errors || [] });
    }
};

module.exports = {
    banUserSchema,
    editUserSchema,
    resetPasswordSchema,
    createPayoutSchema,
    forceEditOrderSchema,
    reassignOrderSchema,
    forceStatusSchema,
    validate
};
