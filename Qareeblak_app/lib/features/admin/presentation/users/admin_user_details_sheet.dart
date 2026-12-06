import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../auth/domain/auth_validators.dart';
import '../../../partner/presentation/widgets/contact_actions_helper.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';

/// Super Admin CRM User Profile, Ban/Unban, Edit & Password Reset Sheet
/// matching `src/components/admin/UserManager.tsx`.
class AdminUserDetailsSheet extends ConsumerStatefulWidget {
  const AdminUserDetailsSheet({
    super.key,
    required this.userId,
    this.initialUser,
    this.onUpdated,
  });

  final String userId;
  final AdminUserModel? initialUser;
  final VoidCallback? onUpdated;

  static Future<void> show(
    BuildContext context, {
    required String userId,
    AdminUserModel? initialUser,
    VoidCallback? onUpdated,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: AdminUserDetailsSheet(
          userId: userId,
          initialUser: initialUser,
          onUpdated: onUpdated,
        ),
      ),
    );
  }

  @override
  ConsumerState<AdminUserDetailsSheet> createState() =>
      _AdminUserDetailsSheetState();
}

class _AdminUserDetailsSheetState
    extends ConsumerState<AdminUserDetailsSheet> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _banReasonCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();

  AdminUserModel? _user;
  int _tab = 0; // 0: عرض وحظر, 1: تعديل, 2: كلمة المرور
  bool _isLoading = true;
  bool _isSaving = false;
  bool _obscurePass = true;
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    _user = widget.initialUser;
    _hydrate(widget.initialUser);
    _loadUser();
  }

  void _hydrate(AdminUserModel? u) {
    if (u == null) return;
    _nameCtrl.text = u.name;
    _phoneCtrl.text = u.phone ?? '';
    _emailCtrl.text = u.email;
  }

  Future<void> _loadUser() async {
    try {
      final fresh =
          await ref.read(adminRepositoryProvider).getUserById(widget.userId);
      if (!mounted) return;
      _hydrate(fresh);
      setState(() {
        _user = fresh;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _banReasonCtrl.dispose();
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleBan(bool ban) async {
    final reason = _banReasonCtrl.text.trim();
    if (ban && reason.isEmpty) {
      setState(() {
        _feedback = 'يرجى إدخال سبب الحظر أولاً';
        _feedbackIsError = true;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _feedback = null;
    });
    try {
      await ref.read(adminRepositoryProvider).banUser(
            widget.userId,
            isBanned: ban,
            reason: reason.isEmpty ? null : reason,
          );
      if (!mounted) return;
      setState(() {
        _feedback = ban ? 'تم حظر المستخدم بنجاح' : 'تم إلغاء الحظر بنجاح';
        _feedbackIsError = false;
      });
      widget.onUpdated?.call();
      await _loadUser();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedback = formatArabicActionError('تعذر تحديث حالة الحظر', e);
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveEdit() async {
    setState(() {
      _isSaving = true;
      _feedback = null;
    });
    try {
      await ref.read(adminRepositoryProvider).editUser(
            widget.userId,
            name: _nameCtrl.text.trim(),
            phone: _phoneCtrl.text.trim(),
            email: _emailCtrl.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _feedback = 'تم تحديث بيانات المستخدم بنجاح';
        _feedbackIsError = false;
      });
      widget.onUpdated?.call();
      await _loadUser();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedback = formatArabicActionError('فشل تحديث البيانات', e);
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _resetPassword() async {
    final pass = _newPasswordCtrl.text;
    if (!AuthValidators.isPasswordStrong(pass)) {
      setState(() {
        _feedback =
            'كلمة المرور يجب أن لا تقل عن 8 أحرف وتشمل حرف كبير وصغير ورقم ورمز.';
        _feedbackIsError = true;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _feedback = null;
    });
    try {
      await ref
          .read(adminRepositoryProvider)
          .resetUserPassword(widget.userId, newPassword: pass);
      if (!mounted) return;
      _newPasswordCtrl.clear();
      setState(() {
        _feedback = 'تم إعادة تعيين كلمة المرور بنجاح';
        _feedbackIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedback = formatArabicActionError('فشل إعادة تعيين كلمة المرور', e);
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = _user;
    final strength = AuthValidators.checkPassword(_newPasswordCtrl.text);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(user?.name ?? 'ملف المستخدم'),
        actions: [
          IconButton(
            tooltip: 'إغلاق',
            icon: const Icon(LucideIcons.x),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: _isLoading && user == null
          ? const Center(child: CircularProgressIndicator())
          : user == null
              ? const Center(child: Text('تعذر تحميل بيانات المستخدم'))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      child: SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 0, label: Text('الملف والحظر')),
                          ButtonSegment(value: 1, label: Text('تعديل')),
                          ButtonSegment(value: 2, label: Text('كلمة المرور')),
                        ],
                        selected: {_tab},
                        onSelectionChanged: (v) =>
                            setState(() => _tab = v.first),
                      ),
                    ),
                    if (_feedback != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 4,
                        ),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: (_feedbackIsError
                                  ? AppColors.error
                                  : AppColors.success)
                              .withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                        child: Text(
                          _feedback!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: _feedbackIsError
                                ? AppColors.errorDarkText
                                : AppColors.successDarkText,
                          ),
                        ),
                      ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        children: [
                          if (_tab == 0) ...[
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${user.name} (${user.arabicRoleLabel})',
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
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
                                            color: (user.isBanned
                                                    ? AppColors.error
                                                    : AppColors.success)
                                                .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(
                                              AppSpacing.radiusPill,
                                            ),
                                          ),
                                          child: Text(
                                            user.isBanned ? 'محظور' : 'نشط',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: user.isBanned
                                                  ? AppColors.errorDarkText
                                                  : AppColors.successDarkText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    if (user.email.isNotEmpty)
                                      Text('البريد: ${user.email}'),
                                    if ((user.phone ?? '').isNotEmpty) ...[
                                      Text('الهاتف: ${user.phone}'),
                                      const SizedBox(height: AppSpacing.xs),
                                      Wrap(
                                        spacing: AppSpacing.xs,
                                        children: [
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 36),
                                            ),
                                            onPressed: () => launchCustomerCall(
                                              context,
                                              user.phone!,
                                            ),
                                            icon: const Icon(
                                              LucideIcons.phone,
                                              size: 14,
                                            ),
                                            label: const Text('اتصال'),
                                          ),
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 36),
                                            ),
                                            onPressed: () =>
                                                launchCustomerWhatsApp(
                                              context,
                                              user.phone!,
                                            ),
                                            icon: const Icon(
                                              LucideIcons.messageCircle,
                                              size: 14,
                                            ),
                                            label: const Text('واتساب'),
                                          ),
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 36),
                                            ),
                                            onPressed: () =>
                                                copyPhoneToClipboard(
                                              context,
                                              user.phone!,
                                            ),
                                            icon: const Icon(
                                              LucideIcons.copy,
                                              size: 14,
                                            ),
                                            label: const Text('نسخ'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            if (!user.isBanned) ...[
                              TextField(
                                controller: _banReasonCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'سبب الحظر *',
                                  hintText: 'مثال: مخالفة شروط الاستخدام',
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: user.isBanned
                                    ? AppColors.successDarkText
                                    : AppColors.error,
                              ),
                              onPressed: _isSaving
                                  ? null
                                  : () => _toggleBan(!user.isBanned),
                              icon: Icon(
                                user.isBanned
                                    ? LucideIcons.circleCheck
                                    : LucideIcons.ban,
                                size: 16,
                              ),
                              label: Text(
                                user.isBanned
                                    ? 'إلغاء حظر المستخدم'
                                    : 'حظر المستخدم',
                              ),
                            ),
                          ] else if (_tab == 1) ...[
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'الاسم',
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'رقم الهاتف',
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'البريد الإلكتروني',
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            ElevatedButton.icon(
                              onPressed: _isSaving ? null : _saveEdit,
                              icon: const Icon(LucideIcons.save, size: 16),
                              label: const Text('حفظ التعديلات'),
                            ),
                          ] else ...[
                            TextField(
                              controller: _newPasswordCtrl,
                              obscureText: _obscurePass,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: 'كلمة المرور الجديدة',
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePass
                                        ? LucideIcons.eye
                                        : LucideIcons.eyeOff,
                                    size: 18,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePass = !_obscurePass,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: 4,
                              children: [
                                _RuleBadge('8+ أحرف', strength.minLength),
                                _RuleBadge('حرف كبير', strength.hasUpper),
                                _RuleBadge('حرف صغير', strength.hasLower),
                                _RuleBadge('رقم', strength.hasNumber),
                                _RuleBadge('رمز خاص', strength.hasSymbol),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            ElevatedButton.icon(
                              onPressed: _isSaving ? null : _resetPassword,
                              icon: const Icon(LucideIcons.keyRound, size: 16),
                              label: const Text('تعيين كلمة المرور'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _RuleBadge extends StatelessWidget {
  const _RuleBadge(this.label, this.passed);
  final String label;
  final bool passed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (passed ? AppColors.success : AppColors.error)
            .withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: passed ? AppColors.successDarkText : AppColors.errorDarkText,
        ),
      ),
    );
  }
}
