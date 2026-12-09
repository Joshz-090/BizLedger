import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/authentication/domain/user_profile.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

enum AuthStatus { initializing, unauthenticated, authenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.errorMessage,
  });

  const AuthState.initializing() : this(status: AuthStatus.initializing);
  const AuthState.unauthenticated({String? errorMessage})
      : this(status: AuthStatus.unauthenticated, errorMessage: errorMessage);
  const AuthState.authenticated(UserProfile user)
      : this(status: AuthStatus.authenticated, user: user);

  final AuthStatus status;
  final UserProfile? user;
  final String? errorMessage;

  bool get isAuthenticated => status == AuthStatus.authenticated && user != null;
}

class AuthController extends Notifier<AuthState> {
  bool _bootstrapped = false;

  @override
  AuthState build() {
    if (!_bootstrapped) {
      _bootstrapped = true;
      Future.microtask(bootstrap);
    }
    return const AuthState.initializing();
  }

  Future<void> bootstrap() async {
    state = const AuthState.initializing();
    try {
      final authRepo = ref.read(authRepositoryProvider);
      final token = await authRepo.getCurrentAccessToken();
      if (token == null || token.isEmpty) {
        ref.read(businessControllerProvider.notifier).reset();
        state = const AuthState.unauthenticated();
        return;
      }

      final profile = await authRepo.fetchMyProfile();
      await ref.read(businessControllerProvider.notifier).loadBusinesses();
      state = AuthState.authenticated(profile);
    } on AppException catch (exc) {
      if (exc.isUnauthorized) {
        await ref.read(authRepositoryProvider).signOut();
      }
      ref.read(businessControllerProvider.notifier).reset();
      state = AuthState.unauthenticated(errorMessage: exc.message);
    } catch (_) {
      ref.read(businessControllerProvider.notifier).reset();
      state = const AuthState.unauthenticated();
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    final authRepo = ref.read(authRepositoryProvider);
    await authRepo.signIn(email: email, password: password);
    final profile = await authRepo.fetchMyProfile();
    await ref.read(businessControllerProvider.notifier).loadBusinesses();
    state = AuthState.authenticated(profile);
  }

  Future<RegistrationResult> register({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) async {
    final authRepo = ref.read(authRepositoryProvider);
    final result = await authRepo.register(
      fullName: fullName,
      email: email,
      password: password,
      phone: phone,
    );
    if (!result.requiresEmailConfirmation) {
      final profile = await authRepo.fetchMyProfile();
      await ref.read(businessControllerProvider.notifier).loadBusinesses();
      state = AuthState.authenticated(profile);
    }
    return result;
  }

  Future<void> sendPasswordReset({required String email}) {
    return ref.read(authRepositoryProvider).sendPasswordReset(email: email);
  }

  Future<void> updateProfile({
    required String fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    final updated = await ref.read(authRepositoryProvider).updateMyProfile(
          fullName: fullName,
          phone: phone,
          avatarUrl: avatarUrl,
        );
    state = AuthState.authenticated(updated);
  }

  Future<void> handleUnauthorized() async {
    if (state.status == AuthStatus.unauthenticated) return;
    await signOut();
    state = const AuthState.unauthenticated(
      errorMessage: 'Your session expired. Please sign in again.',
    );
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    ref.read(businessControllerProvider.notifier).reset();
    state = const AuthState.unauthenticated();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
