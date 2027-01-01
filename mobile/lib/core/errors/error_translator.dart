import 'dart:async';
import 'dart:io';

import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/l10n/app_strings.dart';

/// Converts raw exceptions, network errors, and backend codes into clear,
/// non-technical messages in the user's selected language (English / Amharic).
class ErrorTranslator {
  static String toUserMessage(Object error, AppStrings s) {
    if (error is SocketException) {
      return s.errNoInternet;
    }
    if (error is TimeoutException) {
      return s.errServerUnavailable;
    }

    if (error is AppException) {
      switch (error.code) {
        case 'NO_INTERNET':
          return s.errNoInternet;
        case 'SERVER_UNAVAILABLE':
          return s.errServerUnavailable;
        case 'INVALID_CREDENTIALS':
          return s.errInvalidCredentials;
        case 'EMAIL_NOT_CONFIRMED':
          return s.errEmailNotConfirmed;
        case 'EMAIL_ALREADY_REGISTERED':
          return s.errEmailAlreadyRegistered;
        case 'WEAK_PASSWORD':
          return s.errWeakPassword;
        case 'INVALID_EMAIL':
          return s.errInvalidEmailFormat;
        case 'RATE_LIMITED':
          return s.errRateLimited;
        case 'AUTHENTICATION_ERROR':
          return s.errSessionExpired;
        case 'SUPABASE_NOT_CONFIGURED':
          return s.errServiceNotReady;
        case 'SERVER_ERROR':
          return s.errServerInternal;
      }

      if (error.statusCode != null) {
        if (error.statusCode == 401) return s.errSessionExpired;
        if (error.statusCode == 429) return s.errRateLimited;
        if (error.statusCode == 502 ||
            error.statusCode == 503 ||
            error.statusCode == 504) {
          return s.errServerUnavailable;
        }
        if (error.statusCode! >= 500) return s.errServerInternal;
      }
    }

    final raw = error.toString().trim();
    final low = raw.toLowerCase();

    // Detect network / DNS / offline problems before leaking developer text
    if (_containsAny(low, const [
      'socketexception',
      'failed host lookup',
      'no address associated with hostname',
      'network is unreachable',
      'software caused connection abort',
      'connection reset by peer',
      'errno = 7',
      'clientexception',
      'connection errored',
    ])) {
      return s.errNoInternet;
    }

    // Detect server down / refused / timeout / waking up
    if (_containsAny(low, const [
      'connection refused',
      'connection timed out',
      'receive timeout',
      'connection timeout',
      'timeoutexception',
      '502 bad gateway',
      '503 service unavailable',
      '504 gateway',
      'unable to reach bizledger server',
    ])) {
      return s.errServerUnavailable;
    }

    // Auth-specific problems
    if (_containsAny(low, const [
      'invalid login credentials',
      'invalid_credentials',
      'wrong password',
      'user not found',
    ])) {
      return s.errInvalidCredentials;
    }
    if (_containsAny(low, const ['email not confirmed', 'email_not_confirmed'])) {
      return s.errEmailNotConfirmed;
    }
    if (_containsAny(low, const [
      'user already registered',
      'already been registered',
      'already registered',
    ])) {
      return s.errEmailAlreadyRegistered;
    }
    if (_containsAny(low, const [
      'password should be at least',
      'weak_password',
      'weak password',
    ])) {
      return s.errWeakPassword;
    }
    if (_containsAny(low, const [
      'unable to validate email',
      'invalid format',
      'invalid_email',
    ])) {
      return s.errInvalidEmailFormat;
    }
    if (_containsAny(low, const [
      'rate limit',
      'too many requests',
      'security purposes',
      '429',
    ])) {
      return s.errRateLimited;
    }
    if (_containsAny(low, const [
      'jwt',
      'session expired',
      'token expired',
      'not authenticated',
    ])) {
      return s.errSessionExpired;
    }
    if (_containsAny(low, const [
      'supabase is not configured',
      'dart-define',
    ])) {
      return s.errServiceNotReady;
    }
    if (_containsAny(low, const [
      'invalid invitation token',
      'string should have at least 8 characters',
      'invitation is no longer valid',
    ])) {
      return s.errInvalidInviteToken;
    }
    if (low.contains('invitation has expired')) {
      return s.errInviteExpired;
    }
    if (low.contains('different email address')) {
      return s.errInviteWrongEmail;
    }
    if (low.contains('already an active member')) {
      return s.errInviteAlreadyMember;
    }

    // If the string looks like raw developer code/trace, replace with friendly text
    if (_looksTechnical(raw)) {
      return s.errGenericFriendly;
    }

    return raw.isEmpty ? s.errGenericFriendly : raw;
  }

  static bool _containsAny(String haystack, List<String> needles) {
    for (final n in needles) {
      if (haystack.contains(n)) return true;
    }
    return false;
  }

  static bool _looksTechnical(String text) {
    final low = text.toLowerCase();
    return low.contains('exception') ||
        low.contains('stacktrace') ||
        low.contains('http://') ||
        low.contains('https://') ||
        low.contains('errno') ||
        low.contains('dioerror') ||
        low.contains('type \'') ||
        low.contains('null check') ||
        text.contains('{') ||
        text.contains('[');
  }
}
