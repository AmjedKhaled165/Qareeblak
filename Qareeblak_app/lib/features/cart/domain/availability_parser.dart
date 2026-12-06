import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../explore/domain/discovery_models.dart';

/// Standard New Assiut service areas used across checkout & maintenance modals.
const List<String> kNewAssiutAreas = [
  'الحي الأول',
  'الحي الثاني',
  'الحي الثالث',
  'الحي الرابع',
  'الحي الخامس',
  'ابني بيتك',
  'المنطقة الصناعية',
  'منطقة الجامعات',
];

@immutable
class AvailabilitySlot {
  const AvailabilitySlot({
    required this.date,
    required this.time,
    this.status = 'available',
    this.bookedBy,
  });

  final String date;
  final String time;
  final String status; // 'available' | 'booked' | 'unavailable'
  final String? bookedBy;

  bool get isBooked => status == 'booked';
  bool get isUnavailable => status == 'unavailable';
  bool get isAvailable => !isBooked && !isUnavailable;

  AvailabilitySlot copyWith({
    String? date,
    String? time,
    String? status,
    String? bookedBy,
  }) {
    return AvailabilitySlot(
      date: date ?? this.date,
      time: time ?? this.time,
      status: status ?? this.status,
      bookedBy: bookedBy ?? this.bookedBy,
    );
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'time': time,
        'status': status,
        'bookedBy': ?bookedBy,
      };

  factory AvailabilitySlot.fromJson(Map<String, dynamic> json) {
    return AvailabilitySlot(
      date: (json['date'] ?? '').toString().trim(),
      time: (json['time'] ?? '').toString().trim(),
      status: (json['status'] ?? 'available').toString().trim(),
      bookedBy: json['bookedBy']?.toString(),
    );
  }
}

@immutable
class PlaygroundPricing {
  const PlaygroundPricing({
    this.morning = 0,
    this.night = 0,
    this.nightStartHour = '06:00 م',
    this.nightEndHour = '06:00 ص',
  });

  final double morning;
  final double night;
  final String nightStartHour;
  final String nightEndHour;

  PlaygroundPricing copyWith({
    double? morning,
    double? night,
    String? nightStartHour,
    String? nightEndHour,
  }) {
    return PlaygroundPricing(
      morning: morning ?? this.morning,
      night: night ?? this.night,
      nightStartHour: nightStartHour ?? this.nightStartHour,
      nightEndHour: nightEndHour ?? this.nightEndHour,
    );
  }

  Map<String, dynamic> toJson() => {
        'morning': morning,
        'night': night,
        'nightStartHour': nightStartHour,
        'nightEndHour': nightEndHour,
      };

  factory PlaygroundPricing.fromJson(Map<String, dynamic> json) {
    double parseNum(dynamic v) =>
        v is num ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? 0);

    return PlaygroundPricing(
      morning: parseNum(json['morning']),
      night: parseNum(json['night']),
      nightStartHour:
          (json['nightStartHour'] ?? '06:00 م').toString().trim(),
      nightEndHour: (json['nightEndHour'] ?? '06:00 ص').toString().trim(),
    );
  }

  static int parseHour24(String str) {
    final trimmed = str.trim();
    if (trimmed.isEmpty) return 0;
    final parts = trimmed.split(RegExp(r'\s+'));
    final hourPart = parts.first.split(':').first;
    var hour = int.tryParse(hourPart) ?? 0;
    final ampm = parts.length > 1 ? parts[1] : '';
    if (ampm == 'م' && hour != 12) hour += 12;
    if (ampm == 'ص' && hour == 12) hour = 0;
    return hour;
  }

  bool isNightTime(String slotTimeRange) {
    final startStr = slotTimeRange.split(' - ').first;
    final slotHour = parseHour24(startStr);
    final startNight = parseHour24(nightStartHour);
    final endNight = parseHour24(nightEndHour);

    if (startNight <= endNight) {
      return slotHour >= startNight && slotHour < endNight;
    }
    return slotHour >= startNight || slotHour < endNight;
  }

  double calculateTotal(List<String> selectedTimes) {
    var total = 0.0;
    final fallback = morning > 0 ? morning : night;
    for (final slot in selectedTimes) {
      if (morning > 0 && night > 0) {
        total += isNightTime(slot) ? night : morning;
      } else {
        total += fallback;
      }
    }
    return total;
  }
}

@immutable
class ParsedAvailability {
  const ParsedAvailability({
    this.slots = const [],
    this.pricing = const PlaygroundPricing(),
  });

  final List<AvailabilitySlot> slots;
  final PlaygroundPricing pricing;

  List<String> get availableDates {
    final dates = <String>{};
    for (final s in slots) {
      if (!s.isBooked && s.date.isNotEmpty) dates.add(s.date);
    }
    return dates.toList();
  }

  List<String> availableTimesForDate(String date) {
    return slots
        .where((s) => s.date == date && !s.isBooked && s.time.isNotEmpty)
        .map((s) => s.time)
        .toList();
  }
}

/// Generates 24 hourly ranges (`12:00 ص - 01:00 ص` .. `11:00 م - 12:00 ص`)
/// matching `playground-inline-booking.tsx`.
List<String> generate24HourSlots() {
  String formatHour(int h) {
    final ampm = h >= 12 ? 'م' : 'ص';
    final hour12 = h % 12 == 0 ? 12 : h % 12;
    return '${hour12.toString().padLeft(2, '0')}:00 $ampm';
  }

  return List.generate(24, (i) {
    final next = (i + 1) % 24;
    return '${formatHour(i)} - ${formatHour(next)}';
  });
}

/// Parses hidden `__AVAILABILITY__` service entry from a provider's services list.
ParsedAvailability parseProviderAvailability(List<ServiceItemModel> services) {
  ServiceItemModel? availService;
  for (final s in services) {
    if (s.name == '__AVAILABILITY__') {
      availService = s;
      break;
    }
  }
  if (availService?.description == null ||
      availService!.description!.trim().isEmpty) {
    return const ParsedAvailability();
  }

  try {
    final decoded = jsonDecode(availService.description!);
    if (decoded is List) {
      return ParsedAvailability(
        slots: decoded
            .whereType<Map>()
            .map((e) => AvailabilitySlot.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
    }
    if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      final rawSlots = map['slots'];
      final slots = rawSlots is List
          ? rawSlots
              .whereType<Map>()
              .map(
                (e) => AvailabilitySlot.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList()
          : const <AvailabilitySlot>[];
      final pricing = map['pricing'] is Map
          ? PlaygroundPricing.fromJson(
              Map<String, dynamic>.from(map['pricing'] as Map),
            )
          : const PlaygroundPricing();
      return ParsedAvailability(slots: slots, pricing: pricing);
    }
  } catch (_) {
    // Ignore malformed availability JSON safely.
  }

  return const ParsedAvailability();
}

/// Finds the hidden `__AVAILABILITY__` service entry if present.
ServiceItemModel? findAvailabilityService(List<ServiceItemModel> services) {
  for (final s in services) {
    if (s.name == '__AVAILABILITY__') return s;
  }
  return null;
}

/// Serializes availability slots list for Doctor / Maintenance `__AVAILABILITY__`.
String serializeAvailabilitySlots(List<AvailabilitySlot> slots) {
  return jsonEncode(slots.map((s) => s.toJson()).toList());
}

/// Serializes playground slots and day/night pricing into `__AVAILABILITY__` JSON.
String serializePlaygroundAvailability({
  required List<AvailabilitySlot> slots,
  required PlaygroundPricing pricing,
}) {
  return jsonEncode({
    'slots': slots.map((s) => s.toJson()).toList(),
    'pricing': pricing.toJson(),
  });
}
