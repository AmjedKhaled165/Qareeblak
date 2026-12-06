import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../data/wheel_repository.dart';
import '../domain/wheel_models.dart';

/// Active wheel segments shown on `/wheel`.
final wheelPrizesProvider = FutureProvider<List<WheelPrizeModel>>((ref) async {
  try {
    final prizes = await ref.read(wheelRepositoryProvider).getPrizes();
    return prizes.isNotEmpty ? prizes : kFallbackWheelPrizes;
  } catch (_) {
    return kFallbackWheelPrizes;
  }
});

/// Active unused Wheel of Fortune prizes for the authenticated customer.
class MyPrizesNotifier extends AsyncNotifier<List<WheelPrizeModel>> {
  @override
  Future<List<WheelPrizeModel>> build() async {
    final auth = ref.watch(
      authSessionProvider.select(
        (s) => (s.isAuthenticated, s.isGuest, s.userId),
      ),
    );
    if (!auth.$1 || auth.$2) {
      return const [];
    }
    return ref.read(wheelRepositoryProvider).getMyPrizes();
  }

  Future<void> refresh() async {
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      state = const AsyncData([]);
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(wheelRepositoryProvider).getMyPrizes(),
    );
  }
}

final myPrizesProvider =
    AsyncNotifierProvider<MyPrizesNotifier, List<WheelPrizeModel>>(
  MyPrizesNotifier.new,
);
