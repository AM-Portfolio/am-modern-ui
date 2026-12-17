import 'package:flutter_test/flutter_test.dart';
import 'package:am_common/core/config/config_service.dart';

void main() {
  test('OMS defaults to the host-root ingress', () {
    final omsBase = ConfigService.config.api.oms!.baseUrl;

    // Wallet/order routes are owned by am-oms at /v1/*, not Java /trade.
    expect(omsBase, isNot(endsWith('/trade')));
  });
}
