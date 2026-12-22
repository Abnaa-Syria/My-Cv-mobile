import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'config.dart';
import 'token_store.dart';

/// An API failure in the backend's shape: { error: { code, message, details } }.
class ApiException implements Exception {
  ApiException({this.status, required this.code, required this.message, this.details});

  final int? status;
  final String code;
  final String message;
  final dynamic details;

  bool get isNetwork => code == 'NETWORK';
  bool get isUnauthorized => status == 401;

  /// Field → first message, for showing errors under inputs.
  /// Validation errors come as { field: [messages] }; conflicts as { field: 'email' }.
  Map<String, String> get fieldErrors {
    final d = details;
    if (d is! Map) return const {};
    if (d['field'] is String) return {d['field'] as String: message};
    final out = <String, String>{};
    d.forEach((k, v) {
      if (v is List && v.isNotEmpty) out['$k'] = '${v.first}';
      if (v is String) out['$k'] = v;
    });
    return out;
  }

  static ApiException from(Object e) {
    if (e is ApiException) return e;
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['error'] is Map) {
        final err = data['error'] as Map;
        return ApiException(status: e.response?.statusCode, code: '${err['code']}', message: '${err['message']}', details: err['details']);
      }
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
        return ApiException(code: 'NETWORK', message: 'Can’t reach MyCV. Check your connection and try again.');
      }
      return ApiException(status: e.response?.statusCode, code: 'HTTP_${e.response?.statusCode ?? 0}', message: 'Something went wrong. Please try again.');
    }
    return ApiException(code: 'UNKNOWN', message: 'Something went wrong. Please try again.');
  }

  @override
  String toString() => message;
}

/// One Dio for the whole app. Adds the access token, refreshes it once on 401 (concurrent
/// requests share the same refresh) and reports a dead session through [onSessionExpired].
class Api {
  Api(this.tokens) {
    dio = Dio(BaseOptions(baseUrl: AppConfig.apiUrl, connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 30), headers: {'accept': 'application/json'}));
    dio.interceptors.add(InterceptorsWrapper(onRequest: _onRequest, onError: _onError));
  }

  final TokenStore tokens;
  late final Dio dio;
  VoidCallback? onSessionExpired;
  Future<bool>? _refreshing;

  static const _noAuth = ['/auth/login', '/auth/refresh', '/auth/forgot-password', '/auth/verify-otp', '/auth/reset-password', '/auth/password-policy'];

  void _onRequest(RequestOptions o, RequestInterceptorHandler h) {
    final access = tokens.access;
    if (access != null && !_noAuth.any(o.path.endsWith)) o.headers['authorization'] = 'Bearer $access';
    h.next(o);
  }

  Future<void> _onError(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    final retriable = e.response?.statusCode == 401 && !_noAuth.any(o.path.endsWith) && o.extra['retried'] != true && tokens.refresh != null;
    if (!retriable) return h.next(e);
    final ok = await (_refreshing ??= _refresh().whenComplete(() => _refreshing = null));
    if (!ok) {
      onSessionExpired?.call();
      return h.next(e);
    }
    try {
      o.extra['retried'] = true;
      o.headers['authorization'] = 'Bearer ${tokens.access}';
      h.resolve(await dio.fetch(o));
    } on DioException catch (err) {
      h.next(err);
    }
  }

  Future<bool> _refresh() async {
    try {
      final r = await dio.post('/auth/refresh', data: {'refreshToken': tokens.refresh});
      await tokens.save(access: r.data['accessToken'], refresh: r.data['refreshToken']);
      return true;
    } catch (_) {
      await tokens.clear();
      return false;
    }
  }

  // Thin helpers that turn every failure into an ApiException.
  Future<T> get<T>(String path, {Map<String, dynamic>? query}) => _wrap(() => dio.get(path, queryParameters: _clean(query)));
  Future<T> post<T>(String path, [Object? body]) => _wrap(() => dio.post(path, data: body));
  Future<T> put<T>(String path, [Object? body]) => _wrap(() => dio.put(path, data: body));
  Future<T> patch<T>(String path, [Object? body]) => _wrap(() => dio.patch(path, data: body));
  Future<T> delete<T>(String path) => _wrap(() => dio.delete(path));

  Future<T> _wrap<T>(Future<Response> Function() call) async {
    try {
      final r = await call();
      return r.data as T;
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    return {
      for (final e in q.entries)
        if (e.value != null && '${e.value}'.isNotEmpty) e.key: e.value,
    };
  }

  /// Step 1 of every upload: send the bytes, get back { id, originalName, mimeType, sizeBytes }.
  Future<Map<String, dynamic>> upload(Uint8List bytes, String filename, {void Function(double)? onProgress}) => _wrap(
    () => dio.post(
      '/uploads',
      data: FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)}),
      onSendProgress: onProgress == null ? null : (sent, total) => total > 0 ? onProgress(sent / total) : null,
    ),
  );

  /// Raw bytes of a protected file (documents and CVs need the auth header, so they're fetched here).
  Future<Uint8List> bytes(String path) async {
    final data = await _wrap<List<int>>(() => dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes)));
    return Uint8List.fromList(data);
  }

  /// Headers for authenticated images (candidate photos, documents).
  Map<String, String> get authHeaders => {if (tokens.access != null) 'authorization': 'Bearer ${tokens.access}'};

  String url(String path) => '${AppConfig.apiUrl}$path';
}
