import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/network/error_mapper.dart';
import '../../../../../core/router/app_routes.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/app_smart_image.dart';
import '../../../../../core/widgets/app_toast.dart';
import '../../../domain/partner_excel_exporter.dart';
import '../../../domain/partner_models.dart';
import '../../partner_owner_provider.dart';
import '../../widgets/contact_actions_helper.dart';

enum _TeamSubTab { managers, drivers, sessions }

/// Owner Team Management tab: Supervisors, Couriers, assignments, registrations,
/// deletions, availability switches, and Daily GPS Sessions log.
class OwnerTeamTab extends ConsumerStatefulWidget {
  const OwnerTeamTab({super.key});

  @override
  ConsumerState<OwnerTeamTab> createState() => _OwnerTeamTabState();
}

class _OwnerTeamTabState extends ConsumerState<OwnerTeamTab> {
  _TeamSubTab _subTab = _TeamSubTab.managers;
  final _searchCtrl = TextEditingController();
  bool _isExporting = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportTeamExcel(PartnerOwnerState state) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final periodLabel = state.period == PartnerPeriodFilter.custom &&
              state.customDate != null
          ? DateFormat('yyyy-MM-dd').format(state.customDate!)
          : state.period.arabicLabel;
      final bytes = buildOwnerTeamWorkbookBytes(
        supervisors: state.supervisors,
        couriers: state.couriers,
        orders: state.filteredOrdersForPeriod,
        sessions: state.sessions,
        periodLabel: periodLabel,
      );
      await ref.read(partnerExcelSaverProvider).saveAndShare(
            bytes: bytes,
            fileName:
                'team_report_${DateFormat('yyyyMMdd').format(DateTime.now())}.xlsx',
            subject: 'تقرير الفريق - $periodLabel',
          );
      if (mounted) AppToast.success('تم تصدير تقرير الفريق بنجاح');
    } catch (e) {
      if (mounted) {
        AppToast.error(formatArabicError(e));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _openRegisterModal(
    String role,
    List<HalanUserModel> supervisors,
  ) async {
    final result = await showModalBottomSheet<Map<String, String?>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RegisterTeamMemberSheet(
        role: role,
        supervisors: supervisors,
      ),
    );

    if (result != null && mounted) {
      await ref.read(partnerOwnerProvider.notifier).registerTeamMember(
            name: result['name'] ?? '',
            username: result['username'] ?? '',
            phone: result['phone'] ?? '',
            email: result['email'] ?? '',
            password: result['password'] ?? '',
            role: role,
            supervisorId: result['supervisorId'],
          );
    }
  }

  Future<void> _openAssignSupervisorsDialog(HalanUserModel courier) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final currentState = ref.watch(partnerOwnerProvider);
          final latestCourier = currentState.couriers.firstWhere(
            (c) => c.id == courier.id,
            orElse: () => courier,
          );
          final supervisors = currentState.supervisors;

          return Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'تعيين المشرفين للمندوب: ${latestCourier.name}',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final sup in supervisors)
                  CheckboxListTile(
                    title: Text(sup.name),
                    subtitle: Text('@${sup.username}'),
                    value: latestCourier.isAssignedTo(sup.id),
                    onChanged: (checked) {
                      ref
                          .read(partnerOwnerProvider.notifier)
                          .toggleCourierSupervisorAssignment(
                            courierId: latestCourier.id,
                            supervisorId: sup.id,
                            assign: checked == true,
                          );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(HalanUserModel user) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: Text('هل أنت متأكد من حذف "${user.name}" نهائياً؟'),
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
      await ref.read(partnerOwnerProvider.notifier).deleteTeamMember(user.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(partnerOwnerProvider);
    final notifier = ref.read(partnerOwnerProvider.notifier);

    final query = _searchCtrl.text.trim().toLowerCase();
    final managers = state.supervisors
        .where(
          (m) =>
              query.isEmpty ||
              m.name.toLowerCase().contains(query) ||
              m.username.toLowerCase().contains(query),
        )
        .toList();
    final drivers = state.couriers
        .where(
          (d) =>
              query.isEmpty ||
              d.name.toLowerCase().contains(query) ||
              d.username.toLowerCase().contains(query),
        )
        .toList();

    return Column(
      children: [
        Container(
          color: theme.cardColor,
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<_TeamSubTab>(
                segments: [
                  ButtonSegment(
                    value: _TeamSubTab.managers,
                    label: Text('المشرفين (${state.supervisors.length})'),
                  ),
                  ButtonSegment(
                    value: _TeamSubTab.drivers,
                    label: Text('المناديب (${state.couriers.length})'),
                  ),
                  ButtonSegment(
                    value: _TeamSubTab.sessions,
                    label: Text('الجلسات (${state.sessions.length})'),
                  ),
                ],
                selected: {_subTab},
                onSelectionChanged: (sel) =>
                    setState(() => _subTab = sel.first),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'بحث بالاسم أو اسم المستخدم...',
                        prefixIcon: Icon(LucideIcons.search, size: 17),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_subTab != _TeamSubTab.sessions) ...[
                    const SizedBox(width: AppSpacing.xs),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: () => _openRegisterModal(
                        _subTab == _TeamSubTab.managers
                            ? 'supervisor'
                            : 'courier',
                        state.supervisors,
                      ),
                      icon: const Icon(LucideIcons.userPlus, size: 17),
                      label: Text(
                        _subTab == _TeamSubTab.managers
                            ? 'إضافة مشرف'
                            : 'إضافة مندوب',
                      ),
                    ),
                  ] else ...[
                    const SizedBox(width: AppSpacing.xs),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: notifier.startCourierSession,
                      icon: const Icon(LucideIcons.play, size: 16),
                      label: const Text('بدء جلسة'),
                    ),
                  ],
                  const SizedBox(width: AppSpacing.xs),
                  IconButton.outlined(
                    tooltip: 'تصدير إكسل',
                    onPressed:
                        _isExporting ? null : () => _exportTeamExcel(state),
                    icon: _isExporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.fileSpreadsheet, size: 18),
                  ),
                ],
              ),
            ],
          ),
        ),
        Divider(height: 1, color: qTheme.cardBorder),

        Expanded(
          child: RefreshIndicator(
            onRefresh: () => notifier.refreshAll(),
            child: _subTab == _TeamSubTab.managers
                ? _buildManagersList(managers, state, notifier)
                : _subTab == _TeamSubTab.drivers
                    ? _buildDriversList(drivers, state, notifier)
                    : _buildSessionsList(state),
          ),
        ),
      ],
    );
  }

  Widget _buildManagersList(
    List<HalanUserModel> managers,
    PartnerOwnerState state,
    PartnerOwnerNotifier notifier,
  ) {
    if (managers.isEmpty) {
      return ListView(
        children: const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(child: Text('لا يوجد مشرفين')),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: managers.length,
      itemBuilder: (context, index) {
        final m = managers[index];
        final assignedCount =
            state.couriers.where((c) => c.isAssignedTo(m.id)).length;
        return Card(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AppSmartImage(
                    imageUrl: m.avatar,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.name,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                      Text(
                        '@${m.username} • $assignedCount مندوب',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: m.isAvailable,
                  onChanged: (v) => notifier.toggleUserAvailability(m.id, v),
                ),
                if (m.phone != null && m.phone!.trim().isNotEmpty)
                  IconButton(
                    tooltip: 'اتصال بالمشرف',
                    onPressed: () => launchCustomerCall(context, m.phone!),
                    icon: const Icon(
                      LucideIcons.phone,
                      size: 18,
                      color: AppColors.successDarkText,
                    ),
                  ),
                IconButton(
                  tooltip: 'التفاصيل',
                  onPressed: () => context.push(
                    '/partner/manager-details/${Uri.encodeComponent(m.id)}',
                  ),
                  icon: const Icon(LucideIcons.barChart3, size: 18),
                ),
                IconButton(
                  tooltip: 'حذف',
                  color: AppColors.error,
                  onPressed: () => _confirmDelete(m),
                  icon: const Icon(LucideIcons.trash2, size: 18),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDriversList(
    List<HalanUserModel> drivers,
    PartnerOwnerState state,
    PartnerOwnerNotifier notifier,
  ) {
    if (drivers.isEmpty) {
      return ListView(
        children: const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(child: Text('لا يوجد مناديب')),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: drivers.length,
      itemBuilder: (context, index) {
        final d = drivers[index];
        return Card(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AppSmartImage(
                        imageUrl: d.avatar,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: InkWell(
                        onTap: () => context.push(
                          AppRoutes.partnerDriverDetailsPath(d.id),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              d.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                            Text(
                              '${d.courierStatus} • @${d.username}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Switch(
                      value: d.isAvailable,
                      onChanged: (v) =>
                          notifier.toggleUserAvailability(d.id, v),
                    ),
                    IconButton(
                      tooltip: 'حذف',
                      color: AppColors.error,
                      onPressed: () => _confirmDelete(d),
                      icon: const Icon(LucideIcons.trash2, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => _openAssignSupervisorsDialog(d),
                      icon: const Icon(LucideIcons.userCheck, size: 14),
                      label: Text('المشرفين (${d.supervisorIds.length})'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => context.push(
                        AppRoutes.partnerDriverDetailsPath(d.id),
                      ),
                      icon: const Icon(LucideIcons.barChart3, size: 14),
                      label: const Text('التفاصيل'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => context.push(
                        '/partner/tracking/${Uri.encodeComponent(d.id)}?name=${Uri.encodeComponent(d.name)}',
                      ),
                      icon: const Icon(
                        LucideIcons.mapPin,
                        color: AppColors.secondary,
                        size: 14,
                      ),
                      label: const Text('تتبع مباشر'),
                    ),
                    if (d.phone != null && d.phone!.trim().isNotEmpty)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () => launchCustomerCall(context, d.phone!),
                        icon: const Icon(
                          LucideIcons.phone,
                          size: 14,
                          color: AppColors.successDarkText,
                        ),
                        label: const Text('اتصال'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSessionsList(PartnerOwnerState state) {
    if (state.sessions.isEmpty) {
      return ListView(
        children: const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(child: Text('لا توجد جلسات يومية مسجلة')),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: state.sessions.length,
      itemBuilder: (context, index) {
        final s = state.sessions[index];
        final match = state.couriers.where((c) => c.id == s.courierId);
        final courierName =
            match.isNotEmpty ? match.first.name : 'مندوب #${s.courierId}';
        return Card(
          margin: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: AppColors.successSoft,
              child: Icon(
                LucideIcons.radio,
                color: AppColors.successDarkText,
                size: 18,
              ),
            ),
            title: Text(courierName),
            subtitle: Text('التاريخ: ${s.sessionDate}'),
            trailing: s.startedAt != null
                ? Text(DateFormat('HH:mm').format(s.startedAt!.toLocal()))
                : null,
          ),
        );
      },
    );
  }
}

class _RegisterTeamMemberSheet extends StatefulWidget {
  const _RegisterTeamMemberSheet({
    required this.role,
    required this.supervisors,
  });

  final String role;
  final List<HalanUserModel> supervisors;

  @override
  State<_RegisterTeamMemberSheet> createState() =>
      _RegisterTeamMemberSheetState();
}

class _RegisterTeamMemberSheetState extends State<_RegisterTeamMemberSheet> {
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String _selectedSupervisorId = '';
  String? _validationError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isDriver = widget.role == 'courier';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg + bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isDriver ? 'إضافة مندوب جديد' : 'إضافة مشرف جديد',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'الاسم الكامل'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _usernameCtrl,
              decoration: const InputDecoration(labelText: 'اسم المستخدم'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration:
                  const InputDecoration(labelText: 'رقم الهاتف (اختياري)'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'البريد الإلكتروني (اختياري)',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _passwordCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور (6 أحرف على الأقل)',
              ),
            ),
            if (isDriver && widget.supervisors.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _selectedSupervisorId,
                decoration: const InputDecoration(
                  labelText: 'ربط بمشرف (اختياري)',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('بدون ربط حالياً'),
                  ),
                  for (final s in widget.supervisors)
                    DropdownMenuItem(value: s.id, child: Text(s.name)),
                ],
                onChanged: (v) =>
                    setState(() => _selectedSupervisorId = v ?? ''),
              ),
            ],
            if (_validationError != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _validationError!,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: () {
                if (_nameCtrl.text.trim().isEmpty ||
                    _usernameCtrl.text.trim().isEmpty) {
                  setState(
                    () => _validationError = 'يرجى إدخال الاسم الكامل واسم المستخدم',
                  );
                  return;
                }
                if (_passwordCtrl.text.length < 6) {
                  setState(
                    () => _validationError = 'كلمة المرور يجب أن تكون 6 أحرف على الأقل',
                  );
                  return;
                }
                Navigator.of(context).pop<Map<String, String?>>({
                  'name': _nameCtrl.text,
                  'username': _usernameCtrl.text,
                  'phone': _phoneCtrl.text,
                  'email': _emailCtrl.text,
                  'password': _passwordCtrl.text,
                  'supervisorId':
                      _selectedSupervisorId.isEmpty ? null : _selectedSupervisorId,
                });
              },
              child: const Text('تسجيل العضو'),
            ),
          ],
        ),
      ),
    );
  }
}
