import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/widgets/app_toast.dart';
import '../../chat/data/chat_repository.dart';
import '../../chat/domain/chat_models.dart';
import '../../explore/domain/category_utils.dart';
import '../../explore/domain/discovery_models.dart';
import '../data/provider_dashboard_repository.dart';
import '../domain/provider_dashboard_models.dart';

/// Complete Riverpod state for `/provider-dashboard`.
@immutable
class ProviderDashboardState {
  const ProviderDashboardState({
    this.provider,
    this.isLoading = false,
    this.isTogglingStatus = false,
    this.errorMessage,
    this.bookings = const [],
    this.bookingsLoading = false,
    this.bookingsLoadingMore = false,
    this.bookingsPage = 1,
    this.bookingsHasMore = false,
    this.bookingsNextLastId,
    this.optimisticStatuses = const {},
    this.services = const [],
    this.servicesLoading = false,
    this.consultations = const [],
    this.consultationsLoading = false,
    this.consultationsHasMore = false,
    this.consultationsLastId,
  });

  final ProviderModel? provider;
  final bool isLoading;
  final bool isTogglingStatus;
  final String? errorMessage;

  final List<ProviderBookingModel> bookings;
  final bool bookingsLoading;
  final bool bookingsLoadingMore;
  final int bookingsPage;
  final bool bookingsHasMore;
  final String? bookingsNextLastId;
  final Map<String, String> optimisticStatuses;

  final List<ServiceItemModel> services;
  final bool servicesLoading;

  final List<ConsultationModel> consultations;
  final bool consultationsLoading;
  final bool consultationsHasMore;
  final int? consultationsLastId;

  List<ServiceItemModel> get visibleServices =>
      services.where((s) => s.name != '__AVAILABILITY__').toList();

  ProviderAppointmentMode get appointmentMode =>
      resolveAppointmentMode(provider?.category);

  int get unreadChatsCount => consultations.fold<int>(
        0,
        (sum, c) => sum + c.unreadCount,
      );

  ProviderDashboardStats get stats => ProviderDashboardStats.compute(
        provider: provider,
        bookings: bookings,
        services: services,
        unreadChatsCount: unreadChatsCount,
      );

  String effectiveStatusFor(ProviderBookingModel booking) =>
      optimisticStatuses[booking.id] ?? booking.status;

  ProviderDashboardState copyWith({
    ProviderModel? provider,
    bool? isLoading,
    bool? isTogglingStatus,
    String? errorMessage,
    bool clearError = false,
    List<ProviderBookingModel>? bookings,
    bool? bookingsLoading,
    bool? bookingsLoadingMore,
    int? bookingsPage,
    bool? bookingsHasMore,
    String? bookingsNextLastId,
    Map<String, String>? optimisticStatuses,
    List<ServiceItemModel>? services,
    bool? servicesLoading,
    List<ConsultationModel>? consultations,
    bool? consultationsLoading,
    bool? consultationsHasMore,
    int? consultationsLastId,
  }) {
    return ProviderDashboardState(
      provider: provider ?? this.provider,
      isLoading: isLoading ?? this.isLoading,
      isTogglingStatus: isTogglingStatus ?? this.isTogglingStatus,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      bookings: bookings ?? this.bookings,
      bookingsLoading: bookingsLoading ?? this.bookingsLoading,
      bookingsLoadingMore: bookingsLoadingMore ?? this.bookingsLoadingMore,
      bookingsPage: bookingsPage ?? this.bookingsPage,
      bookingsHasMore: bookingsHasMore ?? this.bookingsHasMore,
      bookingsNextLastId: bookingsNextLastId ?? this.bookingsNextLastId,
      optimisticStatuses: optimisticStatuses ?? this.optimisticStatuses,
      services: services ?? this.services,
      servicesLoading: servicesLoading ?? this.servicesLoading,
      consultations: consultations ?? this.consultations,
      consultationsLoading: consultationsLoading ?? this.consultationsLoading,
      consultationsHasMore: consultationsHasMore ?? this.consultationsHasMore,
      consultationsLastId: consultationsLastId ?? this.consultationsLastId,
    );
  }
}

/// Manages `/provider-dashboard` data, optimistic mutations, and live Socket.io sync.
class ProviderDashboardNotifier extends Notifier<ProviderDashboardState> {
  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;
  SocketService? _socket;
  String? _joinedProviderPresenceId;

  @override
  ProviderDashboardState build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    final auth = ref.watch(
      authSessionProvider.select(
        (s) => (s.isAuthenticated, s.userId, s.email, s.role),
      ),
    );
    final socket = ref.read(socketServiceProvider);
    _socket = socket;

    void onBookingEvent(dynamic raw, {bool isNewIncoming = false}) {
      if (!_isAlive(generation)) return;
      final providerId = state.provider?.id;
      if (providerId == null || providerId.isEmpty) return;

      if (raw is Map) {
        final incomingPids = <String>{
          if (raw['providerId'] != null &&
              raw['providerId'].toString().trim().isNotEmpty)
            raw['providerId'].toString().trim(),
          if (raw['provider_id'] != null &&
              raw['provider_id'].toString().trim().isNotEmpty)
            raw['provider_id'].toString().trim(),
          if (raw['encodedProviderId'] != null &&
              raw['encodedProviderId'].toString().trim().isNotEmpty)
            raw['encodedProviderId'].toString().trim(),
        };
        if (incomingPids.isNotEmpty && !incomingPids.contains(providerId)) {
          return;
        }
      }
      if (isNewIncoming) {
        _playIncomingOrderAlert();
      }
      refreshBookings();
    }

    void onNewBookingEvent(dynamic raw) =>
        onBookingEvent(raw, isNewIncoming: true);

    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
      if (_joinedProviderPresenceId != null) {
        socket.emitPharmacistOffline(_joinedProviderPresenceId!);
        _joinedProviderPresenceId = null;
      }
      socket.off('new_booking', onNewBookingEvent);
      socket.off('new-booking', onNewBookingEvent);
      socket.off('booking-updated', onBookingEvent);
      socket.off('order-updated', onBookingEvent);
      socket.off('order_updated', onBookingEvent);
      socket.off('order-status-changed', onBookingEvent);
    });

    if (!auth.$1) {
      return const ProviderDashboardState();
    }

    socket.on('new_booking', onNewBookingEvent);
    socket.on('new-booking', onNewBookingEvent);
    socket.on('booking-updated', onBookingEvent);
    socket.on('order-updated', onBookingEvent);
    socket.on('order_updated', onBookingEvent);
    socket.on('order-status-changed', onBookingEvent);
    Future.microtask(loadInitial);
    return const ProviderDashboardState(isLoading: true);
  }

  void _playIncomingOrderAlert() {
    try {
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.mediumImpact();
    } catch (_) {
      // Headless tests may not bind platform audio/haptic channels.
    }
  }

  Future<void> loadInitial() async {
    final generation = _lifecycleGeneration;
    final session = ref.read(authSessionProvider);
    if (!session.isAuthenticated) return;

    state = state.copyWith(isLoading: true, clearError: true);
    final repo = ref.read(providerDashboardRepositoryProvider);

    try {
      ProviderModel? provider;
      final email = session.email?.trim();
      if (email != null && email.isNotEmpty) {
        provider = await repo.getProviderByEmail(email).catchError((_) => null);
      }
      if (provider == null &&
          session.userId != null &&
          session.userId!.isNotEmpty) {
        provider =
            await repo.getProviderById(session.userId!).catchError((_) => null);
      }

      if (!_isAlive(generation)) return;

      if (provider == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'لم يتم العثور على ملف مقدم الخدمة لهذا الحساب',
        );
        return;
      }

      state = state.copyWith(
        provider: provider,
        services: provider.services,
        isLoading: false,
      );

      if (provider.id.isNotEmpty && _joinedProviderPresenceId != provider.id) {
        if (_joinedProviderPresenceId != null) {
          _socket?.emitPharmacistOffline(_joinedProviderPresenceId!);
        }
        _joinedProviderPresenceId = provider.id;
        _socket?.emitPharmacistOnline(provider.id);
      }

      await Future.wait([
        refreshBookings(),
        refreshServices(),
        refreshConsultations(),
      ]);
    } catch (e) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'حدث خطأ أثناء تحميل لوحة التحكم',
      );
    }
  }

  Future<void> toggleOnlineStatus(bool value) async {
    final generation = _lifecycleGeneration;
    final current = state.provider;
    if (current == null || state.isTogglingStatus) return;

    final previous = current.isOnline;
    state = state.copyWith(
      isTogglingStatus: true,
      provider: current.copyWith(isOnline: value),
    );

    try {
      final confirmed = await ref
          .read(providerDashboardRepositoryProvider)
          .toggleOnlineStatus(value);
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        isTogglingStatus: false,
        provider: current.copyWith(isOnline: confirmed),
      );
      AppToast.success(
        confirmed
            ? 'أنت الآن متاح لاستقبال الطلبات 🟢'
            : 'تم إخفاء الحساب مؤقتاً 🔴',
      );
    } catch (e) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        isTogglingStatus: false,
        provider: current.copyWith(isOnline: previous),
      );
      AppToast.error('تعذر تحديث حالة التوفر');
    }
  }

  Future<void> refreshBookings() async {
    final generation = _lifecycleGeneration;
    final providerId = state.provider?.id;
    if (providerId == null || providerId.isEmpty) return;

    state = state.copyWith(bookingsLoading: true);
    try {
      final page = await ref
          .read(providerDashboardRepositoryProvider)
          .getProviderBookings(providerId, page: 1, limit: 15);
      if (!_isAlive(generation)) return;
      state = state.copyWith(
        bookings: page.bookings,
        bookingsPage: 1,
        bookingsHasMore: page.hasMore,
        bookingsNextLastId: page.nextLastId,
        bookingsLoading: false,
        optimisticStatuses: const {},
      );
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(bookingsLoading: false);
    }
  }

  Future<void> loadMoreBookings() async {
    final generation = _lifecycleGeneration;
    final providerId = state.provider?.id;
    if (providerId == null ||
        providerId.isEmpty ||
        !state.bookingsHasMore ||
        state.bookingsLoadingMore) {
      return;
    }

    state = state.copyWith(bookingsLoadingMore: true);
    final nextPage = state.bookingsPage + 1;
    try {
      final page = await ref
          .read(providerDashboardRepositoryProvider)
          .getProviderBookings(
            providerId,
            page: nextPage,
            limit: 15,
            lastId: state.bookingsNextLastId,
          );
      if (!_isAlive(generation)) return;

      final existingIds = state.bookings.map((b) => b.id).toSet();
      final incoming =
          page.bookings.where((b) => !existingIds.contains(b.id)).toList();

      state = state.copyWith(
        bookings: [...state.bookings, ...incoming],
        bookingsPage: nextPage,
        bookingsHasMore: page.hasMore,
        bookingsNextLastId: page.nextLastId,
        bookingsLoadingMore: false,
      );
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(bookingsLoadingMore: false);
    }
  }

  Future<bool> updateBookingStatus(
    String bookingId,
    String newStatus, {
    double? price,
  }) async {
    final generation = _lifecycleGeneration;
    final repo = ref.read(providerDashboardRepositoryProvider);
    final provider = state.provider;
    final matching = state.bookings.where((b) => b.id == bookingId).toList();
    final targetBooking = matching.isNotEmpty ? matching.first : null;

    final nextOptimistic = Map<String, String>.from(state.optimisticStatuses)
      ..[bookingId] = newStatus;
    state = state.copyWith(optimisticStatuses: nextOptimistic);

    try {
      await repo.updateBookingStatus(bookingId, newStatus, price: price);
      if (!_isAlive(generation)) return true;

      var linkedHalanId = targetBooking?.halanOrderId;

      if (targetBooking != null) {
        final isAppointmentProvider = isDoctorProvider(provider?.category) ||
            isMaintenanceProvider(provider?.category) ||
            isPlaygroundProvider(provider?.category);

        if (!isAppointmentProvider) {
          if (newStatus == 'confirmed') {
            try {
              if (linkedHalanId != null && linkedHalanId.isNotEmpty) {
                await repo.updateHalanOrderStatus(linkedHalanId, 'pending');
              } else {
                var items = await repo.fetchLiveHalanItems(
                  bookingId: targetBooking.id,
                );
                if (items.isEmpty) items = targetBooking.items;

                final products = items.isNotEmpty
                    ? items
                        .map(
                          (item) => {
                            'name': item.name,
                            'quantity': item.quantity,
                            'price': item.price,
                          },
                        )
                        .toList()
                    : [
                        {
                          'name': targetBooking.serviceName,
                          'quantity': 1,
                          'price': price ?? targetBooking.effectivePrice,
                        },
                      ];

                final createdId = await repo.createHalanOrderForBooking({
                  'customerName': targetBooking.userName.isNotEmpty
                      ? targetBooking.userName
                      : 'عميل مجهول',
                  'customerPhone': targetBooking.extractedPhone ?? '',
                  'pickupAddress': provider?.name ?? 'المحل',
                  'deliveryAddress':
                      targetBooking.extractedAddress ?? 'غير محدد',
                  'notes': targetBooking.details ?? '',
                  'products': products,
                  'deliveryFee': 0,
                  'status': 'confirmed',
                  'autoAssign': true,
                  'courierId': null,
                  'source': 'qareeblak',
                  'orderType': 'app',
                });

                if (createdId != null && createdId.isNotEmpty) {
                  linkedHalanId = createdId;
                  try {
                    await repo.linkBookingHalanOrder(bookingId, createdId);
                  } catch (_) {}
                }
              }
            } catch (_) {}
          } else if (newStatus == 'completed' &&
              linkedHalanId != null &&
              linkedHalanId.isNotEmpty) {
            try {
              await repo.updateHalanOrderStatus(
                linkedHalanId,
                'ready_for_pickup',
              );
            } catch (_) {}
            try {
              await repo.publishHalanOrder(linkedHalanId);
            } catch (_) {}
          }
        }

        final uid = targetBooking.userId;
        if (uid != null && uid.isNotEmpty) {
          final storeName = provider?.name ?? targetBooking.providerName;
          if (newStatus == 'confirmed') {
            final phonePart = isCarServiceProvider(provider?.category)
                ? ' رقم التواصل: ${provider?.phone ?? ref.read(authSessionProvider).phone ?? 'غير متوفر'}'
                : '';
            try {
              await repo.sendCustomerNotification(
                userId: uid,
                message:
                    'تم قبول طلبك! مقدم الخدمة $storeName وافق على الموعد.$phonePart',
                type: 'booking_confirmed',
                relatedId: targetBooking.id,
              );
            } catch (_) {}
          } else if (newStatus == 'completed') {
            try {
              await repo.sendCustomerNotification(
                userId: uid,
                message: 'تم الانتهاء من تجهيز طلبك من $storeName!',
                type: 'status_update',
                relatedId: targetBooking.id,
              );
            } catch (_) {}
          }
        }
      }

      if (!_isAlive(generation)) return true;

      final updatedList = state.bookings.map((b) {
        if (b.id != bookingId) return b;
        return b.copyWith(
          status: newStatus,
          price: price ?? b.price,
          halanOrderId: linkedHalanId ?? b.halanOrderId,
        );
      }).toList();

      final cleaned = Map<String, String>.from(state.optimisticStatuses)
        ..remove(bookingId);
      state = state.copyWith(
        bookings: updatedList,
        optimisticStatuses: cleaned,
      );
      AppToast.success('تم تحديث حالة الطلب بنجاح');
      return true;
    } catch (_) {
      if (!_isAlive(generation)) return false;
      final reverted = Map<String, String>.from(state.optimisticStatuses)
        ..remove(bookingId);
      state = state.copyWith(optimisticStatuses: reverted);
      AppToast.error('فشل تحديث حالة الطلب');
      return false;
    }
  }

  Future<bool> rescheduleBooking(String bookingId, DateTime newDate) async {
    final generation = _lifecycleGeneration;
    try {
      await ref
          .read(providerDashboardRepositoryProvider)
          .rescheduleBooking(bookingId, newDate);
      if (!_isAlive(generation)) return true;

      final updatedList = state.bookings.map((b) {
        if (b.id != bookingId) return b;
        return b.copyWith(
          status: 'provider_rescheduled',
          appointmentDate: newDate,
          lastUpdatedBy: 'provider',
        );
      }).toList();

      state = state.copyWith(bookings: updatedList);
      AppToast.success('تم إرسال الموعد المقترح للعميل بنجاح');
      return true;
    } catch (_) {
      AppToast.error('تعذر تعديل الموعد');
      return false;
    }
  }

  Future<bool> acceptAppointment(String bookingId) async {
    final generation = _lifecycleGeneration;
    final repo = ref.read(providerDashboardRepositoryProvider);
    final provider = state.provider;
    final matching = state.bookings.where((b) => b.id == bookingId).toList();
    final targetBooking = matching.isNotEmpty ? matching.first : null;
    try {
      await repo.acceptAppointment(bookingId);
      if (!_isAlive(generation)) return true;

      final uid = targetBooking?.userId;
      if (targetBooking != null && uid != null && uid.isNotEmpty) {
        final storeName = provider?.name ?? targetBooking.providerName;
        final phonePart = isCarServiceProvider(provider?.category)
            ? ' رقم التواصل: ${provider?.phone ?? ref.read(authSessionProvider).phone ?? 'غير متوفر'}'
            : '';
        try {
          await repo.sendCustomerNotification(
            userId: uid,
            message:
                'تم قبول طلبك! مقدم الخدمة $storeName وافق على الموعد.$phonePart',
            type: 'booking_confirmed',
            relatedId: targetBooking.id,
          );
        } catch (_) {}
      }

      if (!_isAlive(generation)) return true;
      final updatedList = state.bookings.map((b) {
        if (b.id != bookingId) return b;
        return b.copyWith(status: 'confirmed');
      }).toList();

      state = state.copyWith(bookings: updatedList);
      AppToast.success('تم تأكيد الموعد بنجاح ✅');
      return true;
    } catch (_) {
      AppToast.error('تعذر تأكيد الموعد');
      return false;
    }
  }

  Future<bool> createProviderOrder(ProviderOrderPayload payload) async {
    final generation = _lifecycleGeneration;
    try {
      await ref
          .read(providerDashboardRepositoryProvider)
          .createProviderOrder(payload);
      if (!_isAlive(generation)) return true;
      AppToast.success('تم إنشاء طلب التوصيل بنجاح 🎉');
      await refreshBookings();
      return true;
    } catch (_) {
      AppToast.error('فشل إنشاء طلب التوصيل');
      return false;
    }
  }

  Future<int> createProviderOrdersBatch(
    List<ProviderOrderPayload> payloads,
  ) async {
    if (payloads.isEmpty) return 0;
    final generation = _lifecycleGeneration;
    final repo = ref.read(providerDashboardRepositoryProvider);
    try {
      await Future.wait(payloads.map(repo.createProviderOrder));
      if (!_isAlive(generation)) return payloads.length;
      AppToast.success(
        payloads.length > 1
            ? 'تم إنشاء ${payloads.length} طلبات بنجاح 🎉'
            : 'تم إنشاء طلب التوصيل بنجاح 🎉',
      );
      await refreshBookings();
      return payloads.length;
    } catch (_) {
      AppToast.error('فشل إنشاء طلبات التوصيل');
      return 0;
    }
  }

  Future<bool> updateProviderOrder(
    String bookingId,
    ProviderOrderPayload payload,
  ) async {
    final generation = _lifecycleGeneration;
    try {
      await ref
          .read(providerDashboardRepositoryProvider)
          .updateProviderOrder(bookingId, payload);
      if (!_isAlive(generation)) return true;
      AppToast.success('تم تعديل الطلب بنجاح');
      await refreshBookings();
      return true;
    } catch (_) {
      AppToast.error('تعذر تعديل الطلب');
      return false;
    }
  }

  Future<bool> updateProviderOrderStatus(
    String bookingId,
    String providerStatus, // 'preparing' | 'ready'
  ) async {
    final generation = _lifecycleGeneration;
    final mapped = providerStatus == 'ready' ? 'completed' : 'confirmed';
    final nextOptimistic = Map<String, String>.from(state.optimisticStatuses)
      ..[bookingId] = mapped;
    state = state.copyWith(optimisticStatuses: nextOptimistic);

    try {
      await ref
          .read(providerDashboardRepositoryProvider)
          .updateProviderOrderStatus(bookingId, providerStatus);
      if (!_isAlive(generation)) return true;

      final updatedList = state.bookings.map((b) {
        if (b.id != bookingId) return b;
        return b.copyWith(status: mapped);
      }).toList();

      final cleaned = Map<String, String>.from(state.optimisticStatuses)
        ..remove(bookingId);
      state = state.copyWith(
        bookings: updatedList,
        optimisticStatuses: cleaned,
      );
      AppToast.success(
        providerStatus == 'ready'
            ? 'تم التجهيز — جاهز للاستلام ✅'
            : 'تم تحديث الحالة: جاري التجهيز',
      );
      return true;
    } catch (_) {
      if (!_isAlive(generation)) return false;
      final reverted = Map<String, String>.from(state.optimisticStatuses)
        ..remove(bookingId);
      state = state.copyWith(optimisticStatuses: reverted);
      AppToast.error('تعذر تحديث حالة تجهيز الطلب');
      return false;
    }
  }

  Future<void> refreshServices() async {
    final generation = _lifecycleGeneration;
    final providerId = state.provider?.id;
    if (providerId == null || providerId.isEmpty) return;

    state = state.copyWith(servicesLoading: true);
    try {
      final list = await ref
          .read(providerDashboardRepositoryProvider)
          .getProviderServices(providerId);
      if (!_isAlive(generation)) return;
      state = state.copyWith(services: list, servicesLoading: false);
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(servicesLoading: false);
    }
  }

  Future<bool> saveService({
    String? existingId,
    required ServiceMutationPayload payload,
  }) async {
    final generation = _lifecycleGeneration;
    final repo = ref.read(providerDashboardRepositoryProvider);
    try {
      if (existingId != null && existingId.isNotEmpty) {
        await repo.updateService(existingId, payload);
        AppToast.success('تم تحديث الخدمة بنجاح ✅');
      } else {
        await repo.createService(payload);
        AppToast.success('تمت إضافة الخدمة بنجاح ✅');
      }
      if (_isAlive(generation)) {
        await refreshServices();
      }
      return true;
    } catch (_) {
      AppToast.error('تعذر حفظ بيانات الخدمة');
      return false;
    }
  }

  Future<bool> deleteService(String serviceId) async {
    final generation = _lifecycleGeneration;
    try {
      await ref
          .read(providerDashboardRepositoryProvider)
          .deleteService(serviceId);
      if (!_isAlive(generation)) return true;
      final updated = state.services.where((s) => s.id != serviceId).toList();
      state = state.copyWith(services: updated);
      AppToast.success('تم حذف الخدمة');
      return true;
    } catch (_) {
      AppToast.error('تعذر حذف الخدمة');
      return false;
    }
  }

  Future<bool> saveAvailability({
    required String descriptionJson,
    double basePrice = 0,
  }) async {
    final providerId = state.provider?.id;
    if (providerId == null || providerId.isEmpty) return false;

    String? existingId;
    for (final s in state.services) {
      if (s.name == '__AVAILABILITY__') {
        existingId = s.id;
        break;
      }
    }

    final ok = await saveService(
      existingId: existingId,
      payload: ServiceMutationPayload(
        providerId: providerId,
        name: '__AVAILABILITY__',
        description: descriptionJson,
        price: basePrice,
        isActive: false,
      ),
    );
    return ok;
  }

  Future<void> refreshConsultations() async {
    final generation = _lifecycleGeneration;
    final providerId = state.provider?.id;
    if (providerId == null || providerId.isEmpty) return;

    state = state.copyWith(consultationsLoading: true);
    try {
      final list = await ref
          .read(chatRepositoryProvider)
          .getProviderConsultations(providerId, limit: 20);
      if (!_isAlive(generation)) return;

      final lastId =
          list.isNotEmpty ? int.tryParse(list.last.id) : null;
      state = state.copyWith(
        consultations: list,
        consultationsLoading: false,
        consultationsHasMore: list.length >= 20,
        consultationsLastId: lastId,
      );
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(consultationsLoading: false);
    }
  }

  Future<void> loadMoreConsultations() async {
    final generation = _lifecycleGeneration;
    final providerId = state.provider?.id;
    if (providerId == null ||
        providerId.isEmpty ||
        !state.consultationsHasMore ||
        state.consultationsLoading ||
        state.consultationsLastId == null) {
      return;
    }

    state = state.copyWith(consultationsLoading: true);
    try {
      final list = await ref
          .read(chatRepositoryProvider)
          .getProviderConsultations(
            providerId,
            limit: 20,
            lastId: state.consultationsLastId,
          );
      if (!_isAlive(generation)) return;

      final existingIds = state.consultations.map((c) => c.id).toSet();
      final incoming = list.where((c) => !existingIds.contains(c.id)).toList();
      final lastId =
          list.isNotEmpty ? int.tryParse(list.last.id) : state.consultationsLastId;

      state = state.copyWith(
        consultations: [...state.consultations, ...incoming],
        consultationsLoading: false,
        consultationsHasMore: list.length >= 20,
        consultationsLastId: lastId,
      );
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(consultationsLoading: false);
    }
  }

  void setConversationsPresence(bool online) {
    final socket = _socket;
    final pid = state.provider?.id;
    if (socket == null || pid == null || pid.isEmpty) return;
    if (online) {
      _joinedProviderPresenceId = pid;
      socket.emitPharmacistOnline(pid);
    } else {
      socket.emitPharmacistOffline(pid);
      if (_joinedProviderPresenceId == pid) {
        _joinedProviderPresenceId = null;
      }
    }
  }
}

final providerDashboardProvider =
    NotifierProvider<ProviderDashboardNotifier, ProviderDashboardState>(
  ProviderDashboardNotifier.new,
);
