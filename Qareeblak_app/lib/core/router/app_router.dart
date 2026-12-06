import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../features/admin/presentation/audit/admin_audit_log_screen.dart';
import '../../features/admin/presentation/catalog/admin_catalog_screen.dart';
import '../../features/admin/presentation/complaints/admin_complaints_screen.dart';
import '../../features/admin/presentation/finance/admin_finance_screen.dart';
import '../../features/admin/presentation/finance/admin_payouts_screen.dart';
import '../../features/admin/presentation/live/admin_live_screen.dart';
import '../../features/admin/presentation/orders/admin_orders_screen.dart';
import '../../features/admin/presentation/overview/admin_overview_screen.dart';
import '../../features/admin/presentation/overview/admin_requests_screen.dart';
import '../../features/admin/presentation/settings/admin_settings_screen.dart';
import '../../features/admin/presentation/users/admin_users_screen.dart';
import '../../features/admin/presentation/wheel/admin_wheel_screen.dart';
import '../../features/admin/presentation/zones/admin_zones_screen.dart';
import '../../features/auth/presentation/complete_phone_screen.dart';
import '../../features/auth/presentation/join_provider_screen.dart';
import '../../features/auth/presentation/legal_screens.dart';
import '../../features/auth/presentation/login_portal_screen.dart';
import '../../features/auth/presentation/partner_login_screen.dart';
import '../../features/auth/presentation/user_login_screen.dart';
import '../../features/cart/presentation/cart_provider.dart';
import '../../features/cart/presentation/widgets/cart_modal.dart';
import '../../features/chat/presentation/customer_consultation_chat_screen.dart';
import '../../features/explore/presentation/craftsmen_screen.dart';
import '../../features/explore/presentation/discovery_providers.dart';
import '../../features/explore/presentation/explore_screen.dart';
import '../../features/explore/presentation/housing_screen.dart';
import '../../features/explore/presentation/provider_details_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/partner/presentation/driver/driver_details_screen.dart';
import '../../features/partner/presentation/driver/partner_driver_screen.dart';
import '../../features/partner/presentation/driver/partner_stats_screen.dart';
import '../../features/partner/presentation/fleet_map_screen.dart';
import '../../features/partner/presentation/manager/manager_details_screen.dart';
import '../../features/partner/presentation/manager/partner_manager_screen.dart';
import '../../features/partner/presentation/orders/create_partner_order_screen.dart';
import '../../features/partner/presentation/orders/edit_partner_order_screen.dart';
import '../../features/partner/presentation/orders/partner_order_detail_screen.dart';
import '../../features/partner/presentation/orders/partner_orders_screen.dart';
import '../../features/partner/presentation/owner/partner_owner_screen.dart';
import '../../features/partner/presentation/partner_settings_screen.dart';
import '../../features/partner/presentation/single_driver_tracking_screen.dart';
import '../../features/partner/presentation/widgets/tracking_guard.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/provider_dashboard/presentation/provider_dashboard_screen.dart';
import '../../features/tracking/presentation/track_detail_screen.dart';
import '../../features/tracking/presentation/track_hub_screen.dart';
import '../../features/wheel/presentation/wheel_screen.dart';
import '../auth/auth_session_provider.dart';
import '../auth/user_role.dart';
import '../constants/app_colors.dart';
import '../widgets/customer_bottom_nav.dart';
import 'app_routes.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Role-based [GoRouter] enforcing exact navigation guards across:
/// - Guest / Customer (5-tab shell + mandatory phone completion gate)
/// - Service Provider (`/provider-dashboard`)
/// - Halan Partner Owner / Supervisor / Courier (`/partner/*`)
/// - Super Admin (`/admin`)
final appRouterProvider = Provider<GoRouter>((ref) {
  final sessionNotifier = ref.watch(authSessionProvider.notifier);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.home,
    refreshListenable: sessionNotifier.routerRefreshListenable,
    redirect: (context, state) {
      final session = ref.read(authSessionProvider);
      if (!session.isInitialized) return null;

      final location = state.matchedLocation;
      if (location == AppRoutes.privacy || location == AppRoutes.terms) {
        return null;
      }

      final isAuthPath = location.startsWith('/login') ||
          location == AppRoutes.completePhone ||
          location == AppRoutes.join;

      // 1. Mandatory phone completion gate for Google-synced customers
      if (session.needsPhoneCompletion &&
          location != AppRoutes.completePhone &&
          !location.startsWith('/login')) {
        sessionNotifier.setPostPhoneRedirect(location);
        return AppRoutes.completePhone;
      }

      // 2. Unauthenticated protection for role dashboards & profile
      if (!session.isAuthenticated) {
        if (location == AppRoutes.profile || location.startsWith('/chat/')) {
          return AppRoutes.login;
        }
        if (location.startsWith('/partner')) {
          return AppRoutes.loginPartner;
        }
        if (location.startsWith(AppRoutes.providerDashboard) ||
            location.startsWith(AppRoutes.admin)) {
          return AppRoutes.login;
        }
        return null;
      }

      final role = session.role;

      // 3. Dispatch `/partner` & `/partner/dashboard` to the exact sub-role dashboard
      if (location == AppRoutes.partnerRoot ||
          location == AppRoutes.partnerDashboard) {
        if (role == UserRole.partnerOwner) return AppRoutes.partnerOwner;
        if (role == UserRole.partnerSupervisor) return AppRoutes.partnerManager;
        if (role == UserRole.partnerCourier) return AppRoutes.partnerDriver;
        if (role == UserRole.admin) return AppRoutes.partnerOwner;
        return AppRoutes.home;
      }

      // 4. Prevent cross-role & sub-role access
      if (role.isPartnerStaff) {
        if (location.startsWith(AppRoutes.providerDashboard)) {
          return AppRoutes.partnerRoot;
        }
        if (location.startsWith(AppRoutes.admin) &&
            role != UserRole.partnerOwner) {
          return AppRoutes.partnerRoot;
        }
        if (role == UserRole.partnerCourier &&
            (location == AppRoutes.partnerOwner ||
                location == AppRoutes.partnerManager ||
                location == AppRoutes.partnerMap ||
                location.startsWith('/partner/manager-details/') ||
                location.startsWith('/partner/orders/edit/'))) {
          return AppRoutes.partnerDriver;
        }
        if (role == UserRole.partnerSupervisor &&
            location == AppRoutes.partnerOwner) {
          return AppRoutes.partnerManager;
        }
        if (location == AppRoutes.home ||
            location == AppRoutes.explore ||
            location == AppRoutes.wheel) {
          return AppRoutes.partnerRoot;
        }
      } else if (role.isProvider) {
        if (location.startsWith('/partner') ||
            location.startsWith(AppRoutes.admin) ||
            location == AppRoutes.home ||
            location == AppRoutes.explore ||
            location == AppRoutes.wheel ||
            location == AppRoutes.track ||
            location.startsWith('/track/')) {
          return AppRoutes.providerDashboard;
        }
      } else if (role.isAdmin) {
        if (location.startsWith(AppRoutes.providerDashboard)) {
          return AppRoutes.admin;
        }
      } else {
        // Customer / Guest
        if (location.startsWith('/partner') ||
            location.startsWith(AppRoutes.providerDashboard) ||
            location.startsWith(AppRoutes.admin)) {
          return AppRoutes.home;
        }
      }

      // 5. Redirect away from auth screens once logged in (unless completing phone)
      if (isAuthPath &&
          location != AppRoutes.completePhone &&
          !session.needsPhoneCompletion) {
        if (role.isPartnerStaff) return AppRoutes.partnerRoot;
        if (role.isProvider) return AppRoutes.providerDashboard;
        if (role.isAdmin) return AppRoutes.admin;
        return AppRoutes.home;
      }

      return null;
    },
    routes: [
      // -----------------------------------------------------------------------
      // CUSTOMER 5-TAB SHELL
      // -----------------------------------------------------------------------
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _CustomerShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => HomeScreen(
                  addToOrderId: state.uri.queryParameters['addToOrderId'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.explore,
                builder: (context, state) => ExploreScreen(
                  initialQuery: state.uri.queryParameters['q'],
                  initialCategory: state.uri.queryParameters['category'],
                  addToOrderId: state.uri.queryParameters['addToOrderId'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.track,
                builder: (context, state) => const TrackHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.wheel,
                builder: (context, state) => const WheelScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // -----------------------------------------------------------------------
      // AUTH, ONBOARDING & LEGAL ROUTES
      // -----------------------------------------------------------------------
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPortalScreen(),
      ),
      GoRoute(
        path: AppRoutes.loginUser,
        builder: (context, state) => const UserLoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.loginPartner,
        builder: (context, state) => const PartnerLoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.completePhone,
        builder: (context, state) => const CompletePhoneScreen(),
      ),
      GoRoute(
        path: AppRoutes.join,
        builder: (context, state) => const JoinProviderScreen(),
      ),
      GoRoute(
        path: AppRoutes.privacy,
        builder: (context, state) => const PrivacyScreen(),
      ),
      GoRoute(
        path: AppRoutes.terms,
        builder: (context, state) => const TermsScreen(),
      ),

      // -----------------------------------------------------------------------
      // CUSTOMER VERTICALS & STOREFRONT DETAILS
      // -----------------------------------------------------------------------
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.craftsmen,
        builder: (context, state) => const CraftsmenScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.housing,
        builder: (context, state) => const HousingScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.providerDetails,
        builder: (context, state) => ProviderDetailsScreen(
          providerId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
          addToOrderId: state.uri.queryParameters['addToOrderId'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.trackDetails,
        builder: (context, state) => TrackDetailScreen(
          trackingId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoutes.chatRoom,
        builder: (context, state) {
          final extra = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null;
          return CustomerConsultationChatScreen(
            consultationId: Uri.decodeComponent(
              state.pathParameters['consultationId'] ?? '',
            ),
            providerName:
                extra?['providerName']?.toString() ?? 'المحادثة الآمنة',
            isCarService: extra?['isCarService'] == true,
          );
        },
      ),

      // -----------------------------------------------------------------------
      // ROLE DASHBOARD GUARDED SHELLS
      // -----------------------------------------------------------------------
      GoRoute(
        path: AppRoutes.providerDashboard,
        builder: (context, state) => const ProviderDashboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.partnerRoot,
        builder: (context, state) => const _RedirectLoadingScaffold(),
      ),
      GoRoute(
        path: AppRoutes.partnerDashboard,
        builder: (context, state) => const _RedirectLoadingScaffold(),
      ),
      GoRoute(
        path: AppRoutes.partnerOwner,
        builder: (context, state) => const PartnerOwnerScreen(),
      ),
      GoRoute(
        path: AppRoutes.partnerManager,
        builder: (context, state) => const PartnerManagerScreen(),
      ),
      GoRoute(
        path: AppRoutes.partnerManagerDetails,
        builder: (context, state) => ManagerDetailsScreen(
          managerId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: AppRoutes.partnerMap,
        builder: (context, state) => const FleetMapScreen(),
      ),
      GoRoute(
        path: AppRoutes.partnerTracking,
        builder: (context, state) => SingleDriverTrackingScreen(
          driverId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
          initialDriverName: state.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: AppRoutes.partnerSettings,
        builder: (context, state) => const PartnerSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.partnerDriver,
        builder: (context, state) => const TrackingGuard(
          child: PartnerDriverScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.partnerDriverDetails,
        builder: (context, state) => DriverDetailsScreen(
          driverId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: AppRoutes.partnerStats,
        builder: (context, state) => const TrackingGuard(
          child: PartnerStatsScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.partnerOrders,
        builder: (context, state) => const PartnerOrdersScreen(),
      ),
      GoRoute(
        path: AppRoutes.partnerOrdersCreate,
        builder: (context, state) => CreatePartnerOrderScreen(
          initialDriverId: state.uri.queryParameters['driverId'],
          initialDriverName: state.uri.queryParameters['driverName'],
        ),
      ),
      GoRoute(
        path: AppRoutes.partnerOrderEdit,
        builder: (context, state) => EditPartnerOrderScreen(
          orderId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: AppRoutes.partnerOrderDetail,
        builder: (context, state) => PartnerOrderDetailScreen(
          orderId: Uri.decodeComponent(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: AppRoutes.admin,
        builder: (context, state) => const AdminOverviewScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminRequests,
        builder: (context, state) => const AdminRequestsScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminLive,
        builder: (context, state) => const AdminLiveScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminOrders,
        builder: (context, state) => AdminOrdersScreen(
          currentPath: AppRoutes.adminOrders,
          initialSearch: state.uri.queryParameters['search'] ?? '',
          initialType: state.uri.queryParameters['type'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.adminOrdersDelivery,
        builder: (context, state) => const AdminOrdersScreen(
          currentPath: AppRoutes.adminOrdersDelivery,
          pageTitle: 'طلبات التوصيل',
          initialType: 'app',
          hideTypeFilter: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminOrdersMaintenance,
        builder: (context, state) => const AdminOrdersScreen(
          currentPath: AppRoutes.adminOrdersMaintenance,
          pageTitle: 'طلبات الصيانة والحرفيين',
          initialType: 'maintenance',
          hideTypeFilter: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminUsers,
        builder: (context, state) => AdminUsersScreen(
          currentPath: AppRoutes.adminUsers,
          initialSearch: state.uri.queryParameters['search'] ?? '',
          initialRole: state.uri.queryParameters['type'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.adminUsersCustomers,
        builder: (context, state) => const AdminUsersScreen(
          currentPath: AppRoutes.adminUsersCustomers,
          pageTitle: 'العملاء',
          initialRole: 'customer',
          hideRoleTabs: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminUsersProviders,
        builder: (context, state) => const AdminUsersScreen(
          currentPath: AppRoutes.adminUsersProviders,
          pageTitle: 'مقدمي الخدمات',
          initialRole: 'provider',
          hideRoleTabs: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminUsersCouriers,
        builder: (context, state) => const AdminUsersScreen(
          currentPath: AppRoutes.adminUsersCouriers,
          pageTitle: 'المناديب',
          initialRole: 'partner_courier',
          hideRoleTabs: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminUsersAdmins,
        builder: (context, state) => const AdminUsersScreen(
          currentPath: AppRoutes.adminUsersAdmins,
          pageTitle: 'المسؤولين',
          initialRole: 'admin',
          hideRoleTabs: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminFinance,
        builder: (context, state) => const AdminFinanceScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminFinancePayouts,
        builder: (context, state) => const AdminPayoutsScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminCatalog,
        builder: (context, state) => const AdminCatalogScreen(
          currentPath: AppRoutes.adminCatalog,
          initialTab: 0,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminCatalogCategories,
        builder: (context, state) => const AdminCatalogScreen(
          currentPath: AppRoutes.adminCatalogCategories,
          initialTab: 0,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminCatalogProducts,
        builder: (context, state) => const AdminCatalogScreen(
          currentPath: AppRoutes.adminCatalogProducts,
          initialTab: 1,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminCatalogPricing,
        builder: (context, state) => const AdminCatalogScreen(
          currentPath: AppRoutes.adminCatalogPricing,
          initialTab: 2,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminWheel,
        builder: (context, state) => const AdminWheelScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminZones,
        builder: (context, state) => const AdminZonesScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminComplaints,
        builder: (context, state) => const AdminComplaintsScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminAuditLog,
        builder: (context, state) => const AdminAuditLogScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminSettings,
        builder: (context, state) => const AdminSettingsScreen(),
      ),
    ],
  );
});

class _CustomerShellScaffold extends ConsumerWidget {
  const _CustomerShellScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartState = ref.watch(cartProvider);
    final activeOrderId = ref.watch(activeAddToOrderIdProvider);
    final infoCount = activeOrderId != null
        ? cartState.infoCartItemsFor(activeOrderId).length
        : 0;
    final badgeCount =
        infoCount > 0 ? infoCount : cartState.totalItemCount;

    return Scaffold(
      extendBody: true,
      body: navigationShell,
      floatingActionButton: badgeCount > 0
          ? FloatingActionButton.extended(
              backgroundColor:
                  infoCount > 0 ? AppColors.success : AppColors.violet,
              foregroundColor: Colors.white,
              onPressed: () => CartModal.show(context),
              icon: const Icon(LucideIcons.shoppingCart),
              label: Text(
                infoCount > 0 ? 'إضافة للطلب ($badgeCount)' : 'السلة ($badgeCount)',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      bottomNavigationBar: CustomerBottomNav(
        currentIndex: navigationShell.currentIndex,
        onTap: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
      ),
    );
  }
}

/// Minimal loading view shown momentarily while [GoRouter.redirect] resolves role target.
class _RedirectLoadingScaffold extends StatelessWidget {
  const _RedirectLoadingScaffold();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
