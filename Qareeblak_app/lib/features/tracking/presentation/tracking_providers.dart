import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../data/tracking_repository.dart';
import '../domain/tracking_models.dart';

class CustomerOrdersNotifier extends AsyncNotifier<List<TrackedOrderModel>> {
  String? _manualPhone;

  @override
  Future<List<TrackedOrderModel>> build() async {
    final auth = ref.watch(
      authSessionProvider.select(
        (s) => (s.isInitialized, s.isAuthenticated, s.userId, s.phone),
      ),
    );
    if (!auth.$1) return const [];
    if (!auth.$2) {
      if (_manualPhone != null && _manualPhone!.isNotEmpty) {
        return ref
            .read(trackingRepositoryProvider)
            .getCustomerOrders(phone: _manualPhone);
      }
      return const [];
    }
    return ref.read(trackingRepositoryProvider).getCustomerOrders(
          userId: auth.$3,
          phone: auth.$4,
        );
  }

  Future<void> refresh() async {
    final session = ref.read(authSessionProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (!session.isAuthenticated) {
        if (_manualPhone != null && _manualPhone!.isNotEmpty) {
          return ref
              .read(trackingRepositoryProvider)
              .getCustomerOrders(phone: _manualPhone);
        }
        return const [];
      }
      return ref.read(trackingRepositoryProvider).getCustomerOrders(
            userId: session.userId,
            phone: session.phone,
          );
    });
  }

  Future<void> lookupByPhone(String phone) async {
    _manualPhone = phone.trim();
    if (_manualPhone!.isEmpty) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref
          .read(trackingRepositoryProvider)
          .getCustomerOrders(phone: _manualPhone),
    );
  }
}

final customerOrdersProvider =
    AsyncNotifierProvider<CustomerOrdersNotifier, List<TrackedOrderModel>>(
  CustomerOrdersNotifier.new,
);

final trackedOrderProvider =
    FutureProvider.autoDispose.family<TrackedOrderModel, String>((ref, id) {
  return ref.read(trackingRepositoryProvider).getOrderDetail(id);
});
