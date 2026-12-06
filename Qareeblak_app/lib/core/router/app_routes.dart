/// Named path constants mirroring `src/app/` route topology.
class AppRoutes {
  AppRoutes._();

  // Customer Shell Tabs
  static const String home = '/';
  static const String explore = '/explore';
  static const String track = '/track';
  static const String wheel = '/wheel';
  static const String profile = '/profile';

  // Auth & Onboarding
  static const String login = '/login';
  static const String loginUser = '/login/user';
  static const String loginPartner = '/login/partner';
  static const String completePhone = '/complete-phone';
  static const String join = '/join';

  // Customer Detail / Verticals
  static const String craftsmen = '/craftsmen';
  static const String housing = '/housing';
  static const String providerDetails = '/provider/:id';
  static const String trackDetails = '/track/:id';
  static const String chatRoom = '/chat/:consultationId';
  static const String privacy = '/privacy';
  static const String terms = '/terms';

  // Service Provider
  static const String providerDashboard = '/provider-dashboard';

  // Halan Partner Suite
  static const String partnerRoot = '/partner';
  static const String partnerDashboard = '/partner/dashboard';
  static const String partnerOwner = '/partner/owner';
  static const String partnerManager = '/partner/manager';
  static const String partnerManagerDetails = '/partner/manager-details/:id';
  static const String partnerDriver = '/partner/driver';
  static const String partnerDriverDetails = '/partner/driver-details/:id';
  static const String partnerOrders = '/partner/orders';
  static const String partnerOrdersCreate = '/partner/orders/create';
  static const String partnerOrderDetail = '/partner/orders/:id';
  static const String partnerOrderEdit = '/partner/orders/edit/:id';
  static const String partnerMap = '/partner/map';
  static const String partnerTracking = '/partner/tracking/:id';
  static const String partnerStats = '/partner/stats';
  static const String partnerSettings = '/partner/settings';

  // Super Admin
  static const String admin = '/admin';
  static const String adminRequests = '/admin/requests';
  static const String adminLive = '/admin/live';
  static const String adminOrders = '/admin/orders';
  static const String adminOrdersDelivery = '/admin/orders/delivery';
  static const String adminOrdersMaintenance = '/admin/orders/maintenance';
  static const String adminUsers = '/admin/users';
  static const String adminUsersCustomers = '/admin/users/customers';
  static const String adminUsersProviders = '/admin/users/providers';
  static const String adminUsersCouriers = '/admin/users/couriers';
  static const String adminUsersAdmins = '/admin/users/admins';
  static const String adminFinance = '/admin/finance';
  static const String adminFinancePayouts = '/admin/finance/payouts';
  static const String adminCatalog = '/admin/catalog';
  static const String adminCatalogCategories = '/admin/catalog/categories';
  static const String adminCatalogProducts = '/admin/catalog/products';
  static const String adminCatalogPricing = '/admin/catalog/pricing';
  static const String adminWheel = '/admin/wheel';
  static const String adminZones = '/admin/zones';
  static const String adminComplaints = '/admin/complaints';
  static const String adminAuditLog = '/admin/audit-log';
  static const String adminSettings = '/admin/settings';

  static String partnerDriverDetailsPath(String id) =>
      '/partner/driver-details/${Uri.encodeComponent(id)}';

  static String partnerTrackingPath(String id) =>
      '/partner/tracking/${Uri.encodeComponent(id)}';

  static String partnerOrderDetailPath(String id) =>
      '/partner/orders/${Uri.encodeComponent(id)}';

  static String partnerOrderEditPath(String id) =>
      '/partner/orders/edit/${Uri.encodeComponent(id)}';
}
