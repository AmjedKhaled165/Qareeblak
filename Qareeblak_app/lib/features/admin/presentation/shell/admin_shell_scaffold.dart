import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/theme_provider.dart';
import 'admin_security_gate_provider.dart';

/// Enforces the server-verified [AdminSecurityGateNotifier] and wraps verified
/// Super Admin screens in a responsive Arabic RTL Drawer shell mirroring
/// `src/app/admin/layout.tsx` & `src/components/admin/AdminSidebar.tsx`.
class AdminShellScaffold extends ConsumerWidget {
  const AdminShellScaffold({
    super.key,
    required this.title,
    required this.currentPath,
    required this.body,
    this.actions,
    this.floatingActionButton,
  });

  final String title;
  final String currentPath;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  void _openQuickSearch(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => const _QuickSearchDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(adminSecurityGateProvider);

    if (!gate.isVerified) {
      return const _AdminSecurityGateView();
    }

    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          ...?actions,
          IconButton(
            tooltip: 'بحث شامل',
            icon: const Icon(LucideIcons.search),
            onPressed: () => _openQuickSearch(context),
          ),
          IconButton(
            tooltip: isDark ? 'الوضع النهاري' : 'الوضع الليلي',
            icon: Icon(isDark ? LucideIcons.sun : LucideIcons.moon),
            onPressed: () => ref.read(themeModeProvider.notifier).toggleTheme(),
          ),
        ],
      ),
      drawer: _AdminNavigationDrawer(currentPath: currentPath),
      floatingActionButton: floatingActionButton,
      body: body,
    );
  }
}

class _AdminSecurityGateView extends ConsumerStatefulWidget {
  const _AdminSecurityGateView();

  @override
  ConsumerState<_AdminSecurityGateView> createState() =>
      _AdminSecurityGateViewState();
}

class _AdminSecurityGateViewState
    extends ConsumerState<_AdminSecurityGateView> {
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncLockoutTimer(ref.read(adminSecurityGateProvider));
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _syncLockoutTimer(AdminSecurityGateState gate) {
    if (gate.isLockedOut()) {
      _countdownTimer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) {
          if (!mounted) {
            _countdownTimer?.cancel();
            return;
          }
          final current = ref.read(adminSecurityGateProvider);
          if (!current.isLockedOut()) {
            _countdownTimer?.cancel();
            _countdownTimer = null;
          }
          setState(() {});
        },
      );
    } else {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  Future<void> _submit() async {
    final idText = _identifierCtrl.text.trim();
    final passText = _passwordCtrl.text;
    if (idText.isEmpty || passText.isEmpty) return;

    await ref.read(adminSecurityGateProvider.notifier).submitCredentials(
          identifier: idText,
          password: passText,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AdminSecurityGateState>(adminSecurityGateProvider, (_, next) {
      _syncLockoutTimer(next);
    });
    final gate = ref.watch(adminSecurityGateProvider);

    final remainingSecs = gate.remainingLockoutSeconds();
    final lockedOut = remainingSecs > 0;

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: AppColors.darkCard,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  border: Border.all(color: AppColors.darkBorder),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.16),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusLg),
                          border: Border.all(
                            color: AppColors.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.shieldAlert,
                          color: AppColors.error,
                          size: 30,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const Text(
                      'بوابة أمان وحماية مسؤول النظام',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.darkTextPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'إعادة التحقق الأمني من الخادم — وضع المسؤول الأعلى',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.darkTextMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    if (gate.errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.12),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(
                            color: AppColors.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.circleAlert,
                              size: 18,
                              color: AppColors.error,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                gate.errorMessage!,
                                style: const TextStyle(
                                  color: AppColors.errorSoft,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],

                    TextField(
                      controller: _identifierCtrl,
                      enabled: !lockedOut && !gate.isSubmitting,
                      style: const TextStyle(color: AppColors.darkTextPrimary),
                      decoration: const InputDecoration(
                        labelText: 'الاسم أو البريد الإلكتروني للمسؤول',
                        hintText: 'admin@qareeblak.com',
                        prefixIcon: Icon(LucideIcons.userCog, size: 18),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    TextField(
                      controller: _passwordCtrl,
                      enabled: !lockedOut && !gate.isSubmitting,
                      obscureText: _obscurePassword,
                      style: const TextStyle(color: AppColors.darkTextPrimary),
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'كلمة المرور المشفرة',
                        prefixIcon: const Icon(LucideIcons.lock, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
                            size: 18,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    ElevatedButton.icon(
                      onPressed:
                          (lockedOut || gate.isSubmitting) ? null : _submit,
                      icon: gate.isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.keyRound, size: 18),
                      label: Text(
                        lockedOut
                            ? 'مغلق مؤقتاً ($remainingSecs ثانية)'
                            : 'تسجيل الدخول والتحقق الآمن',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    TextButton.icon(
                      onPressed: () async {
                        await ref
                            .read(authSessionProvider.notifier)
                            .clearSession();
                      },
                      icon: const Icon(LucideIcons.logOut, size: 16),
                      label: const Text('تسجيل الخروج من الجلسة'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminNavigationDrawer extends ConsumerWidget {
  const _AdminNavigationDrawer({required this.currentPath});

  final String currentPath;

  void _go(BuildContext context, String route) {
    Navigator.of(context).pop();
    context.go(route);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final session = ref.watch(authSessionProvider);

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            // Header Branding
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                gradient: AppColors.adminBadgeGradient,
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: const Icon(
                      LucideIcons.shield,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'لوحة المسؤول الأعلى',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          session.name ?? 'المسؤول الأعلى',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Navigation Tree
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                children: [
                  _DrawerSectionLabel('لوحة التحكم'),
                  _DrawerTile(
                    label: 'النظرة العامة',
                    icon: LucideIcons.layoutDashboard,
                    selected: currentPath == AppRoutes.admin,
                    onTap: () => _go(context, AppRoutes.admin),
                  ),
                  _DrawerTile(
                    label: 'المراقبة الحية',
                    icon: LucideIcons.activity,
                    selected: currentPath == AppRoutes.adminLive,
                    trailingBadge: 'LIVE',
                    trailingColor: AppColors.success,
                    onTap: () => _go(context, AppRoutes.adminLive),
                  ),
                  _DrawerTile(
                    label: 'طلبات الانضمام',
                    icon: LucideIcons.fileCheck,
                    selected: currentPath == AppRoutes.adminRequests,
                    onTap: () => _go(context, AppRoutes.adminRequests),
                  ),

                  const Divider(),
                  _DrawerSectionLabel('العمليات'),
                  ExpansionTile(
                    leading: const Icon(LucideIcons.package, size: 20),
                    title: const Text(
                      'مركز الطلبات',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    initiallyExpanded:
                        currentPath.startsWith('/admin/orders'),
                    children: [
                      _DrawerTile(
                        label: 'جميع الطلبات',
                        icon: LucideIcons.shoppingBag,
                        selected: currentPath == AppRoutes.adminOrders,
                        dense: true,
                        onTap: () => _go(context, AppRoutes.adminOrders),
                      ),
                      _DrawerTile(
                        label: 'طلبات التوصيل',
                        icon: LucideIcons.truck,
                        selected: currentPath == AppRoutes.adminOrdersDelivery,
                        dense: true,
                        onTap: () => _go(context, AppRoutes.adminOrdersDelivery),
                      ),
                      _DrawerTile(
                        label: 'طلبات الصيانة',
                        icon: LucideIcons.wrench,
                        selected:
                            currentPath == AppRoutes.adminOrdersMaintenance,
                        dense: true,
                        onTap: () =>
                            _go(context, AppRoutes.adminOrdersMaintenance),
                      ),
                    ],
                  ),
                  ExpansionTile(
                    leading: const Icon(LucideIcons.users, size: 20),
                    title: const Text(
                      'إدارة المستخدمين',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    initiallyExpanded:
                        currentPath.startsWith('/admin/users'),
                    children: [
                      _DrawerTile(
                        label: 'جميع المستخدمين',
                        icon: LucideIcons.users,
                        selected: currentPath == AppRoutes.adminUsers,
                        dense: true,
                        onTap: () => _go(context, AppRoutes.adminUsers),
                      ),
                      _DrawerTile(
                        label: 'العملاء',
                        icon: LucideIcons.user,
                        selected:
                            currentPath == AppRoutes.adminUsersCustomers,
                        dense: true,
                        onTap: () =>
                            _go(context, AppRoutes.adminUsersCustomers),
                      ),
                      _DrawerTile(
                        label: 'مقدمي الخدمات',
                        icon: LucideIcons.store,
                        selected:
                            currentPath == AppRoutes.adminUsersProviders,
                        dense: true,
                        onTap: () =>
                            _go(context, AppRoutes.adminUsersProviders),
                      ),
                      _DrawerTile(
                        label: 'المناديب',
                        icon: LucideIcons.bike,
                        selected: currentPath == AppRoutes.adminUsersCouriers,
                        dense: true,
                        onTap: () => _go(context, AppRoutes.adminUsersCouriers),
                      ),
                      _DrawerTile(
                        label: 'المسؤولين',
                        icon: LucideIcons.userCog,
                        selected: currentPath == AppRoutes.adminUsersAdmins,
                        dense: true,
                        onTap: () => _go(context, AppRoutes.adminUsersAdmins),
                      ),
                    ],
                  ),

                  const Divider(),
                  _DrawerSectionLabel('الإدارة المالية والتسويق والنظام'),
                  _DrawerTile(
                    label: 'ملخص الأرباح',
                    icon: LucideIcons.wallet,
                    selected: currentPath == AppRoutes.adminFinance,
                    onTap: () => _go(context, AppRoutes.adminFinance),
                  ),
                  _DrawerTile(
                    label: 'تسوية المدفوعات',
                    icon: LucideIcons.banknote,
                    selected: currentPath == AppRoutes.adminFinancePayouts,
                    onTap: () => _go(context, AppRoutes.adminFinancePayouts),
                  ),
                  _DrawerTile(
                    label: 'الكتالوج والمنتجات',
                    icon: LucideIcons.layers,
                    selected: currentPath == AppRoutes.adminCatalog,
                    onTap: () => _go(context, AppRoutes.adminCatalog),
                  ),
                  _DrawerTile(
                    label: 'عجلة الحظ',
                    icon: LucideIcons.gift,
                    selected: currentPath == AppRoutes.adminWheel,
                    onTap: () => _go(context, AppRoutes.adminWheel),
                  ),
                  _DrawerTile(
                    label: 'المناطق الجغرافية',
                    icon: LucideIcons.mapPin,
                    selected: currentPath == AppRoutes.adminZones,
                    onTap: () => _go(context, AppRoutes.adminZones),
                  ),
                  _DrawerTile(
                    label: 'الشكاوى والدعم',
                    icon: LucideIcons.messageSquareWarning,
                    selected: currentPath == AppRoutes.adminComplaints,
                    onTap: () => _go(context, AppRoutes.adminComplaints),
                  ),
                  _DrawerTile(
                    label: 'سجل التدقيق',
                    icon: LucideIcons.scrollText,
                    selected: currentPath == AppRoutes.adminAuditLog,
                    onTap: () => _go(context, AppRoutes.adminAuditLog),
                  ),
                  _DrawerTile(
                    label: 'الإعدادات وواتساب',
                    icon: LucideIcons.settings,
                    selected: currentPath == AppRoutes.adminSettings,
                    onTap: () => _go(context, AppRoutes.adminSettings),
                  ),
                ],
              ),
            ),

            Divider(height: 1, color: qTheme.cardBorder),
            ListTile(
              leading: const Icon(LucideIcons.logOut, color: AppColors.error),
              title: Text(
                'تسجيل الخروج',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: () async {
                Navigator.of(context).pop();
                ref.read(adminSecurityGateProvider.notifier).lockSession();
                await ref.read(authSessionProvider.notifier).clearSession();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerSectionLabel extends StatelessWidget {
  const _DrawerSectionLabel(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final qTheme = context.qTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xxs,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: qTheme.textMuted,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.dense = false,
    this.trailingBadge,
    this.trailingColor,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool dense;
  final String? trailingBadge;
  final Color? trailingColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: dense,
      selected: selected,
      selectedTileColor: AppColors.primaryLight.withValues(alpha: 0.10),
      selectedColor: AppColors.primaryLight,
      leading: Icon(icon, size: dense ? 18 : 20),
      title: Text(
        label,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
          fontSize: dense ? 13 : 14,
        ),
      ),
      trailing: trailingBadge != null
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: (trailingColor ?? AppColors.primaryLight)
                    .withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
              ),
              child: Text(
                trailingBadge!,
                style: TextStyle(
                  color: trailingColor ?? AppColors.primaryLight,
                  fontWeight: FontWeight.w900,
                  fontSize: 10,
                ),
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}

class _QuickSearchDialog extends StatefulWidget {
  const _QuickSearchDialog();

  @override
  State<_QuickSearchDialog> createState() => _QuickSearchDialogState();
}

class _QuickSearchDialogState extends State<_QuickSearchDialog> {
  final _searchCtrl = TextEditingController();
  String _target = 'orders';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('بحث سريع في المنصة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _searchCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'رقم الطلب، اسم العميل، الهاتف...',
              prefixIcon: Icon(LucideIcons.search, size: 18),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'orders', label: Text('الطلبات')),
              ButtonSegment(value: 'users', label: Text('المستخدمين')),
            ],
            selected: {_target},
            onSelectionChanged: (val) =>
                setState(() => _target = val.first),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () {
            final q = Uri.encodeComponent(_searchCtrl.text.trim());
            final router = GoRouter.of(context);
            Navigator.of(context).pop();
            if (_target == 'orders') {
              router.go(
                q.isEmpty
                    ? AppRoutes.adminOrders
                    : '${AppRoutes.adminOrders}?search=$q',
              );
            } else {
              router.go(
                q.isEmpty
                    ? AppRoutes.adminUsers
                    : '${AppRoutes.adminUsers}?search=$q',
              );
            }
          },
          child: const Text('بحث'),
        ),
      ],
    );
  }
}
