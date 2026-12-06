import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/config/env_config.dart';

/// Validates whether [lat], [lng] fall within New Assiut operational bounds
/// (`[27.223, 31.256]` to `[27.315, 31.359]`).
bool isWithinNewAssiutBounds(double lat, double lng) {
  return lat >= EnvConfig.newAssiutSouthWest.latitude &&
      lat <= EnvConfig.newAssiutNorthEast.latitude &&
      lng >= EnvConfig.newAssiutSouthWest.longitude &&
      lng <= EnvConfig.newAssiutNorthEast.longitude;
}

/// Clamps [lat], [lng] into New Assiut operational bounds for safe map/socket use.
LatLng clampToNewAssiutBounds(double lat, double lng) {
  final clampedLat = lat
      .clamp(
        EnvConfig.newAssiutSouthWest.latitude,
        EnvConfig.newAssiutNorthEast.latitude,
      )
      .toDouble();
  final clampedLng = lng
      .clamp(
        EnvConfig.newAssiutSouthWest.longitude,
        EnvConfig.newAssiutNorthEast.longitude,
      )
      .toDouble();
  return LatLng(clampedLat, clampedLng);
}

/// Time period selector used across Partner Owner & Manager analytics dashboards.
enum PartnerPeriodFilter {
  today,
  week,
  month,
  custom;

  String get arabicLabel {
    return switch (this) {
      PartnerPeriodFilter.today => 'اليوم',
      PartnerPeriodFilter.week => 'هذا الأسبوع',
      PartnerPeriodFilter.month => 'هذا الشهر',
      PartnerPeriodFilter.custom => 'تحديد يوم',
    };
  }
}

/// Evaluates whether [date] falls within [period] (using Saturday-based weeks).
bool isDateInPartnerPeriod(
  DateTime? date,
  PartnerPeriodFilter period, {
  DateTime? customDate,
  DateTime? referenceNow,
}) {
  if (date == null) return false;
  final localDate = date.toLocal();
  final now = (referenceNow ?? DateTime.now()).toLocal();
  final startOfToday = DateTime(now.year, now.month, now.day);

  switch (period) {
    case PartnerPeriodFilter.today:
      return !localDate.isBefore(startOfToday);
    case PartnerPeriodFilter.week:
      // Dart weekday: Mon=1 .. Sat=6, Sun=7. Shift so Saturday=0.
      final jsDay = now.weekday % 7; // Sun=0, Mon=1, ..., Sat=6
      final diffFromSat = (jsDay + 1) % 7;
      final satStart = startOfToday.subtract(Duration(days: diffFromSat));
      return !localDate.isBefore(satStart);
    case PartnerPeriodFilter.month:
      final monthStart = DateTime(now.year, now.month, 1);
      return !localDate.isBefore(monthStart);
    case PartnerPeriodFilter.custom:
      if (customDate == null) return true;
      final cStart =
          DateTime(customDate.year, customDate.month, customDate.day);
      final cEnd = cStart.add(const Duration(days: 1));
      return !localDate.isBefore(cStart) && localDate.isBefore(cEnd);
  }
}

/// Normalizes order source values into `'qareeblak' | 'manual' | 'whatsapp' | 'maintenance'`.
String normalizeHalanSource(String? rawSource) {
  final value = (rawSource ?? '').trim().toLowerCase();
  if (value.isEmpty) return 'unknown';
  if (value.contains('qareeblak') || value.contains('قريبلك')) {
    return 'qareeblak';
  }
  if (value.contains('whatsapp') ||
      value.contains('واتس') ||
      value.contains('وتس')) {
    return 'whatsapp';
  }
  if (value.contains('maintenance') || value.contains('صيانة')) {
    return 'maintenance';
  }
  if (value.contains('manual') || value.contains('يدوي')) {
    return 'manual';
  }
  return value;
}

double _asDouble(dynamic v, {double fallback = 0}) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim()) ?? fallback;
}

double? _asNullableDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim());
}

int _asInt(dynamic v, {int fallback = 0}) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString().trim()) ??
      double.tryParse(v.toString().trim())?.toInt() ??
      fallback;
}

bool _asBool(dynamic v, {bool fallback = false}) {
  if (v == null) return fallback;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().trim().toLowerCase();
  if (s == 'true' || s == '1') return true;
  if (s == 'false' || s == '0') return false;
  return fallback;
}

/// Halan Partner team member model (Owner, Supervisor/Manager, or Courier).
@immutable
class HalanUserModel {
  const HalanUserModel({
    required this.id,
    required this.name,
    required this.username,
    this.email,
    this.phone,
    this.avatar,
    required this.role,
    this.isAvailable = true,
    this.courierStatus = 'متاح',
    this.supervisorIds = const [],
    this.cashNumber,
    this.instapayAccount,
    this.createdAt,
  });

  final String id;
  final String name;
  final String username;
  final String? email;
  final String? phone;
  final String? avatar;
  final String role; // 'owner' | 'supervisor' | 'courier'
  final bool isAvailable;
  final String courierStatus;
  final List<String> supervisorIds;
  final String? cashNumber;
  final String? instapayAccount;
  final DateTime? createdAt;

  bool get isOwner => role == 'owner';
  bool get isSupervisor => role == 'supervisor';
  bool get isCourier => role == 'courier';

  bool isAssignedTo(String supervisorId) =>
      supervisorIds.contains(supervisorId);

  HalanUserModel copyWith({
    String? id,
    String? name,
    String? username,
    String? email,
    String? phone,
    String? avatar,
    String? role,
    bool? isAvailable,
    String? courierStatus,
    List<String>? supervisorIds,
    String? cashNumber,
    String? instapayAccount,
    DateTime? createdAt,
  }) {
    return HalanUserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      username: username ?? this.username,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      avatar: avatar ?? this.avatar,
      role: role ?? this.role,
      isAvailable: isAvailable ?? this.isAvailable,
      courierStatus: courierStatus ?? this.courierStatus,
      supervisorIds: supervisorIds ?? this.supervisorIds,
      cashNumber: cashNumber ?? this.cashNumber,
      instapayAccount: instapayAccount ?? this.instapayAccount,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory HalanUserModel.fromJson(Map<String, dynamic> json) {
    final rawRole = (json['role'] ?? json['user_type'] ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceFirst('partner_', '');
    final normalizedRole =
        rawRole == 'manager' ? 'supervisor' : (rawRole == 'driver' ? 'courier' : rawRole);

    final rawSupIds = json['supervisorIds'] ?? json['supervisor_ids'];
    final supIds = rawSupIds is List
        ? rawSupIds.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : const <String>[];

    final rawCreated = (json['createdAt'] ?? json['created_at'])?.toString();

    return HalanUserModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name_ar'] ?? json['name'] ?? json['username'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      avatar: json['avatar']?.toString(),
      role: normalizedRole.isEmpty ? 'courier' : normalizedRole,
      isAvailable: _asBool(
        json['isAvailable'] ?? json['is_available'],
        fallback: true,
      ),
      courierStatus:
          (json['courierStatus'] ?? json['courier_status'] ?? 'متاح')
              .toString(),
      supervisorIds: supIds,
      cashNumber: (json['cash_number'] ?? json['cashNumber'])?.toString(),
      instapayAccount:
          (json['instapay_account'] ?? json['instapayAccount'])?.toString(),
      createdAt: rawCreated != null ? DateTime.tryParse(rawCreated) : null,
    );
  }
}

/// Line item inside a [HalanOrderModel].
@immutable
class HalanOrderItemModel {
  const HalanOrderItemModel({
    required this.name,
    required this.price,
    this.quantity = 1,
    this.providerId,
    this.providerName,
    this.notes,
  });

  final String name;
  final double price;
  final int quantity;
  final String? providerId;
  final String? providerName;
  final String? notes;

  double get lineTotal => price * quantity;

  Map<String, dynamic> toJson() => {
        'name': name,
        'price': price,
        'quantity': quantity,
        'providerId': ?providerId,
        'providerName': ?providerName,
        'notes': ?notes,
      };

  factory HalanOrderItemModel.fromJson(Map<String, dynamic> json) {
    final qty = _asInt(json['quantity'], fallback: 1);
    return HalanOrderItemModel(
      name: (json['name'] ?? json['product_name'] ?? 'منتج').toString(),
      price: _asDouble(json['price'] ?? json['unit_price']),
      quantity: qty <= 0 ? 1 : qty,
      providerId: (json['providerId'] ?? json['provider_id'])?.toString(),
      providerName:
          (json['providerName'] ?? json['provider_name'])?.toString(),
      notes: json['notes']?.toString(),
    );
  }
}

/// Per-provider sub-order breakdown returned on split/parent Qareeblak orders.
@immutable
class HalanSubOrderModel {
  const HalanSubOrderModel({
    required this.id,
    this.providerId,
    required this.providerName,
    required this.status,
    this.items = const [],
    this.price = 0,
  });

  final String id;
  final String? providerId;
  final String providerName;
  final String status;
  final List<HalanOrderItemModel> items;
  final double price;

  String get arabicStatusLabel => halanOrderStatusLabel(status);

  factory HalanSubOrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    List<dynamic> parsedItems = const [];
    if (rawItems is List) {
      parsedItems = rawItems;
    } else if (rawItems is String && rawItems.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(rawItems);
        if (decoded is List) parsedItems = decoded;
      } catch (_) {}
    }

    final parsedLineItems = parsedItems
        .whereType<Map>()
        .map((e) => HalanOrderItemModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final explicitPrice = _asDouble(json['price'] ?? json['total_price']);
    final computedPrice = explicitPrice > 0
        ? explicitPrice
        : parsedLineItems.fold<double>(0, (s, item) => s + item.lineTotal);

    return HalanSubOrderModel(
      id: (json['id'] ?? '').toString(),
      providerId: (json['provider_id'] ?? json['providerId'])?.toString(),
      providerName: (json['provider_name'] ??
              json['providerName'] ??
              'مقدم خدمة')
          .toString(),
      status: (json['status'] ?? 'pending').toString().trim(),
      items: parsedLineItems,
      price: computedPrice,
    );
  }
}

/// Shared Arabic status label lookup for Halan orders and sub-orders.
String halanOrderStatusLabel(String status) {
  return switch (status.trim()) {
    'pending' => 'قيد الانتظار',
    'confirmed' => 'جاري التحضير',
    'ready_for_pickup' => 'جاهز للاستلام',
    'completed' => 'تم التجهيز',
    'assigned' => 'تم تعيين مندوب',
    'picked_up' || 'in_transit' || 'delivering' => 'جاري التوصيل',
    'delivered' || 'تم التوصيل' => 'تم التوصيل',
    'cancelled' || 'ملغي' => 'ملغي',
    'edited' => 'معدل',
    _ => status,
  };
}

/// Audit entry inside `order.edit_history`.
@immutable
class HalanOrderEditEntry {
  const HalanOrderEditEntry({
    this.timestamp,
    required this.description,
    this.editedBy,
  });

  final DateTime? timestamp;
  final String description;
  final String? editedBy;

  factory HalanOrderEditEntry.fromJson(Map<String, dynamic> json) {
    final rawTime =
        (json['timestamp'] ?? json['edited_at'] ?? json['date'])?.toString();
    return HalanOrderEditEntry(
      timestamp: rawTime != null ? DateTime.tryParse(rawTime) : null,
      description:
          (json['change'] ?? json['description'] ?? 'تم التعديل').toString(),
      editedBy: (json['edited_by'] ?? json['editedBy'])?.toString(),
    );
  }
}

/// Halan delivery order model matching `server/routes/halan-orders.js`.
@immutable
class HalanOrderModel {
  const HalanOrderModel({
    required this.id,
    required this.displayId,
    required this.orderNumber,
    required this.customerName,
    required this.customerPhone,
    this.pickupAddress = '',
    required this.deliveryAddress,
    this.pickupLat,
    this.pickupLng,
    this.deliveryLat,
    this.deliveryLng,
    required this.status,
    required this.source,
    this.orderType,
    this.providerName,
    this.courierId,
    this.courierEncodedId,
    this.courierName,
    this.supervisorId,
    this.supervisorName,
    this.deliveryFee = 0,
    this.totalPrice = 0,
    this.items = const [],
    this.subOrders = const [],
    this.providersReadyForPickup = true,
    this.isPublished = false,
    this.notes,
    this.isEdited = false,
    this.isModifiedByCourier = false,
    this.editHistory = const [],
    required this.createdAt,
    this.deliveredAt,
  });

  final String id;
  final String displayId;
  final String orderNumber;
  final String customerName;
  final String customerPhone;
  final String pickupAddress;
  final String deliveryAddress;
  final double? pickupLat;
  final double? pickupLng;
  final double? deliveryLat;
  final double? deliveryLng;
  final String status;
  final String source;
  final String? orderType;
  final String? providerName;
  final String? courierId;
  final String? courierEncodedId;
  final String? courierName;
  final String? supervisorId;
  final String? supervisorName;
  final double deliveryFee;
  final double totalPrice;
  final List<HalanOrderItemModel> items;
  final List<HalanSubOrderModel> subOrders;
  final bool providersReadyForPickup;
  final bool isPublished;
  final String? notes;
  final bool isEdited;
  final bool isModifiedByCourier;
  final List<HalanOrderEditEntry> editHistory;
  final DateTime createdAt;
  final DateTime? deliveredAt;

  double get itemsSubtotal {
    if (items.isNotEmpty) {
      return items.fold<double>(0, (sum, i) => sum + i.lineTotal);
    }
    if (totalPrice > 0) {
      final diff = totalPrice - deliveryFee;
      return diff > 0 ? diff : 0;
    }
    return 0;
  }

  double get grandTotal {
    if (items.isNotEmpty) return itemsSubtotal + deliveryFee;
    if (totalPrice > 0) return totalPrice;
    return deliveryFee;
  }

  bool get isDelivered =>
      status == 'delivered' || status == 'تم التوصيل';

  bool get isCancelled => status == 'cancelled' || status == 'ملغي';

  String get arabicSourceLabel {
    return switch (normalizeHalanSource(source)) {
      'qareeblak' => 'قريبلك',
      'manual' => 'يدوي',
      'whatsapp' => 'واتساب',
      'maintenance' => 'صيانة',
      _ => source.isEmpty ? 'غير محدد' : source,
    };
  }

  String get arabicStatusLabel => halanOrderStatusLabel(status);

  bool matchesCourier(String? candidateId) {
    final clean = candidateId?.trim() ?? '';
    if (clean.isEmpty) return false;
    return (courierId != null && courierId!.trim() == clean) ||
        (courierEncodedId != null && courierEncodedId!.trim() == clean);
  }

  HalanOrderModel copyWith({
    String? id,
    String? displayId,
    String? orderNumber,
    String? customerName,
    String? customerPhone,
    String? pickupAddress,
    String? deliveryAddress,
    String? status,
    String? source,
    String? providerName,
    String? courierId,
    String? courierName,
    String? supervisorId,
    String? supervisorName,
    double? deliveryFee,
    double? totalPrice,
    List<HalanOrderItemModel>? items,
    List<HalanSubOrderModel>? subOrders,
    bool? providersReadyForPickup,
    bool? isPublished,
    String? notes,
    bool? isEdited,
    DateTime? deliveredAt,
  }) {
    return HalanOrderModel(
      id: id ?? this.id,
      displayId: displayId ?? this.displayId,
      orderNumber: orderNumber ?? this.orderNumber,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      pickupAddress: pickupAddress ?? this.pickupAddress,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      deliveryLat: deliveryLat,
      deliveryLng: deliveryLng,
      status: status ?? this.status,
      source: source ?? this.source,
      orderType: orderType,
      providerName: providerName ?? this.providerName,
      courierId: courierId ?? this.courierId,
      courierName: courierName ?? this.courierName,
      supervisorId: supervisorId ?? this.supervisorId,
      supervisorName: supervisorName ?? this.supervisorName,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      totalPrice: totalPrice ?? this.totalPrice,
      items: items ?? this.items,
      subOrders: subOrders ?? this.subOrders,
      providersReadyForPickup:
          providersReadyForPickup ?? this.providersReadyForPickup,
      isPublished: isPublished ?? this.isPublished,
      notes: notes ?? this.notes,
      isEdited: isEdited ?? this.isEdited,
      isModifiedByCourier: isModifiedByCourier,
      editHistory: editHistory,
      createdAt: createdAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
    );
  }

  factory HalanOrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    List<dynamic> parsedItems = const [];
    if (rawItems is List) {
      parsedItems = rawItems;
    } else if (rawItems is String && rawItems.trim().startsWith('[')) {
      try {
        final d = jsonDecode(rawItems);
        if (d is List) parsedItems = d;
      } catch (_) {}
    }

    final rawHist = json['edit_history'] ?? json['editHistory'];
    List<dynamic> parsedHist = const [];
    if (rawHist is List) {
      parsedHist = rawHist;
    } else if (rawHist is String && rawHist.trim().startsWith('[')) {
      try {
        final d = jsonDecode(rawHist);
        if (d is List) parsedHist = d;
      } catch (_) {}
    }

    final rawSubOrders = json['sub_orders'] ?? json['subOrders'];
    final parsedSubOrders = rawSubOrders is List
        ? rawSubOrders
            .whereType<Map>()
            .map((e) => HalanSubOrderModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <HalanSubOrderModel>[];

    final idStr = (json['id'] ?? '').toString();
    final createdRaw = (json['created_at'] ?? json['createdAt'])?.toString();
    final deliveredRaw =
        (json['delivered_at'] ?? json['deliveredAt'])?.toString();

    return HalanOrderModel(
      id: idStr,
      displayId: (json['display_id'] ?? json['displayId'] ?? idStr).toString(),
      orderNumber:
          (json['order_number'] ?? json['orderNumber'] ?? idStr).toString(),
      customerName:
          (json['customer_name'] ?? json['customerName'] ?? 'عميل').toString(),
      customerPhone:
          (json['customer_phone'] ?? json['customerPhone'] ?? '').toString(),
      pickupAddress:
          (json['pickup_address'] ?? json['pickupAddress'] ?? '').toString(),
      deliveryAddress:
          (json['delivery_address'] ?? json['deliveryAddress'] ?? '')
              .toString(),
      pickupLat: _asNullableDouble(json['pickup_lat'] ?? json['pickupLat']),
      pickupLng: _asNullableDouble(json['pickup_lng'] ?? json['pickupLng']),
      deliveryLat:
          _asNullableDouble(json['delivery_lat'] ?? json['deliveryLat']),
      deliveryLng:
          _asNullableDouble(json['delivery_lng'] ?? json['deliveryLng']),
      status: (json['status'] ?? 'pending').toString().trim(),
      source: normalizeHalanSource(json['source']?.toString()),
      orderType: (json['order_type'] ?? json['orderType'])?.toString(),
      providerName: (json['provider_name'] ?? json['providerName'])?.toString(),
      courierId: (json['courier_id'] ?? json['courierId'])?.toString(),
      courierEncodedId: json['courierId']?.toString(),
      courierName:
          (json['courier_name'] ?? json['courierName'])?.toString(),
      supervisorId: (json['supervisor_id'] ?? json['supervisorId'])?.toString(),
      supervisorName:
          (json['supervisor_name'] ?? json['supervisorName'])?.toString(),
      deliveryFee: _asDouble(json['delivery_fee'] ?? json['deliveryFee']),
      totalPrice: _asDouble(
        json['total_price'] ?? json['totalPrice'] ?? json['price'],
      ),
      items: parsedItems
          .whereType<Map>()
          .map((e) => HalanOrderItemModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      subOrders: parsedSubOrders,
      providersReadyForPickup: _asBool(
        json['providers_ready_for_pickup'] ?? json['providersReadyForPickup'],
        fallback: true,
      ),
      isPublished: _asBool(
        json['is_published'] ?? json['isPublished'] ?? json['published'],
      ),
      notes: json['notes']?.toString(),
      isEdited: _asBool(json['is_edited'] ?? json['isEdited']),
      isModifiedByCourier: _asBool(
        json['is_modified_by_courier'] ?? json['isModifiedByCourier'],
      ),
      editHistory: parsedHist
          .whereType<Map>()
          .map((e) => HalanOrderEditEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      createdAt: (createdRaw != null ? DateTime.tryParse(createdRaw) : null) ??
          DateTime.now(),
      deliveredAt:
          deliveredRaw != null ? DateTime.tryParse(deliveredRaw) : null,
    );
  }
}

/// Shared catalog product from `/api/halan/products`.
@immutable
class HalanProductModel {
  const HalanProductModel({
    required this.id,
    required this.name,
    this.createdAt,
  });

  final String id;
  final String name;
  final DateTime? createdAt;

  factory HalanProductModel.fromJson(Map<String, dynamic> json) {
    final rawCreated = (json['created_at'] ?? json['createdAt'])?.toString();
    return HalanProductModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      createdAt: rawCreated != null ? DateTime.tryParse(rawCreated) : null,
    );
  }
}

/// Courier daily location activation session from `/api/halan/users/sessions`.
@immutable
class CourierSessionModel {
  const CourierSessionModel({
    required this.id,
    required this.courierId,
    required this.sessionDate,
    this.startedAt,
  });

  final String id;
  final String courierId;
  final String sessionDate;
  final DateTime? startedAt;

  factory CourierSessionModel.fromJson(Map<String, dynamic> json) {
    final rawStarted =
        (json['started_at'] ?? json['startedAt'])?.toString();
    return CourierSessionModel(
      id: (json['id'] ?? '').toString(),
      courierId: (json['courier_id'] ?? json['courierId'] ?? '').toString(),
      sessionDate:
          (json['session_date'] ?? json['sessionDate'] ?? '').toString(),
      startedAt: rawStarted != null ? DateTime.tryParse(rawStarted) : null,
    );
  }
}

/// Real-time courier GPS ping received over Socket.io (`updateLocation` / `driver-location`).
@immutable
class DriverLocationUpdate {
  const DriverLocationUpdate({
    required this.driverId,
    this.encodedDriverId,
    this.name,
    required this.lat,
    required this.lng,
    this.heading = 0,
    this.speed = 0,
    this.accuracy = 0,
    required this.timestamp,
    this.isOnline = true,
    this.courierStatus,
  });

  final String driverId;
  final String? encodedDriverId;
  final String? name;
  final double lat;
  final double lng;
  final double heading;
  final double speed;
  final double accuracy;
  final DateTime timestamp;
  final bool isOnline;
  final String? courierStatus;

  LatLng get point => LatLng(lat, lng);

  bool matchesDriverId(String targetId) {
    final t = targetId.trim();
    if (t.isEmpty) return false;
    return driverId == t ||
        (encodedDriverId != null && encodedDriverId!.isNotEmpty && encodedDriverId == t);
  }

  DriverLocationUpdate copyWith({
    String? name,
    String? encodedDriverId,
    double? lat,
    double? lng,
    double? heading,
    double? speed,
    double? accuracy,
    DateTime? timestamp,
    bool? isOnline,
    String? courierStatus,
  }) {
    return DriverLocationUpdate(
      driverId: driverId,
      encodedDriverId: encodedDriverId ?? this.encodedDriverId,
      name: name ?? this.name,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      heading: heading ?? this.heading,
      speed: speed ?? this.speed,
      accuracy: accuracy ?? this.accuracy,
      timestamp: timestamp ?? this.timestamp,
      isOnline: isOnline ?? this.isOnline,
      courierStatus: courierStatus ?? this.courierStatus,
    );
  }

  static DriverLocationUpdate? tryFromSocketMap(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final driverId = (map['driverId'] ?? map['courierId'] ?? '').toString().trim();
    final encodedDriverId = map['encodedDriverId']?.toString().trim();
    final lat = _asNullableDouble(map['lat'] ?? map['latitude']);
    final lng = _asNullableDouble(map['lng'] ?? map['longitude']);
    if (driverId.isEmpty || lat == null || lng == null) return null;

    final clamped = clampToNewAssiutBounds(lat, lng);
    return DriverLocationUpdate(
      driverId: driverId,
      encodedDriverId:
          encodedDriverId != null && encodedDriverId.isNotEmpty ? encodedDriverId : null,
      name: map['name']?.toString(),
      lat: clamped.latitude,
      lng: clamped.longitude,
      heading: _asDouble(map['heading']),
      speed: _asDouble(map['speed']),
      accuracy: _asDouble(map['accuracy']),
      timestamp: DateTime.tryParse('${map['timestamp'] ?? ''}') ?? DateTime.now(),
      isOnline: true,
      courierStatus: map['courierStatus']?.toString(),
    );
  }
}

/// Per-supervisor breakdown card displayed on [OwnerOverviewTab].
@immutable
class SupervisorPerformanceStat {
  const SupervisorPerformanceStat({
    required this.supervisor,
    required this.assignedCouriersCount,
    required this.totalOrders,
    required this.deliveredOrders,
    required this.deliveryFees,
    required this.sales,
  });

  final HalanUserModel supervisor;
  final int assignedCouriersCount;
  final int totalOrders;
  final int deliveredOrders;
  final double deliveryFees;
  final double sales;
}

/// Aggregated analytics matching `OwnerDashboard` and `ManagerDashboard` period math.
@immutable
class PartnerAnalyticsSummary {
  const PartnerAnalyticsSummary({
    this.totalSales = 0,
    this.totalDeliveryFees = 0,
    this.qareeblakDeliveryRevenue = 0,
    this.qareeblakOrdersCount = 0,
    this.deliveredOrders = 0,
    this.totalOrders = 0,
    this.activeCouriersCount = 0,
    this.supervisors = const [],
  });

  final double totalSales;
  final double totalDeliveryFees;
  final double qareeblakDeliveryRevenue;
  final int qareeblakOrdersCount;
  final int deliveredOrders;
  final int totalOrders;
  final int activeCouriersCount;
  final List<SupervisorPerformanceStat> supervisors;

  factory PartnerAnalyticsSummary.compute({
    required List<HalanUserModel> users,
    required List<HalanOrderModel> orders,
    required PartnerPeriodFilter period,
    DateTime? customDate,
    DateTime? referenceNow,
  }) {
    final supervisorsList = users.where((u) => u.isSupervisor).toList();
    final couriersList = users.where((u) => u.isCourier).toList();

    final periodOrders = orders
        .where(
          (o) => isDateInPartnerPeriod(
            o.createdAt,
            period,
            customDate: customDate,
            referenceNow: referenceNow,
          ),
        )
        .toList();

    final delivered = periodOrders.where((o) => o.isDelivered).toList();
    final totalFees =
        delivered.fold<double>(0, (s, o) => s + o.deliveryFee);
    final totalSales =
        delivered.fold<double>(0, (s, o) => s + o.grandTotal);

    final qOrders =
        delivered.where((o) => o.source == 'qareeblak').toList();
    final qRevenue =
        qOrders.fold<double>(0, (s, o) => s + o.deliveryFee);

    final supervisorStats = supervisorsList.map((sup) {
      final assignedCouriers = couriersList
          .where((c) => c.isAvailable && c.isAssignedTo(sup.id))
          .length;
      final supOrders =
          periodOrders.where((o) => o.supervisorId == sup.id).toList();
      final supDelivered = supOrders.where((o) => o.isDelivered).toList();
      final supFees =
          supDelivered.fold<double>(0, (s, o) => s + o.deliveryFee);
      final supSales =
          supDelivered.fold<double>(0, (s, o) => s + o.grandTotal);

      return SupervisorPerformanceStat(
        supervisor: sup,
        assignedCouriersCount: assignedCouriers,
        totalOrders: supOrders.length,
        deliveredOrders: supDelivered.length,
        deliveryFees: supFees,
        sales: supSales,
      );
    }).toList();

    return PartnerAnalyticsSummary(
      totalSales: totalSales,
      totalDeliveryFees: totalFees,
      qareeblakDeliveryRevenue: qRevenue,
      qareeblakOrdersCount: qOrders.length,
      deliveredOrders: delivered.length,
      totalOrders: periodOrders.length,
      activeCouriersCount: couriersList.where((c) => c.isAvailable).length,
      supervisors: supervisorStats,
    );
  }
}

/// Supported live status choices for Halan couriers.
const kCourierStatuses = <String>[
  'متاح',
  'مشغول',
  'في استراحة',
  'غير متصل',
];

/// Result payload returned when creating a Halan delivery order (supports split mode).
@immutable
class CreateHalanOrderResult {
  const CreateHalanOrderResult({
    this.order,
    this.splitMode = false,
    this.bookingIds = const [],
    this.message,
  });

  final HalanOrderModel? order;
  final bool splitMode;
  final List<String> bookingIds;
  final String? message;
}

/// All 9 filter tabs supported on the Partner Orders Operations screen.
enum HalanOrderFilter {
  all,
  extraServices,
  pending,
  preparing,
  ready,
  inTransit,
  delivered,
  edited,
  cancelled;

  String get arabicLabel {
    return switch (this) {
      HalanOrderFilter.all => 'الكل',
      HalanOrderFilter.extraServices => 'خدمات إضافية',
      HalanOrderFilter.pending => 'قيد الانتظار',
      HalanOrderFilter.preparing => 'جاري التحضير',
      HalanOrderFilter.ready => 'تم التجهيز',
      HalanOrderFilter.inTransit => 'جاري التوصيل',
      HalanOrderFilter.delivered => 'تم التوصيل',
      HalanOrderFilter.edited => 'معدلة',
      HalanOrderFilter.cancelled => 'ملغاة',
    };
  }

  /// Backend `?status=` query parameter when the tab relies on server filtering.
  String? get backendStatusParam {
    return switch (this) {
      HalanOrderFilter.edited => 'edited',
      HalanOrderFilter.cancelled => 'deleted',
      _ => null,
    };
  }
}

/// Applies the 9-tab partner status/source filters and search query to [orders].
List<HalanOrderModel> filterHalanOrders(
  List<HalanOrderModel> orders,
  HalanOrderFilter filter, {
  String searchQuery = '',
}) {
  final q = searchQuery.trim().toLowerCase();

  return orders.where((order) {
    final matchesFilter = switch (filter) {
      HalanOrderFilter.all => true,
      HalanOrderFilter.extraServices =>
        order.orderType == 'extra_service' ||
            order.source == 'extra_service' ||
            (order.notes ?? '').contains('خدمات إضافية'),
      HalanOrderFilter.edited =>
        order.isEdited || order.status == 'edited',
      HalanOrderFilter.cancelled =>
        order.status == 'cancelled' ||
            order.status == 'deleted' ||
            order.status == 'ملغي',
      HalanOrderFilter.pending =>
        order.status == 'pending' || order.status == 'assigned',
      HalanOrderFilter.preparing => _effectiveHalanStatus(order) == 'confirmed',
      HalanOrderFilter.ready =>
        const {'ready_for_pickup', 'completed'}
            .contains(_effectiveHalanStatus(order)),
      HalanOrderFilter.inTransit =>
        const {'picked_up', 'in_transit', 'delivering'}
            .contains(_effectiveHalanStatus(order)),
      HalanOrderFilter.delivered =>
        const {'delivered', 'تم التوصيل'}
            .contains(_effectiveHalanStatus(order)),
    };

    if (!matchesFilter) return false;
    if (q.isEmpty) return true;

    final haystack = [
      order.id,
      order.displayId,
      order.orderNumber,
      order.customerName,
      order.customerPhone,
      order.pickupAddress,
      order.deliveryAddress,
      order.courierName ?? '',
      order.providerName ?? '',
      order.notes ?? '',
    ].join(' ').toLowerCase();

    return haystack.contains(q);
  }).toList();
}

String _effectiveHalanStatus(HalanOrderModel order) {
  final isEffectivelyReady = order.subOrders.isNotEmpty &&
      order.providersReadyForPickup &&
      const {'pending', 'assigned', 'confirmed'}.contains(order.status);
  return isEffectivelyReady ? 'ready_for_pickup' : order.status;
}

/// Next progression action available to a courier on an active order.
@immutable
class CourierStatusAction {
  const CourierStatusAction({
    required this.nextStatus,
    required this.label,
    this.requiresDeliveryFee = false,
    this.blockedByProviders = false,
    this.isAcceptAction = false,
  });

  final String nextStatus;
  final String label;
  final bool requiresDeliveryFee;
  final bool blockedByProviders;
  final bool isAcceptAction;
}

/// Computes the next workflow action for [order] on the Courier Dashboard.
CourierStatusAction? nextCourierOrderAction(HalanOrderModel order) {
  final status = order.status.trim();
  if (status == 'delivered' ||
      status == 'تم التوصيل' ||
      status == 'cancelled' ||
      status == 'ملغي' ||
      status == 'deleted') {
    return null;
  }

  final hasCourier =
      order.courierId != null && order.courierId!.trim().isNotEmpty;

  if (!hasCourier &&
      const {'pending', 'ready_for_pickup', 'confirmed', 'جاهز للاستلام'}
          .contains(status)) {
    final targetStatus =
        (status == 'ready_for_pickup' || status == 'جاهز للاستلام')
            ? 'ready_for_pickup'
            : 'assigned';
    return CourierStatusAction(
      nextStatus: targetStatus,
      label: 'قبول الطلب',
      isAcceptAction: true,
    );
  }

  if (const {
    'pending',
    'assigned',
    'confirmed',
    'ready_for_pickup',
    'completed',
    'جاهز للاستلام',
  }.contains(status)) {
    return CourierStatusAction(
      nextStatus: 'picked_up',
      label: 'تم الاستلام من المتجر',
      blockedByProviders: !order.providersReadyForPickup,
    );
  }

  if (status == 'picked_up') {
    return const CourierStatusAction(
      nextStatus: 'in_transit',
      label: 'في الطريق للعميل',
    );
  }

  if (status == 'in_transit' || status == 'delivering') {
    return CourierStatusAction(
      nextStatus: 'delivered',
      label: 'تم التوصيل للعميل',
      requiresDeliveryFee: order.deliveryFee <= 0,
    );
  }

  return null;
}

/// Normalizes an Egyptian mobile/landline number for `https://wa.me/<digits>`.
String formatEgyptWhatsAppNumber(String rawPhone) {
  final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('00')) {
    return digits.substring(2);
  }
  if (digits.startsWith('20')) {
    return digits;
  }
  if (digits.startsWith('0')) {
    return '20${digits.substring(1)}';
  }
  if (digits.length == 10 && digits.startsWith('1')) {
    return '20$digits';
  }
  return digits;
}

/// Paginated response envelope from `GET /api/halan/orders?page=&limit=`.
@immutable
class HalanOrdersPage {
  const HalanOrdersPage({
    required this.orders,
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
  });

  final List<HalanOrderModel> orders;
  final int total;
  final int page;
  final int limit;
  final int totalPages;
}
