import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../config/env_config.dart';

/// Singleton Socket.io client wrapping `server/socket/handlers.js` rooms & events.
class SocketService {
  io.Socket? _socket;

  final Map<String, Set<void Function(dynamic)>> _listeners = {};
  final Map<String, int> _consultationRooms = {};
  final Map<String, int> _orderTrackingRooms = {};
  final Map<String, int> _driverTrackingRooms = {};
  final Set<String> _onlineProviderIds = {};
  List<String> _activeCourierOrderIds = const [];
  int _managersFleetCount = 0;
  int _adminRoomCount = 0;
  String? _activeDriverOnlineId;
  String? _lastUserId;
  String? _lastUserType;

  @visibleForTesting
  void Function(String event, dynamic data)? onEmitForTesting;

  bool get isConnected => _socket?.connected ?? false;
  io.Socket? get rawSocket => _socket;

  @visibleForTesting
  int listenerCount(String event) => _listeners[event]?.length ?? 0;

  @visibleForTesting
  int get adminRoomRefCount => _adminRoomCount;

  @visibleForTesting
  List<String> get activeCourierOrderIds =>
      List.unmodifiable(_activeCourierOrderIds);

  @visibleForTesting
  Set<String> get onlineProviderIds => Set.unmodifiable(_onlineProviderIds);

  void _emit(String event, [dynamic data]) {
    onEmitForTesting?.call(event, data);
    if (data == null) {
      _socket?.emit(event);
    } else {
      _socket?.emit(event, data);
    }
  }

  void connect({
    required String token,
    String? userId,
    String? userType,
  }) {
    _teardownSocketOnly();
    _lastUserId = userId;
    _lastUserType = userType ?? 'customer';

    final optionBuilder = io.OptionBuilder()
        .setTransports(['websocket', 'polling'])
        .enableReconnection()
        .setReconnectionDelay(2000)
        .setReconnectionDelayMax(30000)
        .setAuth({'token': token})
        .setExtraHeaders({'Authorization': 'Bearer $token'});

    final socket = io.io(EnvConfig.socketUrl, optionBuilder.build());
    _socket = socket;

    // Re-attach registered app listeners onto the new socket instance.
    _listeners.forEach((event, handlers) {
      for (final handler in handlers) {
        socket.on(event, handler);
      }
    });

    socket.onConnect((_) {
      if (kDebugMode) {
        debugPrint('[SocketService] Connected: ${socket.id}');
      }
      _rejoinActiveRooms();
    });

    socket.onConnectError((error) {
      if (kDebugMode) {
        debugPrint('[SocketService] Connect error: $error');
      }
    });

    socket.onDisconnect((reason) {
      if (kDebugMode) {
        debugPrint('[SocketService] Disconnected: $reason');
      }
    });
  }

  void _rejoinActiveRooms() {
    if (_lastUserId != null && _lastUserId!.isNotEmpty) {
      _emit('user-join', {
        'userId': _lastUserId,
        'userType': _lastUserType ?? 'customer',
      });
    }
    for (final entry in _consultationRooms.entries) {
      if (entry.value > 0) _emit('join-consultation', entry.key);
    }
    for (final entry in _orderTrackingRooms.entries) {
      if (entry.value > 0) _emit('join-tracking', entry.key);
    }
    for (final entry in _driverTrackingRooms.entries) {
      if (entry.value > 0) _emit('join-driver-tracking', entry.key);
    }
    if (_managersFleetCount > 0) {
      _emit('join-managers');
    }
    if (_adminRoomCount > 0) {
      _emit('join-admin');
    }
    for (final providerId in _onlineProviderIds) {
      _emit('pharmacist-online', providerId);
    }
    if (_activeDriverOnlineId != null && _activeDriverOnlineId!.isNotEmpty) {
      _emit('driver-online', _activeDriverOnlineId);
    }
  }

  @visibleForTesting
  void replayActiveRoomsForTesting() => _rejoinActiveRooms();

  void joinUserRoom({required String userId, required String userType}) {
    _lastUserId = userId;
    _lastUserType = userType;
    _emit('user-join', {'userId': userId, 'userType': userType});
  }

  void joinConsultation(String consultationId) {
    final next = (_consultationRooms[consultationId] ?? 0) + 1;
    _consultationRooms[consultationId] = next;
    if (next == 1) {
      _emit('join-consultation', consultationId);
    }
  }

  void leaveConsultation(String consultationId) {
    final current = _consultationRooms[consultationId] ?? 0;
    if (current <= 1) {
      _consultationRooms.remove(consultationId);
      if (current == 1) {
        _emit('leave-consultation', consultationId);
      }
    } else {
      _consultationRooms[consultationId] = current - 1;
    }
  }

  void joinOrderTracking(String orderId) {
    final next = (_orderTrackingRooms[orderId] ?? 0) + 1;
    _orderTrackingRooms[orderId] = next;
    if (next == 1) {
      _emit('join-tracking', orderId);
    }
  }

  void leaveOrderTracking(String orderId) {
    final current = _orderTrackingRooms[orderId] ?? 0;
    if (current <= 1) {
      _orderTrackingRooms.remove(orderId);
      if (current == 1) {
        _emit('leave-tracking', orderId);
      }
    } else {
      _orderTrackingRooms[orderId] = current - 1;
    }
  }

  void joinManagersFleet() {
    _managersFleetCount += 1;
    if (_managersFleetCount == 1) {
      _emit('join-managers');
    }
  }

  void leaveManagersFleet() {
    if (_managersFleetCount <= 1) {
      final wasActive = _managersFleetCount == 1;
      _managersFleetCount = 0;
      if (wasActive) {
        _emit('leave-managers');
      }
    } else {
      _managersFleetCount -= 1;
    }
  }

  void joinAdminRoom() {
    _adminRoomCount += 1;
    if (_adminRoomCount == 1) {
      _emit('join-admin');
    }
  }

  void leaveAdminRoom() {
    if (_adminRoomCount <= 1) {
      final wasActive = _adminRoomCount == 1;
      _adminRoomCount = 0;
      if (wasActive) {
        _emit('leave-admin');
      }
    } else {
      _adminRoomCount -= 1;
    }
  }

  void joinDriverTracking(String driverId) {
    final next = (_driverTrackingRooms[driverId] ?? 0) + 1;
    _driverTrackingRooms[driverId] = next;
    if (next == 1) {
      _emit('join-driver-tracking', driverId);
    }
  }

  void leaveDriverTracking(String driverId) {
    final current = _driverTrackingRooms[driverId] ?? 0;
    if (current <= 1) {
      _driverTrackingRooms.remove(driverId);
      if (current == 1) {
        _emit('leave-driver-tracking', driverId);
      }
    } else {
      _driverTrackingRooms[driverId] = current - 1;
    }
  }

  void setActiveCourierOrderIds(Iterable<String> orderIds) {
    final next = orderIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    _activeCourierOrderIds = next;
  }

  void emitDriverOnline(String driverId) {
    _activeDriverOnlineId = driverId;
    _emit('driver-online', driverId);
  }

  void emitDriverLogout(String driverId) {
    _activeDriverOnlineId = null;
    _activeCourierOrderIds = const [];
    _emit('driver-logout', driverId);
  }

  void emitTyping({
    required String consultationId,
    required String userName,
    required String userType,
  }) {
    _emit('typing', {
      'consultationId': consultationId,
      'userId': ?_lastUserId,
      'userName': userName,
      'userType': userType,
    });
  }

  void emitStopTyping(String consultationId) {
    _emit('stop-typing', {'consultationId': consultationId});
  }

  void emitPharmacistOnline(String providerId) {
    final pid = providerId.trim();
    if (pid.isEmpty) return;
    _onlineProviderIds.add(pid);
    _emit('pharmacist-online', pid);
  }

  void emitPharmacistOffline(String providerId) {
    final pid = providerId.trim();
    if (pid.isEmpty) return;
    _onlineProviderIds.remove(pid);
    _emit('pharmacist-offline', pid);
  }

  void emitSendServiceOffer({
    required String consultationId,
    required String providerId,
    required String providerName,
    required String serviceName,
    required num estimatedPrice,
    String? appointmentDate,
    String? notes,
  }) {
    _emit('send_service_offer', {
      'consultationId': consultationId,
      'providerId': providerId,
      'providerName': providerName,
      'senderName': providerName,
      'serviceName': serviceName,
      'estimatedPrice': estimatedPrice,
      'appointmentDate': ?appointmentDate,
      'notes': ?notes,
    });
  }

  void emitAcceptServiceOffer({
    required String consultationId,
    required int messageId,
    required String customerId,
    required Map<String, dynamic> offer,
  }) {
    final price = offer['estimatedPrice'] ?? offer['price'];
    final serviceName = offer['serviceName'];
    _emit('accept_service_offer', {
      'consultationId': consultationId,
      'messageId': messageId,
      'customerId': customerId,
      'price': ?price,
      'serviceName': ?serviceName,
      'offer': offer,
    });
  }

  void emitDriverLocation({
    required String courierId,
    required double latitude,
    required double longitude,
    String? orderId,
    String? driverName,
    double heading = 0,
    double speed = 0,
    double accuracy = 0,
  }) {
    final mergedOrderIds = <String>[
      ..._activeCourierOrderIds,
      if (orderId != null &&
          orderId.trim().isNotEmpty &&
          !_activeCourierOrderIds.contains(orderId.trim()))
        orderId.trim(),
    ];
    final effectiveOrderId =
        orderId ?? (mergedOrderIds.isNotEmpty ? mergedOrderIds.first : null);
    final payload = <String, dynamic>{
      'courierId': courierId,
      'driverId': courierId,
      'orderId': ?effectiveOrderId,
      if (mergedOrderIds.isNotEmpty) 'orderIds': mergedOrderIds,
      'name': ?driverName,
      'lat': latitude,
      'lng': longitude,
      'latitude': latitude,
      'longitude': longitude,
      'heading': heading,
      'speed': speed,
      'accuracy': accuracy,
      'timestamp': DateTime.now().toIso8601String(),
    };
    _emit('sendLocation', payload);
  }

  void on(String event, void Function(dynamic data) handler) {
    final set = _listeners.putIfAbsent(event, () => <void Function(dynamic)>{});
    if (set.add(handler)) {
      _socket?.on(event, handler);
    }
  }

  void off(String event, [void Function(dynamic data)? handler]) {
    if (handler != null) {
      final set = _listeners[event];
      set?.remove(handler);
      if (set != null && set.isEmpty) {
        _listeners.remove(event);
      }
      _socket?.off(event, handler);
      return;
    }
    _listeners.remove(event);
    _socket?.off(event);
  }

  void _teardownSocketOnly() {
    if (_socket != null) {
      _socket!
        ..clearListeners()
        ..disconnect()
        ..dispose();
      _socket = null;
    }
  }

  void disconnect() {
    _teardownSocketOnly();
    _consultationRooms.clear();
    _orderTrackingRooms.clear();
    _driverTrackingRooms.clear();
    _onlineProviderIds.clear();
    _activeCourierOrderIds = const [];
    _managersFleetCount = 0;
    _adminRoomCount = 0;
    _activeDriverOnlineId = null;
    _lastUserId = null;
    _lastUserType = null;
  }

  void dispose() {
    _listeners.clear();
    disconnect();
  }
}

final socketServiceProvider = Provider<SocketService>((ref) {
  final service = SocketService();
  ref.onDispose(service.dispose);
  return service;
});
