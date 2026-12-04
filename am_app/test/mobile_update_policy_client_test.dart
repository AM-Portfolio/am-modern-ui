import 'package:am_app/features/app_update/data/mobile_update_policy_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a required policy returned by the backend', () {
    final policy = MobileUpdatePolicy.fromJson({
      'revision': 'dev-2',
      'mode': 'required',
      'latest_version': '2.0.3',
      'latest_build': 414,
      'min_supported_build': 414,
      'store_url': 'https://example.test/install',
    });

    expect(policy.mode, MobileUpdateMode.required);
    expect(policy.latestBuild, 414);
    expect(policy.minSupportedBuild, 414);
  });

  test('treats an unknown mode as off', () {
    final policy = MobileUpdatePolicy.fromJson({'mode': 'unexpected'});

    expect(policy.mode, MobileUpdateMode.off);
  });

  test('prompts for an optional update on every new app launch', () {
    final policy = MobileUpdatePolicy.fromJson({
      'mode': 'optional',
      'latest_build': 414,
    });

    final decision = MobileUpdatePolicyClient.decide(
      policy: policy,
      installedVersion: '2.0.2',
      installedBuild: 413,
    );

    expect(decision.shouldOfferUpdate, isTrue);
    expect(decision.isUpdateRequired, isFalse);
    expect(decision.shouldPrompt, isTrue);
  });

  test('blocks only builds below a required minimum', () {
    final policy = MobileUpdatePolicy.fromJson({
      'mode': 'required',
      'latest_build': 414,
      'min_supported_build': 414,
    });

    final decision = MobileUpdatePolicyClient.decide(
      policy: policy,
      installedVersion: '2.0.2',
      installedBuild: 413,
    );

    expect(decision.isUpdateRequired, isTrue);
    expect(decision.shouldPrompt, isTrue);
  });

  test('optional forces below effective min (Rule B)', () {
    final policy = MobileUpdatePolicy.fromJson({
      'mode': 'optional',
      'latest_build': 425,
      'min_supported_build': 414,
    });

    final forced = MobileUpdatePolicyClient.decide(
      policy: policy,
      installedVersion: '2.0.2',
      installedBuild: 410,
    );
    expect(forced.isUpdateRequired, isTrue);
    expect(forced.shouldOfferUpdate, isFalse);

    final soft = MobileUpdatePolicyClient.decide(
      policy: policy,
      installedVersion: '2.0.3',
      installedBuild: 420,
    );
    expect(soft.isUpdateRequired, isFalse);
    expect(soft.shouldOfferUpdate, isTrue);

    final current = MobileUpdatePolicyClient.decide(
      policy: policy,
      installedVersion: '2.0.3',
      installedBuild: 425,
    );
    expect(current.shouldPrompt, isFalse);
  });

  test('off never prompts even when behind', () {
    final policy = MobileUpdatePolicy.fromJson({
      'mode': 'off',
      'latest_build': 425,
      'min_supported_build': 414,
    });
    final decision = MobileUpdatePolicyClient.decide(
      policy: policy,
      installedVersion: '2.0.2',
      installedBuild: 410,
    );
    expect(decision.shouldPrompt, isFalse);
  });
}
