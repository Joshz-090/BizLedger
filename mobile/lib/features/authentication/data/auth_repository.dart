import 'dart:async';
import 'dart:io';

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

  AppException _mapAuthError(Object exc) {
    if (exc is AppException) return exc;
    if (exc is SocketException) {
      return const AppException(
        message: 'No internet connection. Please turn on Wi-Fi or mobile data and try again.',
        code: 'NO_INTERNET',
      );
    }
    if (exc is TimeoutException) {
      return const AppException(
        message: 'The server took too long to respond. Please check your internet and try again.',
        code: 'SERVER_UNAVAILABLE',
      );
    }
    if (exc is AuthException) {
      final rawMsg = exc.message;
      final low = rawMsg.toLowerCase();
      final status = int.tryParse(exc.statusCode ?? '');
      if (low.contains('invalid login credentials') ||
          low.contains('invalid_credentials')) {
        return AppException(
          message: 'Incorrect email or password. Please check your details and try again.',
          code: 'INVALID_CREDENTIALS',
          statusCode: status,
        );
      }
      if (low.contains('email not confirmed')) {
        return AppException(
          message: 'Your email is not confirmed yet. Please open the confirmation link in your email first.',
          code: 'EMAIL_NOT_CONFIRMED',
          statusCode: status,
        );
      }
      if (low.contains('already registered') || low.contains('already exists')) {
        return AppException(
          message: 'An account with this email already exists. Try signing in instead.',
          code: 'EMAIL_ALREADY_REGISTERED',
          statusCode: status,
        );
      }
      if (low.contains('password should be at least') || low.contains('weak')) {
        return AppException(
          message: 'Please choose a stronger password (at least 8 characters).',
          code: 'WEAK_PASSWORD',
          statusCode: status,
        );
      }
      if (low.contains('unable to validate email') || low.contains('invalid format')) {
        return AppException(
          message: 'Please enter a valid email address.',
          code: 'INVALID_EMAIL',
          statusCode: status,
        );
      }
      if (status == 429 || low.contains('rate limit') || low.contains('security purposes')) {
        return const AppException(
          message: 'Too many attempts. Please wait a minute and try again.',
          code: 'RATE_LIMITED',
          statusCode: 429,
        );
      }
      if (low.contains('socketexception') ||
          low.contains('failed host lookup') ||
          low.contains('clientexception')) {
        return const AppException(
          message: 'No internet connection. Please turn on Wi-Fi or mobile data and try again.',
          code: 'NO_INTERNET',
        );
      }
      return AppException(
        message: rawMsg,
        code: 'AUTH_ERROR',
        statusCode: status,
      );
    }

    final low = exc.toString().toLowerCase();
    if (low.contains('socketexception') ||
        low.contains('failed host lookup') ||
        low.contains('no address associated') ||
        low.contains('network is unreachable') ||
        low.contains('clientexception')) {
      return const AppException(
        message: 'No internet connection. Please turn on Wi-Fi or mobile data and try again.',
        code: 'NO_INTERNET',
      );
    }
    if (low.contains('timeout') || low.contains('connection refused')) {
      return const AppException(
        message: 'The server is not responding right now. Please try again in a moment.',
        code: 'SERVER_UNAVAILABLE',
      );
    }
    return const AppException(
      message: 'Something went wrong while signing in. Please try again.',
      code: 'AUTH_ERROR',
    );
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
          message: 'Your email is not confirmed yet. Please verify your email first.',
          code: 'EMAIL_NOT_CONFIRMED',
        );
      }
      await _storage.saveAccessToken(token);
    } catch (exc) {
      throw _mapAuthError(exc);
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
        emailRedirectTo: _config.emailRedirectUrl,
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
    } catch (exc) {
      throw _mapAuthError(exc);
    }
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    try {
      await _supabase.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: _config.emailRedirectUrl,
      );
    } catch (exc) {
      throw _mapAuthError(exc);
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
