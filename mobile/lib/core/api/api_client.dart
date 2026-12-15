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
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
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
    } catch (exc) {
      if (exc is AppException) rethrow;
      throw AppException(message: 'Unexpected error: $exc');
    }
  }

  AppException _mapDioException(DioException exc) {
    final status = exc.response?.statusCode;
    final body = exc.response?.data;
    if (body is Map<String, dynamic>) {
      final err = body['error'];
      if (err is Map<String, dynamic>) {
        return AppException(
          message: err['message']?.toString() ?? 'Request failed',
          code: err['code']?.toString() ?? 'API_ERROR',
          statusCode: status,
        );
      }
      if (body['detail'] != null) {
        return AppException(
          message: body['detail'].toString(),
          code: 'API_ERROR',
          statusCode: status,
        );
      }
    }

    if (exc.type == DioExceptionType.connectionTimeout ||
        exc.type == DioExceptionType.receiveTimeout ||
        exc.type == DioExceptionType.connectionError) {
      return const AppException(
        message: 'Unable to reach BizLedger server. Check your connection and API URL.',
        code: 'NETWORK_ERROR',
      );
    }

    return AppException(
      message: exc.message ?? 'Network request failed',
      code: 'HTTP_ERROR',
      statusCode: status,
    );
  }
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
