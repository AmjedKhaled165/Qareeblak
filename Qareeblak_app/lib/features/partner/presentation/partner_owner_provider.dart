import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/partner_repository.dart';
import '../domain/partner_models.dart';

/// State container for Partner Owner Dashboard (`/partner/owner`).
@immutable
class PartnerOwnerState {
  const PartnerOwnerState({
    this.period = PartnerPeriodFilter.month,
    this.customDate,
    this.users = const [],
    this.orders = const [],
    this.products = const [],
    this.sessions = const [],
    this.ordersPage = 1,
    this.ordersTotalPages = 1,
    this.ordersTotal = 0,
    this.isLoading = false,
    this.isMutating = false,
    this.errorMessage,
  });

  final PartnerPeriodFilter period;
  final DateTime? customDate;
  final List<HalanUserModel> users;
  final List<HalanOrderModel> orders;
  final List<HalanProductModel> products;
  final List<CourierSessionModel> sessions;
  final int ordersPage;
  final int ordersTotalPages;
  final int ordersTotal;
  final bool isLoading;
  final bool isMutating;
  final String? errorMessage;

  List<HalanUserModel> get supervisors =>
      users.where((u) => u.isSupervisor).toList();

  List<HalanUserModel> get couriers =>
      users.where((u) => u.isCourier).toList();

  List<HalanOrderModel> get filteredOrdersForPeriod => orders
      .where(
        (o) => isDateInPartnerPeriod(
          o.createdAt,
          period,
          customDate: customDate,
        ),
      )
      .toList();

  PartnerAnalyticsSummary get analytics => PartnerAnalyticsSummary.compute(
        users: users,
        orders: orders,
        period: period,
        customDate: customDate,
      );

  PartnerOwnerState copyWith({
    PartnerPeriodFilter? period,
    DateTime? customDate,
    bool clearCustomDate = false,
    List<HalanUserModel>? users,
    List<HalanOrderModel>? orders,
    List<HalanProductModel>? products,
    List<CourierSessionModel>? sessions,
    int? ordersPage,
    int? ordersTotalPages,
    int? ordersTotal,
    bool? isLoading,
    bool? isMutating,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PartnerOwnerState(
      period: period ?? this.period,
      customDate: clearCustomDate ? null : (customDate ?? this.customDate),
      users: users ?? this.users,
      orders: orders ?? this.orders,
      products: products ?? this.products,
      sessions: sessions ?? this.sessions,
      ordersPage: ordersPage ?? this.ordersPage,
      ordersTotalPages: ordersTotalPages ?? this.ordersTotalPages,
      ordersTotal: ordersTotal ?? this.ordersTotal,
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages Owner Dashboard overview analytics, orders meta/courier edits,
/// team member CRUD & daily sessions, and shared catalog products.
class PartnerOwnerNotifier extends Notifier<PartnerOwnerState> {
  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;

  @override
  PartnerOwnerState build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    final auth = ref.watch(
      authSessionProvider.select((s) => (s.isAuthenticated, s.role, s.userId)),
    );
    final socket = ref.read(socketServiceProvider);

    void reload(_) {
      if (_isAlive(generation)) refreshAll(silent: true);
    }

    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
      socket.off('new_booking', reload);
      socket.off('new-booking', reload);
      socket.off('order-updated', reload);
      socket.off('order_updated', reload);
      socket.off('order-status-changed', reload);
      socket.off('driver-status-changed', reload);
      socket.off('driver-courier-status-changed', reload);
    });

    if (!auth.$1) {
      return const PartnerOwnerState();
    }

    socket.on('new_booking', reload);
    socket.on('new-booking', reload);
    socket.on('order-updated', reload);
    socket.on('order_updated', reload);
    socket.on('order-status-changed', reload);
    socket.on('driver-status-changed', reload);
    socket.on('driver-courier-status-changed', reload);
    Future.microtask(refreshAll);
    return const PartnerOwnerState(isLoading: true);
  }

  void setPeriod(PartnerPeriodFilter period) {
    state = state.copyWith(period: period);
  }

  void setCustomDate(DateTime date) {
    state = state.copyWith(
      period: PartnerPeriodFilter.custom,
      customDate: date,
    );
  }

  Future<void> refreshAll({bool silent = false}) async {
    final generation = _lifecycleGeneration;
    if (!silent) {
      state = state.copyWith(isLoading: true, clearError: true);
    }

    final repo = ref.read(partnerRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getUsers(),
        repo.getOrdersPage(page: state.ordersPage, limit: 50),
        repo.getProducts().catchError((_) => const <HalanProductModel>[]),
        repo.getDailySessions().catchError((_) => const <CourierSessionModel>[]),
      ]);
      if (!_isAlive(generation)) return;
      final pageResult = results[1] as HalanOrdersPage;
      state = state.copyWith(
        users: results[0] as List<HalanUserModel>,
        orders: pageResult.orders,
        ordersPage: pageResult.page,
        ordersTotalPages: pageResult.totalPages,
        ordersTotal: pageResult.total,
        products: results[2] as List<HalanProductModel>,
        sessions: results[3] as List<CourierSessionModel>,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل بيانات لوحة المالك',
      );
    }
  }

  Future<void> fetchOrdersPage({
    required int page,
    String? status,
    String? source,
    String? courierId,
    String? supervisorId,
  }) async {
    final generation = _lifecycleGeneration;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final pageResult = await ref.read(partnerRepositoryProvider).getOrdersPage(
            page: page < 1 ? 1 : page,
            limit: 50,
            status: status,
            source: source,
            courierId: courierId,
            supervisorId: supervisorId,
          );
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        orders: pageResult.orders,
        ordersPage: pageResult.page,
        ordersTotalPages: pageResult.totalPages,
        ordersTotal: pageResult.total,
        isLoading: false,
      );
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(isLoading: false);
      AppToast.error('تعذر تحميل صفحة الطلبات');
    }
  }

  Future<bool> updateOrderMeta(
    String orderId, {
    String? supervisorId,
    String? source,
  }) async {
    final generation = _lifecycleGeneration;
    state = state.copyWith(isMutating: true);
    try {
      final updated = await ref
          .read(partnerRepositoryProvider)
          .updateOrderMeta(orderId, supervisorId: supervisorId, source: source);
      if (!_isAlive(generation)) return true;

      if (updated != null) {
        final next = state.orders
            .map((o) => o.id == orderId ? updated : o)
            .toList();
        state = state.copyWith(orders: next, isMutating: false);
      } else {
        await refreshAll(silent: true);
        if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      }
      AppToast.success('تم تحديث بيانات الطلب');
      return true;
    } catch (e) {
      if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      AppToast.error(formatArabicError(e));
      return false;
    }
  }

  Future<bool> assignOrderCourier(String orderId, String courierId) async {
    final generation = _lifecycleGeneration;
    state = state.copyWith(isMutating: true);
    try {
      final updated = await ref
          .read(partnerRepositoryProvider)
          .assignOrderCourier(orderId, courierId: courierId);
      if (!_isAlive(generation)) return true;
      if (updated != null) {
        final next = state.orders
            .map((o) => o.id == orderId ? updated : o)
            .toList();
        state = state.copyWith(orders: next, isMutating: false);
      } else {
        await refreshAll(silent: true);
        if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      }
      AppToast.success('تم تعيين المندوب للطلب');
      return true;
    } catch (_) {
      if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      AppToast.error('تعذر تعيين المندوب');
      return false;
    }
  }

  Future<int> bulkAssignCourier(List<String> orderIds, String courierId) async {
    if (orderIds.isEmpty || courierId.trim().isEmpty) return 0;
    final generation = _lifecycleGeneration;
    state = state.copyWith(isMutating: true);
    final repo = ref.read(partnerRepositoryProvider);
    var successCount = 0;
    final updatedById = <String, HalanOrderModel>{};
    try {
      for (final orderId in orderIds) {
        try {
          final updated =
              await repo.assignOrderCourier(orderId, courierId: courierId);
          successCount++;
          if (updated != null) {
            updatedById[orderId] = updated;
          }
        } catch (_) {
          // Continue remaining selected orders so partial failures are tolerated.
        }
      }
      if (!_isAlive(generation)) return successCount;
      if (updatedById.isNotEmpty && updatedById.length == orderIds.length) {
        final next =
            state.orders.map((o) => updatedById[o.id] ?? o).toList();
        state = state.copyWith(orders: next, isMutating: false);
      } else {
        await refreshAll(silent: true);
        if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      }
      if (successCount > 0) {
        AppToast.success('تم تعيين المندوب لـ $successCount طلبات');
      } else {
        AppToast.error('تعذر تعيين المندوب للطلبات المحددة');
      }
      return successCount;
    } catch (_) {
      if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      AppToast.error('تعذر تنفيذ التعيين الجماعي');
      return successCount;
    }
  }

  Future<bool> registerTeamMember({
    required String name,
    required String username,
    String? email,
    String? phone,
    required String password,
    required String role,
    String? supervisorId,
  }) async {
    final generation = _lifecycleGeneration;
    state = state.copyWith(isMutating: true);
    try {
      await ref.read(partnerRepositoryProvider).registerMember(
            name: name,
            username: username,
            email: email,
            phone: phone,
            password: password,
            role: role,
            supervisorId: supervisorId,
          );
      if (!_isAlive(generation)) return true;
      await refreshAll(silent: true);
      if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      AppToast.success(
        role == 'supervisor'
            ? 'تمت إضافة المشرف بنجاح'
            : 'تمت إضافة المندوب بنجاح',
      );
      return true;
    } catch (e) {
      if (_isAlive(generation)) state = state.copyWith(isMutating: false);
      AppToast.error(formatArabicError(e));
      return false;
    }
  }

  Future<bool> toggleCourierSupervisorAssignment({
    required String courierId,
    required String supervisorId,
    required bool assign,
  }) async {
    final generation = _lifecycleGeneration;
    try {
      await ref.read(partnerRepositoryProvider).assignCourier(
            userId: courierId,
            supervisorId: supervisorId,
            action: assign ? 'add' : 'remove',
          );
      if (!_isAlive(generation)) return true;

      final nextUsers = state.users.map((u) {
        if (u.id != courierId) return u;
        final updatedSups = List<String>.from(u.supervisorIds);
        if (assign && !updatedSups.contains(supervisorId)) {
          updatedSups.add(supervisorId);
        } else if (!assign) {
          updatedSups.remove(supervisorId);
        }
        return u.copyWith(supervisorIds: updatedSups);
      }).toList();
      state = state.copyWith(users: nextUsers);
      AppToast.success('تم تحديث ربط المندوب بالمشرف');
      return true;
    } catch (_) {
      AppToast.error('تعذر تحديث تعيين المندوب');
      return false;
    }
  }

  Future<void> toggleUserAvailability(String userId, bool nextAvailable) async {
    final generation = _lifecycleGeneration;
    final prev = state.users;
    state = state.copyWith(
      users: prev
          .map((u) => u.id == userId ? u.copyWith(isAvailable: nextAvailable) : u)
          .toList(),
    );
    try {
      await ref
          .read(partnerRepositoryProvider)
          .updateAvailability(userId, nextAvailable);
    } catch (_) {
      if (_isAlive(generation)) state = state.copyWith(users: prev);
      AppToast.error('تعذر تحديث حالة التوفر');
    }
  }

  Future<bool> deleteTeamMember(String userId) async {
    final generation = _lifecycleGeneration;
    try {
      await ref.read(partnerRepositoryProvider).deleteUser(userId);
      if (!_isAlive(generation)) return true;
      state = state.copyWith(
        users: state.users.where((u) => u.id != userId).toList(),
      );
      AppToast.success('تم حذف العضو بنجاح');
      return true;
    } catch (_) {
      AppToast.error('فشل حذف العضو');
      return false;
    }
  }

  Future<void> startCourierSession() async {
    final generation = _lifecycleGeneration;
    try {
      await ref.read(partnerRepositoryProvider).startDailySession();
      final sessions =
          await ref.read(partnerRepositoryProvider).getDailySessions();
      if (_isAlive(generation)) state = state.copyWith(sessions: sessions);
      AppToast.success('تم تسجيل الجلسة وتحديث القائمة');
    } catch (_) {
      AppToast.error('تعذر بدء الجلسة');
    }
  }

  Future<bool> addProduct(String name) async {
    if (name.trim().isEmpty) return false;
    final generation = _lifecycleGeneration;
    try {
      final created =
          await ref.read(partnerRepositoryProvider).createProduct(name);
      if (!_isAlive(generation)) return true;
      state = state.copyWith(products: [created, ...state.products]);
      AppToast.success('تمت إضافة المنتج بنجاح');
      return true;
    } catch (e) {
      AppToast.error(formatArabicError(e));
      return false;
    }
  }

  Future<bool> deleteProduct(String id) async {
    final generation = _lifecycleGeneration;
    try {
      await ref.read(partnerRepositoryProvider).deleteProduct(id);
      if (!_isAlive(generation)) return true;
      state = state.copyWith(
        products: state.products.where((p) => p.id != id).toList(),
      );
      AppToast.success('تم حذف المنتج');
      return true;
    } catch (_) {
      AppToast.error('تعذر حذف المنتج');
      return false;
    }
  }
}

final partnerOwnerProvider =
    NotifierProvider<PartnerOwnerNotifier, PartnerOwnerState>(
  PartnerOwnerNotifier.new,
);
