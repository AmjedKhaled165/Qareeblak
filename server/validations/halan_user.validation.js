const { z } = require('zod');

const ALLOWED_COURIER_STATUSES = [
    'متاح',
    'مشغول',
    'شبه متاح',
    'شبه مشغول',
    'في استراحة',
    'غير متصل',
    'في جولة',
    'خارج الخدمة',
    'في توصيل',
];

const assignCourierSchema = z.object({
    userId: z.union([z.number().int().positive(), z.string().min(1).max(128)]),
    supervisorId: z.union([z.number().int().positive(), z.string().min(1).max(128)]),
    action: z.enum(['add', 'remove'])
}).strict();

const updateAvailabilitySchema = z.object({
    isAvailable: z.boolean()
}).strict();

const updateCourierStatusSchema = z.object({
    courierStatus: z.enum(ALLOWED_COURIER_STATUSES, {
        errorMap: () => ({ message: 'حالة المندوب غير صالحة' })
    })
}).strict();

const updateProfileSchema = z.object({
    name_ar: z.string().min(2).max(100).optional(),
    username: z.string().min(3).max(50).optional(),
    email: z.string().email().max(150).optional(),
    phone: z.string().min(8).max(20).optional(),
    avatar: z.string().max(3_000_000).optional().nullable(),
    oldPassword: z.string().max(128).optional(),
    newPassword: z.string()
        .min(8, 'كلمة المرور يجب أن تكون 8 أحرف على الأقل')
        .max(128)
        .regex(/[A-Z]/, 'يجب أن تحتوي على حرف كابيتال واحد على الأقل')
        .regex(/[a-z]/, 'يجب أن تحتوي على حرف صغير واحد على الأقل')
        .regex(/[0-9]/, 'يجب أن تحتوي على رقم واحد على الأقل')
        .regex(/[^A-Za-z0-9]/, 'يجب أن تحتوي على رمز أو علامة خاصة واحدة على الأقل')
        .optional(),
    cash_number: z.string().max(50).optional().nullable(),
    instapay_account: z.string().max(100).optional().nullable()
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
    assignCourierSchema,
    updateAvailabilitySchema,
    updateCourierStatusSchema,
    updateProfileSchema,
    validate
};
