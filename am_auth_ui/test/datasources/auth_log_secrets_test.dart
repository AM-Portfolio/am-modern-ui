import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:am_auth_ui/features/authentication/data/datasources/auth_remote_datasource.dart';
import 'package:am_auth_ui/features/authentication/data/datasources/identity_auth_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Reply implements HttpClientAdapter {
  _Reply(this.status, this.body);
  final int status;
  final Object body;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream,
          Future<void>? cancelFuture) async =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

Future<String> logsOf(Future<Object?> Function() call) async {
  final logged = <String>[];
  await runZoned(
    () async {
      try {
        await call();
      } catch (_) {
        // only what was logged matters here
      }
    },
    zoneSpecification: ZoneSpecification(
      print: (_, __, ___, line) => logged.add(line),
    ),
  );
  return logged.join('\n');
}

Dio dio(int status, Object body) =>
    Dio(BaseOptions(baseUrl: 'https://example.invalid'))
      ..httpClientAdapter = _Reply(status, body);

const signedIn = {
  'user_id': 'u1',
  'email': 'a@example.invalid',
  'access_token': 'SECRET-ACCESS',
  'refresh_token': 'SECRET-REFRESH',
  'user': {'id': 'u1', 'email': 'a@example.invalid'},
};

// FastAPI echoes what was sent when it refuses a request.
const refused = {
  'detail': [
    {'loc': ['body', 'password'], 'msg': 'too short', 'input': 'SECRET-PASSWORD'}
  ]
};

void main() {
  test('email sign-in does not log the tokens', () async {
    final logs = await logsOf(
        () => AuthRemoteDataSource(dio(200, signedIn)).emailLogin('a@example.invalid', 'SECRET-PASSWORD'));
    expect(logs, isNotEmpty);
    expect(logs, isNot(contains('SECRET')));
  });

  test('Google sign-in does not log the tokens', () async {
    final logs = await logsOf(
        () => AuthRemoteDataSource(dio(200, signedIn)).googleLogin('SECRET-ID-TOKEN'));
    expect(logs, isNotEmpty);
    expect(logs, isNot(contains('SECRET')));
  });

  for (final (name, call) in <(String, Future<Object?> Function(Dio))>[
    ('sign-in', (d) => AuthRemoteDataSource(d).emailLogin('a@example.invalid', 'x')),
    ('Google sign-in', (d) => AuthRemoteDataSource(d).googleLogin('x')),
    ('identity sign-in', (d) => IdentityAuthRemoteDataSource(d).emailLogin('a@example.invalid', 'x')),
    ('identity Google sign-in', (d) => IdentityAuthRemoteDataSource(d).googleLogin('x')),
    (
      'identity registration',
      (d) => IdentityAuthRemoteDataSource(d)
          .register(name: 'A', email: 'a@example.invalid', password: 'x')
    ),
  ]) {
    test('a refused $name does not log what was sent', () async {
      final logs = await logsOf(() => call(dio(422, refused)));
      expect(logs, isNot(contains('SECRET')));
      expect(logs, contains('422'));
    });
  }
}
