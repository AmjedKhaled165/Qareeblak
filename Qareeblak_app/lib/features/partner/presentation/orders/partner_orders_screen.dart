import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/auth/user_role.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/network/socket_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';

/// Partner Orders Operations Hub (`/partner/orders`) matching
/// `src/app/partner/orders/page.tsx`: 9 filter tabs, search,
/// long-press multi-select bulk courier assignment, and soft delete.
class PartnerOrdersScreen extends ConsumerStatefulWidget {
  const PartnerOrdersScreen({super.key});

  @override
  ConsumerState<PartnerOrdersScreen> createState() =>
      _PartnerOrdersScreenState();
}

class _PartnerOrdersScreenState extends ConsumerState<PartnerOrdersScreen> {
  final _searchCtrl = TextEditingController();
  SocketService? _socket;

  HalanOrderFilter _filter = HalanOrderFilter.all;
  String _searchQuery = '';
  bool _isLoading = true;
  bool _isAssigning = false;
  bool _isSelectionMode = false;

  List<HalanOrderModel> _orders = const [];
  List<HalanUserModel> _couriers = const [];
  final Set<String> _selectedIds = <String>{};

  @override
  void initState() {
    super.initState();
    _initSocket();
    _loadData();
  }

  void _initSocket() {
    final socket = ref.read(socketServiceProvider);
    _socket = socket;
    socket.on('order-assigned', _onOrderSocket);
    socket.on('order-published', _onOrderSocket);
    socket.on('order-updated', _onOrderSocket);
    socket.on('order_updated', _onOrderSocket);
    socket.on('order-status-changed', _onOrderSocket);
    socket.on('order-deleted', _onOrderSocket);
  }

  void _onOrderSocket(dynamic _) {
    if (!mounted) return;
    _loadData(silent: true);
  }

  @override
  void dispose() {
    _socket?.off('order-assigned', _onOrderSocket);
    _socket?.off('order-published', _onOrderSocket);
    _socket?.off('order-updated', _onOrderSocket);
    _socket?.off('order_updated', _onOrderSocket);
    _socket?.off('order-status-changed', _onOrderSocket);
    _socket?.off('order-deleted', _onOrderSocket);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    final repo = ref.read(partnerRepositoryProvider);
    final session = ref.read(authSessionProvider);
    final isCourier = session.role == UserRole.partnerCourier;

    try {
      final ordersFuture = repo.getOrders(
        status: _filter.backendStatusParam,
        courierId: isCourier ? session.userId : null,
      );
      final couriersFuture = isCourier
          ? Future.value(const <HalanUserModel>[])
          : repo.getUsers(role: 'courier');

      final results = await Future.wait([ordersFuture, couriersFuture]);
      if (!mounted) return;
      setState(() {
        _orders = results[0] as List<HalanOrderModel>;
        _couriers = results[1] as List<HalanUserModel>;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _selectFilter(HalanOrderFilter filter) {
    final prevBackend = _filter.backendStatusParam;
    setState(() {
      _filter = filter;
      _selectedIds.clear();
      _isSelectionMode = false;
    });
    if (prevBackend != filter.backendStatusParam ||
        filter.backendStatusParam != null) {
      _loadData();
    }
  }

  void _toggleSelection(String orderId) {
    setState(() {
      if (_selectedIds.contains(orderId)) {
        _selectedIds.remove(orderId);
        if (_selectedIds.isEmpty) {
          _isSelectionMode = false;
        }
      } else {
        _selectedIds.add(orderId);
        _isSelectionMode = true;
      }
    });
  }

  void _enterSelectionMode(String orderId) {
    setState(() {
      _isSelectionMode = true;
      _selectedIds.add(orderId);
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
  }

  Future<void> _openBulkAssignSheet() async {
    if (_selectedIds.isEmpty) return;
    if (_couriers.isEmpty) {
      try {
        _couriers = await ref
            .read(partnerRepositoryProvider)
            .getUsers(role: 'courier');
      } catch (_) {}
      if (!mounted) return;
    }

    final chosen = await showModalBottomSheet<HalanUserModel>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'تعيين مندوب لـ (${_selectedIds.length}) طلبات',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              const Divider(height: 1),
              if (_couriers.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Center(child: Text('لا يوجد مناديب متاحون')),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _couriers.length,
                    itemBuilder: (_, idx) {
                      final courier = _couriers[idx];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.primaryLight.withValues(alpha: 0.12),
                          child: const Icon(
                            LucideIcons.bike,
                            color: AppColors.primaryLight,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          courier.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(courier.courierStatus),
                        onTap: () => Navigator.of(ctx).pop(courier),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (chosen == null || !mounted) return;

    setState(() => _isAssigning = true);
    final repo = ref.read(partnerRepositoryProvider);
    final ids = _selectedIds.toList();
    try {
      for (final id in ids) {
        await repo.assignOrderCourier(id, courierId: chosen.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تعيين ${ids.length} طلبات إلى ${chosen.name}',
          ),
        ),
      );
      _exitSelectionMode();
      await _loadData(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('فشل التعيين الجماعي', e))),
      );
    } finally {
      if (mounted) setState(() => _isAssigning = false);
    }
  }

  Future<void> _confirmDelete(HalanOrderModel order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الطلب'),
        content: Text(
          'هل أنت متأكد من نقل الطلب #${order.displayId} إلى سلة الملغاة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 40),
              backgroundColor: AppColors.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(partnerRepositoryProvider).deleteOrder(order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم نقل الطلب إلى الملغاة')),
      );
      await _loadData(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر حذف الطلب', e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final session = ref.watch(authSessionProvider);
    final isCourier = session.role == UserRole.partnerCourier;
    final visibleOrders = filterHalanOrders(
      _orders,
      isCourier ? HalanOrderFilter.all : _filter,
      searchQuery: _searchQuery,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(isCourier ? 'طلباتي' : 'كل الطلبات'),
        actions: [
          if (_isSelectionMode)
            TextButton(
              onPressed: _exitSelectionMode,
              child: const Text('إلغاء التحديد'),
            ),
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(LucideIcons.refreshCw),
            onPressed: _loadData,
          ),
        ],
      ),
      floatingActionButton: (isCourier || _isSelectionMode)
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final created =
                    await context.push(AppRoutes.partnerOrdersCreate);
                if (created == true && mounted) {
                  _loadData();
                }
              },
              icon: const Icon(LucideIcons.plus),
              label: const Text('طلب جديد'),
            ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'بحث برقم الطلب، العميل، الهاتف أو العنوان...',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
              ),
            ),
          ),

          // 9-Tab Filter Strip (Owner / Supervisor only)
          if (!isCourier)
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                itemCount: HalanOrderFilter.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
                itemBuilder: (_, idx) {
                  final item = HalanOrderFilter.values[idx];
                  final selected = _filter == item;
                  return ChoiceChip(
                    label: Text(item.arabicLabel),
                    selected: selected,
                    onSelected: (_) => _selectFilter(item),
                  );
                },
              ),
            ),

          Divider(height: 1, color: qTheme.cardBorder),

          // Orders List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : visibleOrders.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.packageSearch,
                              size: 52,
                              color: qTheme.textMuted,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'لا توجد طلبات مطابقة',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadData,
                        child: ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            _isSelectionMode ? 96 : 84,
                          ),
                          itemCount: visibleOrders.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.xs),
                          itemBuilder: (context, idx) {
                            final order = visibleOrders[idx];
                            final selected = _selectedIds.contains(order.id);
                            return Card(
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppSpacing.radiusLg),
                                side: BorderSide(
                                  color: selected
                                      ? AppColors.primaryLight
                                      : qTheme.cardBorder,
                                  width: selected ? 2 : 1,
                                ),
                              ),
                              child: InkWell(
                                borderRadius:
                                    BorderRadius.circular(AppSpacing.radiusLg),
                                onLongPress: isCourier
                                    ? null
                                    : () => _enterSelectionMode(order.id),
                                onTap: () async {
                                  if (_isSelectionMode) {
                                    _toggleSelection(order.id);
                                    return;
                                  }
                                  final changed = await context.push(
                                    AppRoutes.partnerOrderDetailPath(order.id),
                                  );
                                  if (changed == true && mounted) {
                                    _loadData(silent: true);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          if (_isSelectionMode) ...[
                                            Checkbox(
                                              value: selected,
                                              onChanged: (_) =>
                                                  _toggleSelection(order.id),
                                            ),
                                          ],
                                          Text(
                                            '#${order.displayId}',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.xs),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryLight
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                AppSpacing.radiusPill,
                                              ),
                                            ),
                                            child: Text(
                                              order.arabicStatusLabel,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: AppColors.primaryLight,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            order.arabicSourceLabel,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: qTheme.textMuted,
                                            ),
                                          ),
                                          const Spacer(),
                                          if (!isCourier && !_isSelectionMode)
                                            IconButton(
                                              tooltip: 'حذف الطلب',
                                              visualDensity:
                                                  VisualDensity.compact,
                                              icon: const Icon(
                                                LucideIcons.trash2,
                                                size: 16,
                                                color: AppColors.error,
                                              ),
                                              onPressed: () =>
                                                  _confirmDelete(order),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${order.customerName} • ${order.customerPhone}',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        order.deliveryAddress,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: qTheme.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      Row(
                                        children: [
                                          Text(
                                            order.courierName != null &&
                                                    order
                                                        .courierName!.isNotEmpty
                                                ? 'المندوب: ${order.courierName}'
                                                : 'بانتظار تعيين مندوب',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: order.courierName != null
                                                  ? AppColors.primaryLight
                                                  : AppColors.warning,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '${order.grandTotal.toStringAsFixed(0)} ج.م',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w900,
                                              color: AppColors.successDarkText,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            DateFormat('HH:mm').format(
                                              order.createdAt.toLocal(),
                                            ),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: qTheme.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),

          // Multi-Select Floating Action Bar
          if (_isSelectionMode)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: theme.cardColor,
                border: Border(top: BorderSide(color: qTheme.cardBorder)),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Text(
                      'تم تحديد ${_selectedIds.length} طلب',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          for (final o in visibleOrders) {
                            _selectedIds.add(o.id);
                          }
                        });
                      },
                      child: const Text('تحديد الكل'),
                    ),
                    const Spacer(),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _isAssigning ? null : _openBulkAssignSheet,
                      icon: const Icon(LucideIcons.userCheck, size: 16),
                      label: Text(
                        _isAssigning ? 'جاري التعيين...' : 'تعيين مندوب',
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
