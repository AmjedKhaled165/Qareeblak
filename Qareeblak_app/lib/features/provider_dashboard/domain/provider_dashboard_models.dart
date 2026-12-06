import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../explore/domain/category_utils.dart';
import '../../explore/domain/discovery_models.dart';

/// Category-adaptive appointments tab mode for a service provider.
enum ProviderAppointmentMode { none, doctor, playground, maintenance }

/// Resolves which Appointments UI mode a provider category uses.
ProviderAppointmentMode resolveAppointmentMode(String? category) {
  if (isDoctorProvider(category)) return ProviderAppointmentMode.doctor;
  if (isPlaygroundProvider(category)) return ProviderAppointmentMode.playground;
  if (isMaintenanceProvider(category)) {
    return ProviderAppointmentMode.maintenance;
  }
  return ProviderAppointmentMode.none;
}

/// Line item inside a standard booking or provider-initiated Halan delivery order.
@immutable
class HalanOrderItem {
  const HalanOrderItem({
    required this.name,
    required this.price,
    this.quantity = 1,
    this.freeQuantity = 0,
  });

  final String name;
  final double price;
  final int quantity;
  final int freeQuantity;

  double get lineTotal => price * quantity;

  factory HalanOrderItem.fromJson(Map<String, dynamic> json) {
    final qty = (json['quantity'] as num?)?.toInt() ??
        int.tryParse('${json['quantity'] ?? 1}') ??
        1;
    final price = (json['price'] as num?)?.toDouble() ??
        (json['unit_price'] as num?)?.toDouble() ??
        double.tryParse('${json['price'] ?? json['unit_price'] ?? 0}') ??
        0;
    final freeQty = (json['freeQuantity'] as num?)?.toInt() ??
        (json['free_quantity'] as num?)?.toInt() ??
        int.tryParse('${json['freeQuantity'] ?? json['free_quantity'] ?? 0}') ??
        0;

    return HalanOrderItem(
      name: (json['name'] ?? json['product_name'] ?? 'صنف').toString().trim(),
      price: price,
      quantity: qty <= 0 ? 1 : qty,
      freeQuantity: freeQty < 0 ? 0 : freeQty,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'price': price,
        'quantity': quantity,
        if (freeQuantity > 0) 'freeQuantity': freeQuantity,
      };
}

/// Null-safe service provider booking / delivery order model matching
/// `src/app/provider-dashboard/page.tsx` and `OrderDetailModal.tsx`.
@immutable
class ProviderBookingModel {
  const ProviderBookingModel({
    required this.id,
    this.displayId,
    this.userId,
    required this.userName,
    this.userPhone,
    required this.serviceName,
    required this.providerName,
    this.providerId,
    required this.status,
    this.date,
    this.details,
    this.items = const [],
    this.price = 0,
    this.halanOrderId,
    this.appointmentDate,
    this.appointmentType,
    this.lastUpdatedBy,
    this.courierName,
    this.courierPhone,
    this.isProviderInitiated = false,
  });

  final String id;
  final String? displayId;
  final String? userId;
  final String userName;
  final String? userPhone;
  final String serviceName;
  final String providerName;
  final String? providerId;
  final String status;
  final DateTime? date;
  final String? details;
  final List<HalanOrderItem> items;
  final double price;
  final String? halanOrderId;
  final DateTime? appointmentDate;
  final String? appointmentType;
  final String? lastUpdatedBy;
  final String? courierName;
  final String? courierPhone;
  final bool isProviderInitiated;

  /// Resolves price from explicit [price], item sum, or `الإجمالي: X` fallback.
  double get effectivePrice {
    if (price > 0) return price;
    if (items.isNotEmpty) {
      final sum = items.fold<double>(0, (acc, item) => acc + item.lineTotal);
      if (sum > 0) return sum;
    }
    if (details != null) {
      final match = RegExp(r'الإجمالي:\s*(\d+(?:\.\d+)?)').firstMatch(details!);
      if (match != null) {
        return double.tryParse(match.group(1) ?? '') ?? 0;
      }
    }
    return 0;
  }

  /// Customer phone extracted from [userPhone] or `details`.
  String? get extractedPhone {
    if (userPhone != null && userPhone!.trim().isNotEmpty) {
      return userPhone!.trim();
    }
    if (details == null) return null;
    final match = RegExp(r'الهاتف:\s*(01[0-9]{9})').firstMatch(details!);
    return match?.group(1);
  }

  /// Address extracted from `details`.
  String? get extractedAddress {
    if (details == null) return null;
    final match = RegExp(r'العنوان:\s*([^|]+)').firstMatch(details!);
    final raw = match?.group(1)?.trim();
    return (raw == null || raw.isEmpty) ? null : raw;
  }

  bool get isAppointment =>
      const {
        'maintenance',
        'medical',
        'playgrounds',
        'playground',
        'car_service',
      }.contains(appointmentType) ||
      (halanOrderId == null &&
          const {
            'pending_appointment',
            'provider_rescheduled',
            'customer_rescheduled',
          }.contains(status));

  bool get isPendingLike =>
      status == 'pending' ||
      status == 'pending_appointment' ||
      status == 'customer_rescheduled';

  bool get isArchived =>
      status == 'completed' || status == 'cancelled' || status == 'rejected';

  bool get isManualOrder => serviceName.contains('طلب يدوي');

  bool get canEditProviderOrder =>
      isProviderInitiated &&
      !isArchived &&
      status != 'delivering' &&
      status != 'delivered';

  ProviderBookingModel copyWith({
    String? id,
    String? displayId,
    String? userId,
    String? userName,
    String? userPhone,
    String? serviceName,
    String? providerName,
    String? providerId,
    String? status,
    DateTime? date,
    String? details,
    List<HalanOrderItem>? items,
    double? price,
    String? halanOrderId,
    DateTime? appointmentDate,
    String? appointmentType,
    String? lastUpdatedBy,
    String? courierName,
    String? courierPhone,
    bool? isProviderInitiated,
  }) {
    return ProviderBookingModel(
      id: id ?? this.id,
      displayId: displayId ?? this.displayId,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userPhone: userPhone ?? this.userPhone,
      serviceName: serviceName ?? this.serviceName,
      providerName: providerName ?? this.providerName,
      providerId: providerId ?? this.providerId,
      status: status ?? this.status,
      date: date ?? this.date,
      details: details ?? this.details,
      items: items ?? this.items,
      price: price ?? this.price,
      halanOrderId: halanOrderId ?? this.halanOrderId,
      appointmentDate: appointmentDate ?? this.appointmentDate,
      appointmentType: appointmentType ?? this.appointmentType,
      lastUpdatedBy: lastUpdatedBy ?? this.lastUpdatedBy,
      courierName: courierName ?? this.courierName,
      courierPhone: courierPhone ?? this.courierPhone,
      isProviderInitiated: isProviderInitiated ?? this.isProviderInitiated,
    );
  }

  factory ProviderBookingModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    List<dynamic> parsedItemList = const [];
    if (rawItems is List) {
      parsedItemList = rawItems;
    } else if (rawItems is String && rawItems.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(rawItems);
        if (decoded is List) parsedItemList = decoded;
      } catch (_) {}
    }

    final items = parsedItemList
        .whereType<Map>()
        .map((e) => HalanOrderItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final rawDetails = json['details']?.toString();
    final rawDate = (json['date'] ?? json['booking_date'] ?? json['created_at'])
        ?.toString();
    final rawAppt =
        (json['appointmentDate'] ?? json['appointment_date'])?.toString();

    final rawPrice = json['price'];
    final price = rawPrice is num
        ? rawPrice.toDouble()
        : double.tryParse('${rawPrice ?? 0}') ?? 0;

    final rawHalanId = json['halanOrderId'] ?? json['halan_order_id'];
    final halanId = rawHalanId == null || rawHalanId.toString().isEmpty
        ? null
        : rawHalanId.toString();

    final source = json['source']?.toString();
    final isInitiated = source == 'provider_initiated' ||
        (rawDetails != null && rawDetails.contains('طلب من مقدم الخدمة'));

    return ProviderBookingModel(
      id: (json['id'] ?? '').toString(),
      displayId: (json['display_id'] ?? json['displayId'])?.toString(),
      userId: (json['userId'] ?? json['user_id'])?.toString(),
      userName: (json['userName'] ?? json['user_name'] ?? 'عميل').toString(),
      userPhone: (json['userPhone'] ?? json['user_phone'])?.toString(),
      serviceName:
          (json['serviceName'] ?? json['service_name'] ?? 'طلب خدمة').toString(),
      providerName:
          (json['providerName'] ?? json['provider_name'] ?? '').toString(),
      providerId: (json['providerId'] ?? json['provider_id'])?.toString(),
      status: (json['status'] ?? 'pending').toString().trim(),
      date: rawDate != null ? DateTime.tryParse(rawDate) : null,
      details: rawDetails,
      items: items,
      price: price,
      halanOrderId: halanId,
      appointmentDate: rawAppt != null ? DateTime.tryParse(rawAppt) : null,
      appointmentType:
          (json['appointmentType'] ?? json['appointment_type'])?.toString(),
      lastUpdatedBy:
          (json['lastUpdatedBy'] ?? json['last_updated_by'])?.toString(),
      courierName: (json['courierName'] ?? json['courier_name'])?.toString(),
      courierPhone:
          (json['courierPhone'] ?? json['courier_phone'])?.toString(),
      isProviderInitiated: isInitiated,
    );
  }
}

/// Paginated response from `GET /bookings/provider/:providerId`.
@immutable
class ProviderBookingsPage {
  const ProviderBookingsPage({
    required this.bookings,
    this.page = 1,
    this.limit = 15,
    this.hasMore = false,
    this.nextLastId,
  });

  final List<ProviderBookingModel> bookings;
  final int page;
  final int limit;
  final bool hasMore;
  final String? nextLastId;
}

/// Request payload for `POST /provider-orders` & `PUT /provider-orders/:id`.
@immutable
class ProviderOrderPayload {
  const ProviderOrderPayload({
    required this.items,
    this.customerPhone,
    this.deliveryAddress,
  });

  final List<HalanOrderItem> items;
  final String? customerPhone;
  final String? deliveryAddress;

  Map<String, dynamic> toJson() => {
        'items': items
            .map(
              (item) => {
                'name': item.name,
                'price': item.price,
                'quantity': item.quantity,
              },
            )
            .toList(),
        if (customerPhone != null && customerPhone!.trim().isNotEmpty)
          'customerPhone': customerPhone!.trim(),
        if (deliveryAddress != null && deliveryAddress!.trim().isNotEmpty)
          'deliveryAddress': deliveryAddress!.trim(),
      };
}

/// Request payload for `POST /services` & `PUT /services/:id`.
@immutable
class ServiceMutationPayload {
  const ServiceMutationPayload({
    this.providerId,
    required this.name,
    this.description,
    required this.price,
    this.image,
    this.offer,
    this.isActive,
  });

  final String? providerId;
  final String name;
  final String? description;
  final double price;
  final String? image;
  final ServiceOfferModel? offer;
  final bool? isActive;

  Map<String, dynamic> toJson() => {
        'providerId': ?providerId,
        'name': name,
        'description': ?description,
        'price': price,
        'image': ?image,
        'is_active': ?isActive,
        if (offer != null)
          'offer': {
            'type': offer!.type,
            'discountPercent': ?offer!.discountPercent,
            'bundleCount': ?offer!.bundleCount,
            'bundleFreeCount': ?offer!.bundleFreeCount,
            if (offer!.endDate != null)
              'endDate': offer!.endDate!.toIso8601String(),
          },
      };
}

/// Aggregated Overview KPIs derived from loaded provider profile, bookings, services, and chats.
@immutable
class ProviderDashboardStats {
  const ProviderDashboardStats({
    this.totalOrders = 0,
    this.pendingOrders = 0,
    this.confirmedOrders = 0,
    this.completedOrders = 0,
    this.estimatedRevenue = 0,
    this.averageRating = 0,
    this.reviewsCount = 0,
    this.activeServicesCount = 0,
    this.unreadChatsCount = 0,
  });

  final int totalOrders;
  final int pendingOrders;
  final int confirmedOrders;
  final int completedOrders;
  final double estimatedRevenue;
  final double averageRating;
  final int reviewsCount;
  final int activeServicesCount;
  final int unreadChatsCount;

  factory ProviderDashboardStats.compute({
    required ProviderModel? provider,
    required List<ProviderBookingModel> bookings,
    required List<ServiceItemModel> services,
    required int unreadChatsCount,
  }) {
    var pending = 0;
    var confirmed = 0;
    var completed = 0;
    var revenue = 0.0;

    for (final b in bookings) {
      if (b.isPendingLike) {
        pending++;
      } else if (b.status == 'confirmed') {
        confirmed++;
      } else if (b.status == 'completed') {
        completed++;
      }

      if (b.status == 'confirmed' || b.status == 'completed') {
        revenue += b.effectivePrice;
      }
    }

    final visibleServicesCount =
        services.where((s) => s.name != '__AVAILABILITY__').length;

    return ProviderDashboardStats(
      totalOrders: bookings.length,
      pendingOrders: pending,
      confirmedOrders: confirmed,
      completedOrders: completed,
      estimatedRevenue: revenue,
      averageRating: provider?.rating ?? 0,
      reviewsCount:
          provider?.reviewsCount ?? provider?.reviewsList.length ?? 0,
      activeServicesCount: visibleServicesCount,
      unreadChatsCount: unreadChatsCount,
    );
  }
}
