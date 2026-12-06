import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Individual line item inside a consultation price quote.
@immutable
class QuoteItemModel {
  const QuoteItemModel({
    required this.name,
    required this.price,
    this.quantity = 1,
  });

  final String name;
  final double price;
  final int quantity;

  factory QuoteItemModel.fromJson(Map<String, dynamic> json) {
    return QuoteItemModel(
      name: (json['name'] ?? json['serviceName'] ?? '').toString(),
      price: (json['price'] as num?)?.toDouble() ??
          double.tryParse('${json['price'] ?? 0}') ??
          0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'price': price,
        if (quantity != 1) 'quantity': quantity,
      };
}

/// Structured representation of both REST `order_quote` JSON messages
/// and Socket `OFFER_PAYLOAD:{...}` (`SERVICE_OFFER`) messages.
@immutable
class QuoteDataModel {
  const QuoteDataModel({
    required this.items,
    required this.totalPrice,
    required this.status,
    this.bookingId,
    this.appointmentDate,
    this.appointmentTime,
    this.appointmentType,
    this.notes,
    this.isServiceOfferFormat = false,
    this.rawOfferPayload,
  });

  final List<QuoteItemModel> items;
  final double totalPrice;
  final String status; // 'pending' | 'accepted'
  final String? bookingId;
  final String? appointmentDate;
  final String? appointmentTime;
  final String? appointmentType;
  final String? notes;
  final bool isServiceOfferFormat;
  final Map<String, dynamic>? rawOfferPayload;

  bool get isAccepted => status.toLowerCase() == 'accepted';
  bool get isCarService =>
      appointmentType == 'car_service' ||
      (appointmentDate != null && appointmentDate!.trim().isNotEmpty);

  QuoteDataModel copyWith({
    List<QuoteItemModel>? items,
    double? totalPrice,
    String? status,
    String? bookingId,
    String? appointmentDate,
    String? appointmentTime,
    String? appointmentType,
    String? notes,
    bool? isServiceOfferFormat,
    Map<String, dynamic>? rawOfferPayload,
  }) {
    return QuoteDataModel(
      items: items ?? this.items,
      totalPrice: totalPrice ?? this.totalPrice,
      status: status ?? this.status,
      bookingId: bookingId ?? this.bookingId,
      appointmentDate: appointmentDate ?? this.appointmentDate,
      appointmentTime: appointmentTime ?? this.appointmentTime,
      appointmentType: appointmentType ?? this.appointmentType,
      notes: notes ?? this.notes,
      isServiceOfferFormat: isServiceOfferFormat ?? this.isServiceOfferFormat,
      rawOfferPayload: rawOfferPayload ?? this.rawOfferPayload,
    );
  }

  /// Attempts to parse a quote from either `order_quote` JSON or `OFFER_PAYLOAD:{...}`.
  static QuoteDataModel? tryParseMessage(
    String? rawMessage,
    String messageType,
  ) {
    if (rawMessage == null || rawMessage.trim().isEmpty) return null;
    final trimmed = rawMessage.trim();

    if (trimmed.startsWith('OFFER_PAYLOAD:')) {
      final jsonStr = trimmed.substring('OFFER_PAYLOAD:'.length).trim();
      try {
        final decoded = jsonDecode(jsonStr);
        if (decoded is! Map) return null;
        final map = Map<String, dynamic>.from(decoded);
        final price = (map['estimatedPrice'] as num?)?.toDouble() ??
            double.tryParse('${map['estimatedPrice'] ?? 0}') ??
            0;
        final serviceName =
            (map['serviceName'] ?? 'عرض خدمة').toString().trim();
        final rawStatus = (map['status'] ?? 'PENDING').toString().toLowerCase();
        return QuoteDataModel(
          items: [QuoteItemModel(name: serviceName, price: price)],
          totalPrice: price,
          status: rawStatus == 'accepted' ? 'accepted' : 'pending',
          bookingId: map['bookingId']?.toString(),
          appointmentDate: map['appointmentDate']?.toString(),
          appointmentTime: map['appointmentTime']?.toString(),
          appointmentType: map['appointmentType']?.toString(),
          notes: map['notes']?.toString(),
          isServiceOfferFormat: true,
          rawOfferPayload: map,
        );
      } catch (_) {
        return null;
      }
    }

    if (messageType == 'order_quote' || trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is! Map) return null;
        final map = Map<String, dynamic>.from(decoded);
        if (map['type'] == 'SERVICE_OFFER') {
          final price = (map['estimatedPrice'] as num?)?.toDouble() ??
              double.tryParse('${map['estimatedPrice'] ?? 0}') ??
              0;
          final serviceName =
              (map['serviceName'] ?? 'عرض خدمة').toString().trim();
          final rawStatus =
              (map['status'] ?? 'PENDING').toString().toLowerCase();
          return QuoteDataModel(
            items: [QuoteItemModel(name: serviceName, price: price)],
            totalPrice: price,
            status: rawStatus == 'accepted' ? 'accepted' : 'pending',
            bookingId: map['bookingId']?.toString(),
            appointmentDate: map['appointmentDate']?.toString(),
            appointmentTime: map['appointmentTime']?.toString(),
            appointmentType: map['appointmentType']?.toString(),
            notes: map['notes']?.toString(),
            isServiceOfferFormat: true,
            rawOfferPayload: map,
          );
        }

        if (!map.containsKey('items') && !map.containsKey('totalPrice')) {
          return null;
        }
        final rawItems = (map['items'] as List?) ?? const [];
        final items = rawItems
            .whereType<Map>()
            .map((e) => QuoteItemModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        final computedTotal = items.fold<double>(
          0,
          (sum, item) => sum + (item.price * item.quantity),
        );
        final total = (map['totalPrice'] as num?)?.toDouble() ??
            (map['total'] as num?)?.toDouble() ??
            double.tryParse('${map['totalPrice'] ?? map['total'] ?? ''}') ??
            computedTotal;
        final status = (map['status'] ?? 'pending').toString().toLowerCase();

        return QuoteDataModel(
          items: items,
          totalPrice: total,
          status: status == 'accepted' ? 'accepted' : 'pending',
          bookingId: map['bookingId']?.toString(),
          appointmentDate: map['appointmentDate']?.toString(),
          appointmentTime: map['appointmentTime']?.toString(),
          appointmentType: map['appointmentType']?.toString(),
          notes: map['notes']?.toString(),
        );
      } catch (_) {
        return null;
      }
    }

    return null;
  }
}

/// Chat message within a customer <-> provider consultation.
@immutable
class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.consultationId,
    this.senderId,
    required this.senderType,
    this.senderName,
    this.message,
    this.imageUrl,
    this.messageType = 'text',
    this.isRead = false,
    required this.createdAt,
    this.isOptimistic = false,
    this.disintermediationWarning = false,
  });

  final int id;
  final String consultationId;
  final String? senderId;
  final String senderType; // 'customer' | 'pharmacist' | 'provider' | 'system'
  final String? senderName;
  final String? message;
  final String? imageUrl;
  final String messageType; // 'text' | 'image' | 'order_quote' | 'system'
  final bool isRead;
  final DateTime createdAt;
  final bool isOptimistic;
  final bool disintermediationWarning;

  QuoteDataModel? get parsedQuote =>
      QuoteDataModel.tryParseMessage(message, messageType);

  bool get isSystem => messageType == 'system' || senderType == 'system';
  bool get isFromCustomer => !isSystem && senderType == 'customer';
  bool get isFromProvider =>
      !isSystem &&
      (senderType == 'pharmacist' || senderType == 'provider');

  ChatMessageModel copyWith({
    int? id,
    String? consultationId,
    String? senderId,
    String? senderType,
    String? senderName,
    String? message,
    String? imageUrl,
    String? messageType,
    bool? isRead,
    DateTime? createdAt,
    bool? isOptimistic,
    bool? disintermediationWarning,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      consultationId: consultationId ?? this.consultationId,
      senderId: senderId ?? this.senderId,
      senderType: senderType ?? this.senderType,
      senderName: senderName ?? this.senderName,
      message: message ?? this.message,
      imageUrl: imageUrl ?? this.imageUrl,
      messageType: messageType ?? this.messageType,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
      isOptimistic: isOptimistic ?? this.isOptimistic,
      disintermediationWarning:
          disintermediationWarning ?? this.disintermediationWarning,
    );
  }

  factory ChatMessageModel.fromJson(
    Map<String, dynamic> json, {
    String fallbackConsultationId = '',
  }) {
    final rawId = json['id'];
    final id = rawId is int
        ? rawId
        : int.tryParse('$rawId') ?? DateTime.now().millisecondsSinceEpoch;
    final rawCreated = (json['created_at'] ?? json['createdAt'])?.toString();
    final createdAt =
        rawCreated != null ? (DateTime.tryParse(rawCreated) ?? DateTime.now()) : DateTime.now();

    final rawMsg = json['message']?.toString();
    final msgType = (json['message_type'] ?? json['messageType'] ?? 'text')
        .toString()
        .trim();

    return ChatMessageModel(
      id: id,
      consultationId: (json['consultation_id'] ??
              json['consultationId'] ??
              fallbackConsultationId)
          .toString(),
      senderId: (json['sender_id'] ?? json['senderId'])?.toString(),
      senderType: (json['sender_type'] ?? json['senderType'] ?? 'customer')
          .toString()
          .trim(),
      senderName: (json['sender_name'] ?? json['senderName'])?.toString(),
      message: rawMsg,
      imageUrl: (json['image_url'] ?? json['imageUrl'])?.toString(),
      messageType: msgType.isEmpty ? 'text' : msgType,
      isRead: json['is_read'] == true || json['isRead'] == true,
      createdAt: createdAt,
      disintermediationWarning: json['disintermediation_warning'] == true,
    );
  }
}

/// Consultation thread metadata used across chat room headers and provider inbox.
@immutable
class ConsultationModel {
  const ConsultationModel({
    required this.id,
    required this.customerId,
    required this.providerId,
    this.customerName,
    this.customerPhone,
    this.providerName,
    this.providerCategory,
    this.status = 'active',
    this.bookingId,
    this.unreadCount = 0,
    this.lastMessage,
    this.updatedAt,
  });

  final String id;
  final String customerId;
  final String providerId;
  final String? customerName;
  final String? customerPhone;
  final String? providerName;
  final String? providerCategory;
  final String status;
  final String? bookingId;
  final int unreadCount;
  final String? lastMessage;
  final DateTime? updatedAt;

  factory ConsultationModel.fromJson(Map<String, dynamic> json) {
    final rawUpdated =
        (json['updated_at'] ?? json['updatedAt'] ?? json['created_at'])
            ?.toString();
    return ConsultationModel(
      id: (json['id'] ?? json['consultationId'] ?? '').toString(),
      customerId: (json['customer_id'] ?? json['customerId'] ?? '').toString(),
      providerId: (json['provider_id'] ?? json['providerId'] ?? '').toString(),
      customerName:
          (json['customer_name'] ?? json['customerName'])?.toString(),
      customerPhone:
          (json['customer_phone'] ?? json['customerPhone'])?.toString(),
      providerName:
          (json['provider_name'] ?? json['providerName'])?.toString(),
      providerCategory:
          (json['provider_category'] ?? json['providerCategory'])?.toString(),
      status: (json['status'] ?? 'active').toString(),
      bookingId: (json['booking_id'] ?? json['bookingId'])?.toString(),
      unreadCount: (json['unread_count'] as num?)?.toInt() ??
          int.tryParse('${json['unread_count'] ?? 0}') ??
          0,
      lastMessage: (json['last_message'] ?? json['lastMessage'])?.toString(),
      updatedAt: rawUpdated != null ? DateTime.tryParse(rawUpdated) : null,
    );
  }
}

/// Cursor-paginated messages response from `GET /chat/:consultationId`.
@immutable
class ChatMessagesPage {
  const ChatMessagesPage({
    required this.messages,
    this.consultation,
    this.nextLastId,
    this.hasMore = false,
  });

  final List<ChatMessageModel> messages;
  final ConsultationModel? consultation;
  final int? nextLastId;
  final bool hasMore;
}

/// Response from `POST /chat/start`.
@immutable
class StartConsultationResult {
  const StartConsultationResult({
    required this.consultationId,
    this.isExisting = false,
  });

  final String consultationId;
  final bool isExisting;
}

/// Response from `POST /chat/:consultationId/accept-quote`.
@immutable
class AcceptQuoteResult {
  const AcceptQuoteResult({
    this.bookingId,
    this.message = 'تم إنشاء الطلب بنجاح',
    this.systemMessage,
  });

  final String? bookingId;
  final String message;
  final ChatMessageModel? systemMessage;
}
