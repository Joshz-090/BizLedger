import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:bizledger/app/config/app_config.dart';
import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/storage/secure_storage_service.dart';
import 'package:bizledger/features/authentication/domain/user_profile.dart';
import 'package:bizledger/features/authentication/presentation/auth_controller.dart';

/// Result returned after sign-up (indicates whether email verification is pending).
class RegistrationResult {
  const RegistrationResult({required this.requiresEmailConfirmation});

  final bool requiresEmailConfirmation;
}

/// Abstract auth contract allowing clean testing without live network calls.
abstract class AuthRepository {
  Future<String?> getCurrentAccessToken();
  Future<void> signIn({required String email, required String password});
  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  });
  Future<void> sendPasswordReset({required String email});
  Future<void> signOut();
  Future<UserProfile> fetchMyProfile();
  Future<UserProfile> updateMyProfile({
    required String fullName,
    String? phone,
    String? avatarUrl,
  });
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository({
    required AppConfig config,
    required SecureStorageService storage,
    required ApiClient apiClient,
  })  : _config = config,
        _storage = storage,
        _apiClient = apiClient;

  final AppConfig _config;
  final SecureStorageService _storage;
  final ApiClient _apiClient;

  SupabaseClient get _supabase {
    if (!_config.isSupabaseConfigured) {
      throw const AppException(
        message:
            'Supabase is not configured. Pass SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define-from-file=env.json.',
        code: 'SUPABASE_NOT_CONFIGURED',
      );
    }
    return Supabase.instance.client;
  }

  @override
  Future<String?> getCurrentAccessToken() async {
    if (!_config.isSupabaseConfigured) {
      return _storage.readAccessToken();
    }
    final session = _supabase.auth.currentSession;
    if (session == null) {
      await _storage.saveAccessToken(null);
      return null;
    }
    if (session.isExpired) {
      try {
        final refreshed = await _supabase.auth.refreshSession();
        final token = refreshed.session?.accessToken;
        await _storage.saveAccessToken(token);
        return token;
      } catch (_) {
        await _storage.saveAccessToken(null);
        return null;
      }
    }
    await _storage.saveAccessToken(session.accessToken);
    return session.accessToken;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final token = response.session?.accessToken;
      if (token == null || token.isEmpty) {
        throw const AppException(
          message: 'No active session returned. Please verify your email.',
          code: 'AUTHENTICATION_ERROR',
        );
      }
      await _storage.saveAccessToken(token);
    } on AuthException catch (exc) {
      throw AppException(
        message: exc.message,
        code: 'AUTH_ERROR',
        statusCode: int.tryParse(exc.statusCode ?? ''),
      );
    }
  }

  @override
  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) async {
    try {
      final response = await _supabase.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'full_name': fullName.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        },
      );
      final token = response.session?.accessToken;
      if (token != null && token.isNotEmpty) {
        await _storage.saveAccessToken(token);
        return const RegistrationResult(requiresEmailConfirmation: false);
      }
      return const RegistrationResult(requiresEmailConfirmation: true);
    } on AuthException catch (exc) {
      throw AppException(
        message: exc.message,
        code: 'AUTH_ERROR',
        statusCode: int.tryParse(exc.statusCode ?? ''),
      );
    }
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    try {
      await _supabase.auth.resetPasswordForEmail(email.trim());
    } on AuthException catch (exc) {
      throw AppException(
        message: exc.message,
        code: 'AUTH_ERROR',
        statusCode: int.tryParse(exc.statusCode ?? ''),
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      if (_config.isSupabaseConfigured) {
        await _supabase.auth.signOut();
      }
    } finally {
      await _storage.clearAuthSession();
    }
  }

  @override
  Future<UserProfile> fetchMyProfile() async {
    final json = await _apiClient.get('/auth/me') as Map<String, dynamic>;
    return UserProfile.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<UserProfile> updateMyProfile({
    required String fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    final json = await _apiClient.patch(
      '/auth/me',
      data: {
        'full_name': fullName.trim(),
        'phone': phone?.trim().isEmpty == true ? null : phone?.trim(),
        if (avatarUrl != null)
          'avatar_url': avatarUrl.trim().isEmpty ? null : avatarUrl.trim(),
      },
    ) as Map<String, dynamic>;
    return UserProfile.fromJson(json['data'] as Map<String, dynamic>);
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final storage = ref.watch(secureStorageProvider);
  return ApiClient(
    config: config,
    onUnauthorized: () {
      ref.read(authControllerProvider.notifier).handleUnauthorized();
    },
    tokenProvider: () async {
      if (config.isSupabaseConfigured) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session != null && !session.isExpired) {
          return session.accessToken;
        }
      }
      return storage.readAccessToken();
    },
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(
    config: ref.watch(appConfigProvider),
    storage: ref.watch(secureStorageProvider),
    apiClient: ref.watch(apiClientProvider),
  );
});
