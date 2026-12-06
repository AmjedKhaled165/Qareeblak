import 'package:flutter/foundation.dart';

double _parseDouble(dynamic value, {double fallback = 0.0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().trim()) ?? fallback;
}

int _parseInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim()) ??
      double.tryParse(value.toString().trim())?.toInt() ??
      fallback;
}

bool _parseBool(dynamic value, {bool fallback = false}) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is num) return value != 0;
  final normalized = value.toString().trim().toLowerCase();
  if (normalized == 'true' || normalized == '1') return true;
  if (normalized == 'false' || normalized == '0') return false;
  return fallback;
}

String? _nonEmptyString(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty ? null : s;
}

/// Promotional offer attached to a [ServiceItemModel].
@immutable
class ServiceOfferModel {
  const ServiceOfferModel({
    required this.type,
    this.discountPercent,
    this.bundleCount,
    this.bundleFreeCount,
    this.endDate,
  });

  final String type; // 'discount' | 'bundle'
  final double? discountPercent;
  final int? bundleCount;
  final int? bundleFreeCount;
  final DateTime? endDate;

  bool get isExpired => endDate != null && endDate!.isBefore(DateTime.now());
  bool get isActive => !isExpired;

  bool get isDiscount =>
      isActive &&
      type == 'discount' &&
      discountPercent != null &&
      discountPercent! > 0;

  bool get isBundle =>
      isActive &&
      type == 'bundle' &&
      bundleCount != null &&
      bundleCount! > 0 &&
      bundleFreeCount != null &&
      bundleFreeCount! > 0;

  String? get badgeLabel {
    if (isDiscount) {
      return 'خصم ${discountPercent!.round()}%';
    }
    if (isBundle) {
      return 'اشتر $bundleCount + $bundleFreeCount هدية';
    }
    return null;
  }

  factory ServiceOfferModel.fromJson(Map<String, dynamic> json) {
    final rawType =
        (json['type'] ?? json['offer_type'] ?? 'discount').toString().trim();
    final rawEnd =
        _nonEmptyString(json['endDate'] ?? json['expiresAt'] ?? json['offer_end_date']);
    DateTime? parsedEnd;
    if (rawEnd != null) {
      parsedEnd = DateTime.tryParse(rawEnd);
    }

    final rawDiscount =
        json['discountPercent'] ?? json['discount_percent'] ?? json['offer_percentage'];
    final rawBundleCount = json['bundleCount'] ?? json['bundle_count'];
    final rawBundleFree = json['bundleFreeCount'] ?? json['bundle_free_count'];

    return ServiceOfferModel(
      type: rawType,
      discountPercent: rawDiscount != null ? _parseDouble(rawDiscount) : null,
      bundleCount: rawBundleCount != null ? _parseInt(rawBundleCount) : null,
      bundleFreeCount: rawBundleFree != null ? _parseInt(rawBundleFree) : null,
      endDate: parsedEnd,
    );
  }
}

/// A service or menu item offered by a provider.
@immutable
class ServiceItemModel {
  const ServiceItemModel({
    required this.id,
    required this.name,
    this.description,
    required this.price,
    this.image,
    this.offer,
  });

  final String id;
  final String name;
  final String? description;
  final double price;
  final String? image;
  final ServiceOfferModel? offer;

  bool get hasActiveDiscount => offer?.isDiscount ?? false;
  bool get hasActiveBundle => offer?.isBundle ?? false;

  double get effectivePrice {
    if (!hasActiveDiscount) return price;
    final pct = offer!.discountPercent!.clamp(0, 100);
    return price * (1 - pct / 100.0);
  }

  int bundleFreeQuantityFor(int purchasedQty) {
    if (!hasActiveBundle || purchasedQty <= 0) return 0;
    final count = offer!.bundleCount!;
    final freeCount = offer!.bundleFreeCount!;
    return (purchasedQty ~/ count) * freeCount;
  }

  factory ServiceItemModel.fromJson(Map<String, dynamic> json) {
    ServiceOfferModel? parsedOffer;
    final rawOffer = json['offer'];
    if (rawOffer is Map<String, dynamic>) {
      parsedOffer = ServiceOfferModel.fromJson(rawOffer);
    } else if (rawOffer is Map) {
      parsedOffer = ServiceOfferModel.fromJson(
        Map<String, dynamic>.from(rawOffer),
      );
    } else if (_parseBool(json['has_offer']) || _parseBool(json['is_offer'])) {
      parsedOffer = ServiceOfferModel.fromJson(json);
    }

    return ServiceItemModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'خدمة').toString(),
      description: _nonEmptyString(json['description']),
      price: _parseDouble(json['price']),
      image: _nonEmptyString(json['image'] ?? json['image_url']),
      offer: parsedOffer,
    );
  }
}

/// Verified customer review belonging to a provider.
@immutable
class ReviewModel {
  const ReviewModel({
    required this.id,
    required this.userName,
    required this.rating,
    required this.comment,
    this.date,
  });

  final String id;
  final String userName;
  final int rating;
  final String comment;
  final String? date;

  factory ReviewModel.fromJson(Map<String, dynamic> json) {
    return ReviewModel(
      id: (json['id'] ?? '').toString(),
      userName:
          _nonEmptyString(json['userName'] ?? json['user_name']) ?? 'عميل قريبلك',
      rating: _parseInt(json['rating'], fallback: 5).clamp(1, 5),
      comment: _nonEmptyString(json['comment']) ?? '',
      date: _nonEmptyString(
        json['date'] ?? json['review_date'] ?? json['created_at'],
      ),
    );
  }
}

/// Service provider / storefront model matching backend `provider.service.js`
/// and vertical curated cards (craftsmen & housing).
@immutable
class ProviderModel {
  const ProviderModel({
    required this.id,
    this.userId,
    required this.name,
    required this.category,
    required this.location,
    this.phone,
    this.email,
    this.description,
    this.rating = 0.0,
    this.reviewsCount = 0,
    this.isOnline = true,
    this.isApproved = true,
    this.image,
    this.coverImage,
    this.joinedDate,
    this.ordersCount = 0,
    this.offersCount = 0,
    this.services = const [],
    this.reviewsList = const [],
    this.priceRange,
    this.brokerName,
    this.beds,
    this.hasWifi = true,
    this.isVerified = false,
  });

  final String id;
  final String? userId;
  final String name;
  final String category;
  final String location;
  final String? phone;
  final String? email;
  final String? description;
  final double rating;
  final int reviewsCount;
  final bool isOnline;
  final bool isApproved;
  final String? image;
  final String? coverImage;
  final String? joinedDate;
  final int ordersCount;
  final int offersCount;
  final List<ServiceItemModel> services;
  final List<ReviewModel> reviewsList;

  // Vertical-specific display metadata (craftsmen & housing)
  final String? priceRange;
  final String? brokerName;
  final String? beds;
  final bool hasWifi;
  final bool isVerified;

  ProviderModel copyWith({
    String? id,
    String? userId,
    String? name,
    String? category,
    String? location,
    String? phone,
    String? email,
    String? description,
    double? rating,
    int? reviewsCount,
    bool? isOnline,
    bool? isApproved,
    String? image,
    String? coverImage,
    String? joinedDate,
    int? ordersCount,
    int? offersCount,
    List<ServiceItemModel>? services,
    List<ReviewModel>? reviewsList,
    String? priceRange,
    String? brokerName,
    String? beds,
    bool? hasWifi,
    bool? isVerified,
  }) {
    return ProviderModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      category: category ?? this.category,
      location: location ?? this.location,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      description: description ?? this.description,
      rating: rating ?? this.rating,
      reviewsCount: reviewsCount ?? this.reviewsCount,
      isOnline: isOnline ?? this.isOnline,
      isApproved: isApproved ?? this.isApproved,
      image: image ?? this.image,
      coverImage: coverImage ?? this.coverImage,
      joinedDate: joinedDate ?? this.joinedDate,
      ordersCount: ordersCount ?? this.ordersCount,
      offersCount: offersCount ?? this.offersCount,
      services: services ?? this.services,
      reviewsList: reviewsList ?? this.reviewsList,
      priceRange: priceRange ?? this.priceRange,
      brokerName: brokerName ?? this.brokerName,
      beds: beds ?? this.beds,
      hasWifi: hasWifi ?? this.hasWifi,
      isVerified: isVerified ?? this.isVerified,
    );
  }

  factory ProviderModel.fromJson(Map<String, dynamic> json) {
    final rawServices = json['services'];
    final servicesList = rawServices is List
        ? rawServices
            .whereType<Map>()
            .map((e) => ServiceItemModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <ServiceItemModel>[];

    final rawReviews = json['reviewsList'];
    final reviews = rawReviews is List
        ? rawReviews
            .whereType<Map>()
            .map((e) => ReviewModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <ReviewModel>[];

    final activeOffersInServices = servicesList
        .where((s) => s.hasActiveDiscount || s.hasActiveBundle)
        .length;

    return ProviderModel(
      id: (json['id'] ?? '').toString(),
      userId: _nonEmptyString(json['userId'] ?? json['user_id']),
      name: _nonEmptyString(json['name']) ?? 'مقدم خدمة',
      category: _nonEmptyString(json['category']) ?? 'عام',
      location:
          _nonEmptyString(json['location'] ?? json['address']) ?? 'أسيوط الجديدة',
      phone: _nonEmptyString(json['phone']),
      email: _nonEmptyString(json['email']),
      description: _nonEmptyString(json['description']),
      rating: _parseDouble(json['rating']),
      reviewsCount: _parseInt(
        json['reviews'] ?? json['reviews_count'] ?? json['reviewsCount'],
      ),
      isOnline: _parseBool(
        json['isOnline'] ?? json['is_online'],
        fallback: true,
      ),
      isApproved: _parseBool(
        json['isApproved'] ?? json['is_approved'],
        fallback: true,
      ),
      image: _nonEmptyString(
        json['image'] ?? json['image_url'] ?? json['avatar'],
      ),
      coverImage: _nonEmptyString(
        json['coverImage'] ?? json['cover_image'],
      ),
      joinedDate: _nonEmptyString(json['joinedDate'] ?? json['joined_date']),
      ordersCount: _parseInt(json['orders_count'] ?? json['ordersCount']),
      offersCount: _parseInt(
        json['offers_count'] ?? json['offersCount'],
        fallback: activeOffersInServices,
      ),
      services: servicesList,
      reviewsList: reviews,
      priceRange: _nonEmptyString(json['price_range'] ?? json['price']),
      brokerName: _nonEmptyString(json['broker_name'] ?? json['brokerName']),
      beds: _nonEmptyString(json['beds']),
      hasWifi: _parseBool(json['has_wifi'] ?? json['hasWifi'], fallback: true),
      isVerified: _parseBool(
        json['is_verified'] ?? json['isVerified'],
        fallback: _parseDouble(json['rating']) >= 4.5,
      ),
    );
  }
}

@immutable
class ProvidersPageResponse {
  const ProvidersPageResponse({
    required this.providers,
    this.nextLastId,
    this.nextLastRating,
    this.hasMore = false,
  });

  final List<ProviderModel> providers;
  final String? nextLastId;
  final double? nextLastRating;
  final bool hasMore;
}

@immutable
class ProviderSearchResult {
  const ProviderSearchResult({
    required this.id,
    required this.name,
    required this.category,
    this.phone,
  });

  final String id;
  final String name;
  final String category;
  final String? phone;

  factory ProviderSearchResult.fromJson(Map<String, dynamic> json) {
    return ProviderSearchResult(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      phone: _nonEmptyString(json['phone']),
    );
  }
}

enum ExtraServiceType {
  utility(
    apiValue: 'utility',
    arabicTitle: 'شحن كروت (كهرباء / مياه / غاز)',
    shortLabel: 'شحن كروت',
  ),
  ride(
    apiValue: 'ride',
    arabicTitle: 'توصيلة مشوار (أفراد)',
    shortLabel: 'توصيلة مشوار',
  ),
  parcel(
    apiValue: 'parcel',
    arabicTitle: 'توصيل طرد / غرض',
    shortLabel: 'توصيل طرد',
  );

  const ExtraServiceType({
    required this.apiValue,
    required this.arabicTitle,
    required this.shortLabel,
  });

  final String apiValue;
  final String arabicTitle;
  final String shortLabel;
}

enum UtilityType {
  electricity(
    apiValue: 'electricity',
    arabicLabel: 'كهرباء',
    chipLabel: '⚡ كهرباء',
  ),
  water(
    apiValue: 'water',
    arabicLabel: 'مياه',
    chipLabel: '💧 مياه',
  ),
  gas(
    apiValue: 'gas',
    arabicLabel: 'غاز',
    chipLabel: '🔥 غاز',
  );

  const UtilityType({
    required this.apiValue,
    required this.arabicLabel,
    required this.chipLabel,
  });

  final String apiValue;
  final String arabicLabel;
  final String chipLabel;
}

@immutable
class ExtraServiceOrderPayload {
  const ExtraServiceOrderPayload({
    required this.customerName,
    required this.customerPhone,
    this.customerId,
    required this.deliveryAddress,
    required this.serviceType,
    this.utilityType = UtilityType.electricity,
    this.amountSpecified = false,
    this.chargeAmount,
    this.notes,
    this.deliveryFee = 20,
  });

  final String customerName;
  final String customerPhone;
  final String? customerId;
  final String deliveryAddress;
  final ExtraServiceType serviceType;
  final UtilityType utilityType;
  final bool amountSpecified;
  final double? chargeAmount;
  final String? notes;
  final double deliveryFee;

  String get serviceTitle {
    switch (serviceType) {
      case ExtraServiceType.utility:
        return 'شحن كارت ${utilityType.arabicLabel}';
      case ExtraServiceType.ride:
        return 'توصيلة مشوار (أفراد)';
      case ExtraServiceType.parcel:
        return 'توصيل طرد / غرض';
    }
  }

  Map<String, dynamic> toJson() {
    final trimmedNotes = notes?.trim();
    final combinedNotes = trimmedNotes != null && trimmedNotes.isNotEmpty
        ? '⚡ خدمات إضافية - قريبلك | $serviceTitle | $trimmedNotes'
        : '⚡ خدمات إضافية - قريبلك | $serviceTitle';
    final effectiveCharge =
        serviceType == ExtraServiceType.utility && amountSpecified
            ? chargeAmount
            : null;
    final priceValue = effectiveCharge ?? 0.0;

    return {
      'customer_name': customerName.trim().isNotEmpty
          ? customerName.trim()
          : 'عميل قريبلك',
      'customer_phone': customerPhone.trim(),
      if (customerId != null && customerId!.trim().isNotEmpty)
        'customer_id': customerId,
      'delivery_address': deliveryAddress.trim(),
      'pickup_address': 'موقع قريبلك - أسيوط الجديدة',
      'order_type': 'extra_service',
      'source': 'qareeblak_extra_service',
      'provider_name': 'خدمات إضافية - قريبلك',
      'delivery_fee': deliveryFee,
      'locked': true,
      'notes': combinedNotes,
      'items': [
        {
          'name_ar': serviceTitle,
          'quantity': 1,
          'unit_price': priceValue,
          'total_price': priceValue,
          if (trimmedNotes != null && trimmedNotes.isNotEmpty)
            'notes': trimmedNotes,
          'extra_service_type': serviceType.apiValue,
          if (serviceType == ExtraServiceType.utility)
            'utility_type': utilityType.apiValue,
          'amount_specified':
              serviceType == ExtraServiceType.utility ? amountSpecified : false,
          'charge_amount': effectiveCharge,
        },
      ],
    };
  }
}

@immutable
class PendingExtraServiceIntent {
  const PendingExtraServiceIntent({
    required this.category,
    required this.timestamp,
  });

  final ExtraServiceType category;
  final DateTime timestamp;

  bool get isFresh =>
      DateTime.now().difference(timestamp) < const Duration(minutes: 30);
}
