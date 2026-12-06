import 'dart:async';

import 'package:confetti/confetti.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/config/env_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_states.dart';
import '../../../core/widgets/app_toast.dart';
import '../../auth/presentation/widgets/auth_guard_modal.dart';
import '../../explore/presentation/discovery_providers.dart';
import '../../partner/presentation/widgets/contact_actions_helper.dart';
import '../data/tracking_repository.dart';
import '../domain/tracking_models.dart';
import 'tracking_providers.dart';

/// Live Order Tracking Detail screen (`/track/:id`) matching
/// `src/app/track/[id]/page.tsx`.
class TrackDetailScreen extends ConsumerStatefulWidget {
  const TrackDetailScreen({
    super.key,
    required this.trackingId,
    this.showLiveMap = true,
  });

  final String trackingId;
  final bool showLiveMap;

  @override
  ConsumerState<TrackDetailScreen> createState() => _TrackDetailScreenState();
}

class _TrackDetailScreenState extends ConsumerState<TrackDetailScreen> {
  final _confettiCtrl = ConfettiController(duration: const Duration(seconds: 3));
  final _mapCtrl = MapController();

  SocketService? _socket;
  Timer? _refreshTimer;
  Timer? _countdownTimer;

  CourierLocationPoint? _courierLocation;
  int _remainingModifySecs = 0;
  bool _isMutating = false;
  bool _celebratedThisOrder = false;
  String? _lastSyncedOrderKey;
  String? _joinedDriverRoomId;
  String? _joinedHalanOrderRoomId;

  @override
  void initState() {
    super.initState();
    _attachRealtime();
  }

  void _attachRealtime() {
    _socket = ref.read(socketServiceProvider);
    _socket?.joinOrderTracking(widget.trackingId);

    _socket?.on('order-status-changed', _onOrderChanged);
    _socket?.on('order-updated', _onOrderChanged);
    _socket?.on('order_updated', _onOrderChanged);
    _socket?.on('booking-updated', _onOrderChanged);
    _socket?.on('updateLocation', _onLocationUpdate);
    _socket?.on('driver-location', _onLocationUpdate);

    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        ref.invalidate(trackedOrderProvider(widget.trackingId));
      }
    });
  }

  void _onOrderChanged(dynamic _) {
    if (!mounted) return;
    ref.invalidate(trackedOrderProvider(widget.trackingId));
  }

  void _onLocationUpdate(dynamic raw) {
    if (!mounted || raw is! Map) return;
    final data = Map<String, dynamic>.from(raw);
    final lat = (data['latitude'] as num?)?.toDouble() ??
        (data['lat'] as num?)?.toDouble() ??
        double.tryParse('${data['latitude'] ?? data['lat'] ?? ''}');
    final lng = (data['longitude'] as num?)?.toDouble() ??
        (data['lng'] as num?)?.toDouble() ??
        double.tryParse('${data['longitude'] ?? data['lng'] ?? ''}');
    if (lat == null || lng == null) return;

    final point = CourierLocationPoint(
      position: LatLng(lat, lng),
      heading: (data['heading'] as num?)?.toDouble() ?? 0,
      driverName: data['name']?.toString(),
      timestamp: DateTime.tryParse(data['timestamp']?.toString() ?? '') ??
          DateTime.now(),
    );
    setState(() => _courierLocation = point);
  }

  void _syncTrackingRooms(TrackedOrderModel order) {
    final socket = _socket;
    if (socket == null) return;
    final stage = getTrackingStageInfo(order.status);
    final isActive = stage.step != 0 && stage.step != 5;

    final targetDriver = isActive ? order.activeCourierId : null;
    if (_joinedDriverRoomId != targetDriver) {
      if (_joinedDriverRoomId != null) {
        socket.leaveDriverTracking(_joinedDriverRoomId!);
      }
      _joinedDriverRoomId = targetDriver;
      if (targetDriver != null) {
        socket.joinDriverTracking(targetDriver);
      }
    }

    final rawHalanId = order.halanOrderId;
    final targetHalanRoom =
        (isActive && rawHalanId != null && rawHalanId != widget.trackingId)
            ? rawHalanId
            : null;
    if (_joinedHalanOrderRoomId != targetHalanRoom) {
      if (_joinedHalanOrderRoomId != null) {
        socket.leaveOrderTracking(_joinedHalanOrderRoomId!);
      }
      _joinedHalanOrderRoomId = targetHalanRoom;
      if (targetHalanRoom != null) {
        socket.joinOrderTracking(targetHalanRoom);
      }
    }
  }

  void _syncTimersForOrder(TrackedOrderModel order) {
    final stage = getTrackingStageInfo(order.status);
    if (stage.step == 5 && !_celebratedThisOrder) {
      _celebratedThisOrder = true;
      Future.microtask(() => _maybeCelebrateOnce(order.id));
    }

    final left = order.remainingModifySeconds();
    if (left != _remainingModifySecs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _remainingModifySecs = left);
      });
    }

    if (left > 0 && _countdownTimer == null) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_remainingModifySecs <= 1) {
          _countdownTimer?.cancel();
          _countdownTimer = null;
          setState(() => _remainingModifySecs = 0);
        } else {
          setState(() => _remainingModifySecs -= 1);
        }
      });
    } else if (left == 0) {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  Future<void> _maybeCelebrateOnce(String orderId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'celebration_v5_$orderId';
      if (prefs.getBool(key) == true) return;
      await prefs.setBool(key, true);
      if (mounted) {
        _confettiCtrl.play();
        _playSuccessSoundCue();
      }
    } catch (_) {
      if (mounted) {
        _confettiCtrl.play();
        _playSuccessSoundCue();
      }
    }
  }

  void _playSuccessSoundCue() {
    try {
      SystemSound.play(SystemSoundType.click);
      HapticFeedback.heavyImpact();
    } catch (_) {
      // Safe no-op in headless widget tests.
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _countdownTimer?.cancel();
    _confettiCtrl.dispose();
    if (_joinedDriverRoomId != null) {
      _socket?.leaveDriverTracking(_joinedDriverRoomId!);
      _joinedDriverRoomId = null;
    }
    if (_joinedHalanOrderRoomId != null) {
      _socket?.leaveOrderTracking(_joinedHalanOrderRoomId!);
      _joinedHalanOrderRoomId = null;
    }
    _socket?.leaveOrderTracking(widget.trackingId);
    _socket?.off('order-status-changed', _onOrderChanged);
    _socket?.off('order-updated', _onOrderChanged);
    _socket?.off('order_updated', _onOrderChanged);
    _socket?.off('booking-updated', _onOrderChanged);
    _socket?.off('updateLocation', _onLocationUpdate);
    _socket?.off('driver-location', _onLocationUpdate);
    _mapCtrl.dispose();
    super.dispose();
  }

  String _formatCountdown(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    AppToast.success('تم نسخ $label');
  }

  Future<void> _cancelOrder(TrackedOrderModel order) async {
    final confirmed = await AppConfirmDialog.show(
      context,
      title: 'إلغاء الطلب؟',
      message: 'هل أنت متأكد أنك تريد إلغاء هذا الطلب؟ لا يمكن التراجع.',
      confirmText: 'تأكيد الإلغاء',
      cancelText: 'تراجع',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    try {
      final msg = await ref
          .read(trackingRepositoryProvider)
          .customerCancelOrder(order.id);
      if (!mounted) return;
      AppToast.success(msg);
      ref.invalidate(trackedOrderProvider(widget.trackingId));
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('حدث خطأ في الاتصال');
    } finally {
      if (mounted) setState(() => _isMutating = false);
    }
  }

  Future<void> _removeItem(
    TrackedOrderModel order, {
    required int itemIndex,
    String? bookingId,
    int? quantityToRemove,
  }) async {
    setState(() => _isMutating = true);
    try {
      final msg = await ref.read(trackingRepositoryProvider).customerRemoveItem(
            order.id,
            itemIndex: itemIndex,
            bookingId: bookingId,
            quantityToRemove: quantityToRemove,
          );
      if (!mounted) return;
      AppToast.success(msg);
      ref.invalidate(trackedOrderProvider(widget.trackingId));
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('فشل في حذف المنتج');
    } finally {
      if (mounted) setState(() => _isMutating = false);
    }
  }

  Future<void> _acceptAppointment(TrackedOrderModel order) async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      await AuthGuardModal.show(
        context,
        onLogin: () => context.push(AppRoutes.loginUser),
      );
      return;
    }

    setState(() => _isMutating = true);
    try {
      final msg = await ref
          .read(trackingRepositoryProvider)
          .acceptAppointment(order.id);
      if (!mounted) return;
      AppToast.success(msg);
      ref.invalidate(trackedOrderProvider(widget.trackingId));
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('تعذر تأكيد الموعد');
    } finally {
      if (mounted) setState(() => _isMutating = false);
    }
  }

  Future<void> _rescheduleAppointment(TrackedOrderModel order) async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      await AuthGuardModal.show(
        context,
        onLogin: () => context.push(AppRoutes.loginUser),
      );
      return;
    }

    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: order.appointmentDate ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(order.appointmentDate ?? now),
    );
    if (pickedTime == null || !mounted) return;

    final newDate = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    setState(() => _isMutating = true);
    try {
      final msg = await ref
          .read(trackingRepositoryProvider)
          .rescheduleBooking(order.id, newDate: newDate);
      if (!mounted) return;
      AppToast.success(msg);
      ref.invalidate(trackedOrderProvider(widget.trackingId));
    } on ApiException catch (e) {
      if (mounted) AppToast.error(e.message);
    } catch (_) {
      if (mounted) AppToast.error('تعذر تأكيد الموعد');
    } finally {
      if (mounted) setState(() => _isMutating = false);
    }
  }

  void _openEditItemsSheet(TrackedOrderModel order) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final rows = <_EditableItemRef>[];

        if (order.isParent && order.subOrders.isNotEmpty) {
          for (final sub in order.subOrders) {
            final isSubLocked = const {
              'ready_for_pickup',
              'in_transit',
              'delivered',
              'cancelled',
            }.contains(normalizeTrackingStatus(sub.status));
            for (var i = 0; i < sub.items.length; i++) {
              rows.add(
                _EditableItemRef(
                  item: sub.items[i],
                  subId: sub.id,
                  subName: sub.providerName,
                  originalIndex: i,
                  locked: isSubLocked,
                ),
              );
            }
          }
        } else {
          for (var i = 0; i < order.items.length; i++) {
            rows.add(
              _EditableItemRef(
                item: order.items[i],
                subId: order.id,
                subName: order.providerName,
                originalIndex: i,
                locked: false,
              ),
            );
          }
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تعديل الطلب',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'يمكنك حذف العناصر أو تقليل الكمية وإضافة أصناف جديدة.',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              for (final entry in rows)
                Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: ListTile(
                    title: Text(entry.item.name),
                    subtitle: Text(
                      '${entry.item.quantity}x • ${(entry.item.price * entry.item.quantity).toStringAsFixed(0)} ج.م${entry.subName != null ? ' (${entry.subName})' : ''}',
                    ),
                    trailing: entry.locked
                        ? const Text('غير قابل للتعديل')
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (entry.item.quantity > 1)
                                IconButton(
                                  tooltip: 'حذف قطعة واحدة',
                                  onPressed: () {
                                    Navigator.of(sheetCtx).pop();
                                    _removeItem(
                                      order,
                                      itemIndex: entry.originalIndex,
                                      bookingId: entry.subId,
                                      quantityToRemove: 1,
                                    );
                                  },
                                  icon: const Icon(
                                    LucideIcons.minus,
                                    color: AppColors.secondary,
                                  ),
                                ),
                              IconButton(
                                tooltip: 'حذف الصنف',
                                onPressed: () {
                                  Navigator.of(sheetCtx).pop();
                                  _removeItem(
                                    order,
                                    itemIndex: entry.originalIndex,
                                    bookingId: entry.subId,
                                  );
                                },
                                icon: const Icon(
                                  LucideIcons.trash2,
                                  color: AppColors.error,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              AppPrimaryButton(
                label: 'أضف منتجات للطلب',
                icon: LucideIcons.plus,
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  ref
                      .read(activeAddToOrderIdProvider.notifier)
                      .setOrderId(order.id);
                  context.go('/?addToOrderId=${Uri.encodeQueryComponent(order.id)}');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(trackedOrderProvider(widget.trackingId));

    return orderAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('تتبع طلبك')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('تتبع طلبك')),
        body: AppErrorState(
          title: 'تعذر تحميل الطلب',
          message: err is ApiException ? err.message : 'الطلب غير موجود',
          onRetry: () => ref.invalidate(trackedOrderProvider(widget.trackingId)),
        ),
      ),
      data: (order) {
        final syncKey =
            '${order.id}|${order.status}|${order.remainingModifySeconds()}|${order.activeCourierId ?? ''}|${order.halanOrderId ?? ''}';
        if (_lastSyncedOrderKey != syncKey) {
          _lastSyncedOrderKey = syncKey;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _syncTimersForOrder(order);
            _syncTrackingRooms(order);
          });
        }
        if (order.isMaintenanceOrder) {
          return _buildMaintenanceScaffold(context, order);
        }
        return _buildDeliveryScaffold(context, order);
      },
    );
  }

  Widget _buildMaintenanceScaffold(
    BuildContext context,
    TrackedOrderModel order,
  ) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final dateText = order.appointmentDate != null
        ? DateFormat('EEEE d MMMM • HH:mm', 'ar')
            .format(order.appointmentDate!.toLocal())
        : 'بانتظار تحديد الموعد';

    return Scaffold(
      appBar: AppBar(
        title: Text('طلب صيانة #${order.displayNumber}'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: () =>
                ref.invalidate(trackedOrderProvider(widget.trackingId)),
            icon: const Icon(LucideIcons.refreshCw, size: 18),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.warning.withValues(alpha: 0.16),
                  AppColors.secondary.withValues(alpha: 0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              children: [
                const Icon(
                  LucideIcons.clock,
                  color: AppColors.warning,
                  size: 46,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  order.status == 'confirmed'
                      ? 'تم تأكيد الموعد'
                      : 'في انتظار تأكيد الموعد',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  dateText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: qTheme.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('تفاصيل الخدمة', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  if (order.providerName != null)
                    _DetailRow(label: 'مقدم الخدمة', value: order.providerName!),
                  if (order.serviceName != null)
                    _DetailRow(label: 'الخدمة', value: order.serviceName!),
                  if (order.deliveryAddress != null)
                    _DetailRow(label: 'العنوان', value: order.deliveryAddress!),
                  if (order.notes != null)
                    _DetailRow(label: 'ملاحظات', value: order.notes!),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (order.status != 'cancelled' && order.status != 'delivered')
            Row(
              children: [
                Expanded(
                  child: AppPrimaryButton(
                    label: 'تأكيد الموعد',
                    icon: LucideIcons.circleCheck,
                    isLoading: _isMutating,
                    onPressed: () => _acceptAppointment(order),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: AppOutlineButton(
                    label: 'تغيير الموعد',
                    icon: LucideIcons.calendar,
                    onPressed: () => _rescheduleAppointment(order),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildDeliveryScaffold(BuildContext context, TrackedOrderModel order) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final stage = getTrackingStageInfo(order.status);
    final canModify = _remainingModifySecs > 0 && order.canModifyNow();
    final mapCenter = _courierLocation?.position ?? EnvConfig.newAssiutCenter;

    return Scaffold(
      appBar: AppBar(
        title: Text('تتبع الطلب #${order.displayNumber}'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: () =>
                ref.invalidate(trackedOrderProvider(widget.trackingId)),
            icon: const Icon(LucideIcons.refreshCw, size: 18),
          ),
        ],
      ),
      body: Stack(
        alignment: Alignment.topCenter,
        children: [
          RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(trackedOrderProvider(widget.trackingId));
              await ref.read(trackedOrderProvider(widget.trackingId).future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                110,
              ),
              children: [
                // Status Hero Card
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    gradient: AppColors.partnerHeaderGradient,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: stage.color,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusLg),
                        ),
                        child: Icon(stage.icon, color: Colors.white, size: 36),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        stage.label,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (stage.normalizedStatus != 'delivered' &&
                          stage.normalizedStatus != 'cancelled')
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                          ),
                          child: Text(
                            'تتبع مباشر',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.highlightDark,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // 5-Stage Progress Stepper
                if (stage.normalizedStatus != 'cancelled')
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('مراحل الطلب', style: theme.textTheme.titleMedium),
                          const SizedBox(height: AppSpacing.md),
                          for (final item in const [
                            (step: 1, label: 'تم استلام الطلب', icon: LucideIcons.package),
                            (step: 2, label: 'جاري التحضير', icon: LucideIcons.chefHat),
                            (step: 3, label: 'تم التحضير', icon: LucideIcons.store),
                            (step: 4, label: 'جاري التوصيل', icon: LucideIcons.truck),
                            (step: 5, label: 'تم التوصيل', icon: LucideIcons.circleCheck),
                          ])
                            _StepperRow(
                              label: item.label,
                              icon: item.icon,
                              isActive: stage.step >= item.step,
                              isCurrent: stage.step == item.step,
                              isLast: item.step == 5,
                            ),
                        ],
                      ),
                    ),
                  ),

                if (canModify) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.clock, color: AppColors.warning),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'يمكنك التعديل أو الإلغاء',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: AppColors.warningDarkText,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'متبقي ${_formatCountdown(_remainingModifySecs)} للتعديل',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _formatCountdown(_remainingModifySecs),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: AppColors.warningDarkText,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Live OSM Courier Map
                if (widget.showLiveMap) ...[
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Row(
                            children: [
                              const Icon(
                                LucideIcons.mapPin,
                                size: 16,
                                color: AppColors.violet,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'موقع التوصيل المباشر (أسيوط الجديدة)',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          height: 200,
                          child: FlutterMap(
                            mapController: _mapCtrl,
                            options: MapOptions(
                              initialCenter: mapCenter,
                              initialZoom: 14.2,
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: EnvConfig.osmTileUrl,
                                userAgentPackageName:
                                    EnvConfig.osmUserAgentPackageName,
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: mapCenter,
                                    width: 42,
                                    height: 42,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: _courierLocation != null
                                            ? AppColors.violet
                                            : AppColors.primaryLight,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 3,
                                        ),
                                      ),
                                      child: Icon(
                                        _courierLocation != null
                                            ? LucideIcons.truck
                                            : LucideIcons.mapPin,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.md),

                // Parent / Sub-Order Breakdown OR Standard Order Items
                if (order.isParent && order.subOrders.isNotEmpty) ...[
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'ملخص الطلب المجمع (${order.subOrders.length} متاجر)',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          _DetailRow(
                            label: 'مجموع المتاجر',
                            value: '${order.itemsTotal.toStringAsFixed(0)} ج.م',
                          ),
                          _DetailRow(
                            label: 'التوصيل',
                            value: order.deliveryFee > 0
                                ? '${order.deliveryFee.toStringAsFixed(0)} ج.م'
                                : 'يحدد من قبل المندوب',
                          ),
                          Divider(color: qTheme.cardBorder),
                          _DetailRow(
                            label: 'الإجمالي الكلي',
                            value: '${order.grandTotal.toStringAsFixed(0)} ج.م',
                            highlight: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'تفاصيل المتاجر (${order.subOrders.length})',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final sub in order.subOrders) ...[
                    _SubOrderCard(
                      sub: sub,
                      onCopyPayment: _copyText,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ] else ...[
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('تفاصيل الطلب', style: theme.textTheme.titleMedium),
                          const SizedBox(height: AppSpacing.sm),
                          for (final item in order.items)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.violet
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusSm,
                                      ),
                                    ),
                                    child: Text(
                                      '${item.quantity}x',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                        color: AppColors.violet,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (item.freeQuantity > 0)
                                          Text(
                                            '+ ${item.freeQuantity} هدية',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: AppColors.successDarkText,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${(item.price * item.quantity).toStringAsFixed(0)} ج.م',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: AppColors.successDarkText,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Divider(color: qTheme.cardBorder),
                          _DetailRow(
                            label: 'المجموع',
                            value: '${order.itemsTotal.toStringAsFixed(0)} ج.م',
                          ),
                          _DetailRow(
                            label: 'التوصيل',
                            value: order.deliveryFee > 0
                                ? '${order.deliveryFee.toStringAsFixed(0)} ج.م'
                                : 'يحدد من قبل المندوب',
                          ),
                          _DetailRow(
                            label: 'الإجمالي',
                            value: '${order.grandTotal.toStringAsFixed(0)} ج.م',
                            highlight: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // Courier Info & One-Tap Cash / InstaPay Copy
                if (order.courierName != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _CourierPaymentCard(
                    courierName: order.courierName!,
                    courierPhone: order.courierPhone,
                    cashNumber: order.courierCashNumber,
                    instapayAccount: order.courierInstapayAccount,
                    onCopy: _copyText,
                  ),
                ],

                // Maintenance Appointment Contact Phone Card
                if (order.isMaintenanceOrder &&
                    order.customerPhone != null &&
                    order.customerPhone!.isNotEmpty &&
                    (stage.normalizedStatus == 'confirmed' ||
                        stage.normalizedStatus == 'ready_for_pickup' ||
                        stage.normalizedStatus == 'delivered')) ...[
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            AppColors.success.withValues(alpha: 0.14),
                        child: const Icon(
                          LucideIcons.phoneCall,
                          color: AppColors.successDarkText,
                        ),
                      ),
                      title: const Text(
                        'رقم الهاتف للتواصل (طلب صيانة)',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        order.customerPhone!,
                        textDirection: TextDirection.ltr,
                      ),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          IconButton(
                            tooltip: 'اتصال',
                            onPressed: () => launchCustomerCall(
                              context,
                              order.customerPhone!,
                            ),
                            icon: const Icon(
                              LucideIcons.phone,
                              color: AppColors.successDarkText,
                            ),
                          ),
                          IconButton(
                            tooltip: 'نسخ الرقم',
                            onPressed: () =>
                                _copyText(order.customerPhone!, 'رقم الهاتف'),
                            icon: const Icon(LucideIcons.copy),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // Address & Notes
                if (order.deliveryAddress != null || order.notes != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'عنوان التوصيل والملاحظات',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          if (order.deliveryAddress != null)
                            _DetailRow(
                              label: 'العنوان',
                              value: order.deliveryAddress!,
                            ),
                          if (order.notes != null)
                            _DetailRow(
                              label: 'ملاحظات',
                              value: order.notes!.replaceAll('|', '\n'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ConfettiWidget(
            confettiController: _confettiCtrl,
            blastDirectionality: BlastDirectionality.explosive,
            shouldLoop: false,
            colors: const [
              AppColors.violet,
              AppColors.primaryLight,
              AppColors.success,
              AppColors.warning,
            ],
          ),
        ],
      ),
      bottomNavigationBar: canModify &&
              stage.normalizedStatus != 'cancelled' &&
              stage.normalizedStatus != 'delivered'
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _isMutating
                            ? null
                            : () {
                                ref
                                    .read(activeAddToOrderIdProvider.notifier)
                                    .setOrderId(order.id);
                                context.go(
                                  '/?addToOrderId=${Uri.encodeQueryComponent(order.id)}',
                                );
                              },
                        icon: const Icon(LucideIcons.plus, size: 17),
                        label: const Text('أضف للطلب'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed:
                            _isMutating ? null : () => _openEditItemsSheet(order),
                        icon: const Icon(LucideIcons.pencil, size: 16),
                        label: const Text('تعديل'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.error.withValues(alpha: 0.14),
                        foregroundColor: AppColors.error,
                        minimumSize: const Size(48, 48),
                      ),
                      tooltip: 'إلغاء الطلب',
                      onPressed: _isMutating ? null : () => _cancelOrder(order),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.isCurrent,
    required this.isLast,
  });

  final String label;
  final IconData icon;
  final bool isActive;
  final bool isCurrent;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final circleColor = isActive ? AppColors.violet : qTheme.elevatedSurface;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: circleColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isActive ? AppColors.violet : qTheme.cardBorder,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 16,
                  color: isActive ? Colors.white : qTheme.textMuted,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: isActive ? AppColors.violet : qTheme.cardBorder,
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: isActive ? AppColors.violet : qTheme.textMuted,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (isCurrent)
                    Text(
                      isLast ? 'تم توصيل طلبك بنجاح!' : 'جاري الآن...',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isLast ? AppColors.success : qTheme.textSecondary,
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

class _SubOrderCard extends StatelessWidget {
  const _SubOrderCard({
    required this.sub,
    required this.onCopyPayment,
  });

  final TrackedSubOrder sub;
  final Future<void> Function(String value, String label) onCopyPayment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final subStage = getTrackingStageInfo(sub.status);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sub.providerName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'طلب فرعي #${sub.displayId ?? sub.id}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: qTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: subStage.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                  child: Text(
                    subStage.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: subStage.color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final item in sub.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${item.quantity}x ${item.name}'),
                    Text(
                      '${(item.price * item.quantity).toStringAsFixed(0)} ج.م',
                    ),
                  ],
                ),
              ),
            Divider(color: qTheme.cardBorder),
            _DetailRow(
              label: 'إجمالي المتجر',
              value: '${sub.computedPrice.toStringAsFixed(0)} ج.م',
              highlight: true,
            ),
            if (sub.courierName != null) ...[
              const SizedBox(height: AppSpacing.xs),
              _CourierPaymentCard(
                courierName: sub.courierName!,
                courierPhone: sub.courierPhone,
                cashNumber: sub.courierCashNumber,
                instapayAccount: sub.courierInstapayAccount,
                onCopy: onCopyPayment,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CourierPaymentCard extends StatelessWidget {
  const _CourierPaymentCard({
    required this.courierName,
    this.courierPhone,
    this.cashNumber,
    this.instapayAccount,
    required this.onCopy,
  });

  final String courierName;
  final String? courierPhone;
  final String? cashNumber;
  final String? instapayAccount;
  final Future<void> Function(String value, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.violet.withValues(alpha: 0.14),
                  child: const Icon(LucideIcons.truck, color: AppColors.violet),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الطيار / المندوب',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: qTheme.textMuted,
                        ),
                      ),
                      Text(
                        courierName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (courierPhone != null)
                        Text(
                          courierPhone!,
                          textDirection: TextDirection.ltr,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (courierPhone != null) ...[
                  IconButton(
                    tooltip: 'اتصال بالمندوب',
                    onPressed: () => launchCustomerCall(context, courierPhone!),
                    icon: const Icon(
                      LucideIcons.phone,
                      size: 18,
                      color: AppColors.successDarkText,
                    ),
                  ),
                  IconButton(
                    tooltip: 'نسخ رقم الهاتف',
                    onPressed: () => onCopy(courierPhone!, 'رقم هاتف المندوب'),
                    icon: const Icon(LucideIcons.copy, size: 18),
                  ),
                ],
              ],
            ),
            if (cashNumber != null || instapayAccount != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: AppColors.info.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'طرق الدفع المتاحة للمندوب:',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.infoDarkText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (cashNumber != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Expanded(
                            child: Text('محفظة إلكترونية (كاش):'),
                          ),
                          Text(
                            cashNumber!,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          IconButton(
                            tooltip: 'نسخ رقم المحفظة',
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                onCopy(cashNumber!, 'رقم المحفظة'),
                            icon: const Icon(LucideIcons.copy, size: 16),
                          ),
                        ],
                      ),
                    ],
                    if (instapayAccount != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Expanded(child: Text('حساب انستا باي:')),
                          Text(
                            instapayAccount!,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          IconButton(
                            tooltip: 'نسخ حساب انستا باي',
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                onCopy(instapayAccount!, 'حساب انستا باي'),
                            icon: const Icon(LucideIcons.copy, size: 16),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: qTheme.textSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: highlight
                  ? theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w900,
                    )
                  : theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditableItemRef {
  const _EditableItemRef({
    required this.item,
    required this.subId,
    required this.subName,
    required this.originalIndex,
    required this.locked,
  });

  final TrackedOrderItem item;
  final String? subId;
  final String? subName;
  final int originalIndex;
  final bool locked;
}
