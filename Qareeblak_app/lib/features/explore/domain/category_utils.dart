import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import 'discovery_models.dart';

/// Normalizes Arabic characters (`أإآ→ا`, `ة→ه`, `ى→ي`) and lowercases Latin text
/// matching `normalizeText` in `src/app/explore/page.tsx`.
String normalizeArabicText(String? text) {
  if (text == null || text.isEmpty) return '';
  return text
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .toLowerCase();
}

const List<String> _pharmacyKeywords = [
  'طبي',
  'صيدلي',
  'صيدلية',
  'صيدليات',
  'طب',
  'دواء',
  'أدوية',
  'medical',
  'pharmacy',
  'pharmacies',
  'medicine',
  'خدمات طبية',
];

const List<String> _restaurantKeywords = [
  'مطعم',
  'مطاعم',
  'كافيه',
  'restaurant',
  'food',
  'طعام',
  'بقالة',
  'grocery',
];

const List<String> _maintenanceKeywords = [
  'صيانة',
  'سباكة',
  'كهرباء',
  'كهربائي',
  'نجارة',
  'دهانات',
  'تكييف',
  'maintenance',
  'plumbing',
  'electrical',
];

const List<String> _carServiceKeywords = [
  'سيارة',
  'سيارات',
  'توصيل',
  'سيارات للتوصيل',
  'car',
  'delivery car',
  'transportation',
];

const List<String> _craftsmanKeywords = [
  'صنايعي',
  'سباك',
  'سباكة',
  'نجار',
  'نجارة',
  'ميكانيكي',
  'ميكانيكا',
  'كهربائي',
  'كهرباء',
  'نقاش',
  'نقاشة',
  'تكييف',
  'دش',
  'تصليح',
  'دهانات',
  'صيانة منزلية',
  'craftsman',
  'handyman',
];

const List<String> _housingKeywords = [
  'سكن',
  'طلاب',
  'طالبات',
  'سماسرة',
  'سمسار',
  'عقارات',
  'عقار',
  'شقق',
  'إيجار',
  'مفروش',
  'housing',
  'broker',
  'real estate',
  'student housing',
];

bool _matchesAnyKeyword(String? category, List<String> keywords) {
  if (category == null || category.trim().isEmpty) return false;
  final normalized = category.toLowerCase().trim();
  return keywords.any((k) => normalized.contains(k.toLowerCase()));
}

bool isPharmacyProvider(String? category) =>
    _matchesAnyKeyword(category, _pharmacyKeywords);

String getPharmacyLabel(String category) {
  if (category.contains('صيدلي') || category.toLowerCase().contains('pharmacy')) {
    return 'صيدلية';
  }
  return 'خدمات طبية';
}

bool isRestaurantProvider(String? category) =>
    _matchesAnyKeyword(category, _restaurantKeywords);

bool isMaintenanceProvider(String? category) =>
    _matchesAnyKeyword(category, _maintenanceKeywords);

bool isCarServiceProvider(String? category) =>
    _matchesAnyKeyword(category, _carServiceKeywords);

bool isDoctorProvider(String? category) {
  if (category == null) return false;
  final normalized = category.toLowerCase().trim();
  return normalized.contains('دكتور') || normalized.contains('ممرض');
}

bool isPlaygroundProvider(String? category) {
  if (category == null) return false;
  final normalized = category.toLowerCase().trim();
  return normalized.contains('ملاعب') || normalized.contains('ملعب');
}

bool isCraftsmanProvider(String? category) =>
    _matchesAnyKeyword(category, _craftsmanKeywords);

bool isHousingProvider(String? category) =>
    _matchesAnyKeyword(category, _housingKeywords);

bool isGroceryProvider(String? category) {
  if (category == null) return false;
  return category.contains('بقالة') ||
      category.contains('سوبر') ||
      category.contains('ماركت') ||
      category.contains('خضار') ||
      category.contains('لحوم');
}

/// Keyword map for smart category inference matching `CATEGORY_KEYWORDS`
/// in `src/app/explore/page.tsx`.
const Map<String, List<String>> kCategoryKeywords = {
  'مطاعم': [
    'مطعم',
    'كافيه',
    'اكل',
    'بيتزا',
    'برجر',
    'قهوة',
    'مقهى',
    'مشويات',
    'طعام',
    'كريب',
    'شاورما',
  ],
  'صنايعية': [
    'صنايعي',
    'سباك',
    'سباكة',
    'نجار',
    'نجارة',
    'كهربائي',
    'كهرباء',
    'نقاش',
    'تكييف',
    'تصليح',
    'ميكانيكي',
    'فني',
    'صيانة',
  ],
  'سكن': [
    'سكن',
    'طلاب',
    'طالبات',
    'شقة',
    'شقق',
    'مفروش',
    'إيجار',
    'عقار',
    'عقارات',
    'سمسار',
    'سماسرة',
    'إقامة',
  ],
  'صيدليات': ['صيدلية', 'علاج', 'دواء', 'روشتة'],
  'دكتور وممرض': [
    'طبيب',
    'دكتور',
    'ممرض',
    'ممرضة',
    'مستشفى',
    'عيادة',
    'تحاليل',
    'اشعة',
    'اسنان',
    'علاج طبيعي',
  ],
  'ملاعب': ['ملعب', 'ملاعب', 'كورة', 'كرة', 'قدم', 'رياضة', 'حجز', 'خماسي', 'مباراة'],
  'سيارات': ['سيارة', 'عربية', 'كاوتش', 'ميكانيكي', 'غسيل', 'ونش', 'بطارية', 'عفشة'],
  'بقالة': ['سوبر ماركت', 'بقالة', 'خضار', 'فاكهة', 'لحوم', 'فراخ', 'جزاره', 'عطارة', 'مخبز', 'تسوق'],
};

/// Automatically infers an Explore category ID from a user search query.
String? inferCategoryFromQuery(String query) {
  if (query.trim().isEmpty) return null;
  final normalizedQuery = normalizeArabicText(query);
  final queryWords = normalizedQuery
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();

  for (final entry in kCategoryKeywords.entries) {
    for (final keyword in entry.value) {
      final normalizedKeyword = normalizeArabicText(keyword);
      for (final word in queryWords) {
        final broadWord =
            word.startsWith('ال') && word.length > 3 ? word.substring(2) : word;
        if (broadWord == normalizedKeyword ||
            normalizedKeyword.contains(broadWord) ||
            broadWord.contains(normalizedKeyword)) {
          return entry.key;
        }
      }
    }
  }
  return null;
}

/// Maps a raw backend category string to one of the Explore category IDs.
String mapProviderToCategoryId(String? rawCategory) {
  final category = rawCategory?.trim() ?? '';
  if (category.isEmpty) return 'all';

  if (isCraftsmanProvider(category)) return 'صنايعية';
  if (isHousingProvider(category)) return 'سكن';
  if (isPharmacyProvider(category)) return 'صيدليات';
  if (isDoctorProvider(category)) return 'دكتور وممرض';
  if (isMaintenanceProvider(category)) return 'صيانة';
  if (isCarServiceProvider(category)) return 'سيارات';
  if (isPlaygroundProvider(category)) return 'ملاعب';
  if (isGroceryProvider(category)) return 'بقالة';
  if (isRestaurantProvider(category)) return 'مطاعم';

  for (final cat in kExploreCategories) {
    if (cat.id == category || cat.label == category) {
      return cat.id;
    }
  }
  return category;
}

/// Builds the full Explore category chips list by merging [kExploreCategories]
/// with any dynamic/custom categories present in backend [providers].
List<ExploreCategoryItem> buildDisplayCategories(
  List<ProviderModel> providers,
) {
  final result = List<ExploreCategoryItem>.from(kExploreCategories);
  final seenIds = result.map((e) => e.id).toSet();

  for (final provider in providers) {
    final mapped = mapProviderToCategoryId(provider.category);
    if (mapped.isEmpty || mapped == 'all' || seenIds.contains(mapped)) {
      continue;
    }
    seenIds.add(mapped);
    result.add(
      ExploreCategoryItem(
        id: mapped,
        label: mapped,
        icon: mapped == 'صيانة' ? LucideIcons.wrench : LucideIcons.sparkles,
        accentColor: AppColors.primaryLight,
      ),
    );
  }
  return result;
}

/// Checks if a single normalized search word matches a provider search index
/// (also handling leading `'ال'`).
bool providerMatchesNormalizedQuery(String searchIndex, String rawQuery) {
  final normalizedQuery = normalizeArabicText(rawQuery.trim());
  if (normalizedQuery.isEmpty) return true;
  final words = normalizedQuery.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return words.every((word) {
    final broadWord =
        word.startsWith('ال') && word.length > 3 ? word.substring(2) : word;
    return searchIndex.contains(word) || searchIndex.contains(broadWord);
  });
}

@immutable
class HomeCategoryItem {
  const HomeCategoryItem({
    required this.name,
    required this.exploreCategoryId,
    required this.icon,
    required this.accentColor,
  });

  final String name;
  final String exploreCategoryId;
  final IconData icon;
  final Color accentColor;
}

/// Exact 9-category quick grid from `src/components/home/HomeClient.tsx`.
const List<HomeCategoryItem> kHomeCategories = [
  HomeCategoryItem(
    name: 'مطاعم وكافيهات',
    exploreCategoryId: 'مطاعم',
    icon: LucideIcons.utensils,
    accentColor: AppColors.secondary,
  ),
  HomeCategoryItem(
    name: 'سكن الطلاب والعقارات',
    exploreCategoryId: 'سكن',
    icon: LucideIcons.house,
    accentColor: Color(0xFF06B6D4),
  ),
  HomeCategoryItem(
    name: 'صنايعية ومهنيين',
    exploreCategoryId: 'صنايعية',
    icon: LucideIcons.wrench,
    accentColor: AppColors.primaryLight,
  ),
  HomeCategoryItem(
    name: 'سوبر ماركت',
    exploreCategoryId: 'بقالة',
    icon: LucideIcons.shoppingBag,
    accentColor: AppColors.success,
  ),
  HomeCategoryItem(
    name: 'صيانة وسباكة',
    exploreCategoryId: 'صنايعية',
    icon: LucideIcons.hammer,
    accentColor: AppColors.info,
  ),
  HomeCategoryItem(
    name: 'صيدليات',
    exploreCategoryId: 'صيدليات',
    icon: LucideIcons.pill,
    accentColor: Color(0xFF059669),
  ),
  HomeCategoryItem(
    name: 'دكتور وممرض',
    exploreCategoryId: 'دكتور وممرض',
    icon: LucideIcons.stethoscope,
    accentColor: Color(0xFF0D9488),
  ),
  HomeCategoryItem(
    name: 'ملاعب',
    exploreCategoryId: 'ملاعب',
    icon: LucideIcons.star,
    accentColor: AppColors.warning,
  ),
  HomeCategoryItem(
    name: 'خدمات سيارات',
    exploreCategoryId: 'سيارات',
    icon: LucideIcons.car,
    accentColor: AppColors.errorRose,
  ),
];

/// Exact popular search terms from `src/components/home/HomeClient.tsx`.
const List<String> kPopularSearches = [
  'سكن طلاب',
  'سباك',
  'كهربائي',
  'صيدلية',
  'مشويات',
  'ونش انقاذ',
];

@immutable
class ExploreCategoryItem {
  const ExploreCategoryItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.accentColor,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color accentColor;
}

/// Exact 10 category chips from `src/app/explore/page.tsx`.
const List<ExploreCategoryItem> kExploreCategories = [
  ExploreCategoryItem(
    id: 'all',
    label: 'جميع الخدمات',
    icon: LucideIcons.sparkles,
    accentColor: AppColors.primaryLight,
  ),
  ExploreCategoryItem(
    id: 'extra',
    label: 'خدمات إضافية 🚀',
    icon: LucideIcons.zap,
    accentColor: AppColors.warning,
  ),
  ExploreCategoryItem(
    id: 'مطاعم',
    label: 'مطاعم وكافيهات',
    icon: LucideIcons.utensils,
    accentColor: AppColors.secondary,
  ),
  ExploreCategoryItem(
    id: 'صنايعية',
    label: 'صنايعية ومهنيين 🛠️',
    icon: LucideIcons.wrench,
    accentColor: AppColors.info,
  ),
  ExploreCategoryItem(
    id: 'سكن',
    label: 'سكن الطلاب والعقارات 🏠',
    icon: LucideIcons.house,
    accentColor: Color(0xFF0D9488),
  ),
  ExploreCategoryItem(
    id: 'صيدليات',
    label: 'صيدليات وطوارئ',
    icon: LucideIcons.pill,
    accentColor: AppColors.success,
  ),
  ExploreCategoryItem(
    id: 'دكتور وممرض',
    label: 'دكتور وممرض',
    icon: LucideIcons.stethoscope,
    accentColor: AppColors.errorRose,
  ),
  ExploreCategoryItem(
    id: 'ملاعب',
    label: 'حجز ملاعب',
    icon: LucideIcons.star,
    accentColor: AppColors.violet,
  ),
  ExploreCategoryItem(
    id: 'سيارات',
    label: 'خدمات سيارات',
    icon: LucideIcons.car,
    accentColor: AppColors.info,
  ),
  ExploreCategoryItem(
    id: 'بقالة',
    label: 'سوبر ماركت',
    icon: LucideIcons.shoppingBag,
    accentColor: AppColors.success,
  ),
];

@immutable
class QuickTagItem {
  const QuickTagItem({required this.label, required this.query});

  final String label;
  final String query;
}

const List<QuickTagItem> kExploreQuickTags = [
  QuickTagItem(label: 'سكن طلاب 🏠', query: 'سكن'),
  QuickTagItem(label: 'سباكة 🔧', query: 'سباك'),
  QuickTagItem(label: 'كهرباء ⚡', query: 'كهربائي'),
  QuickTagItem(label: 'مشويات 🍖', query: 'مشويات'),
  QuickTagItem(label: 'بيتزا 🍕', query: 'بيتزا'),
  QuickTagItem(label: 'صيدلية 💊', query: 'صيدلية'),
  QuickTagItem(label: 'تكييف ❄️', query: 'تكييف'),
  QuickTagItem(label: 'طوارئ 🚨', query: 'طوارئ'),
  QuickTagItem(label: 'ملعب خماسي ⚽', query: 'ملعب'),
];

@immutable
class FilterChipItem {
  const FilterChipItem({required this.id, required this.label});

  final String id;
  final String label;
}

/// 8 craft sub-filters matching `src/app/craftsmen/page.tsx`.
const List<FilterChipItem> kCraftTypes = [
  FilterChipItem(id: 'all', label: 'الجميع 🛠️'),
  FilterChipItem(id: 'سباك', label: 'سباكة 🚰'),
  FilterChipItem(id: 'كهربائي', label: 'كهرباء ⚡'),
  FilterChipItem(id: 'نجار', label: 'نجارة 🪵'),
  FilterChipItem(id: 'نقاش', label: 'نقاشة ودهانات 🎨'),
  FilterChipItem(id: 'تكييف', label: 'تكييف وتبريد ❄️'),
  FilterChipItem(id: 'تصليح', label: 'أجهزة منزلية 🔌'),
  FilterChipItem(id: 'ميكانيكي', label: 'ميكانيكا وسيارات 🚗'),
];

/// 5 housing filters matching `src/app/housing/page.tsx`.
const List<FilterChipItem> kHousingCategories = [
  FilterChipItem(id: 'all', label: 'كل السكن والعقارات 🏠'),
  FilterChipItem(id: 'طلاب', label: 'سكن طلاب (بنين) 🎓'),
  FilterChipItem(id: 'طالبات', label: 'سكن طالبات (بنات) 🌸'),
  FilterChipItem(id: 'مفروش', label: 'شقق مفروشة 🛋️'),
  FilterChipItem(id: 'سمسار', label: 'سماسرة ومكاتب عقار 🏢'),
];
