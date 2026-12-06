const express = require('express');
const router = express.Router();
const userController = require('../controllers/halan_user.controller');
const { verifyToken, isPartnerOrAdmin, isPartnerOwnerOrAdmin, isSupervisorOrHigher } = require('../middleware/auth');
const {
    validate,
    assignCourierSchema,
    updateAvailabilitySchema,
    updateCourierStatusSchema,
    updateProfileSchema
} = require('../validations/halan_user.validation');

router.use(verifyToken);
router.use(isPartnerOrAdmin);

router.get('/', isSupervisorOrHigher, userController.getUsers);
router.get('/sessions', isSupervisorOrHigher, userController.getDailySessions);
router.get('/:id', userController.getUser);
router.post('/assign', isPartnerOwnerOrAdmin, validate(assignCourierSchema), userController.assignCourier);
router.patch('/:id/availability', validate(updateAvailabilitySchema), userController.updateAvailability);
router.patch('/:id/courier-status', validate(updateCourierStatusSchema), userController.updateCourierStatus);
router.put('/:id', validate(updateProfileSchema), userController.updateProfile);
router.post('/start-session', userController.startDailySession);
router.delete('/:id', isPartnerOwnerOrAdmin, userController.deleteUser);

module.exports = router;
