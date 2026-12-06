import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_states.dart';
import '../../../core/widgets/app_toast.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/domain/auth_validators.dart';
import '../../auth/presentation/widgets/password_strength_checklist.dart';
import 'profile_controller.dart';

/// User & Provider Profile Settings screen matching `src/app/profile/page.tsx`.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _oldPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();

  String? _avatar;
  String? _coverImage;
  String _category = '';
  bool _isEditing = false;
  String? _syncedUserId;
  String? _syncedProviderId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncFromSession(
        ref.read(authSessionProvider),
        ref.read(profileControllerProvider),
      );
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    _oldPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  void _syncFromSession(AuthSessionState session, ProfileState profileState) {
    if (!session.isAuthenticated) {
      if (_syncedUserId != null) {
        _syncedUserId = null;
        _syncedProviderId = null;
        _nameCtrl.clear();
        _emailCtrl.clear();
        _phoneCtrl.clear();
        _locationCtrl.clear();
        _avatar = null;
        _coverImage = null;
        _category = '';
      }
      return;
    }

    final uid = session.userId ?? session.email ?? '__auth__';
    if (_syncedUserId != uid) {
      _syncedUserId = uid;
      _syncedProviderId = null;
      _nameCtrl.text = session.name ?? '';
      _emailCtrl.text = session.email ?? '';
      _phoneCtrl.text = session.phone ?? '';
      _avatar = session.avatar;
    }

    if (session.role.isProvider &&
        _syncedProviderId != uid &&
        (profileState.providerCategory != null ||
            profileState.providerLocation != null ||
            profileState.providerCoverImage != null)) {
      _syncedProviderId = uid;
      _category = profileState.providerCategory ?? '';
      _locationCtrl.text = profileState.providerLocation ?? '';
      _coverImage = profileState.providerCoverImage;
    }
  }

  Future<void> _pickAvatar() async {
    if (!_isEditing) return;
    final dataUri = await ref
        .read(profileControllerProvider.notifier)
        .pickCompressedBase64Image();
    if (dataUri != null && mounted) {
      setState(() => _avatar = dataUri);
    }
  }

  Future<void> _pickCoverImage() async {
    if (!_isEditing) return;
    final dataUri = await ref
        .read(profileControllerProvider.notifier)
        .pickCompressedBase64Image();
    if (dataUri != null && mounted) {
      setState(() => _coverImage = dataUri);
    }
  }

  Future<void> _handleSave(AuthSessionState session) async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final oldPass = _oldPasswordCtrl.text;
    final newPass = _newPasswordCtrl.text;

    if (name.length < 3) {
      AppToast.error('الاسم يجب أن يكون 3 أحرف على الأقل');
      return;
    }
    if (phone.isNotEmpty && !AuthValidators.isPhoneValid(phone)) {
      AppToast.error('رقم الهاتف يجب أن يكون من 10 إلى 15 رقم');
      return;
    }
    if (newPass.isNotEmpty) {
      if (oldPass.isEmpty) {
        AppToast.error('يرجى إدخال كلمة المرور الحالية لتغيير كلمة المرور');
        return;
      }
      if (!AuthValidators.isPasswordStrong(newPass)) {
        AppToast.error('كلمة المرور الجديدة لا تستوفي الشروط المطلوبة');
        return;
      }
    }

    final isProvider = session.role.isProvider;
    final ok = await ref.read(profileControllerProvider.notifier).saveProfile(
          ProfileUpdatePayload(
            name: name,
            email: _emailCtrl.text.trim(),
            phone: phone.isEmpty ? null : phone,
            avatar: _avatar,
            oldPassword: oldPass.isEmpty ? null : oldPass,
            newPassword: newPass.isEmpty ? null : newPass,
            category: isProvider && _category.isNotEmpty ? _category : null,
            location: isProvider && _locationCtrl.text.trim().isNotEmpty
                ? _locationCtrl.text.trim()
                : null,
            coverImage: isProvider ? _coverImage : null,
          ),
        );

    if (!mounted) return;
    if (ok) {
      setState(() {
        _isEditing = false;
        _oldPasswordCtrl.clear();
        _newPasswordCtrl.clear();
      });
      AppToast.success('تم حفظ التغييرات بنجاح ✅');
    } else {
      final err = ref.read(profileControllerProvider).error;
      AppToast.error(err ?? 'حدث خطأ أثناء التحديث');
    }
  }

  void _cancelEditing(AuthSessionState session, ProfileState profileState) {
    setState(() {
      _nameCtrl.text = session.name ?? '';
      _emailCtrl.text = session.email ?? '';
      _phoneCtrl.text = session.phone ?? '';
      _avatar = session.avatar;
      _category = profileState.providerCategory ?? '';
      _locationCtrl.text = profileState.providerLocation ?? '';
      _coverImage = profileState.providerCoverImage;
      _oldPasswordCtrl.clear();
      _newPasswordCtrl.clear();
      _isEditing = false;
    });
  }

  Future<void> _handleLogout() async {
    final confirmed = await AppConfirmDialog.show(
      context,
      title: 'تسجيل الخروج',
      message: 'هل أنت متأكد من رغبتك في تسجيل الخروج من حسابك؟',
      confirmText: 'تسجيل الخروج',
      cancelText: 'إلغاء',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    await ref.read(profileControllerProvider.notifier).logout();
    if (!mounted) return;
    AppToast.info('تم تسجيل الخروج بنجاح');
    context.go(AppRoutes.home);
  }

  String _dashboardRouteFor(UserRole role) {
    if (role.isProvider) return AppRoutes.providerDashboard;
    if (role.isPartnerStaff) return AppRoutes.partnerRoot;
    if (role.isAdmin) return AppRoutes.admin;
    return AppRoutes.home;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthSessionState>(authSessionProvider, (_, next) {
      if (mounted) {
        _syncFromSession(next, ref.read(profileControllerProvider));
      }
    });
    ref.listen<ProfileState>(profileControllerProvider, (_, next) {
      if (mounted) {
        _syncFromSession(ref.read(authSessionProvider), next);
      }
    });

    final session = ref.watch(authSessionProvider);
    final profileState = ref.watch(profileControllerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    final isProvider = session.role.isProvider;
    final displayName = (session.name ?? 'مستخدم').trim();
    final initialChar = displayName.isNotEmpty ? displayName[0] : 'ق';
    final roleBadge = session.role == UserRole.customer
        ? (session.isGuest ? 'حساب زائر' : 'عميل نشط')
        : (_category.isNotEmpty ? _category : session.role.arabicLabel);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الملف الشخصي'),
        leading: isProvider
            ? IconButton(
                tooltip: 'العودة',
                onPressed: () => context.go(AppRoutes.providerDashboard),
                icon: const Icon(LucideIcons.arrowRight),
              )
            : null,
        actions: [
          IconButton(
            tooltip: themeMode == ThemeMode.dark
                ? 'التبديل إلى الوضع النهاري'
                : 'التبديل إلى الوضع الليلي',
            onPressed: () =>
                ref.read(themeModeProvider.notifier).toggleTheme(),
            icon: Icon(
              themeMode == ThemeMode.dark
                  ? LucideIcons.sun
                  : LucideIcons.moon,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            110,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                      side: BorderSide(color: qTheme.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Cover + overlapping Avatar header
                        SizedBox(
                          height: 175,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                bottom: 38,
                                child: Container(
                                  decoration: const BoxDecoration(
                                    gradient: AppColors.adminBadgeGradient,
                                  ),
                                  child: isProvider &&
                                          _coverImage != null &&
                                          _coverImage!.isNotEmpty
                                      ? _UniversalImage(
                                          source: _coverImage!,
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                              ),
                              if (isProvider && _isEditing)
                                PositionedDirectional(
                                  top: AppSpacing.sm,
                                  end: AppSpacing.sm,
                                  child: Material(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusPill,
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusPill,
                                      ),
                                      onTap: _pickCoverImage,
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              LucideIcons.camera,
                                              color: Colors.white,
                                              size: 16,
                                            ),
                                            SizedBox(width: 6),
                                            Text(
                                              'تغيير الغلاف',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              PositionedDirectional(
                                bottom: 0,
                                start: AppSpacing.lg,
                                child: GestureDetector(
                                  onTap: _isEditing ? _pickAvatar : null,
                                  child: Container(
                                    width: 96,
                                    height: 96,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: theme.colorScheme.surface,
                                      border: Border.all(
                                        color: theme.scaffoldBackgroundColor,
                                        width: 4,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.2,
                                          ),
                                          blurRadius: 12,
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (_avatar != null &&
                                              _avatar!.isNotEmpty)
                                            _UniversalImage(
                                              source: _avatar!,
                                              fit: BoxFit.cover,
                                            )
                                          else
                                            Container(
                                              color: qTheme.elevatedSurface,
                                              alignment: Alignment.center,
                                              child: Text(
                                                initialChar,
                                                style: theme
                                                    .textTheme.headlineLarge
                                                    ?.copyWith(
                                                  color:
                                                      theme.colorScheme.primary,
                                                ),
                                              ),
                                            ),
                                          if (_isEditing)
                                            Container(
                                              color: Colors.black.withValues(
                                                alpha: 0.45,
                                              ),
                                              alignment: Alignment.center,
                                              child: const Icon(
                                                LucideIcons.camera,
                                                color: Colors.white,
                                                size: 26,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          displayName,
                                          style: theme.textTheme.headlineSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          roleBadge,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!_isEditing)
                                    AppOutlineButton(
                                      label: 'تعديل البيانات',
                                      expanded: false,
                                      height: AppSpacing.buttonHeightSm,
                                      onPressed: () =>
                                          setState(() => _isEditing = true),
                                    ),
                                ],
                              ),

                              if (!_isEditing && !isProvider) ...[
                                const SizedBox(height: AppSpacing.lg),
                                if (session.role == UserRole.customer)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _QuickShortcutCard(
                                          title: 'طلباتي',
                                          icon: LucideIcons.shoppingCart,
                                          color: theme.colorScheme.primary,
                                          onTap: () =>
                                              context.go(AppRoutes.track),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: _QuickShortcutCard(
                                          title: 'عجلة الحظ',
                                          icon: LucideIcons.gift,
                                          color: AppColors.secondary,
                                          onTap: () =>
                                              context.go(AppRoutes.wheel),
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  AppPrimaryButton(
                                    label: 'الانتقال إلى لوحة التحكم',
                                    icon: LucideIcons.layoutDashboard,
                                    onPressed: () => context.go(
                                      _dashboardRouteFor(session.role),
                                    ),
                                  ),
                              ],

                              const SizedBox(height: AppSpacing.lg),
                              const Divider(),
                              const SizedBox(height: AppSpacing.md),

                              AppTextField(
                                controller: _nameCtrl,
                                label: 'الاسم بالكامل',
                                prefixIcon: LucideIcons.user,
                                enabled: _isEditing,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              AppTextField(
                                controller: _emailCtrl,
                                label: 'البريد الإلكتروني (لا يمكن تعديله)',
                                prefixIcon: LucideIcons.mail,
                                forceLtr: true,
                                enabled: false,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              AppTextField(
                                controller: _phoneCtrl,
                                label: 'رقم الهاتف',
                                hintText: '01xxxxxxxxx',
                                prefixIcon: LucideIcons.phone,
                                keyboardType: TextInputType.phone,
                                forceLtr: true,
                                enabled: _isEditing,
                              ),

                              if (isProvider) ...[
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  'تخصص الخدمة',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                DropdownButtonFormField<String>(
                                  initialValue: kProfileProviderCategories.any(
                                    (c) => c.value == _category,
                                  )
                                      ? _category
                                      : null,
                                  decoration: const InputDecoration(
                                    prefixIcon: Icon(LucideIcons.tag, size: 19),
                                  ),
                                  hint: const Text('اختر التخصص...'),
                                  items: [
                                    for (final item
                                        in kProfileProviderCategories)
                                      DropdownMenuItem(
                                        value: item.value,
                                        child: Text(item.label),
                                      ),
                                  ],
                                  onChanged: _isEditing
                                      ? (val) {
                                          if (val != null) {
                                            setState(() => _category = val);
                                          }
                                        }
                                      : null,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppTextField(
                                  controller: _locationCtrl,
                                  label: 'الموقع / العنوان',
                                  hintText: 'أدخل عنوان متجرك أو خدمتك',
                                  prefixIcon: LucideIcons.mapPin,
                                  enabled: _isEditing,
                                ),
                              ],

                              if (_isEditing) ...[
                                const SizedBox(height: AppSpacing.lg),
                                const Divider(),
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  'تغيير كلمة المرور',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppPasswordField(
                                  controller: _oldPasswordCtrl,
                                  label: 'كلمة المرور الحالية (مطلوب للتغيير)',
                                  hintText: 'أدخل كلمة المرور الحالية',
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppPasswordField(
                                  controller: _newPasswordCtrl,
                                  label: 'كلمة المرور الجديدة',
                                  hintText: 'أدخل كلمة المرور الجديدة',
                                  onChanged: (_) => setState(() {}),
                                ),
                                if (_newPasswordCtrl.text.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  PasswordStrengthChecklist(
                                    password: _newPasswordCtrl.text,
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.lg),
                                Row(
                                  children: [
                                    Expanded(
                                      child: AppPrimaryButton(
                                        label: 'حفظ التغييرات',
                                        icon: LucideIcons.save,
                                        isLoading: profileState.isSaving,
                                        onPressed: () => _handleSave(session),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: AppOutlineButton(
                                        label: 'إلغاء',
                                        onPressed: profileState.isSaving
                                            ? null
                                            : () => _cancelEditing(
                                                  session,
                                                  profileState,
                                                ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Preferences & Legal & Logout Card
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                      side: BorderSide(color: qTheme.cardBorder),
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          secondary: Icon(
                            themeMode == ThemeMode.dark
                                ? LucideIcons.moon
                                : LucideIcons.sun,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text('الوضع الليلي'),
                          subtitle: Text(
                            themeMode == ThemeMode.dark
                                ? 'مفعل (التصميم الداكن)'
                                : 'معطل (التصميم الفاتح)',
                          ),
                          value: themeMode == ThemeMode.dark,
                          onChanged: (_) => ref
                              .read(themeModeProvider.notifier)
                              .toggleTheme(),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            LucideIcons.shieldCheck,
                            color: qTheme.textSecondary,
                          ),
                          title: const Text('سياسة الخصوصية'),
                          trailing: const Icon(
                            LucideIcons.chevronLeft,
                            size: 18,
                          ),
                          onTap: () => context.push(AppRoutes.privacy),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            LucideIcons.fileText,
                            color: qTheme.textSecondary,
                          ),
                          title: const Text('شروط الاستخدام'),
                          trailing: const Icon(
                            LucideIcons.chevronLeft,
                            size: 18,
                          ),
                          onTap: () => context.push(AppRoutes.terms),
                        ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: AppDestructiveButton(
                            label: 'تسجيل الخروج',
                            icon: LucideIcons.logOut,
                            isLoading: profileState.isSaving,
                            onPressed: _handleLogout,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickShortcutCard extends StatelessWidget {
  const _QuickShortcutCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.md,
          horizontal: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UniversalImage extends StatelessWidget {
  const _UniversalImage({
    required this.source,
    this.fit = BoxFit.cover,
  });

  final String source;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (source.startsWith('data:image')) {
      final commaIndex = source.indexOf(',');
      if (commaIndex != -1) {
        try {
          final Uint8List bytes = base64Decode(source.substring(commaIndex + 1));
          return Image.memory(
            bytes,
            fit: fit,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
        } catch (_) {
          return const SizedBox.shrink();
        }
      }
    }

    return CachedNetworkImage(
      imageUrl: source,
      fit: fit,
      errorWidget: (_, _, _) => const SizedBox.shrink(),
    );
  }
}
