import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../notifications/presentation/widgets/notification_bell_button.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';

/// Supervisor / Manager Dashboard (`/partner/manager`) matching
/// `src/app/partner/manager/page.tsx`.
class PartnerManagerScreen extends ConsumerStatefulWidget {
  const PartnerManagerScreen({
    super.key,
    this.enableAutoRefresh = true,
    this.refreshInterval = const Duration(seconds: 10),
  });

  final bool enableAutoRefresh;
  final Duration refreshInterval;

  @override
  ConsumerState<PartnerManagerScreen> createState() =>
      _PartnerManagerScreenState();
}

class _PartnerManagerScreenState extends ConsumerState<PartnerManagerScreen>
    with WidgetsBindingObserver {
  PartnerPeriodFilter _period = PartnerPeriodFilter.month;
  DateTime? _customDate;

  List<HalanUserModel> _couriers = const [];
  List<HalanOrderModel> _orders = const [];
  bool _isLoading = true;
  Timer? _autoRefreshTimer;
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
    _startAutoRefresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    _isForeground = resumed;
    if (resumed) {
      unawaited(_loadData());
      _startAutoRefresh();
    } else {
      _autoRefreshTimer?.cancel();
      _autoRefreshTimer = null;
    }
  }

  void _startAutoRefresh() {
    _autoRefreshTimer?.cancel();
    if (!widget.enableAutoRefresh) return;
    _autoRefreshTimer = Timer.periodic(widget.refreshInterval, (_) {
      if (mounted && _isForeground) {
        unawaited(_loadData());
      }
    });
  }

  Future<void> _handleLogout() async {
    await ref.read(authRepositoryProvider).logout();
    if (mounted) {
      context.go(AppRoutes.loginPartner);
    }
  }

  Future<void> _loadData() async {
    final session = ref.read(authSessionProvider);
    final repo = ref.read(partnerRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getUsers(role: 'courier', supervisorId: session.userId),
        repo.getOrders(),
      ]);
      if (!mounted) return;
      final drivers = (results[0] as List<HalanUserModel>)
          .where((d) => d.isAvailable)
          .toList();
      setState(() {
        _couriers = drivers;
        _orders = results[1] as List<HalanOrderModel>;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickCustomDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customDate ?? now,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      setState(() {
        _customDate = picked;
        _period = PartnerPeriodFilter.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final session = ref.watch(authSessionProvider);

    final periodOrders = _orders
        .where(
          (o) => isDateInPartnerPeriod(
            o.createdAt,
            _period,
            customDate: _customDate,
          ),
        )
        .toList();
    final deliveredOrders = periodOrders.where((o) => o.isDelivered).toList();
    final totalFees =
        deliveredOrders.fold<double>(0, (s, o) => s + o.deliveryFee);
    final totalSales =
        deliveredOrders.fold<double>(0, (s, o) => s + o.grandTotal);
    final qareeblakRevenue = deliveredOrders
        .where((o) => o.source == 'qareeblak')
        .fold<double>(0, (s, o) => s + o.deliveryFee);
    final activeOrders = periodOrders.where((o) => !o.isDelivered).toList();

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: AppColors.partnerHeaderGradient,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(AppSpacing.radius2xl),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  MediaQuery.of(context).padding.top + AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'لوحة المشرف',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                session.name ?? 'مسؤول التوصيل',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'الرئيسية',
                          onPressed: () => context.go(AppRoutes.home),
                          icon: const Icon(
                            LucideIcons.home,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'تحديث',
                          onPressed: _loadData,
                          icon: const Icon(
                            LucideIcons.refreshCw,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'خريطة المناديب',
                          onPressed: () => context.push(AppRoutes.partnerMap),
                          icon: const Icon(
                            LucideIcons.mapPin,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const NotificationBellButton(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'الإعدادات',
                          onPressed: () =>
                              context.push(AppRoutes.partnerSettings),
                          icon: const Icon(
                            LucideIcons.settings,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'تسجيل الخروج',
                          onPressed: _handleLogout,
                          icon: const Icon(
                            LucideIcons.logOut,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final p in PartnerPeriodFilter.values)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: ChoiceChip(
                                selected: _period == p,
                                selectedColor: AppColors.secondary,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.12),
                                label: Text(
                                  p == PartnerPeriodFilter.custom &&
                                          _customDate != null
                                      ? DateFormat('yyyy-MM-dd')
                                          .format(_customDate!)
                                      : p.arabicLabel,
                                  style: TextStyle(
                                    color: _period == p
                                        ? Colors.white
                                        : Colors.white70,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                                onSelected: (_) {
                                  if (p == PartnerPeriodFilter.custom) {
                                    _pickCustomDate();
                                  } else {
                                    setState(() => _period = p);
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_isLoading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.all(AppSpacing.md),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // KPI Row 1 & 2
                    Row(
                      children: [
                        Expanded(
                          child: _ManagerKpiTile(
                            label: 'إجمالي المبيعات',
                            value: '${totalSales.toStringAsFixed(0)} ج.م',
                            icon: LucideIcons.dollarSign,
                            color: AppColors.successDarkText,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _ManagerKpiTile(
                            label: 'رسوم التوصيل',
                            value: '${totalFees.toStringAsFixed(0)} ج.م',
                            icon: LucideIcons.trendingUp,
                            color: AppColors.infoDarkText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: _ManagerKpiTile(
                            label: 'إيرادات قريبلك',
                            value: '${qareeblakRevenue.toStringAsFixed(0)} ج.م',
                            icon: LucideIcons.bike,
                            color: AppColors.violetDeep,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _ManagerKpiTile(
                            label: 'المناديب المتاحين',
                            value: '${_couriers.length}',
                            icon: LucideIcons.users,
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Action Shortcuts
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: () =>
                              context.push(AppRoutes.partnerOrders),
                          icon: const Icon(LucideIcons.listOrdered, size: 17),
                          label: const Text('إدارة الطلبات'),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.secondary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: () =>
                              context.push(AppRoutes.partnerOrdersCreate),
                          icon: const Icon(LucideIcons.plus, size: 17),
                          label: const Text('إنشاء طلب'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: () => context.push(AppRoutes.partnerMap),
                          icon: const Icon(LucideIcons.mapPin, size: 17),
                          label: const Text('الخريطة المباشرة'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Assigned Couriers Roster
                    Text(
                      'فريق المناديب (${_couriers.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    if (_couriers.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'لا يوجد مناديب معينين حالياً',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: qTheme.textSecondary,
                            ),
                          ),
                        ),
                      )
                    else
                      for (final d in _couriers) ...[
                        Builder(
                          builder: (context) {
                            final dDelivered = deliveredOrders
                                .where((o) => o.courierId == d.id)
                                .toList();
                            final dFees = dDelivered.fold<double>(
                              0,
                              (s, o) => s + o.deliveryFee,
                            );
                            return Card(
                              margin:
                                  const EdgeInsets.only(bottom: AppSpacing.xs),
                              child: ListTile(
                                onTap: () => context.push(
                                  '/partner/tracking/${Uri.encodeComponent(d.id)}?name=${Uri.encodeComponent(d.name)}',
                                ),
                                leading: const CircleAvatar(
                                  backgroundColor: AppColors.warningSoft,
                                  child: Icon(
                                    LucideIcons.bike,
                                    color: AppColors.secondary,
                                    size: 18,
                                  ),
                                ),
                                title: Text(
                                  d.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                subtitle: Text(
                                  '${d.courierStatus} • ${dDelivered.length} توصيل • ${dFees.toStringAsFixed(0)} ج.م',
                                ),
                                trailing:
                                    const Icon(LucideIcons.chevronLeft, size: 18),
                              ),
                            );
                          },
                        ),
                      ],
                    const SizedBox(height: AppSpacing.lg),

                    // Active Orders Preview
                    Text(
                      'الطلبات النشطة (${activeOrders.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    if (activeOrders.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'لا توجد طلبات نشطة حالياً',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    else
                      for (final o in activeOrders.take(8))
                        Card(
                          margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: ListTile(
                            onTap: () => context.push(
                              '/partner/orders/${Uri.encodeComponent(o.id)}',
                            ),
                            title: Text('#${o.displayId} • ${o.customerName}'),
                            subtitle: Text(
                              '${o.arabicStatusLabel} • ${o.deliveryAddress}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Text(
                              '${o.grandTotal.toStringAsFixed(0)} ج.م',
                              style: const TextStyle(
                                color: AppColors.successDarkText,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ManagerKpiTile extends StatelessWidget {
  const _ManagerKpiTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: AppSpacing.xs),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: qTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
