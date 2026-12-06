const express = require('express');
const router = express.Router();
const { z } = require('zod');
const { verifyToken, isPartnerOrAdmin, isPartnerOwnerOrAdmin } = require('../middleware/auth');
const { validate } = require('../validations/delivery.validation');
const productController = require('../controllers/halan_product.controller');

const createHalanProductSchema = z.object({
    name: z.string().trim().min(1, 'اسم المنتج مطلوب').max(150)
}).strict();

router.use(verifyToken);
router.use(isPartnerOrAdmin);

router.get('/', productController.getAll);
router.post('/', isPartnerOwnerOrAdmin, validate(createHalanProductSchema), productController.create);
router.delete('/:id', isPartnerOwnerOrAdmin, productController.delete);

module.exports = router;
