import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_states.dart';
import '../../../core/widgets/app_toast.dart';
import '../../auth/presentation/widgets/auth_guard_modal.dart';
import '../data/wheel_repository.dart';
import '../domain/wheel_models.dart';
import 'wheel_providers.dart';
import 'widgets/fortune_wheel_painter.dart';

/// Wheel of Fortune screen (`/wheel`) matching `src/app/wheel/page.tsx`.
class WheelScreen extends ConsumerStatefulWidget {
  const WheelScreen({super.key});

  @override
  ConsumerState<WheelScreen> createState() => _WheelScreenState();
}

class _WheelScreenState extends ConsumerState<WheelScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController;
  late final ConfettiController _confettiCtrl;

  Animation<double>? _spinAnimation;
  double _currentRotation = 0;
  bool _isSpinning = false;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    );
    _confettiCtrl = ConfettiController(duration: const Duration(seconds: 3));
  }

  @override
  void dispose() {
    _spinController.dispose();
    _confettiCtrl.dispose();
    super.dispose();
  }

  Future<void> _spin(List<WheelPrizeModel> prizes) async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      await AuthGuardModal.show(
        context,
        onLogin: () => context.push(AppRoutes.loginUser),
      );
      return;
    }

    if (_isSpinning || prizes.isEmpty) return;

    setState(() => _isSpinning = true);
    try {
      final won = await ref.read(wheelRepositoryProvider).spin();
      if (!mounted) return;

      final foundIndex = prizes.indexWhere((p) => p.id == won.id);
      final targetIndex = foundIndex >= 0 ? foundIndex : 0;
      final sliceAngle = (2 * math.pi) / prizes.length;
      final sliceMid = targetIndex * sliceAngle + sliceAngle / 2;

      // Top arrow sits at -pi/2 radians.
      final desiredMod = (-math.pi / 2 - sliceMid) % (2 * math.pi);
      final currentMod = _currentRotation % (2 * math.pi);
      var diff = desiredMod - currentMod;
      if (diff <= 0) diff += 2 * math.pi;

      final targetRotation = _currentRotation + diff + (5 * 2 * math.pi);
      _spinAnimation = Tween<double>(
        begin: _currentRotation,
        end: targetRotation,
      ).animate(
        CurvedAnimation(
          parent: _spinController,
          curve: Curves.easeOutQuart,
        ),
      );

      _spinController.reset();
      await _spinController.forward();
      if (!mounted) return;

      _currentRotation = targetRotation;
      setState(() => _isSpinning = false);
      if (!won.isNoPrize) {
        _confettiCtrl.play();
      }
      ref.read(myPrizesProvider.notifier).refresh();
      _showWonDialog(won);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _isSpinning = false);
        AppToast.error(e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSpinning = false);
        AppToast.error('حدث خطأ أثناء المحاولة، يرجى إعادة المحاولة لاحقاً.');
      }
    }
  }

  Future<void> _showWonDialog(WheelPrizeModel won) {
    return showDialog<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Dialog(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: won.color.withValues(alpha: 0.16),
                  child: Icon(
                    won.isNoPrize
                        ? LucideIcons.sparkles
                        : LucideIcons.circleCheck,
                    color: won.color,
                    size: 36,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  won.isNoPrize ? 'حظاً أوفر المرة القادمة!' : 'مبرووووك لقد فزت بـ',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  won.name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: won.color,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  won.isNoPrize
                      ? 'لم يحالفك الحظ اليوم، جرب مرة أخرى غداً!'
                      : 'سيتم حفظ هذه الجائزة في حسابك لتطبيقها على طلباتك القادمة.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppPrimaryButton(
                  label: 'رائع! إغلاق',
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final session = ref.watch(authSessionProvider);
    final prizesAsync = ref.watch(wheelPrizesProvider);
    final myPrizesAsync = ref.watch(myPrizesProvider);

    final wheelPrizes = prizesAsync.value ?? kFallbackWheelPrizes;
    final needsLogin = !session.isAuthenticated || session.isGuest;

    return Scaffold(
      appBar: AppBar(title: const Text('عجلة الحظ')),
      body: Stack(
        alignment: Alignment.topCenter,
        children: [
          RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(wheelPrizesProvider);
              await ref.read(myPrizesProvider.notifier).refresh();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                110,
              ),
              children: [
                // Hero Banner
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primaryLight, AppColors.secondary],
                    ),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        LucideIcons.sparkles,
                        color: AppColors.highlightDark,
                        size: 32,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'جرب حظك واربح!',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'لف العجلة واكسب خصومات هائلة وجوائز توصيل مجاني على طلباتك القادمة.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.92),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Spinning Wheel Card
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xl,
                    ),
                    child: Column(
                      children: [
                        // Pointer arrow at top
                        const Icon(
                          LucideIcons.chevronDown,
                          size: 34,
                          color: AppColors.error,
                        ),
                        SizedBox(
                          width: 270,
                          height: 270,
                          child: AnimatedBuilder(
                            animation: _spinController,
                            builder: (_, child) {
                              final angle =
                                  _spinAnimation?.value ?? _currentRotation;
                              return Transform.rotate(
                                angle: angle,
                                child: child,
                              );
                            },
                            child: CustomPaint(
                              size: const Size.square(270),
                              painter: FortuneWheelPainter(
                                prizes: wheelPrizes,
                                borderColor: qTheme.isDark
                                    ? AppColors.darkElevated
                                    : AppColors.lightTextPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppPrimaryButton(
                          label: _isSpinning
                              ? 'جاري اللف...'
                              : (needsLogin ? 'سجّل دخولك للّف 🎡' : 'جرب حظك!'),
                          icon: LucideIcons.sparkles,
                          isLoading: _isSpinning,
                          onPressed: () => _spin(wheelPrizes),
                        ),
                        if (needsLogin) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'سجّل دخولك أولاً لتتمكن من تجربة حظك وحفظ جوائزك',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.lg),

                // "جوائزي" Active Prizes Section
                Row(
                  children: [
                    Icon(
                      LucideIcons.gift,
                      color: theme.colorScheme.primary,
                      size: 22,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text('جوائزي وهداياي', style: theme.textTheme.titleLarge),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),

                myPrizesAsync.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(AppSpacing.lg),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (_, _) => AppErrorState(
                    message: 'تعذر تحميل جوائزك الحالية',
                    onRetry: () => ref.read(myPrizesProvider.notifier).refresh(),
                  ),
                  data: (myPrizes) {
                    if (myPrizes.isEmpty) {
                      return const AppEmptyState(
                        title: 'لم تكسب أية جوائز بعد',
                        message:
                            'اضغط على "جرب حظك!" واكسب خصومات أو توصيل مجاني الآن!',
                        icon: LucideIcons.gift,
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: myPrizes.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (_, idx) {
                        final prize = myPrizes[idx];
                        return Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: prize.color,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusMd,
                                    ),
                                  ),
                                  child: const Icon(
                                    LucideIcons.gift,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        prize.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      Text(
                                        '${prize.arabicDescription}${prize.providerId != null ? ' (لمتجر معين)' : ' (لأي متجر)'}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: qTheme.textSecondary,
                                        ),
                                      ),
                                      if (prize.minOrderAmount > 0 ||
                                          prize.expiresAt != null)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Wrap(
                                            spacing: 6,
                                            children: [
                                              if (prize.minOrderAmount > 0)
                                                Text(
                                                  'حد أدنى ${prize.minOrderAmount.toStringAsFixed(0)} ج.م',
                                                  style: theme
                                                      .textTheme.labelSmall
                                                      ?.copyWith(
                                                    color: AppColors
                                                        .warningDarkText,
                                                  ),
                                                ),
                                              if (prize.expiresAt != null)
                                                Text(
                                                  'تنتهي: ${DateFormat('yyyy/M/d', 'ar').format(prize.expiresAt!.toLocal())}',
                                                  style: theme
                                                      .textTheme.labelSmall
                                                      ?.copyWith(
                                                    color: qTheme.textMuted,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.success
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusMd,
                                    ),
                                  ),
                                  child: Text(
                                    'متاح للاستخدام',
                                    style:
                                        theme.textTheme.labelSmall?.copyWith(
                                      color: AppColors.successDarkText,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
          ConfettiWidget(
            confettiController: _confettiCtrl,
            blastDirectionality: BlastDirectionality.explosive,
            shouldLoop: false,
            colors: const [
              AppColors.primaryLight,
              AppColors.violet,
              AppColors.highlightDark,
              AppColors.success,
            ],
          ),
        ],
      ),
    );
  }
}
