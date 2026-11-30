import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:am_common/am_common.dart';

/// Identity acquisition set-once (`PATCH /users/me/acquisition`).
class AcquisitionApiService {
  AcquisitionApiService(this._dio);

  final Dio _dio;

  static String get baseUrl {
    final root = EnvDomains.auth.trim();
    return root.endsWith('/') ? root : '$root/';
  }

  static String currentPlatform() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
        return 'android';
      default:
        return 'web';
    }
  }

  Future<Map<String, dynamic>> getMe() async {
    final response = await _dio.get('users/me');
    _ensureOk(response);
    final body = response.data;
    if (body is Map<String, dynamic>) return body;
    if (body is Map) return Map<String, dynamic>.from(body);
    throw const FormatException('Identity /users/me returned non-object');
  }

  Future<Map<String, dynamic>> setAcquisition({
    required String source,
    String? detail,
  }) async {
    final response = await _dio.patch(
      'users/me/acquisition',
      data: {
        'acquisition_source': source,
        if (detail != null && detail.trim().isNotEmpty)
          'acquisition_source_detail': detail.trim(),
        'platform': currentPlatform(),
      },
    );
    _ensureOk(response);
    final body = response.data;
    if (body is Map<String, dynamic>) return body;
    if (body is Map) return Map<String, dynamic>.from(body);
    return const {};
  }

  void _ensureOk(Response<dynamic> response) {
    final code = response.statusCode ?? 0;
    if (code >= 200 && code < 300) return;
    throw DioException(
      requestOptions: response.requestOptions,
      response: response,
      type: DioExceptionType.badResponse,
      message: 'Acquisition API HTTP $code',
    );
  }
}
