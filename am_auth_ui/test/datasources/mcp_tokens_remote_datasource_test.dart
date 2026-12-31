import 'dart:convert';
import 'dart:typed_data';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Storage extends Fake implements SecureStorageService {
  _Storage(this.token);
  final String token;
  @override
  Future<String?> getAccessToken({bool checkExpiry = true}) async => token;
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body);
  final Object body;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  McpTokensRemoteDataSource source(_Adapter bearer, _Adapter cookie, String token) =>
      McpTokensRemoteDataSource(
        Dio()..httpClientAdapter = bearer,
        storage: _Storage(token),
        cookieDio: Dio()..httpClientAdapter = cookie,
      );

  test('create sends the access tier and lifetime and returns the secret', () async {
    final bearer = _Adapter({'token': 'amt_secret'});
    final secret = await source(bearer, _Adapter({}), 'jwt').createToken(
      label: 'laptop',
      access: McpTokenAccess.createRead,
      ttlDays: 30,
    );
    expect(secret, 'amt_secret');
    expect(bearer.requests.single.method, 'POST');
    expect(bearer.requests.single.path, endsWith('/users/me/mcp-tokens'));
    expect(bearer.requests.single.data,
        {'label': 'laptop', 'access_tier': 'create_read', 'ttl_days': 30});
  });

  test('a cookie session uses the cookie client', () async {
    final bearer = _Adapter([]);
    final cookie = _Adapter([]);
    await source(bearer, cookie, 'bff_cookie_session').listTokens();
    expect(bearer.requests, isEmpty);
    expect(cookie.requests, hasLength(1));
  });

  test('admin revoke targets that user and token', () async {
    final bearer = _Adapter({});
    await source(bearer, _Adapter({}), 'jwt').revokeUserToken('u1', 't1');
    expect(bearer.requests.single.method, 'DELETE');
    expect(bearer.requests.single.path, endsWith('/admin/users/u1/mcp-tokens/t1'));
  });

  test('access and lifetime are read back from a listed token', () {
    final token = McpTokenModel.fromJson({
      'token_id': 't1',
      'label': 'laptop',
      'scope': 'openid profile mcp:read mcp:create',
      'status': 'active',
      'created_at': 0,
      'expires_at': 90 * 86400,
    });
    expect(token.access, McpTokenAccess.createRead);
    expect(token.ttlDays, 90);
    expect(token.isActive, isTrue);
  });
}
