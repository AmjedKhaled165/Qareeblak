import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_smart_image.dart';
import '../../../core/widgets/app_toast.dart';
import '../../auth/data/auth_repository.dart';
import '../data/partner_repository.dart';
import 'providers/courier_tracking_provider.dart';

/// Partner Settings screen (`/partner/settings`) matching
/// `src/app/partner/settings/page.tsx` and reusable `OwnerSettingsDrawer`.
class PartnerSettingsScreen extends ConsumerStatefulWidget {
  const PartnerSettingsScreen({super.key});

  @override
  ConsumerState<PartnerSettingsScreen> createState() =>
      _PartnerSettingsScreenState();
}

class _PartnerSettingsScreenState extends ConsumerState<PartnerSettingsScreen> {
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _cashCtrl = TextEditingController();
  final _instapayCtrl = TextEditingController();

  final _oldPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  final _picker = ImagePicker();
  String? _avatar;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isChangingPass = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final session = ref.read(authSessionProvider);
    final userId = session.userId;
    if (userId == null || userId.isEmpty) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      final user = await ref.read(partnerRepositoryProvider).getUserById(userId);
      if (!mounted) return;
      if (user != null) {
        _nameCtrl.text = user.name;
        _usernameCtrl.text = user.username;
        _phoneCtrl.text = user.phone ?? '';
        _cashCtrl.text = user.cashNumber ?? '';
        _instapayCtrl.text = user.instapayAccount ?? '';
        _avatar = user.avatar;
      } else {
        _nameCtrl.text = session.name ?? '';
        _phoneCtrl.text = session.phone ?? '';
        _avatar = session.avatar;
      }
      setState(() => _isLoading = false);
    } catch (_) {
      if (mounted) {
        _nameCtrl.text = session.name ?? '';
        _phoneCtrl.text = session.phone ?? '';
        _avatar = session.avatar;
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _phoneCtrl.dispose();
    _cashCtrl.dispose();
    _instapayCtrl.dispose();
    _oldPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 700,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _avatar = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر تحميل الصورة. يرجى التحقق من الأذونات.'),
          ),
        );
      }
    }
  }

  Future<void> _saveProfile() async {
    final session = ref.read(authSessionProvider);
    final userId = session.userId;
    if (userId == null || userId.isEmpty) return;

    setState(() => _isSaving = true);
    try {
      final updates = <String, dynamic>{
        'name_ar': _nameCtrl.text.trim(),
        if (_usernameCtrl.text.trim().isNotEmpty)
          'username': _usernameCtrl.text.trim(),
        if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
        'cash_number': _cashCtrl.text.trim().isEmpty
            ? null
            : _cashCtrl.text.trim(),
        'instapay_account': _instapayCtrl.text.trim().isEmpty
            ? null
            : _instapayCtrl.text.trim(),
        'avatar': _avatar,
      };

      await ref
          .read(partnerRepositoryProvider)
          .updateProfile(userId, updates);
      await ref.read(authSessionProvider.notifier).updateCachedUser({
        'name': _nameCtrl.text.trim(),
        'name_ar': _nameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'avatar': _avatar,
      });

      AppToast.success('تم تحديث بيانات الحساب بنجاح ✅');
    } catch (e) {
      AppToast.error(formatArabicError(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _changePassword() async {
    final session = ref.read(authSessionProvider);
    final userId = session.userId;
    if (userId == null || userId.isEmpty) return;

    final oldPass = _oldPassCtrl.text;
    final newPass = _newPassCtrl.text;
    final confirmPass = _confirmPassCtrl.text;
    if (oldPass.isEmpty) {
      AppToast.error('يرجى إدخال كلمة المرور الحالية');
      return;
    }
    if (newPass.length < 6) {
      AppToast.error('كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل');
      return;
    }
    if (newPass != confirmPass) {
      AppToast.error('كلمتا المرور غير متطابقتين');
      return;
    }

    setState(() => _isChangingPass = true);
    try {
      await ref.read(partnerRepositoryProvider).updateProfile(userId, {
        'oldPassword': oldPass,
        'newPassword': newPass,
      });
      _oldPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
      AppToast.success('تم تغيير كلمة المرور بنجاح');
    } catch (e) {
      AppToast.error(formatArabicError(e));
    } finally {
      if (mounted) setState(() => _isChangingPass = false);
    }
  }

  Future<void> _logout() async {
    final session = ref.read(authSessionProvider);
    if (session.role == UserRole.partnerCourier) {
      await ref
          .read(courierTrackingProvider.notifier)
          .stopTracking(emitLogout: true);
    }
    await ref.read(authRepositoryProvider).logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات الشريك')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                // Avatar & Theme Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: AppSmartImage(
                                imageUrl: _avatar,
                                width: 68,
                                height: 68,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Wrap(
                                spacing: AppSpacing.xs,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 40),
                                    ),
                                    onPressed: _pickAvatar,
                                    icon: const Icon(
                                      LucideIcons.camera,
                                      size: 16,
                                    ),
                                    label: const Text('تغيير الصورة'),
                                  ),
                                  if (_avatar != null && _avatar!.isNotEmpty)
                                    TextButton(
                                      onPressed: () =>
                                          setState(() => _avatar = null),
                                      child: const Text(
                                        'حذف',
                                        style:
                                            TextStyle(color: AppColors.error),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: AppSpacing.lg),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(
                            themeMode == ThemeMode.dark
                                ? LucideIcons.moon
                                : LucideIcons.sun,
                          ),
                          title: const Text('الوضع الليلي'),
                          value: themeMode == ThemeMode.dark,
                          onChanged: (_) => ref
                              .read(themeModeProvider.notifier)
                              .toggleTheme(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Account & Payment Profile Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'البيانات الشخصية وبيانات التحويل',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'الاسم بالعربية',
                            prefixIcon: Icon(LucideIcons.user, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _usernameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم المستخدم',
                            prefixIcon: Icon(LucideIcons.atSign, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'رقم الهاتف',
                            prefixIcon: Icon(LucideIcons.phone, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _cashCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'رقم محفظة الكاش (فودافون / غيرها)',
                            prefixIcon: Icon(LucideIcons.wallet, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _instapayCtrl,
                          decoration: const InputDecoration(
                            labelText: 'حساب إنستاباي',
                            prefixIcon: Icon(LucideIcons.landmark, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.secondary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 48),
                          ),
                          onPressed: _isSaving ? null : _saveProfile,
                          icon: const Icon(LucideIcons.save, size: 18),
                          label: Text(_isSaving ? 'جاري الحفظ...' : 'حفظ البيانات'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Password Change Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'تغيير كلمة المرور',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _oldPassCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'كلمة المرور الحالية',
                            prefixIcon: Icon(LucideIcons.lock, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _newPassCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'كلمة المرور الجديدة (6 أحرف+)',
                            prefixIcon: Icon(LucideIcons.keyRound, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _confirmPassCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'تأكيد كلمة المرور الجديدة',
                            prefixIcon: Icon(LucideIcons.shieldCheck, size: 18),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 46),
                          ),
                          onPressed: _isChangingPass ? null : _changePassword,
                          child: Text(
                            _isChangingPass
                                ? 'جاري التغيير...'
                                : 'تحديث كلمة المرور',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorDarkText,
                    side: BorderSide(color: qTheme.cardBorder),
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  onPressed: _logout,
                  icon: const Icon(LucideIcons.logOut, size: 18),
                  label: const Text('تسجيل الخروج'),
                ),
              ],
            ),
    );
  }
}

/// Quick modal sheet / drawer wrapper launched from Owner Dashboard header.
class OwnerSettingsDrawer extends StatelessWidget {
  const OwnerSettingsDrawer({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.92,
        child: ClipRRect(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
          child: OwnerSettingsDrawer(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const PartnerSettingsScreen();
}
