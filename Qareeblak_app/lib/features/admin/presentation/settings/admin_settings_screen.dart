import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/notifications/push_notification_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin System Settings, WhatsApp Integration & Health Screen (`/admin/settings`)
/// matching `src/app/admin/settings/page.tsx` + WhatsApp Evolution API controls.
class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() =>
      _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
  final _invoiceOrderIdCtrl = TextEditingController();
  final _waPhoneCtrl = TextEditingController();
  final _waTextCtrl = TextEditingController();

  bool _isLoading = true;
  bool _isSendingInvoice = false;
  bool _isSendingText = false;
  bool _isCheckingHealth = false;

  WhatsAppStatusModel _waStatus = const WhatsAppStatusModel();
  ServerHealthResult? _health;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _invoiceOrderIdCtrl.dispose();
    _waPhoneCtrl.dispose();
    _waTextCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    setState(() => _isLoading = true);
    final repo = ref.read(adminRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getWhatsAppStatus(),
        repo.checkServerHealth(),
      ]);
      if (!mounted) return;
      setState(() {
        _waStatus = results[0] as WhatsAppStatusModel;
        _health = results[1] as ServerHealthResult;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkHealth() async {
    setState(() => _isCheckingHealth = true);
    try {
      final res = await ref.read(adminRepositoryProvider).checkServerHealth();
      if (!mounted) return;
      setState(() => _health = res);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فحص حالة الخادم حالياً')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCheckingHealth = false);
      }
    }
  }

  String _arabicWhatsappState(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'open':
      case 'connected':
        return 'متصل';
      case 'connecting':
        return 'جاري الاتصال';
      case 'close':
      case 'closed':
      case 'disconnected':
        return 'غير متصل';
      default:
        return 'غير معروف';
    }
  }

  Future<void> _sendInvoice() async {
    final orderId = _invoiceOrderIdCtrl.text.trim();
    if (orderId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال رقم الطلب أولاً')),
      );
      return;
    }

    setState(() => _isSendingInvoice = true);
    try {
      await ref.read(adminRepositoryProvider).sendWhatsAppInvoice(orderId);
      if (!mounted) return;
      _invoiceOrderIdCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إرسال الفاتورة للطلب #$orderId عبر واتساب')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر إرسال الفاتورة', e))),
      );
    } finally {
      if (mounted) setState(() => _isSendingInvoice = false);
    }
  }

  Future<void> _sendDirectText() async {
    final phone = _waPhoneCtrl.text.trim();
    final text = _waTextCtrl.text.trim();
    if (phone.length < 7 || text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال رقم هاتف صحيح ونص الرسالة أولاً'),
        ),
      );
      return;
    }

    setState(() => _isSendingText = true);
    try {
      await ref.read(adminRepositoryProvider).sendWhatsAppText(
            phone: phone,
            text: text,
          );
      if (!mounted) return;
      _waTextCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إرسال رسالة واتساب إلى $phone بنجاح')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر إرسال الرسالة', e))),
      );
    } finally {
      if (mounted) setState(() => _isSendingText = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final themeMode = ref.watch(themeModeProvider);
    final pushStatus = ref.watch(pushNotificationServiceProvider);

    return AdminShellScaffold(
      title: 'الإعدادات وتكامل واتساب',
      currentPath: AppRoutes.adminSettings,
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadStatus,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                // WhatsApp Evolution API Status & Invoice Sender
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.messageCircle,
                              color: AppColors.successDarkText,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                'تكامل واتساب',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (_waStatus.connected
                                        ? AppColors.success
                                        : AppColors.error)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusPill,
                                ),
                              ),
                              child: Text(
                                _waStatus.connected ? 'متصل' : 'غير متصل',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                  color: _waStatus.connected
                                      ? AppColors.successDarkText
                                      : AppColors.errorDarkText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'الحالة: ${_arabicWhatsappState(_waStatus.state)}${_waStatus.phoneNumber != null ? ' • ${_waStatus.phoneNumber}' : ''}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _invoiceOrderIdCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'رقم الطلب لإرسال الفاتورة',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                backgroundColor: AppColors.successDarkText,
                              ),
                              onPressed:
                                  _isSendingInvoice ? null : _sendInvoice,
                              icon: const Icon(LucideIcons.send, size: 15),
                              label: Text(
                                _isSendingInvoice ? 'جاري الإرسال' : 'إرسال فاتورة',
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: AppSpacing.lg),
                        Text(
                          'إرسال رسالة واتساب مباشرة',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        TextField(
                          controller: _waPhoneCtrl,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'رقم الهاتف (مثال: 010xxxxxxxx)',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        TextField(
                          controller: _waTextCtrl,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'نص الرسالة',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: OutlinedButton.icon(
                            onPressed: _isSendingText ? null : _sendDirectText,
                            icon: const Icon(LucideIcons.messageSquare, size: 15),
                            label: Text(
                              _isSendingText ? 'جاري الإرسال...' : 'إرسال رسالة نصية',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Server Health Check Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              LucideIcons.server,
                              color: (_health?.ok ?? false)
                                  ? AppColors.successDarkText
                                  : AppColors.warningDarkText,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                'حالة الخادم وقاعدة البيانات',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                              ),
                              onPressed:
                                  _isCheckingHealth ? null : _checkHealth,
                              child: Text(
                                _isCheckingHealth ? 'جاري الفحص...' : 'فحص الآن',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          _health != null
                              ? '${_health!.message}${_health!.latencyMs != null ? ' (${_health!.latencyMs} ms)' : ''}'
                              : 'لم يتم الفحص بعد',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Theme & Push Notifications Status
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'الوضع الليلي',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          value: themeMode == ThemeMode.dark,
                          onChanged: (_) => ref
                              .read(themeModeProvider.notifier)
                              .toggleTheme(),
                        ),
                        const Divider(),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            LucideIcons.bellRing,
                            color: AppColors.primaryLight,
                          ),
                          title: const Text(
                            'حالة الإشعارات الفورية',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(pushStatus.statusMessage),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Server Gateway Security Info Card (No fake client-side firewall state)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.shieldCheck,
                              color: AppColors.successDarkText,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                'حماية الخادم والوصول',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'يتم فرض حدود الطلبات والحماية من عناوين IP المشبوهة وإلغاء الجلسات مباشرة على مستوى الخادم وبوابة Cloudflare لضمان الحماية الموحدة لكل القنوات.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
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
