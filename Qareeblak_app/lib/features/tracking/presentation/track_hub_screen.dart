import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_states.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/tracking_repository.dart';
import '../domain/tracking_models.dart';
import 'tracking_providers.dart';

/// Order Tracking Hub (`/track`) matching `src/app/track/page.tsx`:
/// - Tracking code search (`GET /halan/orders/track/by-code/:code`)
/// - Customer orders list via session or phone lookup (`POST /halan/orders/customer-orders`)
class TrackHubScreen extends ConsumerStatefulWidget {
  const TrackHubScreen({super.key});

  @override
  ConsumerState<TrackHubScreen> createState() => _TrackHubScreenState();
}

class _TrackHubScreenState extends ConsumerState<TrackHubScreen> {
  final _codeCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _isSearchingCode = false;
  String? _searchError;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchByCode() async {
    final trimmed = _codeCtrl.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _searchError = 'يرجى إدخال كود التتبع أولاً');
      return;
    }

    setState(() {
      _isSearchingCode = true;
      _searchError = null;
    });

    try {
      final order =
          await ref.read(trackingRepositoryProvider).trackByCode(trimmed);
      if (!mounted) return;
      context.push('/track/${Uri.encodeComponent(order.id)}');
    } on ApiException catch (e) {
      if (mounted) setState(() => _searchError = e.message);
    } catch (_) {
      if (mounted) setState(() => _searchError = 'لم يتم العثور على طلب بهذا الكود');
    } finally {
      if (mounted) setState(() => _isSearchingCode = false);
    }
  }

  Future<void> _lookupByPhone() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 10) {
      AppToast.error('يرجى إدخال رقم هاتف صحيح');
      return;
    }
    await ref.read(customerOrdersProvider.notifier).lookupByPhone(phone);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final session = ref.watch(authSessionProvider);
    final ordersAsync = ref.watch(customerOrdersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('طلباتي والتتبع')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(customerOrdersProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            110,
          ),
          children: [
            // Tracking Code Search Card
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.violet.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        LucideIcons.search,
                        color: AppColors.violet,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'تتبع طلبك بكود التتبع',
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'أدخل كود التتبع المكون من 7 أحرف لمتابعة حالة الطلب والمندوب',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: qTheme.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _codeCtrl,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.center,
                      maxLength: 12,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _searchByCode(),
                      onChanged: (_) {
                        if (_searchError != null) {
                          setState(() => _searchError = null);
                        }
                      },
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'AS12EAS',
                        counterText: '',
                      ),
                    ),
                    if (_searchError != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _searchError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    AppPrimaryButton(
                      label: 'تتبع الطلب',
                      icon: LucideIcons.package,
                      isLoading: _isSearchingCode,
                      onPressed: _searchByCode,
                    ),
                  ],
                ),
              ),
            ),

            // Phone Fallback for Guest / Unauthenticated Users
            if (!session.isAuthenticated) ...[
              const SizedBox(height: AppSpacing.md),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'عرض طلباتي برقم الهاتف',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: _phoneCtrl,
                              hintText: '01012345678',
                              prefixIcon: LucideIcons.phone,
                              keyboardType: TextInputType.phone,
                              forceLtr: true,
                              onFieldSubmitted: (_) => _lookupByPhone(),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          FilledButton(
                            onPressed: _lookupByPhone,
                            child: const Text('بحث'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('طلباتي', style: theme.textTheme.titleLarge),
                IconButton(
                  tooltip: 'تحديث',
                  onPressed: () =>
                      ref.read(customerOrdersProvider.notifier).refresh(),
                  icon: const Icon(LucideIcons.refreshCw, size: 18),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),

            ordersAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (_, _) => AppErrorState(
                message: 'تعذر تحميل سجل الطلبات',
                onRetry: () =>
                    ref.read(customerOrdersProvider.notifier).refresh(),
              ),
              data: (orders) {
                if (orders.isEmpty) {
                  return const AppEmptyState(
                    title: 'لا توجد طلبات مسجلة حالياً',
                    message:
                        'ابحث بكود التتبع أو تصفح المتاجر لإنشاء طلبك الأول.',
                    icon: LucideIcons.package,
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: orders.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (_, index) {
                    final order = orders[index];
                    final stage = getTrackingStageInfo(order.status);
                    final dateText = order.createdAt != null
                        ? DateFormat('d MMM • HH:mm', 'ar')
                            .format(order.createdAt!.toLocal())
                        : '';
                    final itemsSummary = order.items.isNotEmpty
                        ? order.items
                            .map((i) => '${i.quantity}x ${i.name}')
                            .join('، ')
                        : (order.serviceName ?? 'تفاصيل الطلب...');

                    return Card(
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                        onTap: () => context.push(
                          '/track/${Uri.encodeComponent(order.id)}',
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color:
                                          stage.color.withValues(alpha: 0.14),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      stage.icon,
                                      color: stage.color,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'طلب #${order.displayNumber}',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        if (dateText.isNotEmpty)
                                          Text(
                                            dateText,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: qTheme.textMuted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          stage.color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      stage.label,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: stage.color,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                children: [
                                  Icon(
                                    LucideIcons.shoppingBag,
                                    size: 14,
                                    color: qTheme.textMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      itemsSummary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                              if (order.deliveryAddress != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      LucideIcons.mapPin,
                                      size: 14,
                                      color: qTheme.textMuted,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        order.deliveryAddress!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: qTheme.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: AppSpacing.sm),
                              Divider(height: 1, color: qTheme.cardBorder),
                              const SizedBox(height: AppSpacing.xs),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${order.grandTotal.toStringAsFixed(0)} ج.م',
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'تتبع التفاصيل',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          color: AppColors.violet,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        LucideIcons.chevronLeft,
                                        size: 16,
                                        color: AppColors.violet,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
