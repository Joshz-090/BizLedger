import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/config/app_config.dart';
import 'package:bizledger/core/errors/app_exception.dart';

/// Centralized HTTP client for FastAPI communication with automatic auth headers.
class ApiClient {
  ApiClient({
    required AppConfig config,
    required Future<String?> Function() tokenProvider,
    this.onUnauthorized,
    Dio? dio,
  })  : _tokenProvider = tokenProvider,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: config.apiBaseUrl,
                connectTimeout: const Duration(seconds: 45),
                receiveTimeout: const Duration(seconds: 60),
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokenProvider();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (err, handler) {
          if (err.response?.statusCode == 401) {
            onUnauthorized?.call();
          }
          handler.next(err);
        },
      ),
    );
  }

  final Dio _dio;
  final Future<String?> Function() _tokenProvider;
  final void Function()? onUnauthorized;

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    return _send(() => _dio.get<dynamic>(path, queryParameters: queryParameters));
  }

  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    return _send(
      () => _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      ),
    );
  }

  Future<dynamic> patch(
    String path, {
    Object? data,
  }) async {
    return _send(() => _dio.patch<dynamic>(path, data: data));
  }

  Future<dynamic> put(
    String path, {
    Object? data,
  }) async {
    return _send(() => _dio.put<dynamic>(path, data: data));
  }

  Future<dynamic> delete(String path) async {
    return _send(() => _dio.delete<dynamic>(path));
  }

  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      return response.data;
    } on DioException catch (exc) {
      throw _mapDioException(exc);
    } on SocketException {
      throw const AppException(
        message: 'No internet connection. Please turn on Wi-Fi or mobile data and try again.',
        code: 'NO_INTERNET',
      );
    } on TimeoutException {
      throw const AppException(
        message: 'The BizLedger server is starting up or not responding right now. Please wait a moment and try again.',
        code: 'SERVER_UNAVAILABLE',
      );
    } catch (exc) {
      if (exc is AppException) rethrow;
      throw const AppException(
        message: 'Something went wrong. Please check your connection and try again.',
        code: 'UNKNOWN_ERROR',
      );
    }
  }

  AppException _mapDioException(DioException exc) {
    final status = exc.response?.statusCode;
    final body = exc.response?.data;
    if (body is Map<String, dynamic>) {
      final err = body['error'];
      if (err is Map<String, dynamic>) {
        return AppException(
          message: err['message']?.toString() ?? 'Request could not be completed.',
          code: err['code']?.toString() ?? 'API_ERROR',
          statusCode: status,
        );
      }
      final detail = body['detail'];
      if (detail != null) {
        final detailMsg = detail is List && detail.isNotEmpty
            ? (detail.first is Map
                  ? detail.first['msg']?.toString() ?? 'Please check the information you entered.'
                  : detail.first.toString())
            : detail.toString();
        return AppException(
          message: detailMsg,
          code: 'API_ERROR',
          statusCode: status,
        );
      }
    }

    if (exc.error is SocketException) {
      return const AppException(
        message: 'No internet connection. Please turn on Wi-Fi or mobile data and try again.',
        code: 'NO_INTERNET',
      );
    }

    if (exc.type == DioExceptionType.connectionError) {
      final msgLow = (exc.message ?? '').toLowerCase();
      if (msgLow.contains('failed host lookup') ||
          msgLow.contains('no address associated') ||
          msgLow.contains('network is unreachable')) {
        return const AppException(
          message: 'No internet connection. Please turn on Wi-Fi or mobile data and try again.',
          code: 'NO_INTERNET',
        );
      }
      return const AppException(
        message: 'The BizLedger server is starting up or not responding right now. Please wait a moment and try again.',
        code: 'SERVER_UNAVAILABLE',
      );
    }

    if (exc.type == DioExceptionType.connectionTimeout ||
        exc.type == DioExceptionType.receiveTimeout ||
        exc.type == DioExceptionType.sendTimeout ||
        status == 502 ||
        status == 503 ||
        status == 504) {
      return AppException(
        message: 'The BizLedger server is starting up or not responding right now. Please wait a moment and try again.',
        code: 'SERVER_UNAVAILABLE',
        statusCode: status,
      );
    }

    if (status == 429) {
      return const AppException(
        message: 'Too many attempts. Please wait a minute and try again.',
        code: 'RATE_LIMITED',
        statusCode: 429,
      );
    }

    if (status != null && status >= 500) {
      return AppException(
        message: 'Something went wrong on our server. Please try again in a moment.',
        code: 'SERVER_ERROR',
        statusCode: status,
      );
    }

    return AppException(
      message: 'Could not reach the BizLedger server. Please check your connection and try again.',
      code: 'SERVER_UNAVAILABLE',
      statusCode: status,
    );
  }
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
