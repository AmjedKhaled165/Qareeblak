import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../partner/presentation/widgets/contact_actions_helper.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Complaints & Support Center (`/admin/complaints`)
/// with graceful 404/405 fallback when `/admin/complaints` is unmounted.
class AdminComplaintsScreen extends ConsumerStatefulWidget {
  const AdminComplaintsScreen({super.key});

  @override
  ConsumerState<AdminComplaintsScreen> createState() =>
      _AdminComplaintsScreenState();
}

class _AdminComplaintsScreenState
    extends ConsumerState<AdminComplaintsScreen> {
  bool _isLoading = true;
  bool _isUnsupported = false;
  String _statusFilter = 'all';
  List<AdminComplaintModel> _complaints = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final res = await ref.read(adminRepositoryProvider).getComplaints();
      if (!mounted) return;
      setState(() {
        _complaints = res.complaints;
        _isUnsupported = res.isUnsupported;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resolve(AdminComplaintModel c) async {
    try {
      final res = await ref
          .read(adminRepositoryProvider)
          .resolveComplaint(c.id, status: 'resolved');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
      if (res.success) await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر التحديث', e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final filtered = _complaints.where((c) {
      if (_statusFilter == 'all') return true;
      return c.status == _statusFilter;
    }).toList();

    return AdminShellScaffold(
      title: 'الشكاوى والدعم الفني',
      currentPath: AppRoutes.adminComplaints,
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
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('الكل (${_complaints.length})'),
                    selected: _statusFilter == 'all',
                    onSelected: (_) => setState(() => _statusFilter = 'all'),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ChoiceChip(
                    label: const Text('معلقة'),
                    selected: _statusFilter == 'pending',
                    onSelected: (_) =>
                        setState(() => _statusFilter = 'pending'),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ChoiceChip(
                    label: const Text('تم الحل'),
                    selected: _statusFilter == 'resolved',
                    onSelected: (_) =>
                        setState(() => _statusFilter = 'resolved'),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _isUnsupported
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.messageSquareWarning,
                                    size: 42,
                                    color: AppColors.warningDarkText,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  const Text(
                                    'بوابة الشكاوى غير مفعلة بعد على الخادم (/admin/complaints)',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'يتم إحصاء الشكاوى المعلقة تلقائياً في النظرة العامة.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: qTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      )
                    : filtered.isEmpty
                        ? const Center(child: Text('لا توجد شكاوى مسجلة'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.xs),
                            itemBuilder: (_, idx) {
                              final c = filtered[idx];
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              c.subject,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            c.arabicStatusLabel,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: c.isPending
                                                  ? AppColors.warningDarkText
                                                  : AppColors.successDarkText,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${c.userName}${c.orderId != null ? ' • طلب #${c.orderId}' : ''}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: qTheme.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(c.message),
                                      const SizedBox(height: AppSpacing.xs),
                                      Row(
                                        children: [
                                          if ((c.userPhone ?? '').isNotEmpty) ...[
                                            IconButton(
                                              icon: const Icon(
                                                LucideIcons.phone,
                                                size: 16,
                                              ),
                                              onPressed: () =>
                                                  launchCustomerCall(
                                                context,
                                                c.userPhone!,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                LucideIcons.messageCircle,
                                                size: 16,
                                                color: AppColors.successDarkText,
                                              ),
                                              onPressed: () =>
                                                  launchCustomerWhatsApp(
                                                context,
                                                c.userPhone!,
                                              ),
                                            ),
                                          ],
                                          const Spacer(),
                                          if (c.isPending)
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                minimumSize: const Size(0, 36),
                                              ),
                                              onPressed: () => _resolve(c),
                                              child: const Text('تم الحل'),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
