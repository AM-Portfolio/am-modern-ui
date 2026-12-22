import 'dart:async';

import 'package:am_library/core/network/api_client.dart';
import 'package:am_library/core/telemetry/telemetry_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// A JWT that expires in 2100, so the client accepts it.
const _token = 'eyJhbGciOiJub25lIn0.eyJleHAiOjQxMDI0NDQ4MDB9.secretsignature';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GetIt.I.registerSingleton<TelemetryService>(TelemetryService()));

  test('a refused request does not repeat what was sent', () async {
    FlutterSecureStorage.setMockInitialValues(
        {'access_token': _token, 'token_expiry': '2099-01-01T00:00:00.000'});
    final client = ApiClient(
      baseUrl: 'https://example.invalid',
      client: MockClient((_) async => http.Response(
          '{"detail":[{"loc":["body","password"],"msg":"too short","input":"hunter2-secret"}]}',
          422)),
    );
    Object? thrown;
    final logged = <String>[];
    await runZoned(
      () async {
        try {
          await client.post('/password', parser: (_) {}, body: {'password': 'hunter2-secret'});
        } catch (e) {
          thrown = e;
        }
      },
      zoneSpecification: ZoneSpecification(
        print: (_, __, ___, line) => logged.add(line),
      ),
    );
    expect('$thrown', contains('too short'));
    expect('$thrown', isNot(contains('hunter2-secret')));
    expect(logged.join('\n'), isNot(contains('hunter2-secret')));
  });

  test('requests are logged without the token or the body', () async {
    FlutterSecureStorage.setMockInitialValues(
        {'access_token': _token, 'token_expiry': '2099-01-01T00:00:00.000'});
    final sent = <http.Request>[];
    final client = ApiClient(
      baseUrl: 'https://example.invalid',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response('{}', 200);
      }),
    );

    final logged = <String>[];
    await runZoned(
      () async {
        await client.get('/things', parser: (_) {});
        await client.post('/password', parser: (_) {}, body: {'password': 'hunter2-secret'});
      },
      zoneSpecification: ZoneSpecification(
        print: (_, __, ___, line) => logged.add(line),
      ),
    );

    // The request really carried both, and the logger really ran.
    expect(sent.first.headers['Authorization'], 'Bearer $_token');
    expect(sent.last.body, contains('hunter2-secret'));
    final all = logged.join('\n');
    expect(all, contains('GET https://example.invalid/things'));
    expect(all, isNot(contains('secretsignature')));
    expect(all, isNot(contains('hunter2-secret')));
  });
}
