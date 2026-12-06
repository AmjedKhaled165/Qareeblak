const { z } = require('zod');

const offerSchema = z.object({
    type: z.enum(['discount', 'bundle', 'percentage', 'fixed', 'free_delivery']).or(z.string().max(40)),
    discountPercent: z.number().min(0).max(100).optional().nullable(),
    bundleCount: z.number().int().min(1).max(100).optional().nullable(),
    bundleFreeCount: z.number().int().min(1).max(100).optional().nullable(),
    endDate: z.string().max(64).optional().nullable()
});

const createServiceSchema = z.object({
    providerId: z.union([z.string().max(128), z.number().int().positive()]).optional().nullable(),
    name: z.string().trim().min(1, 'اسم الخدمة مطلوب').max(150),
    description: z.string().max(1000).optional().nullable(),
    price: z.coerce.number().nonnegative().max(1_000_000),
    image: z.string().max(3_000_000).optional().nullable(),
    offer: offerSchema.optional().nullable()
});

const updateServiceSchema = createServiceSchema.partial();

const validate = (schema, target = 'body') => (req, res, next) => {
    try {
        req[target] = schema.parse(req[target]);
        next();
    } catch (error) {
        return res.status(400).json({ success: false, error: 'بيانات غير صالحة', details: error.issues || error.errors || [] });
    }
};

module.exports = {
    createServiceSchema,
    updateServiceSchema,
    validate
};
