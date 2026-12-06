const { z } = require('zod');

const flexibleIdSchema = z.preprocess((value) => {
    if (typeof value === 'string') {
        const trimmed = value.trim();
        if (!trimmed) return undefined;
        const parsed = Number(trimmed);
        return Number.isFinite(parsed) ? parsed : trimmed;
    }
    if (value === null) return undefined;
    return value;
}, z.union([z.number().int().positive(), z.string()]).optional());

const deliveryItemSchema = z.object({
    name: z.string().min(1, 'اسم المنتج مطلوب'),
    price: z.coerce.number().nonnegative('السعر يجب أن يكون رقماً موجباً'),
    quantity: z.coerce.number().int().positive('الكمية يجب أن تكون رقماً موجباً'),
    providerId: flexibleIdSchema,
    providerName: z.string().optional()
});

const createDeliveryOrderSchema = z.object({
    customerName: z.string().min(1, 'اسم العميل مطلوب'),
    customerPhone: z.string().min(10, 'رقم الهاتف غير صحيح'),
    pickupAddress: z.string().optional().default('المحل / المخزن'),
    deliveryAddress: z.string().min(1, 'عنوان التوصيل مطلوب'),
    pickupLat: z.number().optional().nullable(),
    pickupLng: z.number().optional().nullable(),
    deliveryLat: z.number().optional().nullable(),
    deliveryLng: z.number().optional().nullable(),
    courierId: flexibleIdSchema,
    customerId: flexibleIdSchema,
    autoAssign: z.boolean().optional().default(false),
    notes: z.string().optional().nullable(),
    deliveryFee: z.number().nonnegative().optional().default(0),
    items: z.array(deliveryItemSchema).optional(),
    products: z.array(deliveryItemSchema).optional(), // Support legacy naming
    source: z.string().optional().default('manual'),
    orderType: z.enum(['app', 'manual']).optional()
});

const updateDeliveryOrderSchema = createDeliveryOrderSchema.partial().extend({
    status: z.enum(['pending', 'ready_for_pickup', 'assigned', 'picked_up', 'in_transit', 'delivered', 'cancelled']).optional(),
    customer_name: z.string().min(1).max(150).optional(),
    customer_phone: z.string().min(8).max(25).optional(),
    pickup_address: z.string().max(300).optional().nullable(),
    delivery_address: z.string().min(1).max(300).optional(),
    delivery_fee: z.coerce.number().nonnegative().optional(),
    courier_id: flexibleIdSchema,
    courier_name: z.string().max(150).optional().nullable(),
    supervisor_id: flexibleIdSchema,
    order_type: z.enum(['app', 'manual']).optional(),
    items: z.union([z.array(deliveryItemSchema), z.string()]).optional(),
});

const statusUpdateSchema = z.object({
    status: z.enum(['pending', 'ready_for_pickup', 'assigned', 'picked_up', 'in_transit', 'delivered', 'cancelled']),
    notes: z.string().optional(),
    latitude: z.number().optional(),
    longitude: z.number().optional()
});

const normalizeSource = (value) => {
    if (value == null) return value;
    const text = String(value).trim().toLowerCase();
    if (!text) return undefined;
    if (text.includes('qareeblak') || text.includes('قريبلك')) return 'qareeblak';
    if (text.includes('manual') || text.includes('يدوي')) return 'manual';
    if (text.includes('whatsapp') || text.includes('واتس') || text.includes('وتس')) return 'whatsapp';
    if (text.includes('maintenance') || text.includes('صيانة')) return 'maintenance';
    return text;
};

const assignCourierSchema = z.object({
    courierId: flexibleIdSchema,
    courier_id: flexibleIdSchema,
    notes: z.string().optional()
}).transform((val) => ({
    courierId: val.courierId ?? val.courier_id,
    notes: val.notes
})).refine((val) => (typeof val.courierId === 'number' || typeof val.courierId === 'string') && val.courierId !== '', {
    message: 'معرف المندوب مطلوب'
});

const updateOrderMetaSchema = z.object({
    supervisor_id: flexibleIdSchema,
    source: z.preprocess(normalizeSource, z.enum(['qareeblak', 'manual', 'whatsapp', 'maintenance'])).optional()
}).refine((val) => Object.keys(val).length > 0, {
    message: 'يجب إرسال حقل واحد على الأقل للتحديث'
});

const courierPricingItemSchema = z.object({
    id: flexibleIdSchema,
    name: z.string().min(1).max(200).optional(),
    product_name: z.string().min(1).max(200).optional(),
    price: z.coerce.number().nonnegative().optional(),
    unit_price: z.coerce.number().nonnegative().optional(),
    quantity: z.coerce.number().int().min(1).max(100).optional().default(1),
    providerId: flexibleIdSchema,
    providerName: z.string().max(150).optional(),
    notes: z.string().max(500).optional(),
}).passthrough();

const courierPricingSchema = z.object({
    deliveryFee: z.coerce.number().nonnegative('رسوم التوصيل يجب أن تكون رقماً موجباً'),
    notes: z.string().max(1000).optional(),
    items: z.array(courierPricingItemSchema).min(1).max(50).optional()
});

const customerOrdersLookupSchema = z.object({
    phone: z.string().max(30).optional().nullable(),
    userId: z.union([z.number().int().positive(), z.string().min(1).max(128)]).optional().nullable(),
});

const customerRemoveItemSchema = z.object({
    bookingId: z.union([z.number().int().positive(), z.string().min(1).max(128)]).optional().nullable(),
    itemIndex: z.coerce.number().int().min(0).max(200),
    quantityToRemove: z.coerce.number().int().min(1).max(100).optional().nullable(),
});

const customerAddItemsBulkSchema = z.object({
    providerId: flexibleIdSchema,
    items: z.array(z.object({
        id: z.union([z.number().int().positive(), z.string().min(1).max(64)]),
        name: z.string().min(1).max(200).optional(),
        product_name: z.string().min(1).max(200).optional(),
        quantity: z.coerce.number().int().min(1).max(100).optional().default(1),
        notes: z.string().max(500).optional().nullable(),
        providerId: flexibleIdSchema,
        providerName: z.string().max(150).optional(),
    })).min(1, 'يجب إضافة منتج واحد على الأقل').max(30),
});

const validate = (schema, target = 'body') => (req, res, next) => {
    try {
        req[target] = schema.parse(req[target]);
        next();
    } catch (error) {
        const issues = error.issues || error.errors || [];
        console.error("Delivery validation failed:", JSON.stringify(issues, null, 2));
        const messages = issues.map(e => e.message).join(', ');
        return res.status(400).json({ success: false, error: messages || 'بيانات غير صالحة', details: issues });
    }
};

module.exports = {
    createDeliveryOrderSchema,
    updateDeliveryOrderSchema,
    statusUpdateSchema,
    assignCourierSchema,
    updateOrderMetaSchema,
    courierPricingSchema,
    customerOrdersLookupSchema,
    customerRemoveItemSchema,
    customerAddItemsBulkSchema,
    validate
};
