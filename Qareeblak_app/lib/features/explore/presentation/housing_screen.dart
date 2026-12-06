import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_smart_image.dart';
import '../../../core/widgets/app_states.dart';
import '../domain/category_utils.dart';
import '../domain/discovery_models.dart';
import 'discovery_providers.dart';
import 'phase3b_hooks.dart';

/// Student Housing & Real Estate Vertical matching `src/app/housing/page.tsx`.
class HousingScreen extends StatelessWidget {
  const HousingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('سكن الطلاب والعقارات')),
      body: const HousingContent(embedded: false),
    );
  }
}

/// Reusable Housing body rendered standalone at `/housing` or inline in `/explore`.
class HousingContent extends ConsumerStatefulWidget {
  const HousingContent({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<HousingContent> createState() => _HousingContentState();
}

class _HousingContentState extends ConsumerState<HousingContent> {
  final _searchCtrl = TextEditingController();
  String _selectedType = 'all';
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final providersAsync = ref.watch(providersListProvider);
    final providers = providersAsync.value ?? const [];

    final allHousing =
        providers.where((p) => isHousingProvider(p.category)).toList();

    final normalizedQuery = normalizeArabicText(_searchQuery.trim());
    final filtered = allHousing.where((item) {
      final matchesCat = _selectedType == 'all' ||
          normalizeArabicText(item.category)
              .contains(normalizeArabicText(_selectedType)) ||
          normalizeArabicText(item.name)
              .contains(normalizeArabicText(_selectedType));

      final matchesQuery = normalizedQuery.isEmpty ||
          normalizeArabicText(item.name).contains(normalizedQuery) ||
          normalizeArabicText(item.location).contains(normalizedQuery) ||
          normalizeArabicText(item.brokerName).contains(normalizedQuery);
      return matchesCat && matchesQuery;
    }).toList();

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header + Anti-fraud Security Alert Banner
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                AppColors.success.withValues(alpha: 0.14),
                const Color(0xFF0D9488).withValues(alpha: 0.08),
              ],
            ),
            border: Border.all(
              color: AppColors.success.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.house,
                      size: 15,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'دليل سكن الطلاب والسماسرة المعتمدين 🏠',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.successDarkText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'ابحث عن سكن الطلاب والشقق المفروشة في أسيوط الجديدة',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'تفاوض وتواصل آمن ومباشر مع السماسرة وأصحاب السكن بدون أرقام تليفونات لحماية الطالب ومنع الاحتيال.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: qTheme.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: AppColors.success.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: const Icon(
                        LucideIcons.phoneOff,
                        size: 20,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '🛡️ محادثة آمنة ومعاينة موثوقة عبر منصة قريبلك',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.successDarkText,
                            ),
                          ),
                          Text(
                            'يتم حجب أرقام التليفونات في الشات تلقائياً لضمان تعامل آمن ومواصفات سكن حقيقية.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: qTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        AppSearchField(
          controller: _searchCtrl,
          hintText: 'ابحث عن منطقة، سكن طلاب، أو مكتب سمسار...',
          onChanged: (v) => setState(() => _searchQuery = v),
          onClear: _searchQuery.isEmpty
              ? null
              : () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
        ),
        const SizedBox(height: AppSpacing.sm),

        // 5 Housing Filter Chips
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: kHousingCategories.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
            itemBuilder: (_, index) {
              final cat = kHousingCategories[index];
              final isSelected = _selectedType == cat.id;
              return ChoiceChip(
                label: Text(
                  cat.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isSelected ? Colors.white : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                selected: isSelected,
                selectedColor: AppColors.success,
                onSelected: (_) => setState(() => _selectedType = cat.id),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        if (providersAsync.isLoading && allHousing.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (providersAsync.hasError && allHousing.isEmpty)
          AppErrorState(
            message: formatArabicError(providersAsync.error!),
            onRetry: () => ref.read(providersListProvider.notifier).refresh(),
          )
        else if (allHousing.isEmpty)
          AppEmptyState(
            title: 'لا توجد خيارات سكن متاحة حالياً',
            message:
                'لم يتم إضافة وحدات سكنية بعد، يمكنك التحديث للمحاولة مجدداً.',
            icon: LucideIcons.house,
            actionLabel: 'تحديث القائمة',
            onAction: () => ref.read(providersListProvider.notifier).refresh(),
          )
        else if (filtered.isEmpty)
          AppEmptyState(
            title: 'لم نجد سكن يطابق بحثك',
            message: 'جرب اختيار فئة أخرى أو تغيير عبارة البحث',
            icon: LucideIcons.house,
            actionLabel: 'عرض جميع خيارات السكن',
            onAction: () {
              _searchCtrl.clear();
              setState(() {
                _selectedType = 'all';
                _searchQuery = '';
              });
            },
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) => _HousingCard(
              listing: filtered[index],
            ),
          ),
      ],
    );

    if (widget.embedded) return content;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xxxl,
      ),
      child: content,
    );
  }
}

class _HousingCard extends ConsumerWidget {
  const _HousingCard({required this.listing});

  final ProviderModel listing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final actions = ref.read(storefrontActionsProvider);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => context.push(
              '/provider/${Uri.encodeComponent(listing.id)}',
            ),
            child: SizedBox(
              height: 170,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppSmartImage(
                    imageUrl: listing.coverImage ?? listing.image,
                    fit: BoxFit.cover,
                    fallback: Container(
                      color: AppColors.success.withValues(alpha: 0.14),
                      child: const Icon(
                        LucideIcons.house,
                        size: 42,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                  if (listing.isVerified)
                    PositionedDirectional(
                      top: 10,
                      start: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: theme.cardColor.withValues(alpha: 0.94),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.shieldCheck,
                              size: 14,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'معتمد',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.successDarkText,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    bottom: 10,
                    end: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      child: Text(
                        listing.priceRange ?? 'حسب الطلب',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        listing.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.star,
                            size: 12,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${listing.rating > 0 ? listing.rating.toStringAsFixed(1) : '4.9'} (${listing.reviewsCount})',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${listing.category} • ${listing.brokerName ?? 'مكتب عقاري'}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      LucideIcons.mapPin,
                      size: 14,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        listing.location,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: qTheme.elevatedSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: qTheme.cardBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.bed,
                        size: 16,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          listing.beds ?? 'غرف وأسرة متوفرة',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (listing.hasWifi)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusSm,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.wifi,
                                size: 13,
                                color: AppColors.success,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'واي فاي مجاني',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.successDarkText,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  listing.description ??
                      'سكن وعقارات معتمدة في أسيوط الجديدة مع ضمان التعامل المباشر الآمن.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: qTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                  ),
                  onPressed: () =>
                      actions.openConsultationChat(context, listing),
                  icon: const Icon(LucideIcons.messageSquare, size: 17),
                  label: const Text(
                    'شات وتفاوض آمن مع السمسار / صاحب السكن',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
