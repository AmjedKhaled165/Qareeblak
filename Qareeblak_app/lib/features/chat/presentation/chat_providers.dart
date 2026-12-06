import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/chat_repository.dart';
import '../domain/chat_models.dart';

/// Parses `pharmacist-status` payloads and filters out mismatched providers when [expectedProviderId] is known.
@visibleForTesting
bool? parsePharmacistOnlineStatus(
  dynamic raw, {
  String? expectedProviderId,
}) {
  if (raw is! Map) return null;
  final map = Map<String, dynamic>.from(raw);
  if (expectedProviderId != null && expectedProviderId.trim().isNotEmpty) {
    final expected = expectedProviderId.trim();
    final incomingIds = <String>{
      if (map['providerId'] != null &&
          map['providerId'].toString().trim().isNotEmpty)
        map['providerId'].toString().trim(),
      if (map['encodedProviderId'] != null &&
          map['encodedProviderId'].toString().trim().isNotEmpty)
        map['encodedProviderId'].toString().trim(),
    };
    if (incomingIds.isNotEmpty && !incomingIds.contains(expected)) {
      return null;
    }
  }
  if (map['isOnline'] is bool) return map['isOnline'] as bool;
  final status = map['status']?.toString().trim().toLowerCase();
  if (status == 'online') return true;
  if (status == 'offline') return false;
  return null;
}

/// Checks whether a `user-typing` event originated from the current user.
@visibleForTesting
bool isSelfTypingEvent(
  Map<String, dynamic> raw, {
  required String selfSenderType,
  String? userId,
  String? displayId,
}) {
  final senderType = raw['userType']?.toString().trim();
  if (senderType != null &&
      senderType.isNotEmpty &&
      senderType == selfSenderType) {
    return true;
  }
  final known = <String>{
    if (userId != null && userId.trim().isNotEmpty) userId.trim(),
    if (displayId != null && displayId.trim().isNotEmpty) displayId.trim(),
  };
  if (known.isEmpty) return false;
  final incomingUserId = raw['userId']?.toString().trim();
  final incomingEncodedId = raw['encodedUserId']?.toString().trim();
  return (incomingUserId != null && known.contains(incomingUserId)) ||
      (incomingEncodedId != null && known.contains(incomingEncodedId));
}

/// Immutable configuration identifying a Customer or Provider consultation room.
@immutable
class ChatRoomArgs {
  const ChatRoomArgs({
    this.consultationId,
    this.providerId,
    this.providerName,
    this.providerCategory,
    this.customerName,
    this.customerPhone,
    this.isProviderSide = false,
    this.isCarService = false,
  });

  final String? consultationId;
  final String? providerId;
  final String? providerName;
  final String? providerCategory;
  final String? customerName;
  final String? customerPhone;
  final bool isProviderSide;
  final bool isCarService;
}

/// Immutable UI state for an active consultation chat room.
@immutable
class ChatRoomState {
  const ChatRoomState({
    this.consultationId,
    this.consultation,
    this.messages = const [],
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.nextLastId,
    this.isSending = false,
    this.isSendingQuote = false,
    this.isAcceptingQuote = false,
    this.isOtherPartyOnline = false,
    this.isOtherPartyTyping = false,
    this.typingUserName,
    this.errorMessage,
    this.warningMessage,
  });

  final String? consultationId;
  final ConsultationModel? consultation;
  final List<ChatMessageModel> messages;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int? nextLastId;
  final bool isSending;
  final bool isSendingQuote;
  final bool isAcceptingQuote;
  final bool isOtherPartyOnline;
  final bool isOtherPartyTyping;
  final String? typingUserName;
  final String? errorMessage;
  final String? warningMessage;

  ChatRoomState copyWith({
    String? consultationId,
    ConsultationModel? consultation,
    List<ChatMessageModel>? messages,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? nextLastId,
    bool? isSending,
    bool? isSendingQuote,
    bool? isAcceptingQuote,
    bool? isOtherPartyOnline,
    bool? isOtherPartyTyping,
    String? typingUserName,
    String? errorMessage,
    String? warningMessage,
    bool clearError = false,
    bool clearWarning = false,
  }) {
    return ChatRoomState(
      consultationId: consultationId ?? this.consultationId,
      consultation: consultation ?? this.consultation,
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      nextLastId: nextLastId ?? this.nextLastId,
      isSending: isSending ?? this.isSending,
      isSendingQuote: isSendingQuote ?? this.isSendingQuote,
      isAcceptingQuote: isAcceptingQuote ?? this.isAcceptingQuote,
      isOtherPartyOnline: isOtherPartyOnline ?? this.isOtherPartyOnline,
      isOtherPartyTyping: isOtherPartyTyping ?? this.isOtherPartyTyping,
      typingUserName: typingUserName ?? this.typingUserName,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      warningMessage:
          clearWarning ? null : (warningMessage ?? this.warningMessage),
    );
  }
}

/// Real-time Socket.io + REST controller for a single consultation room.
class ChatRoomController extends ChangeNotifier {
  ChatRoomController({
    required ChatRepository repository,
    required SocketService socketService,
    required this.session,
    required this.args,
  })  : _repo = repository,
        _socket = socketService,
        _state = ChatRoomState(
          consultationId: args.consultationId,
          isLoading: true,
        );

  final ChatRepository _repo;
  final SocketService _socket;
  final AuthSessionState session;
  final ChatRoomArgs args;

  ChatRoomState _state;
  ChatRoomState get state => _state;

  bool _disposed = false;
  bool _socketAttached = false;
  String? _emittedOnlineProviderId;
  Timer? _typingClearTimer;
  Timer? _stopTypingDebounce;
  DateTime? _lastTypingEmitAt;

  String get _selfSenderType => args.isProviderSide ? 'pharmacist' : 'customer';

  Future<void> init() async {
    _update(_state.copyWith(isLoading: true, clearError: true));
    try {
      var activeId = _state.consultationId;
      if ((activeId == null || activeId.isEmpty) && args.providerId != null) {
        final started = await _repo.startConsultation(args.providerId!);
        activeId = started.consultationId;
        _update(_state.copyWith(consultationId: activeId));
      }

      if (activeId == null || activeId.isEmpty) {
        _update(
          _state.copyWith(
            isLoading: false,
            errorMessage: 'معرف المحادثة غير متوفر',
          ),
        );
        return;
      }

      await loadMessages(reset: true);
      _attachSocket(activeId);

      // Mark opponent messages as read without blocking UI if network hiccups.
      try {
        await _repo.markAsRead(activeId);
      } catch (_) {}
    } catch (e) {
      _update(
        _state.copyWith(
          isLoading: false,
          errorMessage: formatArabicError(e),
        ),
      );
    }
  }

  Future<void> loadMessages({bool reset = false}) async {
    final activeId = _state.consultationId;
    if (activeId == null || activeId.isEmpty) return;

    if (reset) {
      _update(_state.copyWith(isLoading: true, clearError: true));
    }

    try {
      final page = await _repo.getMessages(activeId, limit: 50);
      _update(
        _state.copyWith(
          messages: page.messages,
          consultation: page.consultation ?? _state.consultation,
          nextLastId: page.nextLastId,
          hasMore: page.hasMore,
          isLoading: false,
          clearError: true,
        ),
      );
    } catch (e) {
      _update(
        _state.copyWith(
          isLoading: false,
          errorMessage: formatArabicError(e),
        ),
      );
    }
  }

  Future<void> loadOlderMessages() async {
    final activeId = _state.consultationId;
    if (activeId == null ||
        activeId.isEmpty ||
        !_state.hasMore ||
        _state.isLoadingMore ||
        _state.nextLastId == null) {
      return;
    }

    _update(_state.copyWith(isLoadingMore: true));
    try {
      final page = await _repo.getMessages(
        activeId,
        limit: 50,
        lastId: _state.nextLastId,
      );
      final existingIds = _state.messages.map((m) => m.id).toSet();
      final older =
          page.messages.where((m) => !existingIds.contains(m.id)).toList();

      _update(
        _state.copyWith(
          messages: [...older, ..._state.messages],
          nextLastId: page.nextLastId,
          hasMore: page.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      _update(_state.copyWith(isLoadingMore: false));
    }
  }

  Future<bool> sendTextMessage(String rawText) async {
    final text = rawText.trim();
    final activeId = _state.consultationId;
    if (text.isEmpty || activeId == null || activeId.isEmpty) return false;

    final tempId = -DateTime.now().microsecondsSinceEpoch;
    final optimistic = ChatMessageModel(
      id: tempId,
      consultationId: activeId,
      senderId: session.userId,
      senderType: _selfSenderType,
      senderName: session.name,
      message: text,
      createdAt: DateTime.now(),
      isOptimistic: true,
    );

    _update(
      _state.copyWith(
        isSending: true,
        messages: [..._state.messages, optimistic],
        clearWarning: true,
      ),
    );
    notifyStopTyping();

    try {
      final saved = await _repo.sendMessage(
        consultationId: activeId,
        senderType: _selfSenderType,
        message: text,
      );

      final updated = List<ChatMessageModel>.from(_state.messages)
        ..removeWhere((m) => m.id == tempId || m.id == saved.id)
        ..add(saved);

      final wasMasked = saved.disintermediationWarning ||
          ((saved.message ?? '').contains('***') && !text.contains('***'));

      String? warning;
      if (wasMasked) {
        warning =
            'تم إخفاء أرقام التواصل لحمايتك؛ إتمام الطلب داخل الشات يضمن حقك 100%.';
        AppToast.warning(warning);
      }

      _update(
        _state.copyWith(
          isSending: false,
          messages: updated,
          warningMessage: warning,
        ),
      );
      return true;
    } catch (e) {
      final reverted = _state.messages.where((m) => m.id != tempId).toList();
      _update(_state.copyWith(isSending: false, messages: reverted));
      AppToast.error('فشل إرسال الرسالة');
      return false;
    }
  }

  Future<bool> sendImageMessage({
    required String filePath,
    String? fileName,
    String? caption,
  }) async {
    final activeId = _state.consultationId;
    if (activeId == null || activeId.isEmpty) return false;

    _update(_state.copyWith(isSending: true));
    try {
      final saved = await _repo.uploadImage(
        consultationId: activeId,
        senderType: _selfSenderType,
        filePath: filePath,
        fileName: fileName,
      );

      final updated = List<ChatMessageModel>.from(_state.messages)
        ..removeWhere((m) => m.id == saved.id)
        ..add(saved);
      _update(_state.copyWith(isSending: false, messages: updated));

      if (caption != null && caption.trim().isNotEmpty) {
        await sendTextMessage(caption.trim());
      }
      return true;
    } catch (e) {
      _update(_state.copyWith(isSending: false));
      AppToast.error('فشل في رفع الصورة');
      return false;
    }
  }

  Future<bool> sendQuote({
    required List<QuoteItemModel> items,
    String? appointmentDate,
    String? appointmentTime,
    String? appointmentType,
  }) async {
    final activeId = _state.consultationId;
    if (activeId == null || activeId.isEmpty) return false;

    _update(_state.copyWith(isSendingQuote: true));
    try {
      final saved = await _repo.sendQuote(
        consultationId: activeId,
        items: items,
        appointmentDate: appointmentDate,
        appointmentTime: appointmentTime,
        appointmentType: appointmentType,
      );
      final updated = List<ChatMessageModel>.from(_state.messages)
        ..removeWhere((m) => m.id == saved.id)
        ..add(saved);

      _update(_state.copyWith(isSendingQuote: false, messages: updated));
      AppToast.success('تم إرسال عرض السعر بنجاح ✅');
      return true;
    } catch (e) {
      _update(_state.copyWith(isSendingQuote: false));
      AppToast.error(
        formatArabicError(e),
      );
      return false;
    }
  }

  Future<bool> acceptQuote({
    required ChatMessageModel quoteMessage,
    String addressArea = '',
    String addressDetails = '',
    String phone = '',
  }) async {
    final activeId = _state.consultationId;
    if (activeId == null || activeId.isEmpty) return false;

    final parsed = quoteMessage.parsedQuote;
    _update(_state.copyWith(isAcceptingQuote: true));

    try {
      if (parsed?.isServiceOfferFormat == true &&
          parsed?.rawOfferPayload != null) {
        _socket.emitAcceptServiceOffer(
          consultationId: activeId,
          messageId: quoteMessage.id,
          customerId: session.userId ?? '',
          offer: parsed!.rawOfferPayload!,
        );
      }

      if (!(parsed?.isServiceOfferFormat ?? false)) {
        await _repo.acceptQuote(
          consultationId: activeId,
          messageId: quoteMessage.id,
          addressArea: addressArea,
          addressDetails: addressDetails,
          phone: phone.isNotEmpty ? phone : (session.phone ?? ''),
        );
      } else {
        // Update locally in addition to Socket broadcast.
        _markOfferMessageAccepted(quoteMessage.id);
      }

      await loadMessages(reset: false);
      _update(_state.copyWith(isAcceptingQuote: false));
      AppToast.success('تم قبول العرض وإنشاء الطلب بنجاح ✅');
      return true;
    } catch (e) {
      _update(_state.copyWith(isAcceptingQuote: false));
      AppToast.error(
        formatArabicError(e),
      );
      return false;
    }
  }

  void notifyTyping() {
    final activeId = _state.consultationId;
    if (activeId == null || activeId.isEmpty) return;

    final now = DateTime.now();
    if (_lastTypingEmitAt == null ||
        now.difference(_lastTypingEmitAt!) > const Duration(seconds: 2)) {
      _lastTypingEmitAt = now;
      _socket.emitTyping(
        consultationId: activeId,
        userName: session.name ?? (args.isProviderSide ? 'مقدم الخدمة' : 'العميل'),
        userType: _selfSenderType,
      );
    }

    _stopTypingDebounce?.cancel();
    _stopTypingDebounce = Timer(const Duration(seconds: 3), notifyStopTyping);
  }

  void notifyStopTyping() {
    _stopTypingDebounce?.cancel();
    final activeId = _state.consultationId;
    if (activeId != null && activeId.isNotEmpty) {
      _socket.emitStopTyping(activeId);
    }
  }

  void clearWarning() {
    if (_state.warningMessage != null) {
      _update(_state.copyWith(clearWarning: true));
    }
  }

  void _attachSocket(String consultationId) {
    if (_socketAttached) return;
    _socketAttached = true;

    _socket.joinConsultation(consultationId);
    final effectiveProviderId = args.providerId ?? _state.consultation?.providerId;
    if (args.isProviderSide &&
        effectiveProviderId != null &&
        effectiveProviderId.trim().isNotEmpty) {
      _emittedOnlineProviderId = effectiveProviderId.trim();
      _socket.emitPharmacistOnline(_emittedOnlineProviderId!);
    }

    _socket.on('new-message', _onNewMessage);
    _socket.on('new-service-offer', _onNewMessage);
    _socket.on('service-offer-accepted', _onServiceOfferAccepted);
    _socket.on('messages-read', _onMessagesRead);
    _socket.on('user-typing', _onUserTyping);
    _socket.on('user-stop-typing', _onUserStopTyping);
    _socket.on('pharmacist-status', _onPharmacistStatus);
    _socket.on('message_sent', _onMessageSent);
    _socket.on('message_error', _onMessageError);
  }

  void _onNewMessage(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final map = Map<String, dynamic>.from(raw);
    final msg = ChatMessageModel.fromJson(
      map,
      fallbackConsultationId: _state.consultationId ?? '',
    );

    final activeId = _state.consultationId;
    if (msg.consultationId.isNotEmpty &&
        activeId != null &&
        msg.consultationId != activeId) {
      return;
    }

    final existingIdx = _state.messages.indexWhere((m) => m.id == msg.id);
    if (existingIdx != -1) {
      final updated = List<ChatMessageModel>.from(_state.messages);
      updated[existingIdx] = msg;
      _update(_state.copyWith(messages: updated));
      return;
    }

    // Replace optimistic message if it matches sender & body.
    final updated = List<ChatMessageModel>.from(_state.messages)
      ..removeWhere(
        (m) =>
            m.isOptimistic &&
            m.senderType == msg.senderType &&
            m.message == msg.message,
      )
      ..add(msg);

    _update(_state.copyWith(messages: updated));

    if (msg.senderType != _selfSenderType && activeId != null) {
      _repo.markAsRead(activeId).catchError((_) => 0);
    }
  }

  void _onServiceOfferAccepted(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final rawId = raw['messageId'];
    final messageId = rawId is int ? rawId : int.tryParse('$rawId');
    if (messageId != null) {
      _markOfferMessageAccepted(messageId);
    }
  }

  void _markOfferMessageAccepted(int messageId) {
    final updated = _state.messages.map((m) {
      if (m.id != messageId) return m;
      final raw = m.message ?? '';
      if (raw.startsWith('OFFER_PAYLOAD:')) {
        return m.copyWith(
          message: raw.replaceFirst('"PENDING"', '"ACCEPTED"'),
        );
      }
      return m.copyWith(
        message: raw.replaceFirst('"pending"', '"accepted"'),
      );
    }).toList();
    _update(_state.copyWith(messages: updated));
  }

  void _onMessagesRead(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final ids = (raw['messageIds'] as List?)
        ?.map((e) => e is int ? e : int.tryParse('$e'))
        .whereType<int>()
        .toSet();

    final updated = _state.messages.map((m) {
      if (ids == null || ids.contains(m.id)) {
        return m.copyWith(isRead: true);
      }
      return m;
    }).toList();

    _update(_state.copyWith(messages: updated));
  }

  void _onUserTyping(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final map = Map<String, dynamic>.from(raw);
    final incomingCid = map['consultationId']?.toString().trim();
    final activeCid = _state.consultationId?.trim();
    if (incomingCid != null &&
        incomingCid.isNotEmpty &&
        activeCid != null &&
        activeCid.isNotEmpty &&
        incomingCid != activeCid) {
      return;
    }
    if (isSelfTypingEvent(
      map,
      selfSenderType: _selfSenderType,
      userId: session.userId,
      displayId: session.displayId,
    )) {
      return;
    }

    _typingClearTimer?.cancel();
    _typingClearTimer = Timer(const Duration(seconds: 4), () {
      if (!_disposed && _state.isOtherPartyTyping) {
        _update(_state.copyWith(isOtherPartyTyping: false));
      }
    });

    _update(
      _state.copyWith(
        isOtherPartyTyping: true,
        typingUserName: (map['userName'] ?? 'جاري الكتابة').toString(),
      ),
    );
  }

  void _onUserStopTyping(dynamic raw) {
    if (_disposed) return;
    if (raw is Map) {
      final incomingCid = raw['consultationId']?.toString().trim();
      final activeCid = _state.consultationId?.trim();
      if (incomingCid != null &&
          incomingCid.isNotEmpty &&
          activeCid != null &&
          activeCid.isNotEmpty &&
          incomingCid != activeCid) {
        return;
      }
    }
    _typingClearTimer?.cancel();
    if (_state.isOtherPartyTyping) {
      _update(_state.copyWith(isOtherPartyTyping: false));
    }
  }

  void _onPharmacistStatus(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final online = parsePharmacistOnlineStatus(
      raw,
      expectedProviderId: args.providerId ?? _state.consultation?.providerId,
    );
    if (online != null) {
      _update(_state.copyWith(isOtherPartyOnline: online));
    }
  }

  void _onMessageSent(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final warning = raw['warning']?.toString();
    if (warning != null && warning.trim().isNotEmpty) {
      AppToast.warning(warning);
      _update(_state.copyWith(warningMessage: warning));
    }
  }

  void _onMessageError(dynamic raw) {
    if (_disposed || raw is! Map) return;
    final error = raw['error']?.toString() ?? 'تعذر إرسال الرسالة';
    AppToast.error(error);
    _update(_state.copyWith(warningMessage: error));
  }

  void _update(ChatRoomState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _typingClearTimer?.cancel();
    _stopTypingDebounce?.cancel();

    final activeId = _state.consultationId;
    if (_socketAttached && activeId != null && activeId.isNotEmpty) {
      _socket.emitStopTyping(activeId);
      if (_emittedOnlineProviderId != null) {
        _socket.emitPharmacistOffline(_emittedOnlineProviderId!);
        _emittedOnlineProviderId = null;
      }
      _socket.leaveConsultation(activeId);
      _socket.off('new-message', _onNewMessage);
      _socket.off('new-service-offer', _onNewMessage);
      _socket.off('service-offer-accepted', _onServiceOfferAccepted);
      _socket.off('messages-read', _onMessagesRead);
      _socket.off('user-typing', _onUserTyping);
      _socket.off('user-stop-typing', _onUserStopTyping);
      _socket.off('pharmacist-status', _onPharmacistStatus);
      _socket.off('message_sent', _onMessageSent);
      _socket.off('message_error', _onMessageError);
    }

    super.dispose();
  }
}
