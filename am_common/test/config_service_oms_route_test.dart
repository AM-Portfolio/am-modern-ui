import 'package:flutter_test/flutter_test.dart';
import 'package:am_common/core/config/config_service.dart';

void main() {
  test('OMS defaults to the trade gateway prefix', () {
    final omsBase = ConfigService.config.api.oms!.baseUrl;

    // Resources stay relative (/v1/prefs); the gateway prefix belongs here.
    expect(omsBase, endsWith('/trade'));
  });
}
