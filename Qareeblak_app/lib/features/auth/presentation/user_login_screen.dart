import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_toast.dart';
import '../domain/auth_validators.dart';
import 'auth_controller.dart';
import 'widgets/password_strength_checklist.dart';

enum _UserAuthTab { login, register, otp }

/// Customer authentication screen matching `src/app/login/user/page.tsx`:
/// - Login tab
/// - Register tab with strong-password live checklist
/// - 6-digit Email OTP verification tab
/// - Guest login (`POST /auth/guest-login`)
/// - Google sign-in sync (`POST /auth/google-sync` + `phoneRequired` redirect)
/// - Forgot & Reset password modal (`POST /auth/forgot-password` -> `reset-password`)
class UserLoginScreen extends ConsumerStatefulWidget {
  const UserLoginScreen({super.key});

  @override
  ConsumerState<UserLoginScreen> createState() => _UserLoginScreenState();
}

class _UserLoginScreenState extends ConsumerState<UserLoginScreen> {
  _UserAuthTab _activeTab = _UserAuthTab.login;

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  String? _localError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_localError != null) {
      setState(() => _localError = null);
    }
    ref.read(authControllerProvider.notifier).clearError();
  }

  Future<void> _handleLogin() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _localError = 'يرجى إدخال البريد الإلكتروني وكلمة المرور.');
      return;
    }
    if (!AuthValidators.isEmailValid(email)) {
      setState(() => _localError = 'يرجى إدخال عنوان بريد إلكتروني صحيح.');
      return;
    }

    _clearErrors();
    final ok = await ref.read(authControllerProvider.notifier).loginCustomer(
          email: email,
          password: password,
        );
    if (!mounted) return;
    if (ok) {
      AppToast.success('تم تسجيل الدخول بنجاح! نورتنا ❤️');
      context.go(AppRoutes.home);
    }
  }

  Future<void> _handleRegisterStep() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (name.isEmpty || phone.isEmpty || email.isEmpty || password.isEmpty) {
      setState(() => _localError = 'يرجى تعبئة جميع الحقول المطلوبة.');
      return;
    }
    if (!AuthValidators.isFullNameValid(name)) {
      setState(
        () => _localError = 'يرجى كتابة الاسم ثنائياً على الأقل (حروف فقط).',
      );
      return;
    }
    if (!AuthValidators.isEmailValid(email)) {
      setState(() => _localError = 'يرجى إدخال بريد إلكتروني صالح.');
      return;
    }
    if (!AuthValidators.isPhoneValid(phone)) {
      setState(() => _localError = 'رقم الهاتف يجب أن يكون من 10 إلى 15 رقم.');
      return;
    }
    if (!AuthValidators.isPasswordStrong(password)) {
      setState(
        () => _localError = 'كلمة المرور لا تستوفي كل الشروط المطلوبة.',
      );
      return;
    }

    _clearErrors();
    final sent = await ref
        .read(authControllerProvider.notifier)
        .sendRegisterOtp(email);
    if (!mounted) return;
    if (sent) {
      setState(() => _activeTab = _UserAuthTab.otp);
      AppToast.success('تم إرسال رمز التحقق إلى بريدك الإلكتروني');
    }
  }

  Future<void> _handleVerifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (!AuthValidators.isOtpValid(otp)) {
      setState(() => _localError = 'يرجى إدخال رمز تحقق صحيح');
      return;
    }

    _clearErrors();
    final ok = await ref.read(authControllerProvider.notifier).registerCustomer(
          name: _nameCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
          phone: _phoneCtrl.text.trim(),
          otp: otp,
        );
    if (!mounted) return;
    if (ok) {
      AppToast.success('أهلاً بك في عائلة قريبلك! 🚀\nتم إنشاء حسابك بنجاح.');
      context.go(AppRoutes.home);
    }
  }

  Future<void> _handleResendOtp() async {
    final sent = await ref
        .read(authControllerProvider.notifier)
        .sendRegisterOtp(_emailCtrl.text.trim());
    if (!mounted) return;
    if (sent) {
      AppToast.success('تم إعادة إرسال الرمز بنجاح!');
    }
  }

  Future<void> _handleGuestLogin() async {
    _clearErrors();
    final ok = await ref.read(authControllerProvider.notifier).guestLogin();
    if (!mounted) return;
    if (ok) {
      AppToast.success('تم الدخول كزائر بنجاح');
      context.go(AppRoutes.home);
    }
  }

  Future<void> _handleGoogleLogin() async {
    _clearErrors();
    final result =
        await ref.read(authControllerProvider.notifier).googleSignIn();
    if (!mounted) return;
    if (!result.success) {
      AppToast.error(result.error ?? 'فشل تسجيل الدخول عبر Google');
      return;
    }
    if (result.phoneRequired) {
      AppToast.success(
        'تم تسجيل الدخول، برجاء تسجيل رقم الهاتف أولاً لإكمال الحساب',
      );
      context.go(AppRoutes.completePhone);
    } else {
      AppToast.success('تم تسجيل الدخول باستخدام Google بنجاح');
      context.go(AppRoutes.home);
    }
  }

  void _openForgotPasswordSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ForgotPasswordSheet(initialEmail: _emailCtrl.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final authState = ref.watch(authControllerProvider);
    final activeError = _localError ?? authState.error;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'الرجوع للرئيسية',
          onPressed: () => context.go(AppRoutes.home),
          icon: const Icon(LucideIcons.arrowRight),
        ),
        title: const Text('دخول العملاء'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
                      side: BorderSide(color: qTheme.cardBorder),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Image.asset(
                            'assets/images/logo.png',
                            height: 54,
                            errorBuilder: (_, _, _) => Icon(
                              LucideIcons.sparkles,
                              size: 40,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'قريبلك',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w900,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            'بوابتك لكل خدمات أسيوط الجديدة',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: qTheme.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          if (_activeTab != _UserAuthTab.otp) ...[
                            _AuthTabBar(
                              isLogin: _activeTab == _UserAuthTab.login,
                              onSelect: (isLogin) {
                                _clearErrors();
                                setState(() {
                                  _activeTab = isLogin
                                      ? _UserAuthTab.login
                                      : _UserAuthTab.register;
                                });
                              },
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],

                          if (activeError != null) ...[
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: (_localError == null &&
                                        authState.errorType == 'NOT_FOUND' &&
                                        _activeTab == _UserAuthTab.login)
                                    ? AppColors.warning.withValues(alpha: 0.14)
                                    : AppColors.error.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                                border: Border.all(
                                  color: (_localError == null &&
                                          authState.errorType == 'NOT_FOUND' &&
                                          _activeTab == _UserAuthTab.login)
                                      ? AppColors.warning.withValues(alpha: 0.4)
                                      : AppColors.error.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        LucideIcons.circleAlert,
                                        color: (_localError == null &&
                                                authState.errorType ==
                                                    'NOT_FOUND' &&
                                                _activeTab ==
                                                    _UserAuthTab.login)
                                            ? AppColors.warningDarkText
                                            : AppColors.error,
                                        size: 18,
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                      Expanded(
                                        child: Text(
                                          (_localError == null &&
                                                  authState.errorType ==
                                                      'NOT_FOUND' &&
                                                  _activeTab ==
                                                      _UserAuthTab.login)
                                              ? 'الحساب غير موجود'
                                              : activeError,
                                          style:
                                              theme.textTheme.bodySmall?.copyWith(
                                            color: (_localError == null &&
                                                    authState.errorType ==
                                                        'NOT_FOUND' &&
                                                    _activeTab ==
                                                        _UserAuthTab.login)
                                                ? AppColors.warningDarkText
                                                : AppColors.error,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_localError == null &&
                                      authState.errorType == 'NOT_FOUND' &&
                                      _activeTab == _UserAuthTab.login) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'يبدو أنك لم تقم بالتسجيل معنا بعد.',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: qTheme.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 38),
                                      ),
                                      onPressed: () {
                                        _clearErrors();
                                        setState(() {
                                          _activeTab = _UserAuthTab.register;
                                        });
                                      },
                                      icon: const Icon(
                                        LucideIcons.userPlus,
                                        size: 16,
                                      ),
                                      label: const Text('إنشاء حساب جديد'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],

                          if (_activeTab != _UserAuthTab.otp) ...[
                            if (_activeTab == _UserAuthTab.register) ...[
                              AppTextField(
                                controller: _nameCtrl,
                                label: 'الاسم بالكامل',
                                hintText: 'أحمد محمد',
                                prefixIcon: LucideIcons.user,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => _clearErrors(),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              AppTextField(
                                controller: _phoneCtrl,
                                label: 'رقم التليفون',
                                hintText: '01012345678',
                                prefixIcon: LucideIcons.phone,
                                keyboardType: TextInputType.phone,
                                forceLtr: true,
                                textInputAction: TextInputAction.next,
                                onChanged: (v) {
                                  final cleaned = v.replaceAll(RegExp(r'\s+'), '');
                                  if (cleaned != v) {
                                    _phoneCtrl.value = TextEditingValue(
                                      text: cleaned,
                                      selection: TextSelection.collapsed(
                                        offset: cleaned.length,
                                      ),
                                    );
                                  }
                                  _clearErrors();
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            AppTextField(
                              controller: _emailCtrl,
                              label: 'البريد الإلكتروني',
                              hintText: 'name@example.com',
                              prefixIcon: LucideIcons.mail,
                              keyboardType: TextInputType.emailAddress,
                              forceLtr: true,
                              textInputAction: TextInputAction.next,
                              onChanged: (_) => _clearErrors(),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            AppPasswordField(
                              controller: _passwordCtrl,
                              label: 'كلمة المرور',
                              textInputAction: TextInputAction.done,
                              onChanged: (_) {
                                _clearErrors();
                                if (_activeTab == _UserAuthTab.register) {
                                  setState(() {});
                                }
                              },
                              onFieldSubmitted: (_) =>
                                  _activeTab == _UserAuthTab.login
                                      ? _handleLogin()
                                      : _handleRegisterStep(),
                            ),
                            if (_activeTab == _UserAuthTab.login) ...[
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: _openForgotPasswordSheet,
                                  child: const Text('نسيت كلمة المرور؟'),
                                ),
                              ),
                            ],
                            if (_activeTab == _UserAuthTab.register) ...[
                              const SizedBox(height: AppSpacing.sm),
                              PasswordStrengthChecklist(
                                password: _passwordCtrl.text,
                              ),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            AppPrimaryButton(
                              label: _activeTab == _UserAuthTab.login
                                  ? 'دخول'
                                  : 'متابعة وإنشاء حساب',
                              isLoading: authState.isLoading,
                              onPressed: _activeTab == _UserAuthTab.login
                                  ? _handleLogin
                                  : _handleRegisterStep,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(child: Divider(color: qTheme.cardBorder)),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                  ),
                                  child: Text(
                                    'أو',
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ),
                                Expanded(child: Divider(color: qTheme.cardBorder)),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            AppOutlineButton(
                              label: _activeTab == _UserAuthTab.login
                                  ? 'الدخول باستخدام Google'
                                  : 'التسجيل باستخدام Google',
                              icon: LucideIcons.globe,
                              onPressed: authState.isLoading
                                  ? null
                                  : _handleGoogleLogin,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            AppGhostButton(
                              label: 'الدخول كزائر للتصفح السريع',
                              icon: LucideIcons.userCheck,
                              expanded: true,
                              onPressed:
                                  authState.isLoading ? null : _handleGuestLogin,
                            ),
                          ] else ...[
                            // OTP Tab
                            Text(
                              'تأكيد البريد الإلكتروني',
                              style: theme.textTheme.titleLarge,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'تم إرسال رمز تحقق إلى ${_emailCtrl.text.trim()}',
                              style: theme.textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            AppTextField(
                              controller: _otpCtrl,
                              label: 'رمز التحقق (6 أرقام)',
                              hintText: '123456',
                              prefixIcon: LucideIcons.keyRound,
                              keyboardType: TextInputType.number,
                              forceLtr: true,
                              onChanged: (v) {
                                final digits =
                                    v.replaceAll(RegExp(r'\D'), '');
                                if (digits.length > 6 || digits != v) {
                                  final truncated = digits.length > 6
                                      ? digits.substring(0, 6)
                                      : digits;
                                  _otpCtrl.value = TextEditingValue(
                                    text: truncated,
                                    selection: TextSelection.collapsed(
                                      offset: truncated.length,
                                    ),
                                  );
                                }
                                _clearErrors();
                              },
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            AppPrimaryButton(
                              label: 'تأكيد وإنشاء الحساب',
                              isLoading: authState.isLoading,
                              onPressed: _handleVerifyOtp,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            AppGhostButton(
                              label: 'لم يصلك الرمز؟ إعادة إرسال الرمز',
                              expanded: true,
                              onPressed:
                                  authState.isLoading ? null : _handleResendOtp,
                            ),
                            AppGhostButton(
                              label: 'رجوع لتعديل البيانات',
                              expanded: true,
                              onPressed: authState.isLoading
                                  ? null
                                  : () => setState(
                                        () => _activeTab = _UserAuthTab.register,
                                      ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.04),
                  const SizedBox(height: AppSpacing.lg),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Text('محمي بواسطة', style: theme.textTheme.bodySmall),
                      TextButton(
                        onPressed: () => context.push(AppRoutes.privacy),
                        child: const Text('سياسة الخصوصية'),
                      ),
                      Text('و', style: theme.textTheme.bodySmall),
                      TextButton(
                        onPressed: () => context.push(AppRoutes.terms),
                        child: const Text('شروط الخدمة'),
                      ),
                    ],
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

class _AuthTabBar extends StatelessWidget {
  const _AuthTabBar({
    required this.isLogin,
    required this.onSelect,
  });

  final bool isLogin;
  final ValueChanged<bool> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Container(
      decoration: BoxDecoration(
        color: qTheme.elevatedSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: qTheme.cardBorder),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: _TabPill(
              label: 'تسجيل الدخول',
              selected: isLogin,
              theme: theme,
              onTap: () => onSelect(true),
            ),
          ),
          Expanded(
            child: _TabPill(
              label: 'إنشاء حساب جديد',
              selected: !isLogin,
              theme: theme,
              onTap: () => onSelect(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: selected
                ? Colors.white
                : theme.colorScheme.onSurfaceVariant,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _ForgotPasswordSheet extends ConsumerStatefulWidget {
  const _ForgotPasswordSheet({required this.initialEmail});

  final String initialEmail;

  @override
  ConsumerState<_ForgotPasswordSheet> createState() =>
      _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends ConsumerState<_ForgotPasswordSheet> {
  late final TextEditingController _emailCtrl;
  final _tokenCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  bool _otpSent = false;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _tokenCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _emailCtrl.text.trim();
    if (!AuthValidators.isEmailValid(email)) {
      AppToast.error('يرجى إدخال بريد إلكتروني صالح');
      return;
    }
    final ok =
        await ref.read(authControllerProvider.notifier).forgotPassword(email);
    if (!mounted) return;
    if (ok) {
      setState(() => _otpSent = true);
      AppToast.success('إذا كان البريد مسجلاً فستتلقى رمز الاستعادة قريباً.');
    }
  }

  Future<void> _resetPassword() async {
    final token = _tokenCtrl.text.trim();
    final newPass = _newPassCtrl.text;
    if (token.isEmpty) {
      AppToast.error('يرجى إدخال رمز الاستعادة');
      return;
    }
    if (!AuthValidators.isPasswordStrong(newPass)) {
      AppToast.error('كلمة المرور الجديدة لا تستوفي الشروط المطلوبة');
      return;
    }
    final ok = await ref.read(authControllerProvider.notifier).resetPassword(
          token: token,
          newPassword: newPass,
        );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      AppToast.success('تم إعادة تعيين كلمة المرور بنجاح. يمكنك الدخول الآن.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authState = ref.watch(authControllerProvider);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('استعادة كلمة المرور 🔑', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _otpSent
                  ? 'أدخل الرمز المرسل لبريدك وكلمة المرور الجديدة.'
                  : 'أدخل بريدك الإلكتروني لإرسال رمز التحقق.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (!_otpSent) ...[
              AppTextField(
                controller: _emailCtrl,
                label: 'البريد الإلكتروني',
                hintText: 'name@example.com',
                prefixIcon: LucideIcons.mail,
                keyboardType: TextInputType.emailAddress,
                forceLtr: true,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppPrimaryButton(
                label: 'إرسال رمز الاستعادة',
                isLoading: authState.isLoading,
                onPressed: _sendCode,
              ),
            ] else ...[
              AppTextField(
                controller: _tokenCtrl,
                label: 'رمز الاستعادة',
                hintText: '123456',
                prefixIcon: LucideIcons.keyRound,
                keyboardType: TextInputType.number,
                forceLtr: true,
              ),
              const SizedBox(height: AppSpacing.md),
              AppPasswordField(
                controller: _newPassCtrl,
                label: 'كلمة المرور الجديدة',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.sm),
              PasswordStrengthChecklist(password: _newPassCtrl.text),
              const SizedBox(height: AppSpacing.lg),
              AppPrimaryButton(
                label: 'تأكيد كلمة المرور الجديدة',
                isLoading: authState.isLoading,
                onPressed: _resetPassword,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
