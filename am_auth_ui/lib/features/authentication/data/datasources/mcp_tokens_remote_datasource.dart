import 'package:dio/dio.dart';

import '../../../../core/constants/auth_endpoints.dart';
import '../../../../core/services/secure_storage_service.dart';
import '../models/mcp_token_model.dart';

/// Another user, as an admin finds them by email or name.
typedef McpTokenOwner = ({String id, String email});

abstract class McpTokensApi {
  Future<List<McpTokenModel>> listTokens();

  /// Returns the secret. It cannot be read again.
  Future<String> createToken({
    required String label,
    required McpTokenAccess access,
    required int ttlDays,
  });

  Future<void> revokeToken(String tokenId);

  Future<List<McpTokenOwner>> findUsers(String query);

  Future<List<McpTokenModel>> listUserTokens(String userId);

  Future<void> revokeUserToken(String userId, String tokenId);
}

class McpTokensRemoteDataSource implements McpTokensApi {
  McpTokensRemoteDataSource(
    this._dio, {
    required SecureStorageService storage,
    required Dio cookieDio,
  })  : _storage = storage,
        _cookieDio = cookieDio;

  final Dio _dio;
  final SecureStorageService _storage;
  final Dio _cookieDio;

  Future<Dio> _client() async {
    final token = await _storage.getAccessToken();
    final usesCookie = token == 'bff_cookie_session' ||
        token?.startsWith('web-access-') == true;
    return usesCookie ? _cookieDio : _dio;
  }

  Options _options(Dio client) => Options(
        extra: client == _cookieDio ? const {'withCredentials': true} : null,
      );

  Future<List<Map<String, dynamic>>> _getList(
    String url, {
    Map<String, dynamic>? query,
  }) async {
    final client = await _client();
    final response = await client.get<List<dynamic>>(
      url,
      queryParameters: query,
      options: _options(client),
    );
    return (response.data ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  Future<void> _delete(String url) async {
    final client = await _client();
    await client.delete(url, options: _options(client));
  }

  @override
  Future<List<McpTokenModel>> listTokens() async =>
      (await _getList(AuthEndpoints.identityMcpTokens))
          .map(McpTokenModel.fromJson)
          .toList();

  @override
  Future<String> createToken({
    required String label,
    required McpTokenAccess access,
    required int ttlDays,
  }) async {
    final client = await _client();
    final response = await client.post<Map<String, dynamic>>(
      AuthEndpoints.identityMcpTokens,
      data: {'label': label, 'access_tier': access.tier, 'ttl_days': ttlDays},
      options: _options(client),
    );
    return response.data!['token'] as String;
  }

  @override
  Future<void> revokeToken(String tokenId) =>
      _delete(AuthEndpoints.identityMcpToken(tokenId));

  @override
  Future<List<McpTokenOwner>> findUsers(String query) async => (await _getList(
        AuthEndpoints.identityAdminUsers,
        query: {'q': query, 'max': 10},
      ))
          .map((u) => (
                id: u['id'] as String,
                email: (u['email'] ?? u['username'] ?? u['id']) as String,
              ))
          .toList();

  @override
  Future<List<McpTokenModel>> listUserTokens(String userId) async =>
      (await _getList(AuthEndpoints.identityAdminMcpTokens(userId)))
          .map(McpTokenModel.fromJson)
          .toList();

  @override
  Future<void> revokeUserToken(String userId, String tokenId) =>
      _delete('${AuthEndpoints.identityAdminMcpTokens(userId)}/$tokenId');
}
