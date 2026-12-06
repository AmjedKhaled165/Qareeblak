import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/network/api_exceptions.dart';
import '../../wheel/presentation/wheel_providers.dart';
import '../data/cart_bookings_repository.dart';
import '../domain/cart_models.dart';

const String _kCartStorageKey = 'qareeblak_cart';

@immutable
class CartState {
  const CartState({
    this.items = const [],
    this.infoCartByOrder = const {},
    this.isSubmitting = false,
  });

  final List<CartItemModel> items;
  final Map<String, List<InfoCartItemModel>> infoCartByOrder;
  final bool isSubmitting;

  int get totalItemCount =>
      items.fold<int>(0, (sum, item) => sum + item.quantity);

  double get totalAmount =>
      items.fold<double>(0.0, (sum, item) => sum + item.lineTotal);

  Set<String> get providerIds => items.map((e) => e.providerId).toSet();

  Map<String, List<CartItemModel>> get groupedByProvider {
    final map = <String, List<CartItemModel>>{};
    for (final item in items) {
      map.putIfAbsent(item.providerId, () => <CartItemModel>[]).add(item);
    }
    return map;
  }

  int quantityFor(String providerId, String serviceId) {
    for (final item in items) {
      if (item.providerId == providerId && item.id == serviceId) {
        return item.quantity;
      }
    }
    return 0;
  }

  int totalCountForProvider(String providerId) {
    var count = 0;
    for (final item in items) {
      if (item.providerId == providerId) count += item.quantity;
    }
    return count;
  }

  double totalPriceForProvider(String providerId) {
    var total = 0.0;
    for (final item in items) {
      if (item.providerId == providerId) total += item.lineTotal;
    }
    return total;
  }

  List<InfoCartItemModel> infoCartItemsFor(String orderId) =>
      infoCartByOrder[orderId] ?? const [];

  double infoCartTotalFor(String orderId) =>
      infoCartItemsFor(orderId).fold<double>(0.0, (s, i) => s + i.lineTotal);

  CartState copyWith({
    List<CartItemModel>? items,
    Map<String, List<InfoCartItemModel>>? infoCartByOrder,
    bool? isSubmitting,
  }) {
    return CartState(
      items: items ?? this.items,
      infoCartByOrder: infoCartByOrder ?? this.infoCartByOrder,
      isSubmitting: isSubmitting ?? this.isSubmitting,
    );
  }
}

class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() {
    Future.microtask(_loadFromPrefs);
    return const CartState();
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCartStorageKey);
      if (raw == null || raw.trim().isEmpty) return;

      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final loaded = decoded
          .whereType<Map>()
          .map((e) => CartItemModel.fromJson(Map<String, dynamic>.from(e)))
          .where((item) => item.id.isNotEmpty && item.providerId.isNotEmpty)
          .toList();

      if (loaded.isNotEmpty) {
        state = state.copyWith(items: loaded);
      }
    } catch (_) {
      // Ignore storage or parse errors silently so UI/tests never crash.
    }
  }

  Future<void> _persistItems(List<CartItemModel> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kCartStorageKey,
        jsonEncode(items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Ignore storage failures cleanly.
    }
  }

  Future<void> reloadForTesting() => _loadFromPrefs();

  void addItem(CartItemModel item) {
    final idx = state.items.indexWhere(
      (i) => i.id == item.id && i.providerId == item.providerId,
    );
    final next = List<CartItemModel>.from(state.items);
    if (idx >= 0) {
      next[idx] = next[idx].copyWith(
        quantity: next[idx].quantity + (item.quantity > 0 ? item.quantity : 1),
      );
    } else {
      next.add(item);
    }
    state = state.copyWith(items: next);
    _persistItems(next);
  }

  void increment(String providerId, String itemId) {
    final idx = state.items.indexWhere(
      (i) => i.id == itemId && i.providerId == providerId,
    );
    if (idx < 0) return;
    final next = List<CartItemModel>.from(state.items);
    next[idx] = next[idx].copyWith(quantity: next[idx].quantity + 1);
    state = state.copyWith(items: next);
    _persistItems(next);
  }

  void decrement(String providerId, String itemId) {
    final idx = state.items.indexWhere(
      (i) => i.id == itemId && i.providerId == providerId,
    );
    if (idx < 0) return;
    final current = state.items[idx];
    if (current.quantity <= 1) {
      removeItem(providerId, itemId);
      return;
    }
    final next = List<CartItemModel>.from(state.items);
    next[idx] = current.copyWith(quantity: current.quantity - 1);
    state = state.copyWith(items: next);
    _persistItems(next);
  }

  void updateQuantity(String providerId, String itemId, int quantity) {
    if (quantity <= 0) {
      removeItem(providerId, itemId);
      return;
    }
    final idx = state.items.indexWhere(
      (i) => i.id == itemId && i.providerId == providerId,
    );
    if (idx < 0) return;
    final next = List<CartItemModel>.from(state.items);
    next[idx] = next[idx].copyWith(quantity: quantity);
    state = state.copyWith(items: next);
    _persistItems(next);
  }

  void removeItem(String providerId, String itemId) {
    final next = state.items
        .where((i) => !(i.id == itemId && i.providerId == providerId))
        .toList();
    state = state.copyWith(items: next);
    _persistItems(next);
  }

  void clearCart() {
    state = state.copyWith(items: const []);
    _persistItems(const []);
  }

  // ---------------------------------------------------------------------------
  // InfoCart mode (appending items to an active delivery order)
  // ---------------------------------------------------------------------------

  void addToInfoCart(String orderId, InfoCartItemModel item) {
    final updated = Map<String, List<InfoCartItemModel>>.from(
      state.infoCartByOrder,
    );
    final list = List<InfoCartItemModel>.from(updated[orderId] ?? const []);
    list.add(item);
    updated[orderId] = list;
    state = state.copyWith(infoCartByOrder: updated);
  }

  void removeFromInfoCart(String orderId, int index) {
    final current = state.infoCartByOrder[orderId];
    if (current == null || index < 0 || index >= current.length) return;
    final updated = Map<String, List<InfoCartItemModel>>.from(
      state.infoCartByOrder,
    );
    final list = List<InfoCartItemModel>.from(current)..removeAt(index);
    if (list.isEmpty) {
      updated.remove(orderId);
    } else {
      updated[orderId] = list;
    }
    state = state.copyWith(infoCartByOrder: updated);
  }

  void clearInfoCart(String orderId) {
    final updated = Map<String, List<InfoCartItemModel>>.from(
      state.infoCartByOrder,
    )..remove(orderId);
    state = state.copyWith(infoCartByOrder: updated);
  }

  Future<bool> submitInfoCart(String orderId, {String? providerId}) async {
    final items = state.infoCartItemsFor(orderId);
    if (items.isEmpty) return false;

    state = state.copyWith(isSubmitting: true);
    try {
      final ok = await ref.read(cartBookingsRepositoryProvider).submitInfoCartBulk(
            orderId: orderId,
            items: items,
            providerId: providerId ?? items.first.providerId,
          );
      if (ok) {
        clearInfoCart(orderId);
      }
      return ok;
    } finally {
      state = state.copyWith(isSubmitting: false);
    }
  }

  // ---------------------------------------------------------------------------
  // 2-Step Checkout with Wheel Prize & Idempotency-Key
  // ---------------------------------------------------------------------------

  Future<CheckoutResult> checkout({
    required String area,
    required String details,
    required String phone,
    int? userPrizeId,
  }) async {
    if (state.items.isEmpty) {
      throw const ApiException(message: 'السلة فارغة');
    }

    final session = ref.read(authSessionProvider);
    final idempotencyKey =
        'chk_${session.userId ?? 'anon'}_${DateTime.now().microsecondsSinceEpoch}';

    state = state.copyWith(isSubmitting: true);
    try {
      final result = await ref.read(cartBookingsRepositoryProvider).checkout(
            userId: session.userId,
            items: state.items,
            area: area,
            details: details,
            phone: phone,
            userPrizeId: userPrizeId,
            idempotencyKey: idempotencyKey,
          );
      clearCart();
      if (userPrizeId != null) {
        Future.microtask(() => ref.read(myPrizesProvider.notifier).refresh());
      }
      return result;
    } finally {
      state = state.copyWith(isSubmitting: false);
    }
  }
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);
