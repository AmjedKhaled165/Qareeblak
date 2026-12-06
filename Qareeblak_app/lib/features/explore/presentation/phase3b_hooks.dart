import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_toast.dart';
import '../../auth/presentation/widgets/auth_guard_modal.dart';
import '../../cart/domain/cart_models.dart';
import '../../cart/presentation/cart_provider.dart';
import '../../cart/presentation/widgets/booking_modals/booking_modal.dart';
import '../../cart/presentation/widgets/booking_modals/doctor_booking_modal.dart';
import '../../cart/presentation/widgets/booking_modals/maintenance_booking_modal.dart';
import '../../cart/presentation/widgets/booking_modals/playgrounds_booking_modal.dart';
import '../../chat/presentation/customer_consultation_chat_screen.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../domain/discovery_models.dart';

/// Booking modal variants introduced in Phase 3B.
enum BookingModalKind { maintenance, doctor, playground, general }

/// Typed action hooks connecting storefronts & verticals to persistent Cart,
/// InfoCart, category-specific Booking Modals (Phase 3B), and Consultation Chat (Phase 4).
class StorefrontActionHooks {
  StorefrontActionHooks(this._ref);

  final Ref _ref;

  void addToCart(
    BuildContext context,
    ProviderModel provider,
    ServiceItemModel service, {
    int delta = 1,
  }) {
    final notifier = _ref.read(cartProvider.notifier);
    if (delta >= 0) {
      notifier.addItem(
        CartItemModel(
          id: service.id,
          providerId: provider.id,
          providerName: provider.name,
          name: service.name,
          price: service.price,
          quantity: delta == 0 ? 1 : delta,
          image: service.image,
          offer: service.offer,
        ),
      );
      AppToast.success('تمت إضافة "${service.name}" للسلة');
    } else {
      for (var i = 0; i < delta.abs(); i++) {
        notifier.decrement(provider.id, service.id);
      }
    }
  }

  Future<void> addToExistingOrder(
    BuildContext context,
    String orderId,
    ProviderModel provider,
    ServiceItemModel service,
  ) async {
    final notifier = _ref.read(cartProvider.notifier);
    final existingItems = _ref.read(cartProvider).infoCartItemsFor(orderId);

    // 1. Check store mismatch against active InfoCart items for this order
    if (existingItems.isNotEmpty &&
        existingItems.first.providerId != provider.id) {
      final confirmReplace = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('لا يمكن الإضافة من متجر مختلف'),
          content: Text(
            'سلة الإضافة للطلب #$orderId تحتوي حالياً على أصناف من "${existingItems.first.providerName}". هل تريد استبدالها بأصناف من "${provider.name}"؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('استبدال وإضافة'),
            ),
          ],
        ),
      );
      if (confirmReplace != true || !context.mounted) return;
      notifier.clearInfoCart(orderId);
    } else {
      // 2. Check store mismatch against cached tracked order when available
      final trackedAsync = _ref.read(trackedOrderProvider(orderId));
      final tracked = trackedAsync.value;
      if (tracked != null &&
          !tracked.isParent &&
          tracked.providerId != null &&
          tracked.providerId!.isNotEmpty &&
          tracked.providerId != provider.id) {
        AppToast.error(
          'لا يمكن الإضافة من "${provider.name}" لطلب خاص بـ "${tracked.providerName ?? 'متجر آخر'}"',
        );
        return;
      }
    }

    notifier.addToInfoCart(
      orderId,
      InfoCartItemModel(
        id: service.id,
        providerId: provider.id,
        providerName: provider.name,
        name: service.name,
        price: service.effectivePrice,
        quantity: 1,
      ),
    );
    AppToast.success('تمت إضافة "${service.name}" إلى طلب الإلحاق #$orderId');
  }

  void openBookingModal(
    BuildContext context,
    ProviderModel provider, {
    ServiceItemModel? service,
    required BookingModalKind kind,
    VoidCallback? onBookingComplete,
  }) {
    final session = _ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      AuthGuardModal.show(
        context,
        onLogin: () => context.push(AppRoutes.loginUser),
      );
      return;
    }

    switch (kind) {
      case BookingModalKind.maintenance:
        MaintenanceBookingModal.show(
          context,
          provider: provider,
          serviceName: service?.name,
        );
      case BookingModalKind.doctor:
        DoctorBookingModal.show(
          context,
          provider: provider,
          serviceName: service?.name,
        );
      case BookingModalKind.playground:
        PlaygroundsBookingModal.show(
          context,
          provider: provider,
          serviceName: service?.name,
          onBookingComplete: onBookingComplete,
        );
      case BookingModalKind.general:
        BookingModal.show(
          context,
          provider: provider,
          service: service,
        );
    }
  }

  void openConsultationChat(
    BuildContext context,
    ProviderModel provider, {
    bool isPharmacy = false,
    bool openPrescriptionPicker = false,
  }) {
    final session = _ref.read(authSessionProvider);
    if (!session.isAuthenticated || session.isGuest) {
      AuthGuardModal.show(
        context,
        onLogin: () => context.push(AppRoutes.loginUser),
      );
      return;
    }

    final lowerCategory = provider.category.toLowerCase();
    final isCarService = lowerCategory.contains('سيار') ||
        lowerCategory.contains('توصيل') ||
        lowerCategory.contains('نقل') ||
        lowerCategory.contains('car');

    CustomerConsultationChatScreen.show(
      context,
      providerId: provider.id,
      providerName: provider.name,
      providerCategory: provider.category,
      isCarService: isCarService,
      openPrescriptionPicker: openPrescriptionPicker || isPharmacy && openPrescriptionPicker,
    );
  }
}

final storefrontActionsProvider = Provider<StorefrontActionHooks>((ref) {
  return StorefrontActionHooks(ref);
});
