import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Provider Payouts & Settlements Screen (`/admin/finance/payouts`)
/// matching `src/app/admin/finance/payouts/page.tsx`.
class AdminPayoutsScreen extends ConsumerStatefulWidget {
  const AdminPayoutsScreen({super.key});

  @override
  ConsumerState<AdminPayoutsScreen> createState() => _AdminPayoutsScreenState();
}

class _AdminPayoutsScreenState extends ConsumerState<AdminPayoutsScreen> {
  final _searchCtrl = TextEditingController();
  bool _isLoading = true;
  bool _isSubmitting = false;
  List<AdminPayoutModel> _payouts = const [];
  List<ProviderPerformanceModel> _providers = const [];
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
    final repo = ref.read(adminRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getPayouts().catchError((_) => const <AdminPayoutModel>[]),
        repo
            .getProvidersPerformance()
            .catchError((_) => const <ProviderPerformanceModel>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _payouts = results[0] as List<AdminPayoutModel>;
        _providers = results[1] as List<ProviderPerformanceModel>;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openCreatePayoutModal() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CreatePayoutSheet(providers: _providers),
    );
    if (result == null || !mounted) return;

    final targetProvider = (result['providerId'] ?? '').toString().trim();
    final amount = (result['amount'] as num?)?.toDouble();
    final method = (result['method'] ?? 'cash').toString();
    final reference = (result['reference'] ?? '').toString().trim();

    if (targetProvider.isEmpty || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى تحديد مقدم الخدمة وإدخال مبلغ صحيح'),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(adminRepositoryProvider).createPayout(
            providerId: targetProvider,
            amount: amount,
            method: method,
            reference: reference.isEmpty ? null : reference,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل عملية الصرف بنجاح')),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('فشل تسجيل الصرف', e))),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final q = _search.trim().toLowerCase();

    final filtered = _payouts.where((p) {
      if (q.isEmpty) return true;
      return p.providerName.toLowerCase().contains(q) ||
          p.id.toLowerCase().contains(q);
    }).toList();

    final pendingSum = _payouts
        .where((p) => p.status == 'pending')
        .fold<double>(0, (s, p) => s + p.amount);
    final completedSum = _payouts
        .where((p) => p.status != 'pending')
        .fold<double>(0, (s, p) => s + p.amount);

    return AdminShellScaffold(
      title: 'تسوية الحسابات والمدفوعات',
      currentPath: AppRoutes.adminFinancePayouts,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isSubmitting ? null : _openCreatePayoutModal,
        icon: const Icon(LucideIcons.plus),
        label: const Text('تسوية جديدة'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تم تسويته',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                              Text(
                                '${completedSum.toStringAsFixed(0)} ج.م',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.successDarkText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'معلق',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                              Text(
                                '${pendingSum.toStringAsFixed(0)} ج.م',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.warningDarkText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'بحث باسم الشريك أو رقم العملية...',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('لا توجد عمليات صرف مسجلة'))
                    : RefreshIndicator(
                        onRefresh: _loadData,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            0,
                            AppSpacing.md,
                            84,
                          ),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.xs),
                          itemBuilder: (_, idx) {
                            final item = filtered[idx];
                            final dateText = item.createdAt != null
                                ? DateFormat('yyyy-MM-dd')
                                    .format(item.createdAt!.toLocal())
                                : '—';
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppColors.success
                                      .withValues(alpha: 0.14),
                                  child: const Icon(
                                    LucideIcons.banknote,
                                    color: AppColors.successDarkText,
                                    size: 18,
                                  ),
                                ),
                                title: Text(
                                  item.providerName.isNotEmpty
                                      ? item.providerName
                                      : 'مقدم خدمة #${item.providerId}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                subtitle: Text(
                                  '${item.method} • $dateText${item.reference != null ? ' • ${item.reference}' : ''}',
                                ),
                                trailing: Text(
                                  '${item.amount.toStringAsFixed(0)} ج.م',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.successDarkText,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _CreatePayoutSheet extends StatefulWidget {
  const _CreatePayoutSheet({required this.providers});

  final List<ProviderPerformanceModel> providers;

  @override
  State<_CreatePayoutSheet> createState() => _CreatePayoutSheetState();
}

class _CreatePayoutSheetState extends State<_CreatePayoutSheet> {
  final _amountCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _providerIdCtrl = TextEditingController();
  String? _selectedProvId;
  String _method = 'cash';

  @override
  void initState() {
    super.initState();
    _selectedProvId =
        widget.providers.isNotEmpty ? widget.providers.first.providerId : null;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _providerIdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تسجيل عملية صرف جديدة',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (widget.providers.isNotEmpty)
              DropdownButtonFormField<String?>(
                initialValue: _selectedProvId,
                decoration: const InputDecoration(
                  labelText: 'اختر مقدم الخدمة',
                ),
                items: widget.providers
                    .map(
                      (p) => DropdownMenuItem<String?>(
                        value: p.providerId,
                        child: Text(p.providerName),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _selectedProvId = v),
              )
            else
              TextField(
                controller: _providerIdCtrl,
                decoration: const InputDecoration(
                  labelText: 'معرّف مقدم الخدمة *',
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'المبلغ المصروف (ج.م) *',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'طريقة الدفع'),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                DropdownMenuItem(
                  value: 'bank_transfer',
                  child: Text('تحويل بنكي'),
                ),
                DropdownMenuItem(
                  value: 'vodafone_cash',
                  child: Text('فودافون كاش'),
                ),
                DropdownMenuItem(
                  value: 'instapay',
                  child: Text('إنستاباي'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _method = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _refCtrl,
              decoration: const InputDecoration(
                labelText: 'رقم المرجع / الإيصال (اختياري)',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).pop<Map<String, dynamic>>({
                  'providerId':
                      _selectedProvId ?? _providerIdCtrl.text.trim(),
                  'amount': double.tryParse(_amountCtrl.text.trim()),
                  'method': _method,
                  'reference': _refCtrl.text.trim(),
                });
              },
              icon: const Icon(LucideIcons.check, size: 16),
              label: const Text('تأكيد الصرف'),
            ),
          ],
        ),
      ),
    );
  }
}
