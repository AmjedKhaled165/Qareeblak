import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/app_toast.dart';
import '../domain/auth_validators.dart';
import 'auth_controller.dart';

/// Mandatory phone completion screen matching `src/app/complete-phone/page.tsx`.
class CompletePhoneScreen extends ConsumerStatefulWidget {
  const CompletePhoneScreen({super.key});

  @override
  ConsumerState<CompletePhoneScreen> createState() =>
      _CompletePhoneScreenState();
}

class _CompletePhoneScreenState extends ConsumerState<CompletePhoneScreen> {
  final _phoneCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final currentPhone = ref.read(authSessionProvider).phone;
    if (currentPhone != null && currentPhone.isNotEmpty) {
      _phoneCtrl.text = currentPhone;
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final normalized = _phoneCtrl.text.trim();
    if (!AuthValidators.isPhoneValid(normalized)) {
      AppToast.error('رقم الهاتف يجب أن يكون من 10 إلى 15 رقم');
      return;
    }

    final ok = await ref
        .read(authControllerProvider.notifier)
        .completePhone(normalized);
    if (!mounted) return;

    if (ok) {
      AppToast.success('تم حفظ رقم الهاتف بنجاح');
      final target =
          ref.read(authSessionProvider.notifier).consumePostPhoneRedirect();
      context.go(target);
    } else {
      final err = ref.read(authControllerProvider).error;
      AppToast.error(err ?? 'تعذر حفظ رقم الهاتف، حاول مرة أخرى');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('تأكيد رقم الهاتف'),
        actions: [
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: authState.isLoading
                ? null
                : () => ref.read(authControllerProvider.notifier).logout(),
            icon: const Icon(LucideIcons.logOut),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  side: BorderSide(color: qTheme.cardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            LucideIcons.phoneCall,
                            size: 30,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'تأكيد رقم الهاتف',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'لإكمال تسجيل الدخول باستخدام Google، لازم تسجل رقم التليفون أولاً.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      AppTextField(
                        controller: _phoneCtrl,
                        label: 'رقم الهاتف',
                        hintText: '01012345678',
                        prefixIcon: LucideIcons.phone,
                        keyboardType: TextInputType.phone,
                        forceLtr: true,
                        textInputAction: TextInputAction.done,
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
                        },
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AppPrimaryButton(
                        label: 'حفظ والمتابعة',
                        isLoading: authState.isLoading,
                        onPressed: _submit,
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
}
