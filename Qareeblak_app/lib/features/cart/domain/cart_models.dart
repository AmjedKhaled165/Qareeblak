import 'package:flutter/foundation.dart';

import '../../explore/domain/discovery_models.dart';

double _parseCartDouble(dynamic value, {double fallback = 0.0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().trim()) ?? fallback;
}

int _parseCartInt(dynamic value, {int fallback = 1}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim()) ?? fallback;
}

/// Persistent item stored inside the customer's global cart.
@immutable
class CartItemModel {
  const CartItemModel({
    required this.id,
    required this.providerId,
    required this.providerName,
    required this.name,
    required this.price,
    this.quantity = 1,
    this.image,
    this.offer,
  });

  final String id;
  final String providerId;
  final String providerName;
  final String name;
  final double price;
  final int quantity;
  final String? image;
  final ServiceOfferModel? offer;

  bool get hasActiveDiscount => offer?.isDiscount ?? false;
  bool get hasActiveBundle => offer?.isBundle ?? false;

  double get effectiveUnitPrice {
    if (!hasActiveDiscount) return price;
    final pct = offer!.discountPercent!.clamp(0, 100);
    return (price * (1 - pct / 100.0)).roundToDouble();
  }

  int get freeQuantity {
    if (!hasActiveBundle || quantity <= 0) return 0;
    return (quantity ~/ offer!.bundleCount!) * offer!.bundleFreeCount!;
  }

  double get lineTotal => effectiveUnitPrice * quantity;

  CartItemModel copyWith({int? quantity}) {
    return CartItemModel(
      id: id,
      providerId: providerId,
      providerName: providerName,
      name: name,
      price: price,
      quantity: quantity ?? this.quantity,
      image: image,
      offer: offer,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'providerId': providerId,
      'providerName': providerName,
      'name': name,
      'price': price,
      'quantity': quantity,
      if (image != null) 'image': image,
      if (offer != null)
        'offer': {
          'type': offer!.type,
          if (offer!.discountPercent != null)
            'discountPercent': offer!.discountPercent,
          if (offer!.bundleCount != null) 'bundleCount': offer!.bundleCount,
          if (offer!.bundleFreeCount != null)
            'bundleFreeCount': offer!.bundleFreeCount,
          if (offer!.endDate != null)
            'endDate': offer!.endDate!.toIso8601String(),
        },
    };
  }

  Map<String, dynamic> toCheckoutJson() {
    final activeOffer = (offer?.isActive ?? false) ? offer : null;
    final calculatedFree = freeQuantity;
    return {
      'id': id,
      'providerId': providerId,
      'providerName': providerName,
      'name': name,
      'price': effectiveUnitPrice,
      if (activeOffer != null) 'originalPrice': price,
      'quantity': quantity < 1 ? 1 : quantity,
      if (activeOffer != null)
        'offer': {
          'type': activeOffer.type,
          if (activeOffer.discountPercent != null)
            'discountPercent': activeOffer.discountPercent,
          if (activeOffer.bundleCount != null)
            'bundleCount': activeOffer.bundleCount,
          if (activeOffer.bundleFreeCount != null)
            'bundleFreeCount': activeOffer.bundleFreeCount,
          if (activeOffer.endDate != null)
            'endDate': activeOffer.endDate!.toIso8601String(),
        },
      if (calculatedFree > 0) 'freeQuantity': calculatedFree,
    };
  }

  factory CartItemModel.fromJson(Map<String, dynamic> json) {
    final rawOffer = json['offer'];
    return CartItemModel(
      id: (json['id'] ?? '').toString(),
      providerId: (json['providerId'] ?? '').toString(),
      providerName: (json['providerName'] ?? 'مقدم خدمة').toString(),
      name: (json['name'] ?? 'منتج').toString(),
      price: _parseCartDouble(json['price']),
      quantity: _parseCartInt(json['quantity'], fallback: 1),
      image: json['image']?.toString(),
      offer: rawOffer is Map
          ? ServiceOfferModel.fromJson(Map<String, dynamic>.from(rawOffer))
          : null,
    );
  }
}

/// Item staged in InfoCart mode to append to an active delivery order.
@immutable
class InfoCartItemModel {
  const InfoCartItemModel({
    required this.id,
    required this.providerId,
    required this.providerName,
    required this.name,
    required this.price,
    this.quantity = 1,
  });

  final String id;
  final String providerId;
  final String providerName;
  final String name;
  final double price;
  final int quantity;

  double get lineTotal => price * quantity;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'price': price,
      'quantity': quantity,
    };
  }
}

@immutable
class CheckoutResult {
  const CheckoutResult({
    required this.orderIds,
    this.trackingCode,
    this.encryptedParentId,
  });

  final List<String> orderIds;
  final String? trackingCode;
  final String? encryptedParentId;

  String? get primaryTrackId {
    if (encryptedParentId != null && encryptedParentId!.isNotEmpty) {
      return encryptedParentId;
    }
    if (orderIds.isNotEmpty) {
      return orderIds.first;
    }
    return null;
  }
}
