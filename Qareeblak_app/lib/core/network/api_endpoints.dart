/// Centralized API endpoint constants matching `server/index.js` & `server/routes/*`.
class ApiEndpoints {
  ApiEndpoints._();

  // Health
  static const String health = '/health';

  // Auth (`/api/auth`)
  static const String sendRegisterOtp = '/auth/send-register-otp';
  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String guestLogin = '/auth/guest-login';
  static const String providerRequest = '/auth/provider-request';
  static const String forgotPassword = '/auth/forgot-password';
  static const String resetPassword = '/auth/reset-password';
  static const String googleSync = '/auth/google-sync';
  static const String refresh = '/auth/refresh';
  static const String logout = '/auth/logout';
  static const String me = '/auth/me';
  static const String profile = '/auth/profile';
  static const String requests = '/auth/requests';
  static String approveRequest(String id) => '/auth/requests/$id/approve';
  static String rejectRequest(String id) => '/auth/requests/$id/reject';

  // Providers & Services
  static const String providers = '/providers';
  static const String providersSearch = '/providers/search';
  static String providerById(String id) => '/providers/$id';
  static String providerByEmail(String email) =>
      '/providers/by-email/${Uri.encodeComponent(email)}';
  static String providerReviews(String id) => '/providers/$id/reviews';
  static const String providerProfile = '/providers/profile';
  static const String providerStatus = '/providers/status';

  static String servicesByProvider(String providerId) =>
      '/services/provider/$providerId';
  static const String services = '/services';
  static String serviceById(String id) => '/services/$id';

  // Bookings & Provider Orders
  static const String bookings = '/bookings';
  static const String bookingsCheckout = '/bookings/checkout';
  static String bookingsByProvider(String providerId) =>
      '/bookings/provider/$providerId';
  static String bookingsByUser(String userId) => '/bookings/user/$userId';
  static String bookingById(String id) => '/bookings/$id';
  static String bookingStatus(String id) => '/bookings/$id/status';
  static String bookingReschedule(String id) => '/bookings/$id/reschedule';
  static String bookingAcceptAppointment(String id) =>
      '/bookings/$id/accept-appointment';
  static String bookingReorder(String id) => '/bookings/$id/reorder';

  static const String providerOrders = '/provider-orders';
  static String providerOrderById(String id) => '/provider-orders/$id';
  static String providerOrderStatus(String id) => '/provider-orders/$id/status';

  // Extra Services
  static const String deliveryOrdersPublic = '/delivery/orders';

  // Halan Partner Auth, Users, Products & Orders
  static const String halanLogin = '/halan/auth/login';
  static const String halanMe = '/halan/auth/me';
  static const String halanRegister = '/halan/auth/register';
  static const String halanUsers = '/halan/users';
  static const String halanUserSessions = '/halan/users/sessions';
  static const String halanUserAssign = '/halan/users/assign';
  static const String halanUserStartSession = '/halan/users/start-session';
  static String halanUserById(String id) => '/halan/users/$id';
  static String halanUserAvailability(String id) =>
      '/halan/users/$id/availability';
  static String halanUserCourierStatus(String id) =>
      '/halan/users/$id/courier-status';

  static const String halanProducts = '/halan/products';
  static String halanProductById(String id) => '/halan/products/$id';

  static const String halanOrders = '/halan/orders';
  static const String halanCourierHistory = '/halan/orders/courier/history';
  static const String halanCustomerOrders = '/halan/orders/customer-orders';
  static String halanTrackByCode(String code) =>
      '/halan/orders/track/by-code/${Uri.encodeComponent(code)}';
  static String halanTrackById(String id) => '/halan/orders/track/$id';
  static String halanOrderById(String id) => '/halan/orders/$id';
  static String halanOrderAutoAssign(String id) =>
      '/halan/orders/$id/auto-assign';
  static String halanOrderPublish(String id) => '/halan/orders/$id/publish';
  static String halanOrderAssignCourier(String id) =>
      '/halan/orders/$id/assign-courier';
  static String halanOrderCourierPricing(String id) =>
      '/halan/orders/$id/courier-pricing';
  static String halanOrderMeta(String id) => '/halan/orders/$id/meta';
  static String halanOrderStatus(String id) => '/halan/orders/$id/status';
  static String halanCustomerCancel(String id) =>
      '/halan/orders/$id/customer-cancel';
  static String halanCustomerRemoveItem(String id) =>
      '/halan/orders/$id/customer-remove-item';
  static String halanCustomerAddItemsBulk(String id) =>
      '/halan/orders/$id/customer-add-items-bulk';

  // Chat, Notifications & Wheel
  static const String chatStart = '/chat/start';
  static String chatDashboard(String providerId) =>
      '/chat/dashboard/$providerId';
  static String chatMessages(String consultationId) => '/chat/$consultationId';
  static String chatSendMessage(String consultationId) =>
      '/chat/$consultationId/messages';
  static String chatUpload(String consultationId) =>
      '/chat/$consultationId/upload';
  static String chatRead(String consultationId) => '/chat/$consultationId/read';
  static String chatQuote(String consultationId) =>
      '/chat/$consultationId/quote';
  static String chatAcceptQuote(String consultationId) =>
      '/chat/$consultationId/accept-quote';

  static const String notifications = '/notifications';
  static const String notificationsUnreadCount = '/notifications/unread-count';
  static String notificationRead(String id) => '/notifications/$id/read';
  static const String notificationsReadAll = '/notifications/read-all';

  static const String wheelPrizes = '/wheel/prizes';
  static const String wheelSpin = '/wheel/spin';
  static const String wheelMyPrizes = '/wheel/my-prizes';
  static const String wheelAdminPrizes = '/wheel/admin/prizes';
  static String wheelAdminPrizeById(String id) => '/wheel/admin/prizes/$id';

  // Super Admin
  static const String adminStats = '/admin/stats';
  static const String adminOrders = '/admin/orders';
  static String adminOrderById(String id) => '/admin/orders/$id';
  static String adminOrderForceEdit(String id) =>
      '/admin/orders/$id/force-edit';
  static String adminOrderReassign(String id) => '/admin/orders/$id/reassign';
  static String adminOrderForceStatus(String id) =>
      '/admin/orders/$id/force-status';

  static const String adminUsers = '/admin/users';
  static String adminUserById(String id) => '/admin/users/$id';
  static String adminUserBan(String id) => '/admin/users/$id/ban';
  static String adminUserEdit(String id) => '/admin/users/$id/edit';
  static String adminUserResetPassword(String id) =>
      '/admin/users/$id/reset-password';

  static const String adminCouriersAvailable = '/admin/couriers/available';
  static const String adminAuditLogs = '/admin/audit-logs';
  static const String adminFinanceSummary = '/admin/finance/summary';
  static String adminFinanceProvider(String id) =>
      '/admin/finance/provider/$id';
  static const String adminFinancePayouts = '/admin/finance/payouts';
  static const String adminProvidersPerformance =
      '/admin/providers-performance';
  static String adminProviderPerformanceOrders(String id) =>
      '/admin/providers-performance/$id/orders';
  static const String adminCatalogCategories = '/admin/catalog/categories';
  static String adminCatalogCategoryById(String id) =>
      '/admin/catalog/categories/$id';
  static const String adminZones = '/admin/zones';
  static const String adminComplaints = '/admin/complaints';
  static String adminComplaintById(String id) => '/admin/complaints/$id';

  // Push Notifications
  static const String pushVapidKey = '/push/vapid-key';
  static const String pushSubscribe = '/push/subscribe';
  static const String pushUnsubscribe = '/push/unsubscribe';
  static const String pushFcmToken = '/push/fcm-token';

  // WhatsApp Integration
  static const String whatsappStatus = '/whatsapp/status';
  static String whatsappSendInvoice(String orderId) =>
      '/whatsapp/send-invoice/$orderId';
  static const String whatsappSendText = '/whatsapp/send-text';
  static const String whatsappSendMedia = '/whatsapp/send-media';
  static const String whatsappSendAudio = '/whatsapp/send-audio';
  static const String whatsappSendLocation = '/whatsapp/send-location';
  static const String whatsappFetchMedia = '/whatsapp/fetch-media';

  /// Public endpoints that MUST NOT receive an `Authorization` header.
  static const Set<String> publicAuthEndpoints = {
    login,
    register,
    guestLogin,
    googleSync,
    halanLogin,
  };
}
