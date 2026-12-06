import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/network/api_exceptions.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/auth_models.dart';

@immutable
class ProfileState {
  const ProfileState({
    this.isLoadingProvider = false,
    this.isSaving = false,
    this.providerCategory,
    this.providerLocation,
    this.providerCoverImage,
    this.error,
  });

  final bool isLoadingProvider;
  final bool isSaving;
  final String? providerCategory;
  final String? providerLocation;
  final String? providerCoverImage;
  final String? error;

  ProfileState copyWith({
    bool? isLoadingProvider,
    bool? isSaving,
    String? providerCategory,
    String? providerLocation,
    String? providerCoverImage,
    String? error,
    bool clearError = false,
  }) {
    return ProfileState(
      isLoadingProvider: isLoadingProvider ?? this.isLoadingProvider,
      isSaving: isSaving ?? this.isSaving,
      providerCategory: providerCategory ?? this.providerCategory,
      providerLocation: providerLocation ?? this.providerLocation,
      providerCoverImage: providerCoverImage ?? this.providerCoverImage,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class ProfileController extends Notifier<ProfileState> {
  final ImagePicker _picker = ImagePicker();
  int _lifecycleGeneration = 0;
  bool _isDisposed = false;
  bool _isAlive(int generation) =>
      !_isDisposed && _lifecycleGeneration == generation;

  @override
  ProfileState build() {
    final generation = ++_lifecycleGeneration;
    _isDisposed = false;
    ref.onDispose(() {
      if (_lifecycleGeneration == generation) {
        _isDisposed = true;
      }
    });

    final auth = ref.watch(
      authSessionProvider.select((s) => (s.isAuthenticated, s.role, s.email)),
    );
    if (auth.$1 &&
        auth.$2.isProvider &&
        auth.$3 != null &&
        auth.$3!.isNotEmpty) {
      Future.microtask(() => loadProviderInfo(auth.$3!));
    }
    return const ProfileState();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> loadProviderInfo(String email) async {
    final generation = _lifecycleGeneration;
    state = state.copyWith(isLoadingProvider: true, clearError: true);
    try {
      final info = await _repo.getProviderByEmail(email);
      if (!_isAlive(generation)) return;
      if (info != null) {
        state = state.copyWith(
          isLoadingProvider: false,
          providerCategory: info.category,
          providerLocation: info.location,
          providerCoverImage: info.coverImage,
        );
      } else {
        state = state.copyWith(isLoadingProvider: false);
      }
    } catch (_) {
      if (!_isAlive(generation)) return;
      state = state.copyWith(isLoadingProvider: false);
    }
  }

  /// Picks an image from gallery, compresses to max 800x800 @ 80% JPEG,
  /// and returns a `data:image/jpeg;base64,...` string matching web profile uploads.
  Future<String?> pickCompressedBase64Image() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      final encoded = base64Encode(bytes);
      return 'data:image/jpeg;base64,$encoded';
    } catch (_) {
      return null;
    }
  }

  Future<bool> saveProfile(ProfileUpdatePayload payload) async {
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      await _repo.updateProfile(payload);
      state = state.copyWith(
        isSaving: false,
        providerCategory: payload.category ?? state.providerCategory,
        providerLocation: payload.location ?? state.providerLocation,
        providerCoverImage: payload.coverImage ?? state.providerCoverImage,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isSaving: false, error: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSaving: false,
        error: 'حدث خطأ أثناء التحديث',
      );
      return false;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isSaving: true, clearError: true);
    await _repo.logout();
    state = state.copyWith(isSaving: false);
  }
}

final profileControllerProvider =
    NotifierProvider<ProfileController, ProfileState>(ProfileController.new);
