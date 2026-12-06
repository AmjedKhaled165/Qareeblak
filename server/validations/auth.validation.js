const { z } = require('zod');

const strongPassword = z.string()
    .min(8, 'كلمة المرور يجب أن تكون 8 أحرف على الأقل')
    .regex(/[A-Z]/, 'يجب أن تحتوي على حرف كابيتال واحد على الأقل')
    .regex(/[a-z]/, 'يجب أن تحتوي على حرف صغير واحد على الأقل')
    .regex(/[0-9]/, 'يجب أن تحتوي على رقم واحد على الأقل')
    .regex(/[^A-Za-z0-9]/, 'يجب أن تحتوي على رمز أو علامة خاصة واحدة على الأقل');

const registerSchema = z.object({
    name: z.string()
        .min(5, 'يرجى كتابة الاسم ثنائياً على الأقل')
        .max(50)
        .regex(/^[\u0600-\u06FFa-zA-Z\s]+$/, 'الاسم يجب أن يحتوي على حروف فقط'),
    email: z.string().email('بريد إلكتروني غير صالح'),
    phone: z.string()
        .trim()
        .regex(/^\d{10,15}$/, 'رقم الهاتف يجب أن يكون من 10 إلى 15 رقم'),
    // Compatibility: frontend may still send userType.
    // We accept it to avoid 400, while backend service still forces "customer".
    userType: z.enum(['customer', 'provider', 'admin']).optional(),
    password: strongPassword,
    otp: z.string().min(1, 'رمز التحقق مطلوب').optional(),
}).strict();

const loginSchema = z.object({
    identifier: z.string().trim().optional(),
    email: z.string().trim().optional(),
    password: z.string().min(1, 'كلمة المرور مطلوبة'),
}).superRefine((data, ctx) => {
    const identifier = (data.identifier || data.email || '').trim();
    if (!identifier) {
        ctx.addIssue({
            code: z.ZodIssueCode.custom,
            path: ['identifier'],
            message: 'اسم المستخدم أو البريد الإلكتروني مطلوب'
        });
    }
}).transform((data) => ({
    identifier: (data.identifier || data.email || '').trim(),
    password: data.password
}));

const providerRequestSchema = z.object({
    name: z.string().min(3, 'اسم العلامة التجارية يجب أن يكون 3 حروف على الأقل'),
    email: z.string().email('بريد إلكتروني غير صالح'),
    password: strongPassword,
    phone: z.string().min(10, 'رقم الهاتف غير صحيح'),
    category: z.string().min(1, 'التصنيف مطلوب'),
    location: z.string().min(1, 'الموقع مطلوب'),
}).strict();

const safeImageRef = z.string().max(3_000_000, 'حجم الصورة كبير جداً').refine(
    (val) => {
        const trimmed = val.trim();
        return (
            trimmed === '' ||
            trimmed.startsWith('https://') ||
            trimmed.startsWith('http://') ||
            trimmed.startsWith('/') ||
            /^data:image\/(jpeg|jpg|png|webp);base64,[A-Za-z0-9+/=]+$/i.test(trimmed)
        );
    },
    'رابط أو صيغة الصورة غير صالحة'
);

const updateProfileSchema = z.object({
    name: z.string().min(3).max(50).optional(),
    email: z.string().email().optional(),
    phone: z.string().min(10).max(20).optional(),
    avatar: safeImageRef.optional().nullable(),
    cover_photo: safeImageRef.optional().nullable(),
    coverImage: safeImageRef.optional().nullable(),
    category: z.string().max(100).optional().nullable(),
    location: z.string().max(255).optional().nullable(),
    oldPassword: z.string().max(128).optional(),
    newPassword: z.string()
        .min(8, 'كلمة المرور الجديدة يجب أن تكون 8 أحرف على الأقل')
        .regex(/[A-Z]/, 'يجب أن تحتوي على حرف كابيتال واحد على الأقل')
        .regex(/[a-z]/, 'يجب أن تحتوي على حرف صغير واحد على الأقل')
        .regex(/[0-9]/, 'يجب أن تحتوي على رقم واحد على الأقل')
        .regex(/[^A-Za-z0-9]/, 'يجب أن تحتوي على رمز أو علامة خاصة واحدة على الأقل')
        .optional(),
}).strict();

const forgotPasswordSchema = z.object({
    email: z.string().email('بريد إلكتروني غير صالح'),
});

const resetPasswordSchema = z.object({
    email: z.string().email('بريد إلكتروني غير صالح').optional(),
    token: z.string().min(1, 'الرمز مطلوب').max(256),
    newPassword: strongPassword,
});

const validate = (schema, target = 'body') => (req, res, next) => {
    try {
        req[target] = schema.parse(req[target]);
        next();
    } catch (error) {
        const issues = Array.isArray(error?.issues)
            ? error.issues
            : (Array.isArray(error?.errors) ? error.errors : []);
        const errors = issues.length > 0
            ? issues.map((err) => err.message).join(', ')
            : 'بيانات غير صالحة';
        return res.status(400).json({ success: false, error: errors, details: issues });
    }
};

module.exports = {
    registerSchema,
    loginSchema,
    providerRequestSchema,
    updateProfileSchema,
    forgotPasswordSchema,
    resetPasswordSchema,
    validate
};
