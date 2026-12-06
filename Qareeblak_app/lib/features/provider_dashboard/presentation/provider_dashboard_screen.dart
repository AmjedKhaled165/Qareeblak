import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_smart_image.dart';
import '../../chat/domain/chat_models.dart';
import '../../chat/presentation/provider_consultation_chat_screen.dart';
import '../../explore/domain/category_utils.dart';
import '../../notifications/presentation/widgets/notification_bell_button.dart';
import '../domain/provider_dashboard_models.dart';
import 'provider_dashboard_provider.dart';
import 'tabs/appointments/doctor_appointments_tab.dart';
import 'tabs/appointments/maintenance_appointments_tab.dart';
import 'tabs/appointments/playground_appointments_tab.dart';
import 'tabs/conversations_tab.dart';
import 'tabs/orders_tab.dart';
import 'tabs/overview_tab.dart';
import 'tabs/reviews_tab.dart';
import 'tabs/services_tab.dart';
import 'widgets/provider_order_modal.dart';
import 'widgets/service_editor_sheet.dart';

/// Complete Service Provider Dashboard (`/provider-dashboard`) matching
/// `src/app/provider-dashboard/page.tsx`.
class ProviderDashboardScreen extends ConsumerStatefulWidget {
  const ProviderDashboardScreen({super.key});

  @override
  ConsumerState<ProviderDashboardScreen> createState() =>
      _ProviderDashboardScreenState();
}

class _ProviderDashboardScreenState
    extends ConsumerState<ProviderDashboardScreen>
    with TickerProviderStateMixin {
  TabController? _tabController;
  int _lastTabCount = 0;
  int? _conversationsTabIndex;
  bool _isInConversationsTab = false;
  ProviderOrdersFilter _ordersInitialFilter = ProviderOrdersFilter.all;

  @override
  void dispose() {
    _tabController?.removeListener(_onTabChanged);
    _tabController?.dispose();
    super.dispose();
  }

  void _ensureTabController(int count, int? conversationsIndex) {
    _conversationsTabIndex = conversationsIndex;
    if (_tabController != null && _lastTabCount == count) return;

    final prevController = _tabController;
    final prevIndex = prevController?.index ?? 0;
    prevController?.removeListener(_onTabChanged);

    _lastTabCount = count;
    _tabController = TabController(
      length: count,
      initialIndex: prevIndex.clamp(0, count - 1),
      vsync: this,
    )..addListener(_onTabChanged);

    if (prevController != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        prevController.dispose();
      });
    }
  }

  void _onTabChanged() {
    if (_tabController == null || _tabController!.indexIsChanging) return;
    final inConv = _conversationsTabIndex != null &&
        _tabController!.index == _conversationsTabIndex;
    if (inConv != _isInConversationsTab) {
      _isInConversationsTab = inConv;
      ref
          .read(providerDashboardProvider.notifier)
          .setConversationsPresence(inConv);
    }
  }

  Future<void> _openCreateOrder() async {
    final payloads = await ProviderOrderModal.showBatch(context);
    if (payloads == null || payloads.isEmpty || !mounted) return;
    await ref
        .read(providerDashboardProvider.notifier)
        .createProviderOrdersBatch(payloads);
  }

  Future<void> _openAddService(String providerId) async {
    if (providerId.isEmpty) return;
    final payload = await ServiceEditorSheet.show(
      context,
      providerId: providerId,
    );
    if (payload == null || !mounted) return;
    await ref
        .read(providerDashboardProvider.notifier)
        .saveService(payload: payload);
  }

  Future<void> _openConsultationForBooking(
    ProviderBookingModel booking,
    ProviderDashboardState state,
  ) async {
    ConsultationModel? match;
    for (final c in state.consultations) {
      if (booking.userId != null && c.customerId == booking.userId) {
        match = c;
        break;
      }
    }
    if (match != null) {
      await ProviderConsultationChatScreen.show(
        context,
        consultationId: match.id,
        customerName: booking.userName,
        customerPhone: booking.extractedPhone,
        providerId: state.provider?.id,
        providerName: state.provider?.name,
        providerCategory: state.provider?.category,
        isCarService: isCarServiceProvider(state.provider?.category),
      );
      return;
    }

    if (_conversationsTabIndex != null) {
      _tabController?.animateTo(_conversationsTabIndex!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final themeMode = ref.watch(themeModeProvider);
    final state = ref.watch(providerDashboardProvider);
    final notifier = ref.read(providerDashboardProvider.notifier);

    if (state.isLoading && state.provider == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('لوحة تحكم مقدم الخدمة')),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: AppSpacing.sm),
              Text('جاري تحميل بيانات المتجر...'),
            ],
          ),
        ),
      );
    }

    if (state.errorMessage != null && state.provider == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('لوحة تحكم مقدم الخدمة')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.circleAlert,
                  size: 44,
                  color: AppColors.error,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(state.errorMessage!, textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(160, 44),
                  ),
                  onPressed: notifier.loadInitial,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final provider = state.provider;
    final appointmentMode = state.appointmentMode;
    final pendingCount = state.stats.pendingOrders;
    final unreadChats = state.stats.unreadChatsCount;

    final tabs = <Tab>[
      const Tab(text: 'نظرة عامة'),
      Tab(text: pendingCount > 0 ? 'الطلبات ($pendingCount)' : 'الطلبات'),
      const Tab(text: 'الخدمات'),
      if (appointmentMode != ProviderAppointmentMode.none)
        const Tab(text: 'المواعيد'),
      Tab(text: unreadChats > 0 ? 'المحادثات ($unreadChats)' : 'المحادثات'),
      const Tab(text: 'التقييمات'),
    ];

    final conversationsIndex =
        appointmentMode != ProviderAppointmentMode.none ? 4 : 3;
    _ensureTabController(tabs.length, conversationsIndex);

    final tabViews = <Widget>[
      OverviewTab(
        state: state,
        onRefresh: notifier.loadInitial,
        onOpenOrdersPending: () {
          setState(() => _ordersInitialFilter = ProviderOrdersFilter.pending);
          _tabController?.animateTo(1);
        },
        onOpenAllOrders: () {
          setState(() => _ordersInitialFilter = ProviderOrdersFilter.all);
          _tabController?.animateTo(1);
        },
        onSelectBooking: (_) {
          setState(() => _ordersInitialFilter = ProviderOrdersFilter.all);
          _tabController?.animateTo(1);
        },
        onCreateOrder: _openCreateOrder,
        onAddService: () => _openAddService(provider?.id ?? ''),
      ),
      OrdersTab(
        initialFilter: _ordersInitialFilter,
        onOpenConsultationForBooking: (b) =>
            _openConsultationForBooking(b, state),
      ),
      const ServicesTab(),
      if (appointmentMode == ProviderAppointmentMode.doctor)
        const DoctorAppointmentsTab()
      else if (appointmentMode == ProviderAppointmentMode.playground)
        const PlaygroundAppointmentsTab()
      else if (appointmentMode == ProviderAppointmentMode.maintenance)
        const MaintenanceAppointmentsTab(),
      const ConversationsTab(),
      ReviewsTab(
        provider: provider,
        onRefresh: notifier.loadInitial,
      ),
    ];

    final isOnline = provider?.isOnline ?? true;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: AppSpacing.sm,
        title: Row(
          children: [
            AppSmartImage(
              imageUrl: provider?.image,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              borderRadius: BorderRadius.circular(12),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    provider?.name ?? 'مقدم الخدمة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    provider?.category ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: qTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Live online/hidden availability switch
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isOnline ? 'متاح' : 'مخفي',
                style: TextStyle(
                  color: isOnline
                      ? AppColors.successDarkText
                      : AppColors.errorDarkText,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Switch(
                value: isOnline,
                activeThumbColor: AppColors.success,
                onChanged: state.isTogglingStatus
                    ? null
                    : notifier.toggleOnlineStatus,
              ),
            ],
          ),
          const NotificationBellButton(),
          PopupMenuButton<String>(
            icon: const Icon(LucideIcons.ellipsisVertical),
            onSelected: (value) async {
              if (value == 'profile') {
                context.push(AppRoutes.profile);
              } else if (value == 'theme') {
                ref.read(themeModeProvider.notifier).toggleTheme();
              } else if (value == 'logout') {
                await ref.read(authSessionProvider.notifier).clearSession();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'profile',
                child: Row(
                  children: [
                    Icon(LucideIcons.user, size: 17),
                    SizedBox(width: 8),
                    Text('الملف الشخصي'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'theme',
                child: Row(
                  children: [
                    Icon(
                      themeMode == ThemeMode.dark
                          ? LucideIcons.sun
                          : LucideIcons.moon,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      themeMode == ThemeMode.dark
                          ? 'الوضع النهاري'
                          : 'الوضع الليلي',
                    ),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.logOut,
                      size: 17,
                      color: AppColors.error,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'تسجيل الخروج',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: tabs,
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: tabViews,
      ),
    );
  }
}
