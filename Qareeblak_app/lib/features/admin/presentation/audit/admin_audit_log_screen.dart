import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Audit Log Timeline (`/admin/audit-log`) matching
/// `src/app/admin/audit-log/page.tsx`.
class AdminAuditLogScreen extends ConsumerStatefulWidget {
  const AdminAuditLogScreen({super.key});

  @override
  ConsumerState<AdminAuditLogScreen> createState() =>
      _AdminAuditLogScreenState();
}

class _AdminAuditLogScreenState extends ConsumerState<AdminAuditLogScreen> {
  final _userIdCtrl = TextEditingController();

  static const _actions = <String, String>{
    '': 'الكل',
    'force_edit': 'تعديل قسري',
    'force_status': 'تغيير حالة',
    'reassign': 'إعادة تعيين',
    'ban': 'حظر',
    'unban': 'إلغاء حظر',
    'edit_profile': 'تعديل بيانات',
    'reset_password': 'كلمة مرور',
    'create_payout': 'تسوية مالية',
    'delete': 'حذف',
    'create': 'إنشاء',
    'login': 'تسجيل دخول',
  };

  String _actionFilter = '';
  DateTime? _dateFrom;
  int _page = 1;
  int _totalPages = 1;
  bool _isLoading = true;
  List<AdminAuditLogModel> _logs = const [];

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  @override
  void dispose() {
    _userIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLogs() async {
    setState(() => _isLoading = true);
    try {
      final res = await ref.read(adminRepositoryProvider).getAuditLogsPage(
            page: _page,
            action: _actionFilter.isEmpty ? null : _actionFilter,
            userId: _userIdCtrl.text.trim().isEmpty
                ? null
                : _userIdCtrl.text.trim(),
            dateFrom: _dateFrom != null
                ? DateFormat('yyyy-MM-dd').format(_dateFrom!)
                : null,
          );
      if (!mounted) return;
      setState(() {
        _logs = res.logs;
        _page = res.page;
        _totalPages = res.totalPages;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateFrom ?? now,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 7)),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateFrom = picked;
        _page = 1;
      });
      await _loadLogs();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return AdminShellScaffold(
      title: 'سجل التدقيق والمراقبة',
      currentPath: AppRoutes.adminAuditLog,
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadLogs,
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
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _userIdCtrl,
                    keyboardType: TextInputType.number,
                    onSubmitted: (_) {
                      _page = 1;
                      _loadLogs();
                    },
                    decoration: const InputDecoration(
                      hintText: 'بحث برقم المستخدم (ID)...',
                      prefixIcon: Icon(LucideIcons.search, size: 18),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _pickDate,
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text(
                    _dateFrom != null
                        ? DateFormat('yyyy-MM-dd').format(_dateFrom!)
                        : 'من تاريخ',
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: _actions.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
              itemBuilder: (_, idx) {
                final entry = _actions.entries.elementAt(idx);
                return ChoiceChip(
                  label: Text(entry.value),
                  selected: _actionFilter == entry.key,
                  onSelected: (_) {
                    setState(() {
                      _actionFilter = entry.key;
                      _page = 1;
                    });
                    _loadLogs();
                  },
                );
              },
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _logs.isEmpty
                    ? const Center(child: Text('لا توجد سجلات تدقيق مطابقة'))
                    : RefreshIndicator(
                        onRefresh: _loadLogs,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: _logs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.xs),
                          itemBuilder: (_, idx) {
                            final log = _logs[idx];
                            final ts = log.createdAt != null
                                ? DateFormat('yyyy-MM-dd HH:mm')
                                    .format(log.createdAt!.toLocal())
                                : '—';
                            return Card(
                              child: ExpansionTile(
                                leading: const Icon(
                                  LucideIcons.scrollText,
                                  size: 18,
                                  color: AppColors.primaryLight,
                                ),
                                title: Text(
                                  '${log.arabicActionLabel}${log.entityId != null ? ' #${log.entityId}' : ''}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                subtitle: Text(
                                  '${log.description} • $ts',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                childrenPadding: const EdgeInsets.fromLTRB(
                                  AppSpacing.md,
                                  0,
                                  AppSpacing.md,
                                  AppSpacing.md,
                                ),
                                children: [
                                  Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (log.adminName != null)
                                          Text('المسؤول: ${log.adminName}'),
                                        if (log.entityType != null)
                                          Text('الكيان: ${log.entityType}'),
                                        if (log.ipAddress != null)
                                          Text('IP: ${log.ipAddress}'),
                                        if (log.oldValue != null)
                                          Text('القيمة السابقة: ${log.oldValue}'),
                                        if (log.newValue != null)
                                          Text('القيمة الجديدة: ${log.newValue}'),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(top: BorderSide(color: qTheme.cardBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                    ),
                    onPressed: _page > 1
                        ? () {
                            setState(() => _page -= 1);
                            _loadLogs();
                          }
                        : null,
                    icon: const Icon(LucideIcons.chevronRight, size: 16),
                    label: const Text('السابق'),
                  ),
                  Text('صفحة $_page من $_totalPages'),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                    ),
                    onPressed: _page < _totalPages
                        ? () {
                            setState(() => _page += 1);
                            _loadLogs();
                          }
                        : null,
                    icon: const Icon(LucideIcons.chevronLeft, size: 16),
                    label: const Text('التالي'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
