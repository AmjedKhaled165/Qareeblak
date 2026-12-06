import 'dart:convert';

import 'package:flutter/foundation.dart';

double _toDouble(dynamic v, {double fallback = 0}) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim()) ?? fallback;
}

int _toInt(dynamic v, {int fallback = 0}) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString().trim()) ??
      double.tryParse(v.toString().trim())?.toInt() ??
      fallback;
}

bool _toBool(dynamic v, {bool fallback = false}) {
  if (v == null) return fallback;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().trim().toLowerCase();
  if (s == 'true' || s == '1') return true;
  if (s == 'false' || s == '0') return false;
  return fallback;
}

DateTime? _tryDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  return DateTime.tryParse(v.toString());
}

/// Top-performing provider metric inside [AdminStatsModel].
@immutable
class AdminTopProviderStat {
  const AdminTopProviderStat({
    required this.id,
    required this.name,
    this.totalOrders = 0,
    this.totalRevenue = 0,
  });

  final String id;
  final String name;
  final int totalOrders;
  final double totalRevenue;

  factory AdminTopProviderStat.fromJson(Map<String, dynamic> json) {
    return AdminTopProviderStat(
      id: (json['id'] ?? json['provider_id'] ?? '').toString(),
      name: (json['name'] ?? json['provider_name'] ?? 'مقدم خدمة').toString(),
      totalOrders: _toInt(json['total_orders'] ?? json['orders_count']),
      totalRevenue: _toDouble(json['total_revenue'] ?? json['revenue']),
    );
  }
}

/// 24h hourly order bucket inside [AdminStatsModel].
@immutable
class AdminHourlyOrderStat {
  const AdminHourlyOrderStat({
    required this.hour,
    required this.count,
  });

  final String hour;
  final int count;

  factory AdminHourlyOrderStat.fromJson(Map<String, dynamic> json) {
    return AdminHourlyOrderStat(
      hour: (json['hour'] ?? '').toString(),
      count: _toInt(json['count']),
    );
  }
}

/// Platform-wide dashboard metrics returned by `GET /admin/stats`.
@immutable
class AdminStatsModel {
  const AdminStatsModel({
    this.totalUsers = 0,
    this.totalProviders = 0,
    this.totalBookings = 0,
    this.totalRevenue = 0,
    this.pendingComplaints = 0,
    this.pendingOrdersCount = 0,
    this.activeCouriers = 0,
    this.deliveringOrders = 0,
    this.bookingStats = const {},
    this.topProviders = const [],
    this.hourlyOrders = const [],
    this.totalCustomers = 0,
    this.totalReturning = 0,
  });

  final int totalUsers;
  final int totalProviders;
  final int totalBookings;
  final double totalRevenue;
  final int pendingComplaints;
  final int pendingOrdersCount;
  final int activeCouriers;
  final int deliveringOrders;
  final Map<String, int> bookingStats;
  final List<AdminTopProviderStat> topProviders;
  final List<AdminHourlyOrderStat> hourlyOrders;
  final int totalCustomers;
  final int totalReturning;

  factory AdminStatsModel.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] is Map
        ? Map<String, dynamic>.from(json['summary'] as Map)
        : json;
    final retention = json['retention'] is Map
        ? Map<String, dynamic>.from(json['retention'] as Map)
        : const <String, dynamic>{};

    final rawBookingStats = json['bookingStats'];
    final statusMap = <String, int>{};
    if (rawBookingStats is List) {
      for (final item in rawBookingStats.whereType<Map>()) {
        final key = (item['status'] ?? '').toString().trim();
        if (key.isNotEmpty) {
          statusMap[key] = _toInt(item['count']);
        }
      }
    } else if (rawBookingStats is Map) {
      rawBookingStats.forEach((k, v) {
        statusMap[k.toString()] = _toInt(v);
      });
    }

    final rawTop = json['topProviders'];
    final topList = rawTop is List
        ? rawTop
            .whereType<Map>()
            .map((e) => AdminTopProviderStat.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <AdminTopProviderStat>[];

    final rawHourly = json['hourlyOrders'];
    final hourlyList = rawHourly is List
        ? rawHourly
            .whereType<Map>()
            .map((e) => AdminHourlyOrderStat.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <AdminHourlyOrderStat>[];

    final pendingFromStatuses = (statusMap['pending'] ?? 0) + (statusMap['confirmed'] ?? 0);
    final activeFromStatuses = (statusMap['picked_up'] ?? 0) +
        (statusMap['delivering'] ?? 0) +
        (statusMap['in_transit'] ?? 0);

    return AdminStatsModel(
      totalUsers: _toInt(
        summary['total_users'] ?? json['users_count'] ?? json['online_users'],
      ),
      totalProviders: _toInt(
        summary['total_providers'] ??
            json['providers_count'] ??
            json['active_providers'],
      ),
      totalBookings: _toInt(
        summary['total_bookings'] ?? json['total_orders_count'],
      ),
      totalRevenue: _toDouble(
        summary['total_revenue'] ?? json['total_revenue'],
      ),
      pendingComplaints: _toInt(
        summary['pending_complaints'] ?? json['pending_complaints'],
      ),
      pendingOrdersCount: _toInt(
        json['pending_orders_count'],
        fallback: pendingFromStatuses,
      ),
      activeCouriers: _toInt(
        json['active_couriers'] ?? json['couriers_count'],
      ),
      deliveringOrders: _toInt(
        json['delivering_orders'] ?? json['active_orders'],
        fallback: activeFromStatuses,
      ),
      bookingStats: statusMap,
      topProviders: topList,
      hourlyOrders: hourlyList,
      totalCustomers: _toInt(retention['total_customers']),
      totalReturning: _toInt(retention['total_returning']),
    );
  }
}

/// Pending / reviewed provider onboarding request from `GET /auth/requests`.
@immutable
class ProviderJoinRequestModel {
  const ProviderJoinRequestModel({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.category,
    required this.location,
    required this.status,
    this.description,
    this.createdAt,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String category;
  final String location;
  final String status; // 'pending' | 'approved' | 'rejected'
  final String? description;
  final DateTime? createdAt;

  bool get isPending => status == 'pending';

  String get arabicStatusLabel {
    return switch (status) {
      'pending' => 'قيد المراجعة',
      'approved' => 'مقبول',
      'rejected' => 'مرفوض',
      _ => status,
    };
  }

  factory ProviderJoinRequestModel.fromJson(Map<String, dynamic> json) {
    return ProviderJoinRequestModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['business_name'] ?? 'طلب انضمام').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      location: (json['location'] ?? json['address'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString().trim().toLowerCase(),
      description: json['description']?.toString(),
      createdAt: _tryDate(json['date'] ?? json['created_at'] ?? json['createdAt']),
    );
  }
}

/// Line item inside [AdminOrderModel].
@immutable
class AdminOrderItemModel {
  const AdminOrderItemModel({
    required this.name,
    required this.price,
    this.quantity = 1,
    this.notes,
  });

  final String name;
  final double price;
  final int quantity;
  final String? notes;

  double get lineTotal => price * quantity;

  Map<String, dynamic> toJson() => {
        'name': name,
        'price': price,
        'quantity': quantity,
        'notes': ?notes,
      };

  factory AdminOrderItemModel.fromJson(Map<String, dynamic> json) {
    final qty = _toInt(json['quantity'], fallback: 1);
    return AdminOrderItemModel(
      name: (json['name'] ?? json['name_ar'] ?? json['product_name'] ?? 'صنف')
          .toString(),
      price: _toDouble(json['price'] ?? json['unit_price']),
      quantity: qty <= 0 ? 1 : qty,
      notes: json['notes']?.toString(),
    );
  }
}

/// Order statuses supported in Super Admin Operations (`OrderDetailsModal.tsx`).
const kAdminOrderStatuses = <String, String>{
  'pending': 'قيد الانتظار',
  'confirmed': 'جاري التحضير',
  'accepted': 'مقبول',
  'preparing': 'قيد التحضير',
  'ready': 'جاهز',
  'picked_up': 'تم الاستلام',
  'delivering': 'قيد التوصيل',
  'delivered': 'تم التوصيل',
  'completed': 'مكتمل',
  'cancelled': 'ملغي',
  'rejected': 'مرفوض',
};

/// Preset order type filters in `OrdersManager.tsx`.
const kAdminOrderTypes = <String, String>{
  '': 'الكل',
  'app': 'تطبيق',
  'manual': 'توصيل سريع',
  'maintenance': 'صيانة وحرفيين',
  'extra_service': 'خدمات إضافية وشحن',
};

/// Admin order / booking view model from `GET /admin/orders` & `/admin/orders/:id`.
@immutable
class AdminOrderModel {
  const AdminOrderModel({
    required this.id,
    required this.displayId,
    required this.orderNumber,
    required this.customerName,
    required this.customerPhone,
    this.providerId,
    this.providerName = '',
    this.providerPhone,
    this.courierId,
    this.courierName,
    this.courierPhone,
    required this.status,
    this.orderType,
    this.source,
    this.items = const [],
    this.price = 0,
    this.deliveryFee = 0,
    this.notes,
    this.pickupAddress,
    this.deliveryAddress,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String displayId;
  final String orderNumber;
  final String customerName;
  final String customerPhone;
  final String? providerId;
  final String providerName;
  final String? providerPhone;
  final String? courierId;
  final String? courierName;
  final String? courierPhone;
  final String status;
  final String? orderType;
  final String? source;
  final List<AdminOrderItemModel> items;
  final double price;
  final double deliveryFee;
  final String? notes;
  final String? pickupAddress;
  final String? deliveryAddress;
  final DateTime createdAt;
  final DateTime? updatedAt;

  double get itemsTotal {
    if (price > 0) return price;
    return items.fold<double>(0, (sum, i) => sum + i.lineTotal);
  }

  double get grandTotal => itemsTotal + deliveryFee;

  bool get isExtraService =>
      orderType == 'extra_service' ||
      source == 'qareeblak_extra_service' ||
      (notes ?? '').contains('خدمات إضافية');

  String get arabicStatusLabel =>
      kAdminOrderStatuses[status.trim()] ?? status;

  String get arabicTypeLabel {
    final t = (orderType ?? '').trim();
    if (t.isNotEmpty && kAdminOrderTypes.containsKey(t)) {
      return kAdminOrderTypes[t]!;
    }
    return isExtraService ? 'خدمات إضافية' : 'طلب عادي';
  }

  String? get resolvedDeliveryAddress {
    final raw = (deliveryAddress ?? '').trim();
    const placeholders = {'n/a', 'na', 'no address', 'بدون عنوان'};
    if (raw.isEmpty || placeholders.contains(raw.toLowerCase())) return null;
    return raw;
  }

  factory AdminOrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    List<dynamic> itemList = const [];
    if (rawItems is List) {
      itemList = rawItems;
    } else if (rawItems is String && rawItems.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(rawItems);
        if (decoded is List) itemList = decoded;
      } catch (_) {}
    }

    final idStr = (json['id'] ?? '').toString();
    return AdminOrderModel(
      id: idStr,
      displayId: (json['display_id'] ?? json['displayId'] ?? idStr).toString(),
      orderNumber:
          (json['order_number'] ?? json['orderNumber'] ?? idStr).toString(),
      customerName:
          (json['customer_name'] ?? json['user_name'] ?? json['customerName'] ?? 'عميل')
              .toString(),
      customerPhone:
          (json['customer_phone'] ?? json['customerPhone'] ?? '').toString(),
      providerId: (json['provider_id'] ?? json['providerId'])?.toString(),
      providerName:
          (json['provider_name'] ?? json['providerName'] ?? '').toString(),
      providerPhone:
          (json['provider_phone'] ?? json['providerPhone'])?.toString(),
      courierId: (json['courier_id'] ?? json['courierId'])?.toString(),
      courierName:
          (json['courier_name'] ?? json['courierName'])?.toString(),
      courierPhone:
          (json['courier_phone'] ?? json['courierPhone'])?.toString(),
      status: (json['status'] ?? 'pending').toString().trim(),
      orderType: (json['order_type'] ?? json['orderType'])?.toString(),
      source: json['source']?.toString(),
      items: itemList
          .whereType<Map>()
          .map((e) => AdminOrderItemModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      price: _toDouble(json['price'] ?? json['total_price']),
      deliveryFee: _toDouble(json['delivery_fee'] ?? json['deliveryFee']),
      notes: json['notes']?.toString(),
      pickupAddress:
          (json['pickup_address'] ?? json['pickupAddress'])?.toString(),
      deliveryAddress:
          (json['delivery_address'] ?? json['deliveryAddress'])?.toString(),
      createdAt: _tryDate(json['created_at'] ?? json['createdAt']) ??
          DateTime.now(),
      updatedAt: _tryDate(json['updated_at'] ?? json['updatedAt']),
    );
  }
}

/// Paginated response from `GET /admin/orders`.
@immutable
class AdminOrdersPage {
  const AdminOrdersPage({
    this.orders = const [],
    this.nextLastId,
    this.hasMore = false,
    this.limit = 25,
  });

  final List<AdminOrderModel> orders;
  final String? nextLastId;
  final bool hasMore;
  final int limit;
}

/// User role filter tabs matching `UserManager.tsx`.
const kAdminUserTypeLabels = <String, String>{
  '': 'الكل',
  'customer': 'العملاء',
  'provider': 'مقدمي الخدمات',
  'partner_courier': 'المناديب',
  'admin': 'المسؤولين',
};

/// Admin CRM user model from `GET /admin/users` & `GET /admin/users/:id`.
@immutable
class AdminUserModel {
  const AdminUserModel({
    required this.id,
    this.displayId,
    required this.name,
    this.email = '',
    this.phone,
    required this.userType,
    this.isBanned = false,
    this.isOnline = false,
    this.isAvailable = false,
    this.totalOrders = 0,
    this.totalBookings = 0,
    this.rating,
    this.createdAt,
  });

  final String id;
  final String? displayId;
  final String name;
  final String email;
  final String? phone;
  final String userType;
  final bool isBanned;
  final bool isOnline;
  final bool isAvailable;
  final int totalOrders;
  final int totalBookings;
  final double? rating;
  final DateTime? createdAt;

  String get arabicRoleLabel {
    return switch (userType.trim().toLowerCase()) {
      'customer' => 'عميل',
      'provider' => 'مقدم خدمة',
      'partner_courier' || 'courier' || 'driver' => 'مندوب',
      'admin' => 'مسؤول',
      'owner' || 'partner_owner' => 'مالك النظام',
      'supervisor' || 'partner_supervisor' => 'مشرف',
      _ => userType,
    };
  }

  factory AdminUserModel.fromJson(Map<String, dynamic> json) {
    final idStr = (json['id'] ?? '').toString();
    return AdminUserModel(
      id: idStr,
      displayId: (json['display_id'] ?? json['displayId'])?.toString(),
      name: (json['name_ar'] ?? json['name'] ?? json['username'] ?? 'مستخدم')
          .toString(),
      email: (json['email'] ?? '').toString(),
      phone: json['phone']?.toString(),
      userType: (json['user_type'] ?? json['type'] ?? json['role'] ?? 'customer')
          .toString()
          .trim(),
      isBanned: _toBool(json['is_banned'] ?? json['isBanned']),
      isOnline: _toBool(json['is_online'] ?? json['isOnline']),
      isAvailable: _toBool(json['is_available'] ?? json['isAvailable']),
      totalOrders: _toInt(json['total_orders'] ?? json['orders_count']),
      totalBookings: _toInt(json['total_bookings'] ?? json['bookings_count']),
      rating: json['rating'] != null ? _toDouble(json['rating']) : null,
      createdAt: _tryDate(json['created_at'] ?? json['createdAt']),
    );
  }
}

/// Paginated response from `GET /admin/users`.
@immutable
class AdminUsersPage {
  const AdminUsersPage({
    this.users = const [],
    this.page = 1,
    this.limit = 25,
    this.total = 0,
    this.totalPages = 1,
  });

  final List<AdminUserModel> users;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
}

/// Available courier record from `GET /admin/couriers/available`.
@immutable
class AvailableCourierModel {
  const AvailableCourierModel({
    required this.id,
    required this.name,
    this.phone,
    this.isAvailable = true,
    this.activeOrders = 0,
  });

  final String id;
  final String name;
  final String? phone;
  final bool isAvailable;
  final int activeOrders;

  factory AvailableCourierModel.fromJson(Map<String, dynamic> json) {
    return AvailableCourierModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name_ar'] ?? json['name'] ?? json['username'] ?? 'مندوب')
          .toString(),
      phone: json['phone']?.toString(),
      isAvailable: _toBool(json['is_available'] ?? json['isAvailable'], fallback: true),
      activeOrders: _toInt(json['active_orders'] ?? json['activeOrders']),
    );
  }
}

/// Live stream event categories for `/admin/live`.
enum AdminLiveEventCategory {
  all,
  orders,
  bookings,
  couriers,
  extraServices;

  String get arabicLabel {
    return switch (this) {
      AdminLiveEventCategory.all => 'الكل',
      AdminLiveEventCategory.orders => 'الطلبات',
      AdminLiveEventCategory.bookings => 'الحجوزات',
      AdminLiveEventCategory.couriers => 'المناديب',
      AdminLiveEventCategory.extraServices => 'خدمات إضافية',
    };
  }
}

/// Normalized Socket.io event row rendered on the Admin Live Operations Monitor.
@immutable
class AdminLiveEventModel {
  const AdminLiveEventModel({
    required this.id,
    required this.eventType,
    required this.category,
    required this.title,
    required this.subtitle,
    this.orderId,
    required this.statusLabel,
    required this.timestamp,
  });

  final String id;
  final String eventType;
  final AdminLiveEventCategory category;
  final String title;
  final String subtitle;
  final String? orderId;
  final String statusLabel;
  final DateTime timestamp;

  factory AdminLiveEventModel.fromSocket(String eventName, dynamic raw) {
    final map = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    final orderId = (map['orderId'] ??
            map['halanOrderId'] ??
            map['bookingId'] ??
            map['id'])
        ?.toString();
    final statusRaw = (map['status'] ?? map['newStatus'] ?? map['courierStatus'])
        ?.toString();
    final customerName =
        (map['customer_name'] ?? map['customerName'] ?? map['userName'])
            ?.toString();
    final driverId = (map['driverId'] ?? map['courierId'])?.toString();
    final now = DateTime.now();

    final category = switch (eventName) {
      'new_booking' || 'new-booking' || 'booking-updated' =>
        AdminLiveEventCategory.bookings,
      'driver-status-changed' => AdminLiveEventCategory.couriers,
      'new_extra_service_order' => AdminLiveEventCategory.extraServices,
      _ => AdminLiveEventCategory.orders,
    };

    final title = switch (eventName) {
      'new_booking' || 'new-booking' =>
        'حجز جديد ${orderId != null ? '#$orderId' : ''}'.trim(),
      'booking-updated' =>
        'تحديث حجز ${orderId != null ? '#$orderId' : ''}'.trim(),
      'order-assigned' =>
        'تم تعيين مندوب للطلب ${orderId != null ? '#$orderId' : ''}'.trim(),
      'order-published' =>
        'نشر طلب متاح ${orderId != null ? '#$orderId' : ''}'.trim(),
      'order-status-changed' =>
        'تغيير حالة الطلب ${orderId != null ? '#$orderId' : ''}'.trim(),
      'new_extra_service_order' =>
        'طلب خدمة إضافية ${map['service'] ?? ''}'.trim(),
      'driver-status-changed' =>
        'تحديث حالة مندوب ${driverId != null ? '#$driverId' : ''}'.trim(),
      _ => 'تحديث طلب ${orderId != null ? '#$orderId' : ''}'.trim(),
    };

    final parts = <String>[
      if (customerName != null && customerName.isNotEmpty) 'العميل: $customerName',
      if (map['statusMessage'] != null) map['statusMessage'].toString(),
      if (map['type'] != null) 'النوع: ${map['type']}',
    ];

    return AdminLiveEventModel(
      id: '${now.microsecondsSinceEpoch}-$eventName-${orderId ?? ''}',
      eventType: eventName,
      category: category,
      title: title,
      subtitle: parts.isEmpty ? 'حدث فوري مباشر من الخادم' : parts.join(' • '),
      orderId: orderId,
      statusLabel: statusRaw != null && statusRaw.isNotEmpty
          ? (kAdminOrderStatuses[statusRaw] ?? statusRaw)
          : 'مباشر',
      timestamp: now,
    );
  }
}

/// Phase 6B-ready financial overview summary (`GET /admin/finance/summary`).
@immutable
class AdminFinanceSummaryModel {
  const AdminFinanceSummaryModel({
    this.totalRevenue = 0,
    this.platformCommission = 0,
    this.totalProviderEarnings = 0,
    this.totalPayouts = 0,
    this.pendingBalance = 0,
    this.completedOrders = 0,
    this.unpaidBookingsCount = 0,
    this.rawData = const {},
  });

  final double totalRevenue;
  final double platformCommission;
  final double totalProviderEarnings;
  final double totalPayouts;
  final double pendingBalance;
  final int completedOrders;
  final int unpaidBookingsCount;
  final Map<String, dynamic> rawData;

  double get remainingPayouts {
    if (pendingBalance > 0) return pendingBalance;
    final diff = totalProviderEarnings - totalPayouts;
    return diff > 0 ? diff : 0;
  }

  factory AdminFinanceSummaryModel.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;
    final gross = _toDouble(
      data['total_gross_value'] ?? data['total_revenue'] ?? data['totalRevenue'],
    );
    final commission = _toDouble(
      data['total_platform_commission'] ??
          data['platform_commission'] ??
          data['commission'],
    );
    final provEarnings = _toDouble(
      data['total_provider_earnings'],
      fallback: gross > commission ? gross - commission : 0,
    );
    final payoutsMade = _toDouble(
      data['total_payouts_made'] ?? data['total_payouts'] ?? data['paid_amount'],
    );
    return AdminFinanceSummaryModel(
      totalRevenue: gross,
      platformCommission: commission,
      totalProviderEarnings: provEarnings,
      totalPayouts: payoutsMade,
      pendingBalance:
          _toDouble(data['pending_balance'] ?? data['net_balance']),
      completedOrders:
          _toInt(data['completed_orders'] ?? data['orders_count']),
      unpaidBookingsCount: _toInt(data['unpaid_bookings_count']),
      rawData: data,
    );
  }
}

/// Phase 6B-ready provider performance report (`GET /admin/providers-performance`).
@immutable
class ProviderPerformanceModel {
  const ProviderPerformanceModel({
    required this.providerId,
    required this.providerName,
    this.category,
    this.totalOrders = 0,
    this.completedOrders = 0,
    this.totalRevenue = 0,
    this.commissionDue = 0,
    this.totalPaid = 0,
    this.netBalance = 0,
  });

  final String providerId;
  final String providerName;
  final String? category;
  final int totalOrders;
  final int completedOrders;
  final double totalRevenue;
  final double commissionDue;
  final double totalPaid;
  final double netBalance;

  factory ProviderPerformanceModel.fromJson(Map<String, dynamic> json) {
    return ProviderPerformanceModel(
      providerId: (json['provider_id'] ?? json['id'] ?? '').toString(),
      providerName:
          (json['provider_name'] ?? json['name'] ?? 'مقدم خدمة').toString(),
      category: json['category']?.toString(),
      totalOrders: _toInt(json['total_orders']),
      completedOrders: _toInt(json['completed_orders']),
      totalRevenue: _toDouble(json['total_revenue']),
      commissionDue: _toDouble(json['commission_due'] ?? json['commission']),
      totalPaid: _toDouble(json['total_paid']),
      netBalance: _toDouble(json['net_balance']),
    );
  }
}

/// Phase 6B-ready payout record (`GET /admin/finance/payouts`).
@immutable
class AdminPayoutModel {
  const AdminPayoutModel({
    required this.id,
    required this.providerId,
    this.providerName = '',
    required this.amount,
    this.method = 'cash',
    this.reference,
    this.status = 'completed',
    this.createdAt,
  });

  final String id;
  final String providerId;
  final String providerName;
  final double amount;
  final String method;
  final String? reference;
  final String status;
  final DateTime? createdAt;

  factory AdminPayoutModel.fromJson(Map<String, dynamic> json) {
    return AdminPayoutModel(
      id: (json['id'] ?? '').toString(),
      providerId: (json['provider_id'] ?? json['providerId'] ?? '').toString(),
      providerName:
          (json['provider_name'] ?? json['providerName'] ?? '').toString(),
      amount: _toDouble(json['amount']),
      method:
          (json['payout_method'] ?? json['method'] ?? 'cash').toString(),
      reference:
          (json['reference_number'] ?? json['reference'])?.toString(),
      status: (json['status'] ?? 'completed').toString(),
      createdAt: _tryDate(json['created_at'] ?? json['createdAt']),
    );
  }
}

/// Phase 6B-ready audit log entry (`GET /admin/audit-logs`).
@immutable
class AdminAuditLogModel {
  const AdminAuditLogModel({
    required this.id,
    this.adminId,
    this.adminName,
    required this.action,
    this.entityType,
    this.entityId,
    this.description = '',
    this.oldValue,
    this.newValue,
    this.ipAddress,
    this.createdAt,
  });

  final String id;
  final String? adminId;
  final String? adminName;
  final String action;
  final String? entityType;
  final String? entityId;
  final String description;
  final String? oldValue;
  final String? newValue;
  final String? ipAddress;
  final DateTime? createdAt;

  String get arabicActionLabel {
    return switch (action) {
      'force_edit' => 'تعديل قسري',
      'force_status' => 'تغيير حالة',
      'reassign' => 'إعادة تعيين',
      'ban' => 'حظر مستخدم',
      'unban' => 'إلغاء حظر',
      'edit_profile' => 'تعديل بيانات',
      'reset_password' => 'تغيير كلمة مرور',
      'create_payout' => 'تسوية مالية',
      'delete' => 'حذف',
      'create' => 'إنشاء',
      'login' => 'دخول',
      _ => action,
    };
  }

  factory AdminAuditLogModel.fromJson(Map<String, dynamic> json) {
    return AdminAuditLogModel(
      id: (json['id'] ?? '').toString(),
      adminId: (json['admin_id'] ?? json['adminId'])?.toString(),
      adminName: (json['admin_name'] ?? json['adminName'])?.toString(),
      action: (json['action'] ?? '').toString(),
      entityType: (json['entity_type'] ?? json['entityType'])?.toString(),
      entityId: (json['display_entity_id'] ?? json['entity_id'] ?? json['entityId'])
          ?.toString(),
      description:
          (json['description'] ?? json['details'] ?? '').toString(),
      oldValue: json['old_value']?.toString(),
      newValue: json['new_value']?.toString(),
      ipAddress: (json['ip_address'] ?? json['ipAddress'])?.toString(),
      createdAt: _tryDate(json['created_at'] ?? json['createdAt']),
    );
  }
}

/// Paginated response from `GET /admin/audit-logs`.
@immutable
class AdminAuditLogsPage {
  const AdminAuditLogsPage({
    this.logs = const [],
    this.page = 1,
    this.total = 0,
    this.totalPages = 1,
  });

  final List<AdminAuditLogModel> logs;
  final int page;
  final int total;
  final int totalPages;
}

/// Wheel prize configuration managed on `/admin/wheel`.
@immutable
class AdminWheelPrizeModel {
  const AdminWheelPrizeModel({
    required this.id,
    required this.name,
    this.prizeType = 'discount_percent',
    this.prizeValue = 0,
    this.providerId,
    this.probability = 10,
    this.color = '#4F46E5',
    this.minOrderAmount = 0,
    this.expiryDays = 7,
    this.maxUses,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String prizeType; // 'discount_percent' | 'discount_flat' | 'free_delivery'
  final double prizeValue;
  final String? providerId;
  final double probability;
  final String color;
  final double minOrderAmount;
  final int expiryDays;
  final int? maxUses;
  final bool isActive;

  String get arabicTypeLabel {
    return switch (prizeType) {
      'discount_percent' => 'خصم مئوي (%)',
      'discount_flat' => 'خصم ثابت (ج.م)',
      'discount' => 'خصم',
      'free_delivery' => 'توصيل مجاني',
      'free_service' => 'خدمة مجانية',
      'money' => 'رصيد / جائزة نقدية',
      'hard_luck' => 'حظ أوفر',
      'no_prize' => 'بدون جائزة',
      _ => prizeType,
    };
  }

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'prize_type': prizeType,
        'prize_value': prizeValue,
        'provider_id': providerId != null && providerId!.trim().isNotEmpty
            ? int.tryParse(providerId!.trim())
            : null,
        'probability': probability,
        'color': color,
        'min_order_amount': minOrderAmount,
        'expiry_days': expiryDays,
        'max_uses': maxUses,
        'is_active': isActive,
      };

  factory AdminWheelPrizeModel.fromJson(Map<String, dynamic> json) {
    return AdminWheelPrizeModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'جائزة').toString(),
      prizeType: (json['prize_type'] ?? 'discount_percent').toString(),
      prizeValue: _toDouble(json['prize_value']),
      providerId: json['provider_id']?.toString(),
      probability: _toDouble(json['probability'], fallback: 10),
      color: (json['color'] ?? '#4F46E5').toString(),
      minOrderAmount: _toDouble(json['min_order_amount']),
      expiryDays: _toInt(json['expiry_days'], fallback: 7),
      maxUses: json['max_uses'] != null ? _toInt(json['max_uses']) : null,
      isActive: _toBool(json['is_active'], fallback: true),
    );
  }
}

/// Geographic service zone model (`GET /admin/zones` or fallback defaults).
@immutable
class AdminZoneModel {
  const AdminZoneModel({
    required this.id,
    required this.name,
    required this.centerLat,
    required this.centerLng,
    this.radiusKm = 6.0,
    this.deliveryFee = 20,
    this.isActive = true,
  });

  final String id;
  final String name;
  final double centerLat;
  final double centerLng;
  final double radiusKm;
  final double deliveryFee;
  final bool isActive;

  factory AdminZoneModel.fromJson(Map<String, dynamic> json) {
    return AdminZoneModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['name_ar'] ?? 'منطقة خدمة').toString(),
      centerLat: _toDouble(json['center_lat'] ?? json['lat'], fallback: 27.269),
      centerLng: _toDouble(json['center_lng'] ?? json['lng'], fallback: 31.308),
      radiusKm: _toDouble(json['radius_km'], fallback: 6.0),
      deliveryFee: _toDouble(json['delivery_fee'], fallback: 20),
      isActive: _toBool(json['is_active'], fallback: true),
    );
  }
}

/// Customer / provider support complaint model (`GET /admin/complaints`).
@immutable
class AdminComplaintModel {
  const AdminComplaintModel({
    required this.id,
    this.userName = 'مستخدم',
    this.userPhone,
    required this.subject,
    required this.message,
    this.status = 'pending',
    this.orderId,
    this.createdAt,
  });

  final String id;
  final String userName;
  final String? userPhone;
  final String subject;
  final String message;
  final String status; // 'pending' | 'resolved' | 'closed'
  final String? orderId;
  final DateTime? createdAt;

  bool get isPending => status == 'pending';

  String get arabicStatusLabel {
    return switch (status) {
      'pending' => 'معلقة',
      'resolved' => 'تم الحل',
      'closed' => 'مغلقة',
      _ => status,
    };
  }

  factory AdminComplaintModel.fromJson(Map<String, dynamic> json) {
    return AdminComplaintModel(
      id: (json['id'] ?? '').toString(),
      userName:
          (json['user_name'] ?? json['customer_name'] ?? 'مستخدم').toString(),
      userPhone: (json['user_phone'] ?? json['phone'])?.toString(),
      subject: (json['subject'] ?? json['title'] ?? 'بلاغ / شكوى').toString(),
      message: (json['message'] ?? json['description'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      orderId: (json['order_id'] ?? json['booking_id'])?.toString(),
      createdAt: _tryDate(json['created_at'] ?? json['createdAt']),
    );
  }
}

/// Server health check result (`GET /health`).
@immutable
class ServerHealthResult {
  const ServerHealthResult({
    required this.ok,
    required this.message,
    this.latencyMs,
  });

  final bool ok;
  final String message;
  final int? latencyMs;
}

/// Phase 6B-ready WhatsApp Evolution API status (`GET /whatsapp/status`).
@immutable
class WhatsAppStatusModel {
  const WhatsAppStatusModel({
    this.connected = false,
    this.state = 'disconnected',
    this.instanceName,
    this.phoneNumber,
    this.message,
  });

  final bool connected;
  final String state;
  final String? instanceName;
  final String? phoneNumber;
  final String? message;

  factory WhatsAppStatusModel.fromJson(Map<String, dynamic> json) {
    final nestedStatus = json['status'];
    final statusMap = nestedStatus is Map
        ? Map<String, dynamic>.from(nestedStatus)
        : json;
    final rawInstance = statusMap['instance'] ?? json['instance'];
    final instanceMap =
        rawInstance is Map ? Map<String, dynamic>.from(rawInstance) : null;

    final resolvedState = (instanceMap?['state'] ??
            statusMap['state'] ??
            (nestedStatus is String ? nestedStatus : null) ??
            '')
        .toString()
        .trim();
    final connected = _toBool(statusMap['connected']) ||
        _toBool(json['connected']) ||
        resolvedState.toLowerCase() == 'open' ||
        resolvedState.toLowerCase() == 'connected';
    return WhatsAppStatusModel(
      connected: connected,
      state: resolvedState.isNotEmpty
          ? resolvedState
          : (connected ? 'open' : 'disconnected'),
      instanceName: (instanceMap?['instanceName'] ??
              instanceMap?['name'] ??
              statusMap['instance'] ??
              json['instance'])
          ?.toString(),
      phoneNumber: (statusMap['phone'] ??
              instanceMap?['owner'] ??
              json['phone'])
          ?.toString(),
      message: (statusMap['message'] ?? json['message'])?.toString(),
    );
  }
}

/// Safe endpoint result wrapper for operations whose backend route may be unmounted (404/405).
@immutable
class AdminEndpointResult {
  const AdminEndpointResult({
    required this.success,
    required this.message,
    this.isUnsupportedEndpoint = false,
  });

  final bool success;
  final String message;
  final bool isUnsupportedEndpoint;
}
