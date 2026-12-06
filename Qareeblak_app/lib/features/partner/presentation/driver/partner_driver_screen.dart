import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/config/env_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/network/socket_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../notifications/presentation/widgets/notification_bell_button.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';
import '../providers/courier_tracking_provider.dart';
import '../widgets/contact_actions_helper.dart';

/// Courier / Driver Operations Dashboard (`/partner/driver`), matching
/// `src/app/partner/driver/page.tsx`. Usually wrapped inside [TrackingGuard].
class PartnerDriverScreen extends ConsumerStatefulWidget {
  const PartnerDriverScreen({super.key});

  @override
  ConsumerState<PartnerDriverScreen> createState() =>
      _PartnerDriverScreenState();
}

class _PartnerDriverScreenState extends ConsumerState<PartnerDriverScreen> {
  final _mapCtrl = MapController();
  SocketService? _socket;

  bool _isLoading = true;
  bool _isUpdatingStatus = false;
  bool _isMapView = false;
  bool _isAvailable = true;
  String _courierStatus = 'متاح';
  List<HalanOrderModel> _orders = const [];
  String? _selectedMapOrderId;
  final Set<String> _expandedPricingIds = <String>{};
  final Map<String, TextEditingController> _feeControllers = {};
  final Map<String, TextEditingController> _notesControllers = {};
  final Set<String> _busyOrderIds = <String>{};

  @override
  void initState() {
    super.initState();
    _initSocket();
    _loadDriverData();
  }

  void _initSocket() {
    final socket = ref.read(socketServiceProvider);
    _socket = socket;
    socket.on('order-assigned', _onOrderEvent);
    socket.on('order-published', _onOrderEvent);
    socket.on('order-updated', _onOrderEvent);
    socket.on('order_updated', _onOrderEvent);
    socket.on('order-status-changed', _onOrderEvent);
    socket.on('booking-updated', _onOrderEvent);
  }

  void _onOrderEvent(dynamic _) {
    if (!mounted) return;
    _loadDriverData(silent: true);
  }

  @override
  void dispose() {
    _socket?.off('order-assigned', _onOrderEvent);
    _socket?.off('order-published', _onOrderEvent);
    _socket?.off('order-updated', _onOrderEvent);
    _socket?.off('order_updated', _onOrderEvent);
    _socket?.off('order-status-changed', _onOrderEvent);
    _socket?.off('booking-updated', _onOrderEvent);
    _mapCtrl.dispose();
    for (final ctrl in _feeControllers.values) {
      ctrl.dispose();
    }
    for (final ctrl in _notesControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDriverData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    final session = ref.read(authSessionProvider);
    final repo = ref.read(partnerRepositoryProvider);
    final userId = session.userId ?? '';

    try {
      HalanUserModel? profile;
      if (userId.isNotEmpty) {
        try {
          profile = await repo.getUserById(userId);
        } catch (_) {}
      }

      final allOrders = await repo.getOrders();
      if (!mounted) return;

      final active = allOrders.where((order) {
        if (order.isDelivered || order.isCancelled) return false;
        final assignedToMe =
            (userId.isNotEmpty && order.matchesCourier(userId)) ||
                (profile != null &&
                    profile.id.isNotEmpty &&
                    order.matchesCourier(profile.id));
        return assignedToMe;
      }).toList();

      final assignedActiveIds = active
          .where(
            (order) =>
                (userId.isNotEmpty && order.matchesCourier(userId)) ||
                (profile != null &&
                    profile.id.isNotEmpty &&
                    order.matchesCourier(profile.id)),
          )
          .map((order) => order.id)
          .toList(growable: false);
      ref
          .read(courierTrackingProvider.notifier)
          .setActiveOrderIds(assignedActiveIds);

      for (final o in active) {
        _feeControllers.putIfAbsent(
          o.id,
          () => TextEditingController(
            text: o.deliveryFee > 0 ? o.deliveryFee.toStringAsFixed(0) : '',
          ),
        );
        _notesControllers.putIfAbsent(
          o.id,
          () => TextEditingController(text: o.notes ?? ''),
        );
      }

      setState(() {
        if (profile != null) {
          _isAvailable = profile.isAvailable;
          _courierStatus = profile.courierStatus;
        }
        _orders = active;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _changeCourierStatus(String newStatus) async {
    final userId = ref.read(authSessionProvider).userId;
    if (userId == null || userId.isEmpty) return;

    final prev = _courierStatus;
    setState(() {
      _courierStatus = newStatus;
      _isUpdatingStatus = true;
    });
    try {
      await ref.read(partnerRepositoryProvider).updateCourierStatus(
            userId,
            newStatus,
          );
    } catch (e) {
      if (!mounted) return;
      setState(() => _courierStatus = prev);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('فشل تحديث الحالة', e))),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingStatus = false);
    }
  }

  Future<void> _toggleAvailability(bool val) async {
    final userId = ref.read(authSessionProvider).userId;
    if (userId == null || userId.isEmpty) return;

    final prev = _isAvailable;
    setState(() => _isAvailable = val);
    try {
      await ref.read(partnerRepositoryProvider).updateAvailability(userId, val);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAvailable = prev);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('فشل تحديث التوافر', e))),
      );
    }
  }

  Future<void> _savePricing(HalanOrderModel order) async {
    final feeText = (_feeControllers[order.id]?.text ?? '').trim();
    final fee = double.tryParse(feeText);
    if (fee == null || fee < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال قيمة صحيحة لرسوم التوصيل')),
      );
      return;
    }

    final notesText = (_notesControllers[order.id]?.text ?? '').trim();
    setState(() => _busyOrderIds.add(order.id));
    try {
      final updated = await ref
          .read(partnerRepositoryProvider)
          .updateCourierPricing(
            order.id,
            deliveryFee: fee,
            notes: notesText.isEmpty ? null : notesText,
          );
      if (!mounted) return;
      setState(() {
        _expandedPricingIds.remove(order.id);
        if (updated != null) {
          _orders = _orders.map((o) => o.id == order.id ? updated : o).toList();
        } else {
          _orders = _orders
              .map(
                (o) => o.id == order.id
                    ? o.copyWith(deliveryFee: fee, notes: notesText)
                    : o,
              )
              .toList();
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ رسوم التوصيل والملاحظات')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر حفظ التسعير', e))),
      );
    } finally {
      if (mounted) setState(() => _busyOrderIds.remove(order.id));
    }
  }

  Future<void> _advanceOrder(
    HalanOrderModel order,
    CourierStatusAction action,
  ) async {
    if (action.blockedByProviders) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكن الاستلام قبل أن يقوم كل مقدم خدمة بتجهيز طلبه.',
          ),
        ),
      );
      return;
    }

    if (action.requiresDeliveryFee) {
      setState(() => _expandedPricingIds.add(order.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('سعر التوصيل مطلوب قبل إتمام تسليم الطلب.'),
        ),
      );
      return;
    }

    final repo = ref.read(partnerRepositoryProvider);
    final tracking = ref.read(courierTrackingProvider);
    final pos = tracking.effectivePosition;

    setState(() => _busyOrderIds.add(order.id));
    try {
      // Backend restricts assignOrderCourier (PATCH /assign-courier) to owners/supervisors;
      // couriers self-claim and advance status via PATCH /halan/orders/:id/status.
      await repo.updateOrderStatus(
        order.id,
        status: action.nextStatus,
        latitude: pos?.latitude,
        longitude: pos?.longitude,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تنفيذ: ${action.label}')),
      );
      await _loadDriverData(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر تحديث حالة الطلب', e))),
      );
    } finally {
      if (mounted) setState(() => _busyOrderIds.remove(order.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final sessionName = ref.watch(authSessionProvider.select((s) => s.name));
    final tracking = ref.watch(courierTrackingProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          sessionName != null && sessionName.isNotEmpty
              ? 'أهلاً $sessionName'
              : 'لوحة المندوب',
        ),
        actions: [
          const NotificationBellButton(),
          IconButton(
            tooltip: 'إحصائيات الأداء',
            icon: const Icon(LucideIcons.barChart3),
            onPressed: () => context.push(AppRoutes.partnerStats),
          ),
          IconButton(
            tooltip: 'كل الطلبات',
            icon: const Icon(LucideIcons.package),
            onPressed: () => context.push(AppRoutes.partnerOrders),
          ),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(LucideIcons.settings),
            onPressed: () => context.push(AppRoutes.partnerSettings),
          ),
        ],
      ),
      body: Column(
        children: [
          // Top Courier Status, Availability & Mode Controls
          Container(
            color: theme.cardColor,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    // Live GPS status pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (tracking.isTracking
                                ? AppColors.success
                                : AppColors.warning)
                            .withValues(alpha: 0.14),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.radio,
                            size: 13,
                            color: tracking.isTracking
                                ? AppColors.successDarkText
                                : AppColors.warning,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            tracking.isTracking ? 'GPS نشط' : 'GPS متوقف',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: tracking.isTracking
                                  ? AppColors.successDarkText
                                  : AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _isAvailable ? 'متاح للطلبات' : 'غير متاح',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: _isAvailable
                            ? AppColors.successDarkText
                            : qTheme.textMuted,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Switch(
                      value: _isAvailable,
                      onChanged: _toggleAvailability,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ...kCourierStatuses.map((status) {
                            final selected = _courierStatus == status;
                            return Padding(
                              padding: const EdgeInsetsDirectional.only(
                                end: AppSpacing.xs,
                              ),
                              child: ChoiceChip(
                                label: Text(status),
                                selected: selected,
                                onSelected: _isUpdatingStatus
                                    ? null
                                    : (_) => _changeCourierStatus(status),
                              ),
                            );
                          }),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              end: AppSpacing.xs,
                            ),
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              onPressed: () async {
                                await context.push(
                                  AppRoutes.partnerOrdersCreate,
                                );
                                if (mounted) {
                                  unawaited(_loadDriverData());
                                }
                              },
                              icon: const Icon(
                                LucideIcons.plusCircle,
                                size: 15,
                              ),
                              label: const Text('إضافة طلب خارجي'),
                            ),
                          ),
                        ],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    // List / Map Toggle
                    ToggleButtons(
                      isSelected: [!_isMapView, _isMapView],
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      constraints: const BoxConstraints(
                        minHeight: 36,
                        minWidth: 44,
                      ),
                      onPressed: (index) {
                        setState(() => _isMapView = index == 1);
                      },
                      children: const [
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(LucideIcons.list, size: 18),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(LucideIcons.map, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),

          // Main Content Area
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _isMapView
                    ? _buildMapView(context, tracking)
                    : _buildListView(context),
          ),
        ],
      ),
    );
  }

  Widget _buildListView(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    if (_orders.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadDriverData,
        child: ListView(
          children: [
            SizedBox(
              height: 340,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.bike,
                      size: 56,
                      color: qTheme.textMuted,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'لا توجد طلبات نشطة حالياً',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'اسحب للأسفل لتحديث قائمة الطلبات المسندة إليك',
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

    return RefreshIndicator(
      onRefresh: _loadDriverData,
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: _orders.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) => _buildOrderCard(_orders[index]),
      ),
    );
  }

  Widget _buildOrderCard(HalanOrderModel order) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final action = nextCourierOrderAction(order);
    final isBusy = _busyOrderIds.contains(order.id);
    final isPricingExpanded = _expandedPricingIds.contains(order.id);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        onTap: () => context.push(AppRoutes.partnerOrderDetailPath(order.id)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Order Header
              Row(
                children: [
                  Text(
                    '#${order.displayId}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.12),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                    child: Text(
                      order.arabicStatusLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.primaryLight,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${order.grandTotal.toStringAsFixed(0)} ج.م',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: AppColors.successDarkText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),

              // Customer & Contact
              Row(
                children: [
                  const Icon(LucideIcons.user, size: 15),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      order.customerName,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (order.customerPhone.isNotEmpty) ...[
                    IconButton(
                      tooltip: 'اتصال',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        LucideIcons.phone,
                        size: 18,
                        color: AppColors.primaryLight,
                      ),
                      onPressed: () =>
                          launchCustomerCall(context, order.customerPhone),
                    ),
                    IconButton(
                      tooltip: 'واتساب',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        LucideIcons.messageCircle,
                        size: 18,
                        color: AppColors.successDarkText,
                      ),
                      onPressed: () => launchCustomerWhatsApp(
                        context,
                        order.customerPhone,
                      ),
                    ),
                    IconButton(
                      tooltip: 'نسخ الرقم',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(LucideIcons.copy, size: 17),
                      onPressed: () =>
                          copyPhoneToClipboard(context, order.customerPhone),
                    ),
                  ],
                ],
              ),

              if (order.pickupAddress.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.store, size: 15, color: qTheme.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'الاستلام: ${order.pickupAddress}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.mapPin, size: 15, color: qTheme.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'التوصيل: ${order.deliveryAddress}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: qTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),

              if (order.subOrders.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: qTheme.elevatedSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: qTheme.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'الطلبات الفرعية (${order.subOrders.length})',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: qTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...order.subOrders.map(
                        (sub) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '• ${sub.providerName} (${sub.items.length} أصناف)',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              Text(
                                '${sub.price.toStringAsFixed(0)} ج.م · ${sub.arabicStatusLabel}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Text(
                    'رسوم التوصيل: ${order.deliveryFee.toStringAsFixed(0)} ج.م',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: order.deliveryFee > 0
                          ? qTheme.textSecondary
                          : AppColors.warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        if (isPricingExpanded) {
                          _expandedPricingIds.remove(order.id);
                        } else {
                          _expandedPricingIds.add(order.id);
                        }
                      });
                    },
                    icon: const Icon(LucideIcons.pencil, size: 14),
                    label: Text(
                      isPricingExpanded ? 'إخفاء التسعير' : 'تعديل التوصيل',
                    ),
                  ),
                ],
              ),

              // Inline Delivery Fee & Notes Editor
              if (isPricingExpanded) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: qTheme.elevatedSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: qTheme.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _feeControllers[order.id],
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'رسوم التوصيل (ج.م)',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextField(
                        controller: _notesControllers[order.id],
                        decoration: const InputDecoration(
                          labelText: 'ملاحظات المندوب',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: isBusy ? null : () => _savePricing(order),
                        icon: const Icon(LucideIcons.check, size: 16),
                        label: const Text('حفظ التسعير'),
                      ),
                    ],
                  ),
                ),
              ],

              if (action != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          backgroundColor: action.blockedByProviders
                              ? qTheme.textMuted
                              : AppColors.primaryLight,
                        ),
                        onPressed:
                            isBusy ? null : () => _advanceOrder(order, action),
                        icon: isBusy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(LucideIcons.arrowLeftCircle, size: 18),
                        label: Text(action.label),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMapView(BuildContext context, CourierTrackingState tracking) {
    final theme = Theme.of(context);
    final driverPoint =
        tracking.effectivePosition ?? EnvConfig.newAssiutCenter;

    final orderPins = <Marker>[];
    for (final order in _orders) {
      final LatLng? point = (order.deliveryLat != null &&
              order.deliveryLng != null)
          ? LatLng(order.deliveryLat!, order.deliveryLng!)
          : (order.pickupLat != null && order.pickupLng != null
              ? LatLng(order.pickupLat!, order.pickupLng!)
              : null);
      if (point == null) continue;
      final selected = _selectedMapOrderId == order.id;
      orderPins.add(
        Marker(
          point: point,
          width: 96,
          height: 54,
          child: GestureDetector(
            onTap: () => setState(() => _selectedMapOrderId = order.id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: selected ? AppColors.secondary : AppColors.primaryLight,
                borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Center(
                child: Text(
                  '#${order.displayId}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final selectedOrder = _selectedMapOrderId == null
        ? (_orders.isNotEmpty ? _orders.first : null)
        : _orders.where((o) => o.id == _selectedMapOrderId).firstOrNull;

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapCtrl,
          options: MapOptions(
            initialCenter: driverPoint,
            initialZoom: 14.2,
          ),
          children: [
            TileLayer(
              urlTemplate: EnvConfig.osmTileUrl,
              userAgentPackageName: EnvConfig.osmUserAgentPackageName,
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: driverPoint,
                  width: 36,
                  height: 36,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                    child: const Icon(
                      LucideIcons.navigation,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
                ...orderPins,
              ],
            ),
          ],
        ),
        if (selectedOrder != null)
          PositionedDirectional(
            start: AppSpacing.md,
            end: AppSpacing.md,
            bottom: AppSpacing.md,
            child: Card(
              child: ListTile(
                title: Text(
                  'طلب #${selectedOrder.displayId} • ${selectedOrder.customerName}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  '${selectedOrder.deliveryAddress} • ${selectedOrder.arabicStatusLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () => context.push(
                    AppRoutes.partnerOrderDetailPath(selectedOrder.id),
                  ),
                  child: const Text('التفاصيل'),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
