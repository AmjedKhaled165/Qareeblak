import '../../../core/auth/user_role.dart';

class AuthResult {
  const AuthResult({
    required this.success,
    this.user,
    this.token,
    this.role,
    this.phoneRequired = false,
    this.message,
    this.error,
  });

  final bool success;
  final Map<String, dynamic>? user;
  final String? token;
  final UserRole? role;
  final bool phoneRequired;
  final String? message;
  final String? error;
}

class ProviderRequestPayload {
  const ProviderRequestPayload({
    required this.name,
    required this.email,
    required this.password,
    required this.phone,
    required this.category,
    required this.location,
  });

  final String name;
  final String email;
  final String password;
  final String phone;
  final String category;
  final String location;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'phone': phone.trim(),
        'category': category.trim(),
        'location': location.trim(),
      };
}

class ProfileUpdatePayload {
  const ProfileUpdatePayload({
    this.name,
    this.email,
    this.phone,
    this.avatar,
    this.oldPassword,
    this.newPassword,
    this.category,
    this.location,
    this.coverImage,
  });

  final String? name;
  final String? email;
  final String? phone;
  final String? avatar;
  final String? oldPassword;
  final String? newPassword;
  final String? category;
  final String? location;
  final String? coverImage;

  Map<String, dynamic> toJson() => {
        'name': ?name,
        'email': ?email,
        'phone': ?phone,
        'avatar': ?avatar,
        'oldPassword': ?oldPassword,
        'newPassword': ?newPassword,
        'category': ?category,
        'location': ?location,
        'coverImage': ?coverImage,
      };
}

class ProviderProfileInfo {
  const ProviderProfileInfo({
    required this.id,
    required this.name,
    this.email,
    this.category,
    this.location,
    this.phone,
    this.coverImage,
    this.isOnline = true,
  });

  final String id;
  final String name;
  final String? email;
  final String? category;
  final String? location;
  final String? phone;
  final String? coverImage;
  final bool isOnline;

  factory ProviderProfileInfo.fromJson(Map<String, dynamic> json) {
    return ProviderProfileInfo(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: json['email']?.toString(),
      category: json['category']?.toString(),
      location: json['location']?.toString(),
      phone: json['phone']?.toString(),
      coverImage: (json['cover_image'] ?? json['coverImage'])?.toString(),
      isOnline: (json['isOnline'] ?? json['is_online'] ?? true) == true,
    );
  }
}

class JoinCategoryItem {
  const JoinCategoryItem({required this.value, required this.label});
  final String value;
  final String label;
}

class JoinCategoryGroup {
  const JoinCategoryGroup({required this.groupLabel, required this.items});
  final String groupLabel;
  final List<JoinCategoryItem> items;
}

/// Exact grouped categories from `src/app/join/page.tsx`.
const List<JoinCategoryGroup> kJoinCategoryGroups = [
  JoinCategoryGroup(
    groupLabel: '🏠 سكن وعقارات',
    items: [
      JoinCategoryItem(value: 'سكن طلاب - بنين', label: 'سكن طلاب (بنين)'),
      JoinCategoryItem(value: 'سكن طالبات - بنات', label: 'سكن طالبات (بنات)'),
      JoinCategoryItem(
        value: 'سكن عائلي وعقارات',
        label: 'سكن عائلي وعقارات مفروشة',
      ),
      JoinCategoryItem(
        value: 'سمسار وتكاتف عقاري',
        label: 'تسويق عقاري وسمسار سكن',
      ),
    ],
  ),
  JoinCategoryGroup(
    groupLabel: '🔧 صنايعية وخدمات حرفية',
    items: [
      JoinCategoryItem(
        value: 'صنايعي - سباك',
        label: 'سباك (سباكة وصيانة حنفيات ومواسير)',
      ),
      JoinCategoryItem(
        value: 'صنايعي - نجار',
        label: 'نجار (نجارة وأثاث وتصليح)',
      ),
      JoinCategoryItem(
        value: 'صنايعي - ميكانيكي',
        label: 'ميكانيكي (أعطال سيارات ومحركات)',
      ),
      JoinCategoryItem(
        value: 'صنايعي - كهربائي',
        label: 'كهربائي (كهرباء منازل وإضاءة)',
      ),
      JoinCategoryItem(
        value: 'صنايعي - نقاش',
        label: 'نقاش (دهانات وتجديد)',
      ),
      JoinCategoryItem(
        value: 'صنايعي - فني تكييف',
        label: 'فني تكييف وأجهزة منزلية',
      ),
      JoinCategoryItem(
        value: 'صنايعي - عام',
        label: 'صنايعي / فني حرفي عام',
      ),
      JoinCategoryItem(
        value: 'صيانة',
        label: 'صيانة وخدمات منزلية عامة',
      ),
    ],
  ),
  JoinCategoryGroup(
    groupLabel: '🏬 أنشطة ومتاجر',
    items: [
      JoinCategoryItem(value: 'مطاعم', label: 'مطاعم وكافيهات'),
      JoinCategoryItem(value: 'صيدليات', label: 'صيدليات'),
      JoinCategoryItem(value: 'دكتور وممرض', label: 'دكتور وممرض'),
      JoinCategoryItem(value: 'ملاعب', label: 'ملاعب'),
      JoinCategoryItem(value: 'سيارات', label: 'خدمات سيارات ومغاسل'),
      JoinCategoryItem(value: 'بقالة', label: 'سوبر ماركت وبقالة'),
      JoinCategoryItem(value: 'أخرى', label: 'أخرى'),
    ],
  ),
];

/// Flat specialty options used in `src/app/profile/page.tsx` for providers.
const List<JoinCategoryItem> kProfileProviderCategories = [
  JoinCategoryItem(value: 'سكن طلاب - بنين', label: 'سكن طلاب (بنين)'),
  JoinCategoryItem(value: 'سكن طالبات - بنات', label: 'سكن طالبات (بنات)'),
  JoinCategoryItem(value: 'سكن وعقارات', label: 'سكن وعقارات مفروشة'),
  JoinCategoryItem(value: 'صنايعي', label: 'صنايعي / مهني حرفي'),
  JoinCategoryItem(
    value: 'صيانة',
    label: 'صيانة وخدمات منزلية (سباكة/كهرباء)',
  ),
  JoinCategoryItem(value: 'مطاعم', label: 'مطاعم وكافيهات'),
  JoinCategoryItem(value: 'صيدليات', label: 'صيدليات'),
  JoinCategoryItem(value: 'دكتور وممرض', label: 'دكتور وممرض'),
  JoinCategoryItem(value: 'ملاعب', label: 'ملاعب'),
  JoinCategoryItem(value: 'سيارات', label: 'خدمات سيارات'),
  JoinCategoryItem(value: 'بقالة', label: 'سوبر ماركت'),
  JoinCategoryItem(value: 'أخرى', label: 'أخرى'),
];
