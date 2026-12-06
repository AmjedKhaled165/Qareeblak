import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../explore/domain/category_utils.dart';

double _parseTrackDouble(dynamic v, {double fallback = 0.0}) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim()) ?? fallback;
}

int _parseTrackInt(dynamic v, {int fallback = 1}) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString().trim()) ?? fallback;
}

String? _trackNonEmpty(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// Normalizes status strings from Halan & Bookings endpoints into the 5 canonical
/// tracking stages (`pending` -> `confirmed` -> `ready_for_pickup` -> `in_transit` -> `delivered`)
/// plus `cancelled`. Matches `normalizeTrackingStatus` in `src/app/track/[id]/page.tsx`.
String normalizeTrackingStatus(String? status) {
  final raw = (status ?? '').trim().toLowerCase();
  const aliases = <String, String>{
    'تم استلام الطلب': 'pending',
    'new': 'pending',
    'pending': 'pending',
    'assigned': 'pending',
    'pending_appointment': 'pending',
    'جاري التحضير': 'confirmed',
    'جاري التنفيذ': 'confirmed',
    'processing': 'confirmed',
    'confirmed': 'confirmed',
    'accepted': 'confirmed',
    'تم التجهيز': 'ready_for_pickup',
    'تم التحضير': 'ready_for_pickup',
    'جاهز للاستلام': 'ready_for_pickup',
    'ready': 'ready_for_pickup',
    'completed': 'ready_for_pickup',
    'مكتمل': 'ready_for_pickup',
    'ready_for_pickup': 'ready_for_pickup',
    'تم الاستلام من المطعم': 'in_transit',
    'جاري التوصيل': 'in_transit',
    'picked_up': 'in_transit',
    'in_transit': 'in_transit',
    'تم التوصيل': 'delivered',
    'delivered': 'delivered',
    'ملغي': 'cancelled',
    'cancelled': 'cancelled',
    'canceled': 'cancelled',
    'rejected': 'cancelled',
  };
  return aliases[raw] ?? (raw.isEmpty ? 'pending' : raw);
}

@immutable
class TrackingStageInfo {
  const TrackingStageInfo({
    required this.step,
    required this.normalizedStatus,
    required this.label,
    required this.color,
    required this.icon,
  });

  final int step; // 0 = cancelled, 1..5 = stages
  final String normalizedStatus;
  final String label;
  final Color color;
  final IconData icon;
}

TrackingStageInfo getTrackingStageInfo(String? rawStatus) {
  final norm = normalizeTrackingStatus(rawStatus);
  switch (norm) {
    case 'confirmed':
      return const TrackingStageInfo(
        step: 2,
        normalizedStatus: 'confirmed',
        label: 'جاري التحضير',
        color: AppColors.secondary,
        icon: LucideIcons.chefHat,
      );
    case 'ready_for_pickup':
      return const TrackingStageInfo(
        step: 3,
        normalizedStatus: 'ready_for_pickup',
        label: 'تم التحضير',
        color: AppColors.success,
        icon: LucideIcons.store,
      );
    case 'in_transit':
      return const TrackingStageInfo(
        step: 4,
        normalizedStatus: 'in_transit',
        label: 'جاري التوصيل',
        color: AppColors.violet,
        icon: LucideIcons.truck,
      );
    case 'delivered':
      return const TrackingStageInfo(
        step: 5,
        normalizedStatus: 'delivered',
        label: 'تم التوصيل',
        color: AppColors.success,
        icon: LucideIcons.circleCheck,
      );
    case 'cancelled':
      return const TrackingStageInfo(
        step: 0,
        normalizedStatus: 'cancelled',
        label: 'تم الإلغاء',
        color: AppColors.error,
        icon: LucideIcons.x,
      );
    case 'pending':
    default:
      return const TrackingStageInfo(
        step: 1,
        normalizedStatus: 'pending',
        label: 'تم استلام الطلب',
        color: AppColors.warning,
        icon: LucideIcons.package,
      );
  }
}

@immutable
class TrackedOrderItem {
  const TrackedOrderItem({
    required this.name,
    required this.price,
    required this.quantity,
    this.notes,
    this.freeQuantity = 0,
  });

  final String name;
  final double price;
  final int quantity;
  final String? notes;
  final int freeQuantity;

  factory TrackedOrderItem.fromJson(Map<String, dynamic> json) {
    return TrackedOrderItem(
      name: (json['name'] ?? json['name_ar'] ?? 'صنف').toString(),
      price: _parseTrackDouble(json['price'] ?? json['unit_price']),
      quantity: _parseTrackInt(json['quantity'], fallback: 1),
      notes: _trackNonEmpty(json['notes']),
      freeQuantity: _parseTrackInt(
        json['freeQuantity'] ?? json['free_quantity'],
        fallback: 0,
      ),
    );
  }
}

@immutable
class TrackedSubOrder {
  const TrackedSubOrder({
    required this.id,
    this.displayId,
    required this.providerName,
    required this.status,
    required this.price,
    this.items = const [],
    this.courierId,
    this.courierName,
    this.courierPhone,
    this.courierCashNumber,
    this.courierInstapayAccount,
  });

  final String id;
  final String? displayId;
  final String providerName;
  final String status;
  final double price;
  final List<TrackedOrderItem> items;
  final String? courierId;
  final String? courierName;
  final String? courierPhone;
  final String? courierCashNumber;
  final String? courierInstapayAccount;

  double get computedPrice {
    if (price > 0) return price;
    return items.fold<double>(0.0, (s, i) => s + (i.price * i.quantity));
  }

  factory TrackedSubOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final itemsList = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => TrackedOrderItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <TrackedOrderItem>[];

    return TrackedSubOrder(
      id: (json['id'] ?? '').toString(),
      displayId: _trackNonEmpty(json['display_id']),
      providerName: (json['provider_name'] ?? 'متجر').toString(),
      status: (json['status'] ?? 'pending').toString(),
      price: _parseTrackDouble(json['price']),
      items: itemsList,
      courierId: _trackNonEmpty(json['courier_id'] ?? json['courierId']),
      courierName: _trackNonEmpty(json['courier_name']),
      courierPhone: _trackNonEmpty(json['courier_phone']),
      courierCashNumber: _trackNonEmpty(json['courier_cash_number']),
      courierInstapayAccount: _trackNonEmpty(json['courier_instapay_account']),
    );
  }
}

@immutable
class TrackedOrderModel {
  const TrackedOrderModel({
    required this.id,
    this.displayId,
    this.orderNumber,
    required this.customerName,
    this.customerPhone,
    this.deliveryAddress,
    this.pickupAddress,
    required this.status,
    this.items = const [],
    this.deliveryFee = 0,
    this.notes,
    this.createdAt,
    this.halanOrderId,
    this.courierId,
    this.courierEncodedId,
    this.courierName,
    this.courierPhone,
    this.courierCashNumber,
    this.courierInstapayAccount,
    this.providerId,
    this.providerName,
    this.isParent = false,
    this.totalPrice,
    this.subOrders = const [],
    this.appointmentType,
    this.appointmentDate,
    this.serviceName,
    this.category,
  });

  final String id;
  final String? displayId;
  final String? orderNumber;
  final String customerName;
  final String? customerPhone;
  final String? deliveryAddress;
  final String? pickupAddress;
  final String status;
  final List<TrackedOrderItem> items;
  final double deliveryFee;
  final String? notes;
  final DateTime? createdAt;
  final String? halanOrderId;
  final String? courierId;
  final String? courierEncodedId;
  final String? courierName;
  final String? courierPhone;
  final String? courierCashNumber;
  final String? courierInstapayAccount;
  final String? providerId;
  final String? providerName;
  final bool isParent;
  final double? totalPrice;
  final List<TrackedSubOrder> subOrders;
  final String? appointmentType;
  final DateTime? appointmentDate;
  final String? serviceName;
  final String? category;

  String get displayNumber => displayId ?? orderNumber ?? id;

  String? get activeCourierId {
    if (courierEncodedId != null && courierEncodedId!.isNotEmpty) {
      return courierEncodedId;
    }
    if (courierId != null && courierId!.isNotEmpty) {
      return courierId;
    }
    for (final sub in subOrders) {
      if (sub.courierId != null && sub.courierId!.isNotEmpty) {
        return sub.courierId;
      }
    }
    return null;
  }

  bool get isMaintenanceOrder {
    if (appointmentType == 'maintenance' ||
        status == 'pending_appointment' ||
        status == 'provider_rescheduled' ||
        status == 'customer_rescheduled') {
      return true;
    }
    return isMaintenanceProvider(category) ||
        isMaintenanceProvider(serviceName) ||
        isMaintenanceProvider(providerName);
  }

  bool get _hasAnySubPastConfirm {
    const locked = {'ready_for_pickup', 'in_transit', 'delivered', 'cancelled'};
    if (locked.contains(normalizeTrackingStatus(status))) return true;
    for (final s in subOrders) {
      if (locked.contains(normalizeTrackingStatus(s.status))) return true;
    }
    return false;
  }

  int remainingModifySeconds({DateTime? now}) {
    if (createdAt == null || _hasAnySubPastConfirm) return 0;
    final elapsed = (now ?? DateTime.now()).difference(createdAt!).inSeconds;
    final left = 300 - elapsed;
    return left > 0 ? left : 0;
  }

  bool canModifyNow({DateTime? now}) => remainingModifySeconds(now: now) > 0;

  double get itemsTotal {
    if (isParent && subOrders.isNotEmpty) {
      return subOrders.fold<double>(0.0, (s, sub) => s + sub.computedPrice);
    }
    if (items.isNotEmpty) {
      return items.fold<double>(0.0, (s, i) => s + (i.price * i.quantity));
    }
    final tp = totalPrice ?? 0;
    return (tp - deliveryFee).clamp(0.0, double.infinity);
  }

  double get grandTotal {
    if (totalPrice != null && totalPrice! > 0 && !isParent) {
      return totalPrice! + deliveryFee;
    }
    return itemsTotal + deliveryFee;
  }

  factory TrackedOrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final parsedItems = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => TrackedOrderItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <TrackedOrderItem>[];

    final rawSubs = json['sub_orders'];
    final parsedSubs = rawSubs is List
        ? rawSubs
            .whereType<Map>()
            .map((e) => TrackedSubOrder.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <TrackedSubOrder>[];

    final rawCreated = json['created_at'] ?? json['createdAt'];
    final rawAppt = json['appointment_date'] ?? json['appointmentDate'];

    return TrackedOrderModel(
      id: (json['id'] ?? '').toString(),
      displayId: _trackNonEmpty(json['display_id']),
      orderNumber: _trackNonEmpty(json['order_number']),
      customerName:
          _trackNonEmpty(json['customer_name'] ?? json['userName']) ?? 'عميل قريبلك',
      customerPhone: _trackNonEmpty(json['customer_phone'] ?? json['phone']),
      deliveryAddress:
          _trackNonEmpty(json['delivery_address'] ?? json['address']),
      pickupAddress: _trackNonEmpty(json['pickup_address']),
      status: (json['status'] ?? 'pending').toString(),
      items: parsedItems,
      deliveryFee: _parseTrackDouble(json['delivery_fee']),
      notes: _trackNonEmpty(json['notes']),
      createdAt:
          rawCreated != null ? DateTime.tryParse(rawCreated.toString()) : null,
      halanOrderId: _trackNonEmpty(
        json['encoded_halan_order_id'] ??
            json['halan_order_id'] ??
            json['halanOrderId'],
      ),
      courierId: _trackNonEmpty(json['courier_id']),
      courierEncodedId: _trackNonEmpty(json['courierId']),
      courierName: _trackNonEmpty(json['courier_name']),
      courierPhone: _trackNonEmpty(json['courier_phone']),
      courierCashNumber: _trackNonEmpty(json['courier_cash_number']),
      courierInstapayAccount: _trackNonEmpty(json['courier_instapay_account']),
      providerId: _trackNonEmpty(json['provider_id'] ?? json['providerId']),
      providerName: _trackNonEmpty(json['provider_name'] ?? json['providerName']),
      isParent: json['is_parent'] == true,
      totalPrice: json['total_price'] != null || json['price'] != null
          ? _parseTrackDouble(json['total_price'] ?? json['price'])
          : null,
      subOrders: parsedSubs,
      appointmentType: _trackNonEmpty(json['appointment_type']),
      appointmentDate:
          rawAppt != null ? DateTime.tryParse(rawAppt.toString()) : null,
      serviceName: _trackNonEmpty(json['service_name']),
      category: _trackNonEmpty(json['category']),
    );
  }
}

@immutable
class CourierLocationPoint {
  const CourierLocationPoint({
    required this.position,
    this.heading = 0,
    this.driverName,
    required this.timestamp,
  });

  final LatLng position;
  final double heading;
  final String? driverName;
  final DateTime timestamp;
}
