const chatService = require('../services/chat.service');
const chatRepo = require('../repositories/chat.repository');
const pool = require('../db');
const catchAsync = require('../utils/catchAsync');
const AppError = require('../utils/appError');
const logger = require('../utils/logger');
const { encodeEntityId, decodeEntityId } = require('../utils/obfuscate');

exports.startConsultation = catchAsync(async (req, res, next) => {
    const { providerId: rawProviderId } = req.body;
    const { decodeEntityId } = require('../utils/obfuscate');
    
    let providerId = decodeEntityId('provider', String(rawProviderId)) || String(rawProviderId);
    
    // Legacy support: strip any 'P' or 'p' prefixes, etc., and convert to Number
    if (typeof providerId === 'string' && providerId.toUpperCase().startsWith('P')) {
        providerId = providerId.slice(1);
    }
    
    providerId = parseInt(providerId, 10);

    if (isNaN(providerId) || providerId <= 0) {
        throw new AppError('معرف مقدم الخدمة غير صالح', 400);
    }

    const customerId = req.user.id; // From verifyToken

    const result = await chatService.startConsultation(customerId, providerId);

    logger.info(`Consultation started: ${result.consultationId} by user ${customerId}`);
    res.status(200).json({ success: true, ...result });
});

exports.getMessages = catchAsync(async (req, res, next) => {
    const { consultationId } = req.params;
    const { limit = 50, lastId = null } = req.query; // lastId بدل offset
    const userId = req.user.id;

    const safeLimit = Math.min(Math.max(parseInt(limit, 10) || 50, 1), 100);
    const { messages, consultation, nextLastId, hasMore } = await chatService.getMessages(
        consultationId,
        userId,
        safeLimit,
        lastId ? parseInt(lastId, 10) : null
    );

    res.status(200).json({ success: true, messages, consultation, nextLastId, hasMore });
});

exports.sendMessage = catchAsync(async (req, res, next) => {
    const { consultationId } = req.params;
    const userId = req.user.id;
    const io = req.app.get('io');

    const savedMessage = await chatService.sendMessage(consultationId, userId, { ...req.body, io });

    if (io) {
        const canonicalCid = decodeEntityId('consultation', consultationId) || consultationId;
        io.to(`chat-${canonicalCid}`).emit('new-message', savedMessage);
    }

    res.status(200).json({ success: true, message: savedMessage });
});

exports.uploadImage = catchAsync(async (req, res, next) => {
    const { consultationId } = req.params;
    const userId = req.user.id;
    const { senderType } = req.body;

    if (!req.file) {
        return res.status(400).json({ success: false, error: 'لم يتم تحميل أي صورة' });
    }

    // Cloudinary (memoryStorage path), S3 (multerS3 path), or local disk fallback (dev)
    const imageUrl = req.file.cloudinaryUrl
        ? req.file.cloudinaryUrl
        : req.file.location
        ? req.file.location
        : `/uploads/chat/${req.file.filename}`;

    const io = req.app.get('io');
    const savedMessage = await chatService.sendMessage(consultationId, userId, {
        senderType: senderType || 'customer',
        imageUrl,
        io
    });

    if (io) {
        const canonicalCid = decodeEntityId('consultation', consultationId) || consultationId;
        io.to(`chat-${canonicalCid}`).emit('new-message', savedMessage);
    }

    res.status(200).json({ success: true, message: savedMessage });
});

exports.markAsRead = catchAsync(async (req, res, next) => {
    const { consultationId } = req.params;
    const userId = req.user.id;

    const { markedCount, messageIds } = await chatService.markMessagesAsRead(consultationId, userId);

    const io = req.app.get('io');
    if (io && markedCount > 0) {
        const canonicalCid = decodeEntityId('consultation', consultationId) || consultationId;
        io.to(`chat-${canonicalCid}`).emit('messages-read', {
            consultationId: canonicalCid,
            readBy: userId,
            messageIds
        });
    }

    res.status(200).json({ success: true, markedCount });
});

exports.sendQuote = catchAsync(async (req, res, next) => {
    const { consultationId } = req.params;
    const userId = req.user.id;

    const savedMessage = await chatService.sendOrderQuote(consultationId, userId, req.body);

    const io = req.app.get('io');
    if (io) {
        const canonicalCid = decodeEntityId('consultation', consultationId) || consultationId;
        io.to(`chat-${canonicalCid}`).emit('new-message', savedMessage);
    }

    res.status(200).json({ success: true, message: savedMessage });
});

exports.acceptQuote = catchAsync(async (req, res, next) => {
    const { consultationId } = req.params;
    const userId = req.user.id;

    const { booking, sysMsg } = await chatService.acceptQuote(consultationId, userId, req.body);

    const io = req.app.get('io');
    if (io) {
        const canonicalCid = decodeEntityId('consultation', consultationId) || consultationId;
        io.to(`chat-${canonicalCid}`).emit('new-message', sysMsg);
        const enrichedBooking = {
            ...booking,
            encodedProviderId: booking?.provider_id ? encodeEntityId('provider', booking.provider_id) : undefined,
        };
        io.emit('new-booking', enrichedBooking);
        io.emit('new_booking', enrichedBooking);
    }

    res.status(201).json({ success: true, booking, message: 'تم إنشاء الطلب بنجاح' });
});

exports.getProviderConsultations = catchAsync(async (req, res, next) => {
    const { providerId: rawProviderId } = req.params;
    const { status, limit = 20, lastId = null } = req.query; // cursor-based

    const { decodeEntityId } = require('../utils/obfuscate');
    let providerId = decodeEntityId('provider', String(rawProviderId)) || String(rawProviderId);
    
    // Legacy support
    if (typeof providerId === 'string' && providerId.toUpperCase().startsWith('P')) {
        providerId = providerId.slice(1);
    }
    providerId = parseInt(providerId, 10);

    if (isNaN(providerId) || providerId <= 0) {
        throw new AppError('معرف مقدم الخدمة غير صالح', 400);
    }

    // Security check: only the owner of this provider can view their consultations
    const check = await pool.query('SELECT user_id FROM providers WHERE id = $1', [providerId]);
    if (!check.rows.length || (String(check.rows[0].user_id) !== String(req.user.id) && req.user.user_type !== 'admin')) {
        throw new AppError('غير مصرح لك بالوصول لقائمة محادثات هذا المزود', 403);
    }

    const consultations = await chatRepo.getProviderConsultations(
        providerId, status, parseInt(limit), lastId ? parseInt(lastId) : null
    );

    res.status(200).json({
        success: true,
        consultations,
        nextLastId: consultations.length > 0 ? consultations[consultations.length - 1].id : null,
        hasMore: consultations.length === parseInt(limit)
    });
});
