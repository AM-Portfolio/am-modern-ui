import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:am_common/am_common.dart';

import 'support_models.dart';

/// Support tickets against am-user-platform (`/v1/user-platform/support/*`).
class SupportApiService {
  SupportApiService(this._dio);

  final Dio _dio;

  static String get baseUrl {
    final root = EnvDomains.userPlatform.trim();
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

  Future<SupportIssueList> listIssues({int limit = 50, int offset = 0}) async {
    final response = await _dio.get(
      'v1/user-platform/support/issues',
      queryParameters: {'limit': limit, 'offset': offset},
    );
    _ensureOk(response);
    return SupportIssueList.fromJson(_unwrapData(response.data));
  }

  Future<SupportIssue> getIssue(String id) async {
    final response = await _dio.get('v1/user-platform/support/issues/$id');
    _ensureOk(response);
    return SupportIssue.fromJson(_unwrapData(response.data));
  }

  Future<SupportIssue> createIssue({
    required String title,
    required String description,
    required String category,
    String module = 'other',
    String? titlePresetId,
    List<String> attachmentUrls = const [],
    String? pageUrl,
    String? appVersion,
  }) async {
    final response = await _dio.post(
      'v1/user-platform/support/issues',
      data: {
        'title': title,
        'description': description,
        'category': category,
        'module': module,
        'title_preset_id': ?titlePresetId,
        'platform': currentPlatform(),
        'attachment_urls': attachmentUrls,
        'page_url': ?pageUrl,
        'app_version': ?appVersion,
      },
    );
    _ensureOk(response);
    return SupportIssue.fromJson(_unwrapData(response.data));
  }

  Future<SupportIssue> updateIssue(
    String id, {
    String? title,
    String? description,
    String? category,
    String? module,
    List<String>? attachmentUrls,
  }) async {
    final response = await _dio.patch(
      'v1/user-platform/support/issues/$id',
      data: {
        'title': ?title,
        'description': ?description,
        'category': ?category,
        'module': ?module,
        'attachment_urls': ?attachmentUrls,
      },
    );
    _ensureOk(response);
    return SupportIssue.fromJson(_unwrapData(response.data));
  }

  Future<SupportIssue> cancelIssue(String id) async {
    final response = await _dio.delete('v1/user-platform/support/issues/$id');
    _ensureOk(response);
    return SupportIssue.fromJson(_unwrapData(response.data));
  }

  Future<List<SupportComment>> listComments(String issueId) async {
    final response =
        await _dio.get('v1/user-platform/support/issues/$issueId/comments');
    _ensureOk(response);
    final data = response.data;
    List<dynamic> raw;
    if (data is Map && data['data'] is List) {
      raw = data['data'] as List<dynamic>;
    } else if (data is List) {
      raw = data;
    } else {
      raw = const [];
    }
    return raw
        .whereType<Object>()
        .map(
          (e) => SupportComment.fromJson(
            e is Map<String, dynamic>
                ? e
                : Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  Future<SupportComment> addComment(String issueId, String body) async {
    final response = await _dio.post(
      'v1/user-platform/support/issues/$issueId/comments',
      data: {'body': body},
    );
    _ensureOk(response);
    return SupportComment.fromJson(_unwrapData(response.data));
  }

  void _ensureOk(Response<dynamic> response) {
    final code = response.statusCode ?? 0;
    if (code >= 200 && code < 300) return;
    throw DioException(
      requestOptions: response.requestOptions,
      response: response,
      type: DioExceptionType.badResponse,
      message: 'Support API HTTP $code',
    );
  }

  Map<String, dynamic> _unwrapData(Object? body) {
    if (body is! Map) {
      throw const FormatException('Support API returned non-object body');
    }
    final map = Map<String, dynamic>.from(body);
    final data = map['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (map.containsKey('items') || map.containsKey('id')) return map;
    throw const FormatException('Support API missing data envelope');
  }
}
