import 'package:material_ui/material_ui.dart';

double _parseWheelDouble(dynamic value, {double fallback = 0.0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().trim()) ?? fallback;
}

int? _parseWheelInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim());
}

Color _parseHexColor(dynamic rawColor, {Color fallback = const Color(0xFF4F46E5)}) {
  if (rawColor == null) return fallback;
  var hex = rawColor.toString().trim().replaceFirst('#', '');
  if (hex.length == 6) hex = 'FF$hex';
  final parsed = int.tryParse(hex, radix: 16);
  if (parsed == null) return fallback;
  return Color(parsed);
}

/// Wheel of Fortune prize item matching `/api/wheel/prizes` & `/api/wheel/my-prizes`.
@immutable
class WheelPrizeModel {
  const WheelPrizeModel({
    required this.id,
    this.userPrizeId,
    required this.name,
    required this.prizeType,
    this.prizeValue = 0,
    required this.color,
    this.providerId,
    this.encodedProviderId,
    this.minOrderAmount = 0,
    this.expiresAt,
    this.isUsed = false,
  });

  final String id;
  final int? userPrizeId;
  final String name;
  final String prizeType; // 'discount_percent' | 'discount_flat' | 'free_delivery' | 'hard_luck' | 'no_prize' | ...
  final double prizeValue;
  final Color color;
  final String? providerId;
  final String? encodedProviderId;
  final double minOrderAmount;
  final DateTime? expiresAt;
  final bool isUsed;

  bool get isNoPrize =>
      const {'none', 'hard_luck', 'no_prize'}.contains(prizeType.toLowerCase());
  bool get isExpired => expiresAt != null && expiresAt!.isBefore(DateTime.now());

  bool isApplicableTo(Set<String> cartProviderIds) {
    final raw = providerId?.trim() ?? '';
    final enc = encodedProviderId?.trim() ?? '';
    if (raw.isEmpty && enc.isEmpty) return true;
    return (raw.isNotEmpty && cartProviderIds.contains(raw)) ||
        (enc.isNotEmpty && cartProviderIds.contains(enc));
  }

  double computeDiscount({
    required double totalAmount,
    required double providerAmount,
  }) {
    final base = (providerId != null && providerId!.trim().isNotEmpty)
        ? providerAmount
        : totalAmount;
    if (base <= 0) return 0;
    if (minOrderAmount > 0 && base < minOrderAmount) return 0;

    if (prizeType == 'discount_percent') {
      return (base * (prizeValue / 100.0)).clamp(0.0, base);
    }
    if (prizeType == 'discount_flat') {
      return prizeValue.clamp(0.0, base);
    }
    return 0;
  }

  String get arabicDescription {
    if (prizeType == 'free_delivery') {
      return 'استخدمه للحصول على توصيل مجاني';
    }
    if (prizeType == 'discount_percent') {
      return 'خصم ${prizeValue.toStringAsFixed(0)} %';
    }
    if (prizeType == 'discount_flat') {
      return 'خصم ${prizeValue.toStringAsFixed(0)} ج.م';
    }
    return 'حظ أوفر المرة القادمة';
  }

  factory WheelPrizeModel.fromJson(Map<String, dynamic> json) {
    final rawProviderId = json['provider_id'] ?? json['providerId'];
    final rawEncodedProviderId =
        json['encoded_provider_id'] ?? json['encodedProviderId'];
    final rawExp = json['expires_at'] ?? json['expiresAt'];

    return WheelPrizeModel(
      id: (json['id'] ?? json['prize_id'] ?? '').toString(),
      userPrizeId: _parseWheelInt(json['user_prize_id'] ?? json['userPrizeId']),
      name: (json['name'] ?? 'جائزة').toString(),
      prizeType:
          (json['prize_type'] ?? json['type'] ?? 'none').toString().trim(),
      prizeValue: _parseWheelDouble(json['prize_value'] ?? json['value']),
      color: _parseHexColor(json['color']),
      providerId: rawProviderId?.toString().trim().isNotEmpty == true
          ? rawProviderId.toString().trim()
          : null,
      encodedProviderId:
          rawEncodedProviderId?.toString().trim().isNotEmpty == true
              ? rawEncodedProviderId.toString().trim()
              : null,
      minOrderAmount: _parseWheelDouble(
        json['min_order_amount'] ?? json['minOrderAmount'],
      ),
      expiresAt: rawExp != null ? DateTime.tryParse(rawExp.toString()) : null,
      isUsed: json['is_used'] == true,
    );
  }
}

/// Visual fallback prizes when the server returns an empty list (`src/app/wheel/page.tsx`).
const List<WheelPrizeModel> kFallbackWheelPrizes = [
  WheelPrizeModel(
    id: 'fallback-1',
    name: 'حظ أوفر',
    prizeType: 'none',
    color: Color(0xFFFF4B4B),
  ),
  WheelPrizeModel(
    id: 'fallback-2',
    name: 'خصم 10%',
    prizeType: 'discount_percent',
    prizeValue: 10,
    color: Color(0xFF4CAF50),
  ),
  WheelPrizeModel(
    id: 'fallback-3',
    name: 'توصيل مجاني',
    prizeType: 'free_delivery',
    color: Color(0xFF2196F3),
  ),
  WheelPrizeModel(
    id: 'fallback-4',
    name: 'خصم 20%',
    prizeType: 'discount_percent',
    prizeValue: 20,
    color: Color(0xFFFFC107),
  ),
];
