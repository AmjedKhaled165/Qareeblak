/// Canonical user roles mapped across Qareeblak (`qareeblak_token`)
/// and Halan Partner (`halan_token`) backend payloads.
enum UserRole {
  guest,
  customer,
  provider,
  partnerOwner,
  partnerSupervisor,
  partnerCourier,
  admin;

  bool get isGuest => this == UserRole.guest;
  bool get isCustomer => this == UserRole.customer;
  bool get isProvider => this == UserRole.provider;
  bool get isAdmin => this == UserRole.admin;

  bool get isPartnerStaff =>
      this == UserRole.partnerOwner ||
      this == UserRole.partnerSupervisor ||
      this == UserRole.partnerCourier;

  bool get canAccessAdmin =>
      this == UserRole.admin || this == UserRole.partnerOwner;

  String get arabicLabel {
    switch (this) {
      case UserRole.guest:
        return 'زائر';
      case UserRole.customer:
        return 'عميل';
      case UserRole.provider:
        return 'مقدم خدمة';
      case UserRole.partnerOwner:
        return 'مالك الشريك';
      case UserRole.partnerSupervisor:
        return 'مشرف التوصيل';
      case UserRole.partnerCourier:
        return 'مندوب توصيل';
      case UserRole.admin:
        return 'مسؤول النظام';
    }
  }

  /// Resolves backend `user_type`, `type`, or `role` strings identically to
  /// `server/middleware/auth.js` and `src/components/providers/AppProvider.tsx`.
  static UserRole fromBackendString(
    String? rawType, {
    bool isHalanSession = false,
  }) {
    final normalized = (rawType ?? '').trim().toLowerCase();
    if (normalized.isEmpty) {
      return isHalanSession ? UserRole.partnerSupervisor : UserRole.customer;
    }

    if (normalized == 'admin') return UserRole.admin;
    if (normalized == 'partner_owner' || normalized == 'owner') {
      return UserRole.partnerOwner;
    }
    if (normalized == 'partner_supervisor' ||
        normalized == 'supervisor' ||
        normalized == 'manager') {
      return UserRole.partnerSupervisor;
    }
    if (normalized == 'partner_courier' ||
        normalized == 'courier' ||
        normalized == 'driver') {
      return UserRole.partnerCourier;
    }
    if (const [
      'provider',
      'restaurant',
      'pharmacy',
      'maintenance',
      'doctor',
      'playground',
      'market',
      'library',
    ].contains(normalized)) {
      return UserRole.provider;
    }
    if (normalized == 'guest') return UserRole.guest;
    return UserRole.customer;
  }
}
