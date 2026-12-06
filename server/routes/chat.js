// Chat Routes - Refactored for Enterprise Architecture
const express = require('express');
const router = express.Router();

// Middleware
const { verifyToken } = require('../middleware/auth');
const upload = require('../config/multer');
const { optimizeBuffer, uploadToAzureBlob, uploadToCloudinary } = require('../middleware/upload');
const { chatLimiter } = require('../middleware/security');

// Controllers
const chatController = require('../controllers/chat.controller');
const chatService = require('../services/chat.service');

// Validations
const {
    startConsultationSchema,
    sendMessageSchema,
    sendQuoteSchema,
    acceptQuoteSchema,
    validateParams,
    validate
} = require('../validations/chat.validation');

// All routes require Auth Verification (publicLimiter is mounted at /api)
router.use(verifyToken);

// Start or Retrieve Consultation
router.post('/start', validate(startConsultationSchema), chatController.startConsultation);

// Provider specific consultations dashboard
router.get('/dashboard/:providerId', chatController.getProviderConsultations);

// Get Messages (With Pagination parameter handling)
router.get('/:consultationId', validate(validateParams, 'params'), chatController.getMessages);

// Send Standard Message
router.post('/:consultationId/messages', chatLimiter, validate(validateParams, 'params'), validate(sendMessageSchema), chatController.sendMessage);

// Upload Image Message — verify consultation ownership BEFORE multer parses/writes buffers
router.post('/:consultationId/upload', chatLimiter, validate(validateParams, 'params'), (req, res, next) => chatService.verifyOwnershipMiddleware(req, res, next), upload.single('image'), optimizeBuffer, uploadToAzureBlob, uploadToCloudinary, chatController.uploadImage);

// Mark Messages As Read
router.put('/:consultationId/read', validate(validateParams, 'params'), chatController.markAsRead);

// Order Quote Feature (Pharmacist to Customer)
router.post('/:consultationId/quote', chatLimiter, validate(validateParams, 'params'), validate(sendQuoteSchema), chatController.sendQuote);

// Accept Order Quote (Customer)
router.post('/:consultationId/accept-quote', chatLimiter, validate(validateParams, 'params'), validate(acceptQuoteSchema), chatController.acceptQuote);

module.exports = router;
