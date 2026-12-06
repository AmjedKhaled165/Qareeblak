import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/router/app_routes.dart';
import '../../../notifications/presentation/widgets/notification_bell_button.dart';
import '../../domain/partner_models.dart';
import '../partner_owner_provider.dart';
import '../partner_settings_screen.dart';
import '../widgets/drivers_map_widget.dart';
import 'tabs/owner_operations_tab.dart';
import 'tabs/owner_orders_tab.dart';
import 'tabs/owner_overview_tab.dart';
import 'tabs/owner_products_tab.dart';
import 'tabs/owner_team_tab.dart';

/// Complete Halan Partner Owner Dashboard (`/partner/owner`) matching
/// `src/app/partner/owner/page.tsx`.
class PartnerOwnerScreen extends ConsumerStatefulWidget {
  const PartnerOwnerScreen({super.key});

  @override
  ConsumerState<PartnerOwnerScreen> createState() => _PartnerOwnerScreenState();
}

class _PartnerOwnerScreenState extends ConsumerState<PartnerOwnerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCustomDate(PartnerOwnerState state) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: state.customDate ?? now,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null && mounted) {
      ref.read(partnerOwnerProvider.notifier).setCustomDate(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(partnerOwnerProvider);
    final notifier = ref.read(partnerOwnerProvider.notifier);

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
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
                AppSpacing.sm,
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
                              'لوحة المالك',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: AppColors.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'نظرة شاملة على النظام',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      _HeaderActionBtn(
                        icon: LucideIcons.home,
                        tooltip: 'الرئيسية',
                        onPressed: () => context.go(AppRoutes.home),
                      ),
                      _HeaderActionBtn(
                        icon: LucideIcons.refreshCw,
                        tooltip: 'تحديث',
                        onPressed: () => notifier.refreshAll(),
                      ),
                      _HeaderActionBtn(
                        icon: LucideIcons.mapPin,
                        tooltip: 'خريطة المناديب',
                        onPressed: () => OwnerMapModal.show(context),
                      ),
                      const NotificationBellButton(),
                      _HeaderActionBtn(
                        icon: LucideIcons.settings,
                        tooltip: 'الإعدادات',
                        onPressed: () => OwnerSettingsDrawer.show(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Period Filter Row
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final p in PartnerPeriodFilter.values)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: ChoiceChip(
                              selected: state.period == p,
                              selectedColor: AppColors.secondary,
                              backgroundColor: Colors.white.withValues(alpha: 0.1),
                              label: Text(
                                p == PartnerPeriodFilter.custom &&
                                        state.customDate != null
                                    ? DateFormat('yyyy-MM-dd')
                                        .format(state.customDate!)
                                    : p.arabicLabel,
                                style: TextStyle(
                                  color: state.period == p
                                      ? Colors.white
                                      : Colors.white70,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                              onSelected: (_) {
                                if (p == PartnerPeriodFilter.custom) {
                                  _pickCustomDate(state);
                                } else {
                                  notifier.setPeriod(p);
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),

                  TabBar(
                    controller: _tabCtrl,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    indicatorColor: AppColors.secondary,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white60,
                    tabs: const [
                      Tab(text: 'نظرة عامة'),
                      Tab(text: 'الطلبات'),
                      Tab(text: 'الفريق'),
                      Tab(text: 'المنتجات'),
                      Tab(text: 'العمليات'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        body: state.isLoading && state.users.isEmpty && state.orders.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                controller: _tabCtrl,
                children: [
                  OwnerOverviewTab(
                    state: state,
                    onRefresh: () => notifier.refreshAll(),
                    onNavigateTab: (idx) => _tabCtrl.animateTo(idx),
                  ),
                  const OwnerOrdersTab(),
                  const OwnerTeamTab(),
                  const OwnerProductsTab(),
                  OwnerOperationsTab(state: state),
                ],
              ),
      ),
    );
  }
}

class _HeaderActionBtn extends StatelessWidget {
  const _HeaderActionBtn({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: Colors.white, size: 17),
      ),
    );
  }
}
