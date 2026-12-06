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
import '../domain/auth_models.dart';
import '../domain/auth_validators.dart';
import 'auth_controller.dart';
import 'widgets/password_strength_checklist.dart';

/// Join as a Service Provider screen matching `src/app/join/page.tsx`.
class JoinProviderScreen extends ConsumerStatefulWidget {
  const JoinProviderScreen({super.key});

  @override
  ConsumerState<JoinProviderScreen> createState() => _JoinProviderScreenState();
}

class _JoinProviderScreenState extends ConsumerState<JoinProviderScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _customCategoryCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  String _selectedCategory = '';
  String? _localError;
  bool _submitted = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _customCategoryCtrl.dispose();
    _locationCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final location = _locationCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (name.isEmpty ||
        phone.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        _selectedCategory.isEmpty ||
        location.isEmpty) {
      setState(() => _localError = 'يرجى ملء جميع الحقول المطلوبة');
      return;
    }

    if (_selectedCategory == 'أخرى' && _customCategoryCtrl.text.trim().isEmpty) {
      setState(() => _localError = 'يرجى كتابة التخصص في المربع المخصص');
      return;
    }

    if (name.length < 3) {
      setState(
        () => _localError = 'اسم العلامة التجارية يجب أن يكون 3 حروف على الأقل',
      );
      return;
    }

    if (!AuthValidators.isPhoneValid(phone)) {
      setState(() => _localError = 'رقم الهاتف غير صحيح');
      return;
    }

    if (!AuthValidators.isEmailValid(email)) {
      setState(() => _localError = 'بريد إلكتروني غير صالح');
      return;
    }

    if (!AuthValidators.isPasswordStrong(password)) {
      setState(
        () => _localError = 'كلمة المرور لا تستوفي كل الشروط المطلوبة',
      );
      return;
    }

    setState(() => _localError = null);
    ref.read(authControllerProvider.notifier).clearError();

    final finalCategory = _selectedCategory == 'أخرى'
        ? _customCategoryCtrl.text.trim()
        : _selectedCategory;

    final ok = await ref
        .read(authControllerProvider.notifier)
        .submitProviderRequest(
          ProviderRequestPayload(
            name: name,
            email: email,
            password: password,
            phone: phone,
            category: finalCategory,
            location: location,
          ),
        );

    if (!mounted) return;
    if (ok) {
      setState(() => _submitted = true);
    }
  }

  Future<void> _openCategoryPicker() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.tag, size: 20),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'نوع الخدمة / التخصص',
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: [
                      for (final group in kJoinCategoryGroups) ...[
                        Padding(
                          padding: const EdgeInsets.only(
                            top: AppSpacing.sm,
                            bottom: AppSpacing.xs,
                          ),
                          child: Text(
                            group.groupLabel,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        for (final item in group.items)
                          ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                            ),
                            selected: _selectedCategory == item.value,
                            title: Text(item.label),
                            trailing: _selectedCategory == item.value
                                ? Icon(
                                    LucideIcons.check,
                                    color: theme.colorScheme.primary,
                                  )
                                : null,
                            onTap: () => Navigator.of(ctx).pop(item.value),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (chosen != null) {
      setState(() {
        _selectedCategory = chosen;
        _localError = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final authState = ref.watch(authControllerProvider);
    final error = _localError ?? authState.error;

    if (_submitted) {
      return Scaffold(
        appBar: AppBar(title: const Text('تم استلام طلبك!')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
                    side: BorderSide(color: qTheme.cardBorder),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: AppColors.secondary.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            LucideIcons.clock,
                            size: 42,
                            color: AppColors.secondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'تم استلام طلبك!',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'شكراً لانضمامك إلينا يا ${_nameCtrl.text.trim()}.',
                          style: theme.textTheme.bodyLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.secondary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                            border: Border.all(
                              color: AppColors.secondary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            'سيقوم فريقنا بمراجعة طلبك والتواصل معك قريباً.\nبعد الموافقة، يمكنك تسجيل الدخول باستخدام بريدك الإلكتروني.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        AppPrimaryButton(
                          label: 'العودة للرئيسية',
                          onPressed: () => context.go(AppRoutes.home),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'رجوع',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.login),
          icon: const Icon(LucideIcons.arrowRight),
        ),
        title: const Text('انضم لشركاء النجاح'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      gradient: AppColors.adminBadgeGradient,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusPill,
                            ),
                          ),
                          child: Text(
                            '🚀 سجل حسابك مجاناً وبدون أي رسوم',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'كبّر شغلك وضعّف مبيعاتك',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'وصول لآلاف العملاء في أسيوط الجديدة • لوحة تحكم ذكية ومجانية • تقييمات ترفع مصداقيتك',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                      side: BorderSide(color: qTheme.cardBorder),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'بيانات النشاط التجاري',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            controller: _nameCtrl,
                            label: 'اسم النشاط أو صاحب الخدمة',
                            hintText: 'مثال: مطعم البيتزا، أو محمد للسباكة',
                            prefixIcon: LucideIcons.store,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            controller: _phoneCtrl,
                            label: 'رقم الهاتف للتواصل',
                            hintText: '010xxxxxxxx',
                            prefixIcon: LucideIcons.phone,
                            keyboardType: TextInputType.phone,
                            forceLtr: true,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'نوع الخدمة / التخصص',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          InkWell(
                            onTap: _openCategoryPicker,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusSm,
                            ),
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                prefixIcon: Icon(LucideIcons.tag, size: 19),
                                suffixIcon: Icon(
                                  LucideIcons.chevronLeft,
                                  size: 18,
                                ),
                              ),
                              child: Text(
                                _selectedCategory.isEmpty
                                    ? 'اختر التخصص...'
                                    : _selectedCategory,
                                style: _selectedCategory.isEmpty
                                    ? theme.inputDecorationTheme.hintStyle
                                    : theme.textTheme.bodyLarge,
                              ),
                            ),
                          ),
                          if (_selectedCategory == 'أخرى') ...[
                            const SizedBox(height: AppSpacing.md),
                            AppTextField(
                              controller: _customCategoryCtrl,
                              label: 'التخصص (يرجى التحديد)',
                              hintText: 'اكتب تخصصك هنا...',
                              prefixIcon: LucideIcons.sparkles,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            controller: _locationCtrl,
                            label: 'العنوان بالتفصيل',
                            hintText: 'الحي، المجاورة، رقم المجاورة',
                            prefixIcon: LucideIcons.mapPin,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          const Divider(),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'إعدادات حساب الدخول (لوحة التحكم)',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            controller: _emailCtrl,
                            label: 'البريد الإلكتروني',
                            hintText: 'email@example.com',
                            prefixIcon: LucideIcons.mail,
                            keyboardType: TextInputType.emailAddress,
                            forceLtr: true,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppPasswordField(
                            controller: _passwordCtrl,
                            label: 'الرقم السري',
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          PasswordStrengthChecklist(
                            password: _passwordCtrl.text,
                          ),
                          if (error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                              ),
                              child: Text(
                                error,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          AppPrimaryButton(
                            label: authState.isLoading
                                ? 'جاري تسجيل حسابك...'
                                : 'إنشاء حسابي مجاناً 🚀',
                            isLoading: authState.isLoading,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            children: [
                              Text(
                                'بتسجيلك، أنت توافق على',
                                style: theme.textTheme.bodySmall,
                              ),
                              TextButton(
                                onPressed: () => context.push(AppRoutes.terms),
                                child: const Text('شروط الاستخدام'),
                              ),
                              Text('و', style: theme.textTheme.bodySmall),
                              TextButton(
                                onPressed: () =>
                                    context.push(AppRoutes.privacy),
                                child: const Text('سياسة الخصوصية'),
                              ),
                            ],
                          ),
                        ],
                      ),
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
