import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../explore/data/providers_repository.dart';
import '../../../explore/domain/discovery_models.dart';
import '../../../partner/data/partner_repository.dart';
import '../../../partner/domain/partner_models.dart';
import '../../data/admin_repository.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Catalog Management Screen (`/admin/catalog/**`):
/// Tab 0 = Categories (with live provider-derived fallback if `/admin/catalog/categories` is unmounted),
/// Tab 1 = Halan Shared Products (`GET/POST/DELETE /halan/products`),
/// Tab 2 = Pricing & Commission rules reference.
class AdminCatalogScreen extends ConsumerStatefulWidget {
  const AdminCatalogScreen({
    super.key,
    required this.currentPath,
    this.initialTab = 0,
  });

  final String currentPath;
  final int initialTab;

  @override
  ConsumerState<AdminCatalogScreen> createState() => _AdminCatalogScreenState();
}

class _AdminCatalogScreenState extends ConsumerState<AdminCatalogScreen> {
  final _productCtrl = TextEditingController();

  late int _tabIndex;
  bool _isLoading = true;
  bool _hasBackendCategories = false;
  List<Map<String, dynamic>> _categories = const [];
  List<HalanProductModel> _products = const [];
  Map<String, int> _providerCategoryCounts = const {};

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 2);
    _loadData();
  }

  @override
  void didUpdateWidget(covariant AdminCatalogScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      setState(() => _tabIndex = widget.initialTab.clamp(0, 2));
    }
  }

  @override
  void dispose() {
    _productCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final adminRepo = ref.read(adminRepositoryProvider);
    final partnerRepo = ref.read(partnerRepositoryProvider);
    final providersRepo = ref.read(providersRepositoryProvider);

    try {
      final cats = await adminRepo.getCatalogCategories();
      final products = await partnerRepo
          .getProducts()
          .catchError((_) => const <HalanProductModel>[]);
      final provPage = await providersRepo
          .getProviders(limit: 50)
          .catchError((_) => const ProvidersPageResponse(providers: []));

      final counts = <String, int>{};
      for (final p in provPage.providers) {
        final key = p.category.trim().isEmpty ? 'عام' : p.category.trim();
        counts[key] = (counts[key] ?? 0) + 1;
      }

      if (!mounted) return;
      setState(() {
        _hasBackendCategories = cats.isNotEmpty;
        _categories = cats;
        _products = products;
        _providerCategoryCounts = counts;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addProduct() async {
    final name = _productCtrl.text.trim();
    if (name.isEmpty) return;
    try {
      await ref.read(partnerRepositoryProvider).createProduct(name);
      _productCtrl.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت إضافة المنتج للكتالوج')),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر إضافة المنتج', e))),
      );
    }
  }

  Future<void> _deleteProduct(HalanProductModel p) async {
    try {
      await ref.read(partnerRepositoryProvider).deleteProduct(p.id);
      if (!mounted) return;
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر حذف المنتج', e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return AdminShellScaffold(
      title: 'الكتالوج والمنتجات والتسعير',
      currentPath: widget.currentPath,
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadData,
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('التصنيفات')),
                ButtonSegment(value: 1, label: Text('المنتجات')),
                ButtonSegment(value: 2, label: Text('التسعير')),
              ],
              selected: {_tabIndex},
              onSelectionChanged: (v) => setState(() => _tabIndex = v.first),
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : switch (_tabIndex) {
                    0 => _buildCategoriesTab(theme, qTheme),
                    1 => _buildProductsTab(theme),
                    _ => _buildPricingTab(theme),
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildCategoriesTab(ThemeData theme, QareeblakThemeExtension qTheme) {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          if (!_hasBackendCategories)
            Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.info.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: const Text(
                'نقطة إدارة التصنيفات المباشرة (/admin/catalog/categories) غير مفعلة على الخادم؛ يتم عرض التصنيفات المستخلصة من مقدمي الخدمات المسجلين.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          if (_hasBackendCategories)
            ..._categories.map(
              (c) => Card(
                child: ListTile(
                  leading: const Icon(
                    LucideIcons.layers,
                    color: AppColors.primaryLight,
                  ),
                  title: Text(
                    (c['name_ar'] ?? c['name'] ?? 'تصنيف').toString(),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text((c['name'] ?? '').toString()),
                ),
              ),
            )
          else if (_providerCategoryCounts.isEmpty)
            Center(
              child: Text(
                'لا توجد تصنيفات مسجلة بعد',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: qTheme.textMuted,
                ),
              ),
            )
          else
            ..._providerCategoryCounts.entries.map(
              (e) => Card(
                child: ListTile(
                  leading: const Icon(
                    LucideIcons.tag,
                    color: AppColors.primaryLight,
                  ),
                  title: Text(
                    e.key,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  trailing: Text(
                    '${e.value} متجر',
                    style: TextStyle(
                      color: qTheme.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProductsTab(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _productCtrl,
                decoration: const InputDecoration(
                  hintText: 'إضافة منتج جديد للكتالوج المشترك...',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: _addProduct,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('إضافة'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (_products.isEmpty)
          const Center(child: Text('لا توجد منتجات في الكتالوج المشترك'))
        else
          ..._products.map(
            (prod) => Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: ListTile(
                leading: const Icon(
                  LucideIcons.package,
                  color: AppColors.violet,
                ),
                title: Text(
                  prod.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                trailing: IconButton(
                  icon: const Icon(LucideIcons.trash2, color: AppColors.error),
                  onPressed: () => _deleteProduct(prod),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPricingTab(ThemeData theme) {
    final qTheme = context.qTheme;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.wallet, color: AppColors.primaryLight),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'سياسة التسعير والعمولات المباشرة',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'تُدار أسعار الخدمات والمنتجات لكل متجر مباشرة من لوحة مقدم الخدمة، كما تُحدَّد رسوم التوصيل لكل طلب من خلال المندوب أو التعديل الإجباري في تفاصيل الطلب. يمكن متابعة العمولات الفعلية والتسويات المالية من شاشة المالية.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: qTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton.icon(
                  onPressed: () => context.go(AppRoutes.adminFinance),
                  icon: const Icon(LucideIcons.trendingUp, size: 16),
                  label: const Text('الانتقال للمالية والتسويات'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
