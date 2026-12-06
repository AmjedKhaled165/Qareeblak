import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../domain/partner_models.dart';
import '../../partner_owner_provider.dart';

/// Shared Halan Products catalog CRUD tab (`GET/POST/DELETE /api/halan/products`).
class OwnerProductsTab extends ConsumerStatefulWidget {
  const OwnerProductsTab({super.key});

  @override
  ConsumerState<OwnerProductsTab> createState() => _OwnerProductsTabState();
}

class _OwnerProductsTabState extends ConsumerState<OwnerProductsTab> {
  final _addCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _addCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _addProduct() async {
    final name = _addCtrl.text.trim();
    if (name.isEmpty) return;
    final ok = await ref.read(partnerOwnerProvider.notifier).addProduct(name);
    if (ok && mounted) _addCtrl.clear();
  }

  Future<void> _confirmDelete(HalanProductModel p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المنتج'),
        content: Text('هل تريد حذف "${p.name}" من الكتالوج المشترك؟'),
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
    if (ok == true && mounted) {
      await ref.read(partnerOwnerProvider.notifier).deleteProduct(p.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(partnerOwnerProvider);
    final notifier = ref.read(partnerOwnerProvider.notifier);

    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = state.products
        .where((p) => query.isEmpty || p.name.toLowerCase().contains(query))
        .toList();

    return Column(
      children: [
        Container(
          color: theme.cardColor,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _addCtrl,
                      onSubmitted: (_) => _addProduct(),
                      decoration: const InputDecoration(
                        hintText: 'أضف اسم منتج مشترك جديد...',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: _addProduct,
                    icon: const Icon(LucideIcons.plus, size: 17),
                    label: const Text('إضافة'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'بحث في المنتجات...',
                  prefixIcon: Icon(LucideIcons.search, size: 17),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: qTheme.cardBorder),

        Expanded(
          child: RefreshIndicator(
            onRefresh: () => notifier.refreshAll(),
            child: filtered.isEmpty
                ? ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 64),
                        child: Column(
                          children: [
                            Icon(
                              LucideIcons.shoppingBag,
                              size: 44,
                              color: qTheme.textMuted,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'لا توجد منتجات مسجلة',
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
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final p = filtered[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: AppColors.warningSoft,
                            child: Icon(
                              LucideIcons.shoppingBag,
                              color: AppColors.secondary,
                              size: 18,
                            ),
                          ),
                          title: Text(
                            p.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'حذف المنتج',
                            color: AppColors.error,
                            onPressed: () => _confirmDelete(p),
                            icon: const Icon(LucideIcons.trash2, size: 18),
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
