import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../explore/data/providers_repository.dart';
import '../../../explore/domain/discovery_models.dart';
import '../../../partner/presentation/widgets/contact_actions_helper.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Admin Provider Join Requests & Registered Providers Screen (`/admin/requests`).
class AdminRequestsScreen extends ConsumerStatefulWidget {
  const AdminRequestsScreen({super.key});

  @override
  ConsumerState<AdminRequestsScreen> createState() =>
      _AdminRequestsScreenState();
}

class _AdminRequestsScreenState extends ConsumerState<AdminRequestsScreen> {
  final _searchCtrl = TextEditingController();
  int _tabIndex = 0; // 0 = requests, 1 = registered providers
  bool _isLoading = true;
  bool _isBusy = false;

  List<ProviderJoinRequestModel> _requests = const [];
  List<ProviderModel> _providers = const [];
  String _search = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final adminRepo = ref.read(adminRepositoryProvider);
    final provRepo = ref.read(providersRepositoryProvider);
    try {
      final results = await Future.wait([
        adminRepo.getJoinRequests(),
        provRepo.getProviders(limit: 50),
      ]);
      if (!mounted) return;
      final page = results[1] as ProvidersPageResponse;
      setState(() {
        _requests = results[0] as List<ProviderJoinRequestModel>;
        _providers = page.providers;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _approve(ProviderJoinRequestModel req) async {
    final ok = await _confirm(
      title: 'قبول مقدم الخدمة',
      message:
          'هل أنت متأكد من قبول "${req.name}"؟ سيتمكن من تسجيل الدخول وإضافة خدماته.',
      confirmLabel: 'نعم، قبول',
      confirmColor: AppColors.successDarkText,
    );
    if (!ok || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(adminRepositoryProvider).approveJoinRequest(req.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم قبول "${req.name}" بنجاح')),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('حدث خطأ في قبول الطلب', e))),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _reject(ProviderJoinRequestModel req) async {
    final ok = await _confirm(
      title: 'رفض الطلب',
      message: 'هل أنت متأكد من رفض طلب "${req.name}"؟',
      confirmLabel: 'نعم، رفض',
      confirmColor: AppColors.error,
    );
    if (!ok || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(adminRepositoryProvider).rejectJoinRequest(req.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم رفض طلب "${req.name}"')),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('حدث خطأ في رفض الطلب', e))),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteProvider(ProviderModel prov) async {
    final ok = await _confirm(
      title: 'حذف مقدم الخدمة',
      message:
          'هل أنت متأكد من حذف "${prov.name}"؟ سيتم حذف جميع خدماته وحجوزاته نهائياً.',
      confirmLabel: 'نعم، احذف',
      confirmColor: AppColors.error,
    );
    if (!ok || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(adminRepositoryProvider).deleteProvider(prov.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حذف "${prov.name}" بنجاح')),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر حذف مقدم الخدمة', e))),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    required Color confirmColor,
  }) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 40),
              backgroundColor: confirmColor,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return res == true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final q = _search.trim().toLowerCase();

    final filteredReqs = _requests.where((r) {
      if (q.isEmpty) return true;
      return r.name.toLowerCase().contains(q) ||
          r.category.toLowerCase().contains(q) ||
          r.phone.toLowerCase().contains(q);
    }).toList();

    final filteredProviders = _providers.where((p) {
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();

    return AdminShellScaffold(
      title: 'طلبات الانضمام ومقدمي الخدمات',
      currentPath: AppRoutes.adminRequests,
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
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Text('طلبات الانضمام (${_requests.length})'),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text('مقدمو الخدمات (${_providers.length})'),
                    ),
                  ],
                  selected: {_tabIndex},
                  onSelectionChanged: (val) =>
                      setState(() => _tabIndex = val.first),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'بحث بالاسم أو النشاط أو الهاتف...',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadData,
                    child: _tabIndex == 0
                        ? _buildRequestsList(theme, qTheme, filteredReqs)
                        : _buildProvidersList(theme, qTheme, filteredProviders),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestsList(
    ThemeData theme,
    QareeblakThemeExtension qTheme,
    List<ProviderJoinRequestModel> items,
  ) {
    if (items.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 120),
          Center(child: Text('لا توجد طلبات انضمام مطابقة')),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, idx) {
        final req = items[idx];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        req.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (req.isPending
                                ? AppColors.warning
                                : AppColors.success)
                            .withValues(alpha: 0.14),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                      ),
                      child: Text(
                        req.arabicStatusLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: req.isPending
                              ? AppColors.warningDarkText
                              : AppColors.successDarkText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${req.category} • ${req.location}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: qTheme.textSecondary,
                  ),
                ),
                if (req.email.isNotEmpty)
                  Text(
                    req.email,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: qTheme.textMuted,
                    ),
                  ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    if (req.phone.isNotEmpty) ...[
                      IconButton(
                        tooltip: 'اتصال',
                        icon: const Icon(
                          LucideIcons.phone,
                          size: 18,
                          color: AppColors.primaryLight,
                        ),
                        onPressed: () => launchCustomerCall(context, req.phone),
                      ),
                      IconButton(
                        tooltip: 'واتساب',
                        icon: const Icon(
                          LucideIcons.messageCircle,
                          size: 18,
                          color: AppColors.successDarkText,
                        ),
                        onPressed: () =>
                            launchCustomerWhatsApp(context, req.phone),
                      ),
                    ],
                    const Spacer(),
                    if (req.isPending) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          foregroundColor: AppColors.error,
                        ),
                        onPressed: _isBusy ? null : () => _reject(req),
                        icon: const Icon(LucideIcons.x, size: 15),
                        label: const Text('رفض'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          backgroundColor: AppColors.successDarkText,
                        ),
                        onPressed: _isBusy ? null : () => _approve(req),
                        icon: const Icon(LucideIcons.check, size: 15),
                        label: const Text('قبول'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildProvidersList(
    ThemeData theme,
    QareeblakThemeExtension qTheme,
    List<ProviderModel> items,
  ) {
    if (items.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 120),
          Center(child: Text('لا يوجد مقدمو خدمات مطابقون')),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, idx) {
        final prov = items[idx];
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.violet.withValues(alpha: 0.14),
              child: const Icon(
                LucideIcons.store,
                color: AppColors.violet,
                size: 18,
              ),
            ),
            title: Text(
              prov.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text('${prov.category} • ${prov.location}'),
            trailing: IconButton(
              tooltip: 'حذف مقدم الخدمة',
              icon: const Icon(LucideIcons.trash2, color: AppColors.error),
              onPressed: _isBusy ? null : () => _deleteProvider(prov),
            ),
          ),
        );
      },
    );
  }
}
