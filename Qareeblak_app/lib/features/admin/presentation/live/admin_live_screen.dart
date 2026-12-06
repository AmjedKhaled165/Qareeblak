import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/socket_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../orders/admin_order_details_sheet.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Real-Time Live Operations Stream (`/admin/live`) matching
/// `src/app/admin/live/page.tsx`.
class AdminLiveScreen extends ConsumerStatefulWidget {
  const AdminLiveScreen({super.key});

  @override
  ConsumerState<AdminLiveScreen> createState() => _AdminLiveScreenState();
}

class _AdminLiveScreenState extends ConsumerState<AdminLiveScreen> {
  static const List<String> _streamEvents = [
    'new_booking',
    'new-booking',
    'booking-updated',
    'order-updated',
    'order_updated',
    'order-status-changed',
    'order-assigned',
    'order-published',
    'new_extra_service_order',
    'driver-status-changed',
  ];

  SocketService? _socket;
  bool _isLive = true;
  bool _isLoading = true;
  AdminStatsModel _stats = const AdminStatsModel();
  AdminLiveEventCategory _categoryFilter = AdminLiveEventCategory.all;
  final List<AdminLiveEventModel> _events = [];

  final Map<String, void Function(dynamic)> _boundHandlers = {};

  @override
  void initState() {
    super.initState();
    _initSocket();
    _loadStats();
  }

  void _initSocket() {
    final socket = ref.read(socketServiceProvider);
    _socket = socket;
    socket.joinManagersFleet();
    socket.joinAdminRoom();
    for (final evName in _streamEvents) {
      void handler(dynamic raw) => _onSocketEvent(evName, raw);
      _boundHandlers[evName] = handler;
      socket.on(evName, handler);
    }
  }

  void _onSocketEvent(String eventName, dynamic raw) {
    if (!mounted || !_isLive) return;
    final parsed = AdminLiveEventModel.fromSocket(eventName, raw);
    setState(() {
      _events.insert(0, parsed);
      if (_events.length > 100) {
        _events.removeLast();
      }
    });
  }

  Future<void> _loadStats() async {
    setState(() => _isLoading = true);
    try {
      final stats = await ref.read(adminRepositoryProvider).getStats();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    for (final entry in _boundHandlers.entries) {
      _socket?.off(entry.key, entry.value);
    }
    _boundHandlers.clear();
    _socket?.leaveAdminRoom();
    _socket?.leaveManagersFleet();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    final visibleEvents = _categoryFilter == AdminLiveEventCategory.all
        ? _events
        : _events.where((e) => e.category == _categoryFilter).toList();

    return AdminShellScaffold(
      title: 'المراقبة الحية للعمليات',
      currentPath: AppRoutes.adminLive,
      actions: [
        IconButton(
          tooltip: 'تحديث الإحصائيات',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadStats,
        ),
      ],
      body: Column(
        children: [
          // Live Status & Pause/Resume Control Bar
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            color: AppColors.darkCard,
            child: Row(
              children: [
                Icon(
                  LucideIcons.radio,
                  size: 18,
                  color: _isLive ? AppColors.success : AppColors.warning,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isLive ? 'البث المباشر فعّال' : 'البث متوقف مؤقتاً',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        'الأحداث المستلمة: ${_events.length}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    backgroundColor:
                        _isLive ? AppColors.warningDarkText : AppColors.success,
                  ),
                  onPressed: () => setState(() => _isLive = !_isLive),
                  icon: Icon(
                    _isLive ? LucideIcons.pause : LucideIcons.play,
                    size: 15,
                  ),
                  label: Text(_isLive ? 'إيقاف مؤقت' : 'استئناف'),
                ),
              ],
            ),
          ),

          // Live KPI Strip
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _MiniLiveMetric(
                    label: 'مناديب نشطون',
                    value: '${_stats.activeCouriers}',
                    color: AppColors.info,
                  ),
                  _MiniLiveMetric(
                    label: 'قيد التوصيل',
                    value: '${_stats.deliveringOrders}',
                    color: AppColors.warningDarkText,
                  ),
                  _MiniLiveMetric(
                    label: 'مقدمو الخدمات',
                    value: '${_stats.totalProviders}',
                    color: AppColors.successDarkText,
                  ),
                  _MiniLiveMetric(
                    label: 'المستخدمون',
                    value: '${_stats.totalUsers}',
                    color: AppColors.violet,
                  ),
                ],
              ),
            ),
          ),

          // Category Chips
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: AdminLiveEventCategory.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
              itemBuilder: (_, idx) {
                final cat = AdminLiveEventCategory.values[idx];
                return ChoiceChip(
                  label: Text(cat.arabicLabel),
                  selected: _categoryFilter == cat,
                  onSelected: (_) => setState(() => _categoryFilter = cat),
                );
              },
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),

          // Event Feed
          Expanded(
            child: _isLoading && _events.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : visibleEvents.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.activity,
                              size: 48,
                              color: qTheme.textMuted,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'في انتظار الأحداث المباشرة من المنصة...',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: qTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: visibleEvents.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.xs),
                        itemBuilder: (context, idx) {
                          final ev = visibleEvents[idx];
                          return Card(
                            child: ListTile(
                              onTap: ev.orderId != null &&
                                      ev.orderId!.isNotEmpty
                                  ? () => AdminOrderDetailsSheet.show(
                                        context,
                                        orderId: ev.orderId!,
                                      )
                                  : null,
                              leading: CircleAvatar(
                                backgroundColor: AppColors.primaryLight
                                    .withValues(alpha: 0.14),
                                child: const Icon(
                                  LucideIcons.zap,
                                  size: 16,
                                  color: AppColors.primaryLight,
                                ),
                              ),
                              title: Text(
                                ev.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(ev.subtitle),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    ev.statusLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryLight,
                                    ),
                                  ),
                                  Text(
                                    DateFormat('HH:mm:ss')
                                        .format(ev.timestamp),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: qTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _MiniLiveMetric extends StatelessWidget {
  const _MiniLiveMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(label, style: theme.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
