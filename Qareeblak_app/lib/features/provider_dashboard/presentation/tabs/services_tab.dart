import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_smart_image.dart';
import '../../../explore/domain/discovery_models.dart';
import '../provider_dashboard_provider.dart';
import '../widgets/service_editor_sheet.dart';

/// Services catalog CRUD tab for `/provider-dashboard`.
class ServicesTab extends ConsumerWidget {
  const ServicesTab({super.key});

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref,
    String providerId, {
    ServiceItemModel? existing,
  }) async {
    final payload = await ServiceEditorSheet.show(
      context,
      providerId: providerId,
      existing: existing,
    );
    if (payload == null || !context.mounted) return;
    await ref.read(providerDashboardProvider.notifier).saveService(
          existingId: existing?.id,
          payload: payload,
        );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    ServiceItemModel service,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الخدمة'),
        content: Text('هل تريد حذف "${service.name}" نهائياً من القائمة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref
          .read(providerDashboardProvider.notifier)
          .deleteService(service.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(providerDashboardProvider);
    final notifier = ref.read(providerDashboardProvider.notifier);
    final services = state.visibleServices;
    final providerId = state.provider?.id ?? '';

    return Column(
      children: [
        Container(
          color: theme.cardColor,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Text(
                'الخدمات (${services.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: providerId.isEmpty
                    ? null
                    : () => _openEditor(context, ref, providerId),
                icon: const Icon(LucideIcons.plus, size: 17),
                label: const Text('إضافة خدمة'),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: qTheme.cardBorder),

        Expanded(
          child: RefreshIndicator(
            onRefresh: notifier.refreshServices,
            child: state.servicesLoading && services.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : services.isEmpty
                    ? ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 64),
                            child: Column(
                              children: [
                                Icon(
                                  LucideIcons.utensils,
                                  size: 44,
                                  color: qTheme.textMuted,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'لم تقم بإضافة أي خدمات أو منتجات بعد',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: qTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: services.length,
                        itemBuilder: (context, index) {
                          final item = services[index];
                          final offerBadge = item.offer?.badgeLabel;
                          return Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppSmartImage(
                                    imageUrl: item.image,
                                    width: 68,
                                    height: 68,
                                    fit: BoxFit.cover,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusMd,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item.name,
                                                style: theme
                                                    .textTheme.titleSmall
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ),
                                            if (offerBadge != null)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppColors.errorSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    AppSpacing.radiusPill,
                                                  ),
                                                ),
                                                child: Text(
                                                  offerBadge,
                                                  style: const TextStyle(
                                                    color:
                                                        AppColors.errorDarkText,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (item.description != null &&
                                            item.description!.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            item.description!,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: qTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Text(
                                              '${item.effectivePrice.toStringAsFixed(item.effectivePrice == item.effectivePrice.roundToDouble() ? 0 : 2)} ج.م',
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                color:
                                                    AppColors.successDarkText,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            if (item.hasActiveDiscount) ...[
                                              const SizedBox(width: 6),
                                              Text(
                                                '${item.price.toStringAsFixed(0)} ج.م',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: qTheme.textMuted,
                                                  decoration: TextDecoration
                                                      .lineThrough,
                                                ),
                                              ),
                                            ],
                                            const Spacer(),
                                            IconButton(
                                              tooltip: 'تعديل',
                                              onPressed: () => _openEditor(
                                                context,
                                                ref,
                                                providerId,
                                                existing: item,
                                              ),
                                              icon: const Icon(
                                                LucideIcons.pencil,
                                                size: 18,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'حذف',
                                              color: AppColors.error,
                                              onPressed: () => _confirmDelete(
                                                context,
                                                ref,
                                                item,
                                              ),
                                              icon: const Icon(
                                                LucideIcons.trash2,
                                                size: 18,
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
                          );
                        },
                      ),
          ),
        ),
      ],
    );
  }
}
