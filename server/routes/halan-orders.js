const express = require('express');
const router = express.Router();
const jwt = require('jsonwebtoken');

// Middleware
const { authLimiter } = require('../middleware/security');
const deliveryController = require('../controllers/delivery.controller');
const {
    validate,
    createDeliveryOrderSchema,
    updateDeliveryOrderSchema,
    statusUpdateSchema,
    assignCourierSchema,
    updateOrderMetaSchema,
    courierPricingSchema,
    customerOrdersLookupSchema,
    customerRemoveItemSchema,
    customerAddItemsBulkSchema
} = require('../validations/delivery.validation');

const { verifyToken, optionalAuth, isPartnerOrAdmin, isSupervisorOrHigher } = require('../middleware/auth');

// Public customer tracking endpoints (phone/user/code based)
router.get('/track/by-code/:code', deliveryController.trackOrderByCode);
router.post('/customer-orders', authLimiter, optionalAuth, validate(customerOrdersLookupSchema), deliveryController.getCustomerOrdersPublic);
router.get('/track/:id', optionalAuth, deliveryController.trackOrderPublic);
router.post('/:id/customer-cancel', optionalAuth, deliveryController.customerCancel);
router.post('/:id/customer-remove-item', optionalAuth, validate(customerRemoveItemSchema), deliveryController.customerRemoveItem);
router.post('/:id/customer-add-items-bulk', optionalAuth, validate(customerAddItemsBulkSchema), deliveryController.customerAddItemsBulk);

router.use(verifyToken);

const allowPartnerAdminOrProvider = (req, res, next) => {
    const type = String(req.user?.user_type || '').toLowerCase();
    const allowed = [
        'partner_owner',
        'partner_supervisor',
        'partner_courier',
        'courier',
        'admin',
        'owner',
        'provider',
    ];
    if (!req.user || !allowed.includes(type)) {
        return res.status(403).json({ error: 'غير مصرح' });
    }
    next();
};

// Get All Orders (Filtered by Role inside Controller/Service)
router.get('/', isPartnerOrAdmin, deliveryController.getOrders);

// Courier history for stats dashboard
router.get('/courier/history', isPartnerOrAdmin, deliveryController.getCourierHistory);

// Track/Get Single Order (Providers may inspect orders linked to their own bookings)
router.get('/:id', allowPartnerAdminOrProvider, deliveryController.getOrder);

router.use(isPartnerOrAdmin);

// Create New Order (Supports Normal & Split Mode)
router.post('/', validate(createDeliveryOrderSchema), deliveryController.createOrder);

// Update Generic Fields (controller enforces courier field restrictions vs supervisor/owner full edit)
router.put('/:id', validate(updateDeliveryOrderSchema), deliveryController.updateOrder);

// Auto-Assign Courier
router.post('/:id/auto-assign', isSupervisorOrHigher, deliveryController.autoAssign);

// Publish ready order to courier pool
router.post('/:id/publish', isSupervisorOrHigher, deliveryController.publishOrder);

// Manual Assign Courier (Owner/Supervisor)
router.patch('/:id/assign-courier', isSupervisorOrHigher, validate(assignCourierSchema), deliveryController.assignCourier);

// Courier updates delivery fee and notes
router.patch('/:id/courier-pricing', validate(courierPricingSchema), deliveryController.updateCourierPricing);

// Owner-only metadata updates (source/supervisor)
router.patch('/:id/meta', validate(updateOrderMetaSchema), deliveryController.updateOrderMeta);

// Update Status (Generic)
router.patch('/:id/status', validate(statusUpdateSchema), deliveryController.updateStatus);

// Soft Delete
router.delete('/:id', isSupervisorOrHigher, deliveryController.softDelete);

module.exports = router;
