const { z } = require('zod');

const addReviewSchema = z.object({
    userName: z.string().max(100).optional().default('مجهول'),
    rating: z.number().min(1).max(5, 'التقييم يجب أن يكون بين 1 و 5'),
    comment: z.string().max(1000).optional()
});

const updateProviderProfileSchema = z.object({
    name: z.string().min(2).max(150).optional(),
    category: z.string().max(100).optional(),
    location: z.string().max(255).optional(),
    phone: z.string().min(8).max(20).optional(),
    email: z.string().email().max(150).optional(),
    bio: z.string().max(2000).optional().nullable(),
    workingHours: z.any().optional(),
    working_hours: z.any().optional(),
    avatar: z.string().max(3_000_000).optional().nullable(),
    cover_photo: z.string().max(3_000_000).optional().nullable(),
    coverImage: z.string().max(3_000_000).optional().nullable(),
    isAvailable: z.boolean().optional(),
    is_available: z.boolean().optional(),
    latitude: z.coerce.number().min(-90).max(90).optional().nullable(),
    longitude: z.coerce.number().min(-180).max(180).optional().nullable(),
}).passthrough();

const updateProviderStatusSchema = z.object({
    isAvailable: z.boolean().optional(),
    is_available: z.boolean().optional(),
    status: z.string().max(50).optional(),
}).refine((v) => v.isAvailable !== undefined || v.is_available !== undefined || v.status !== undefined, {
    message: 'الحالة مطلوبة'
});

const validate = (schema, target = 'body') => (req, res, next) => {
    try {
        req[target] = schema.parse(req[target]);
        next();
    } catch (error) {
        return res.status(400).json({ success: false, error: 'بيانات غير صالحة', details: error.issues || error.errors || [] });
    }
};

module.exports = {
    addReviewSchema,
    updateProviderProfileSchema,
    updateProviderStatusSchema,
    validate
};
