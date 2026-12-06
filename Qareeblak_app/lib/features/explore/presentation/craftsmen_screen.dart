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

/// Craftsmen Directory Vertical matching `src/app/craftsmen/page.tsx`.
class CraftsmenScreen extends StatelessWidget {
  const CraftsmenScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('صنايعية أسيوط الجديدة')),
      body: const CraftsmenContent(embedded: false),
    );
  }
}

/// Reusable Craftsmen body rendered standalone at `/craftsmen` or inline in `/explore`.
class CraftsmenContent extends ConsumerStatefulWidget {
  const CraftsmenContent({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<CraftsmenContent> createState() => _CraftsmenContentState();
}

class _CraftsmenContentState extends ConsumerState<CraftsmenContent> {
  final _searchCtrl = TextEditingController();
  String _selectedCraft = 'all';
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

    final allCraftsmen =
        providers.where((p) => isCraftsmanProvider(p.category)).toList();

    final normalizedQuery = normalizeArabicText(_searchQuery.trim());
    final filtered = allCraftsmen.where((item) {
      final matchesCraft = _selectedCraft == 'all' ||
          normalizeArabicText(item.category)
              .contains(normalizeArabicText(_selectedCraft)) ||
          normalizeArabicText(item.name)
              .contains(normalizeArabicText(_selectedCraft));

      final matchesQuery = normalizedQuery.isEmpty ||
          normalizeArabicText(item.name).contains(normalizedQuery) ||
          normalizeArabicText(item.location).contains(normalizedQuery) ||
          normalizeArabicText(item.category).contains(normalizedQuery);
      return matchesCraft && matchesQuery;
    }).toList();

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header + Anti-disintermediation Alert Banner
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                AppColors.info.withValues(alpha: 0.14),
                theme.colorScheme.primary.withValues(alpha: 0.08),
              ],
            ),
            border: Border.all(color: AppColors.info.withValues(alpha: 0.28)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.wrench,
                      size: 15,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'خدمة صنايعية أسيوط الجديدة 🛠️',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.info,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'أفضل الصنايعية والمهنيين في مدينتك',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'تواصل مباشر وحجز معاينات مع أفضل السباكين والكهربائية والنجارين بضمان منصة قريبلك.',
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
                    color: AppColors.warning.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: const Icon(
                        LucideIcons.phoneOff,
                        size: 20,
                        color: AppColors.warning,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '🛡️ محادثة وتفاوض آمن بدون أرقام هواتف',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.warningDarkText,
                            ),
                          ),
                          Text(
                            'يتم حجب أرقام التليفونات في الشات تلقائياً لضمان حقوقك وحصولك على ضمان المنصة.',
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

        // Search input
        AppSearchField(
          controller: _searchCtrl,
          hintText: 'ابحث بتخصص، اسم الصنايعي، أو الحي...',
          onChanged: (v) => setState(() => _searchQuery = v),
          onClear: _searchQuery.isEmpty
              ? null
              : () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
        ),
        const SizedBox(height: AppSpacing.sm),

        // 8 Craft Sub-filters
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: kCraftTypes.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
            itemBuilder: (_, index) {
              final craft = kCraftTypes[index];
              final isSelected = _selectedCraft == craft.id;
              return ChoiceChip(
                label: Text(
                  craft.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isSelected ? Colors.white : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                selected: isSelected,
                selectedColor: AppColors.info,
                onSelected: (_) => setState(() => _selectedCraft = craft.id),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        if (providersAsync.isLoading && allCraftsmen.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (providersAsync.hasError && allCraftsmen.isEmpty)
          AppErrorState(
            message: formatArabicError(providersAsync.error!),
            onRetry: () => ref.read(providersListProvider.notifier).refresh(),
          )
        else if (allCraftsmen.isEmpty)
          AppEmptyState(
            title: 'لا يوجد صنايعية متاحون حالياً',
            message:
                'لم يتم تسجيل صنايعية في هذا القسم بعد، يمكنك التحديث للمحاولة مجدداً.',
            icon: LucideIcons.wrench,
            actionLabel: 'تحديث القائمة',
            onAction: () => ref.read(providersListProvider.notifier).refresh(),
          )
        else if (filtered.isEmpty)
          AppEmptyState(
            title: 'لم نجد صنايعية يطابقون بحثك',
            message: 'جرب تغيير التخصص أو كلمة البحث للوصول لأفضل المتاحين',
            icon: LucideIcons.wrench,
            actionLabel: 'عرض جميع الصنايعية',
            onAction: () {
              _searchCtrl.clear();
              setState(() {
                _selectedCraft = 'all';
                _searchQuery = '';
              });
            },
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) => _CraftsmanCard(
              craftsman: filtered[index],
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

class _CraftsmanCard extends ConsumerWidget {
  const _CraftsmanCard({required this.craftsman});

  final ProviderModel craftsman;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final actions = ref.read(storefrontActionsProvider);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => context.push(
                '/provider/${Uri.encodeComponent(craftsman.id)}',
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      AppSmartImage(
                        imageUrl: craftsman.image,
                        width: 76,
                        height: 76,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        fallback: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            color: AppColors.info.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                          ),
                          child: const Icon(
                            LucideIcons.wrench,
                            color: AppColors.info,
                            size: 28,
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        bottom: 4,
                        end: 4,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: craftsman.isOnline
                                ? AppColors.success
                                : qTheme.textMuted,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: Icon(
                            craftsman.isOnline
                                ? LucideIcons.circleCheck
                                : LucideIcons.clock,
                            color: Colors.white,
                            size: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                craftsman.name,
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
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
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
                                    '${craftsman.rating > 0 ? craftsman.rating.toStringAsFixed(1) : '4.8'} (${craftsman.reviewsCount})',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.info.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                              ),
                              child: Text(
                                craftsman.category,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.info,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (craftsman.priceRange != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: qTheme.elevatedSurface,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                  border: Border.all(color: qTheme.cardBorder),
                                ),
                                child: Text(
                                  '💰 ${craftsman.priceRange}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.mapPin,
                              size: 13,
                              color: AppColors.info,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                craftsman.location,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: qTheme.elevatedSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: qTheme.cardBorder),
              ),
              child: Text(
                craftsman.description ??
                    'صنايعي معتمد ومجرب في أسيوط الجديدة مع ضمان المنصة.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: qTheme.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.info,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                    ),
                    onPressed: () =>
                        actions.openConsultationChat(context, craftsman),
                    icon: const Icon(LucideIcons.messageSquare, size: 16),
                    label: const Text(
                      'محادثة آمنة',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                    ),
                    onPressed: () => actions.openBookingModal(
                      context,
                      craftsman,
                      kind: BookingModalKind.maintenance,
                    ),
                    icon: const Icon(LucideIcons.wrench, size: 16),
                    label: const Text(
                      'طلب معاينة',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
