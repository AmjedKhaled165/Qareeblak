import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted key-value storage replacing browser `localStorage` & auth cookies.
class SecureStorageService {
  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
            );

  final FlutterSecureStorage _storage;

  static const String _qareeblakTokenKey = 'qareeblak_token';
  static const String _halanTokenKey = 'halan_token';
  static const String _refreshTokenKey = 'refresh_token';
  static const String _csrfTokenKey = 'csrf_token';
  static const String _userJsonKey = 'qareeblak_user_json';
  static const String _halanUserJsonKey = 'halan_user_json';

  Future<void> saveQareeblakToken(String token) =>
      _storage.write(key: _qareeblakTokenKey, value: token);

  Future<String?> getQareeblakToken() =>
      _storage.read(key: _qareeblakTokenKey);

  Future<void> saveHalanToken(String token) =>
      _storage.write(key: _halanTokenKey, value: token);

  Future<String?> getHalanToken() => _storage.read(key: _halanTokenKey);

  Future<void> saveRefreshToken(String token) =>
      _storage.write(key: _refreshTokenKey, value: token);

  Future<String?> getRefreshToken() => _storage.read(key: _refreshTokenKey);

  Future<void> saveCsrfToken(String token) =>
      _storage.write(key: _csrfTokenKey, value: token);

  Future<String?> getCsrfToken() => _storage.read(key: _csrfTokenKey);

  Future<void> saveUserJson(String json) =>
      _storage.write(key: _userJsonKey, value: json);

  Future<String?> getUserJson() => _storage.read(key: _userJsonKey);

  Future<void> saveHalanUserJson(String json) =>
      _storage.write(key: _halanUserJsonKey, value: json);

  Future<String?> getHalanUserJson() => _storage.read(key: _halanUserJsonKey);

  Future<void> clearQareeblakSession() async {
    await Future.wait([
      _storage.delete(key: _qareeblakTokenKey),
      _storage.delete(key: _refreshTokenKey),
      _storage.delete(key: _csrfTokenKey),
      _storage.delete(key: _userJsonKey),
    ]);
  }

  Future<void> clearHalanSession() async {
    await Future.wait([
      _storage.delete(key: _halanTokenKey),
      _storage.delete(key: _halanUserJsonKey),
    ]);
  }

  Future<void> clearAll() => _storage.deleteAll();
}

final secureStorageProvider = Provider<SecureStorageService>(
  (ref) => SecureStorageService(),
);
