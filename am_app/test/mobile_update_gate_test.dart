import 'package:am_app/features/app_update/data/mobile_update_policy_client.dart';
import 'package:am_app/features/app_update/presentation/mobile_update_gate.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeClient extends MobileUpdatePolicyClient {
  _FakeClient(this._decision);

  final MobileUpdateDecision _decision;

  @override
  Future<MobileUpdateDecision?> check() async => _decision;
}

MobileUpdateDecision _decision({
  required MobileUpdateMode mode,
  required int installedBuild,
  int latestBuild = 425,
  int minSupportedBuild = 0,
}) {
  return MobileUpdatePolicyClient.decide(
    policy: MobileUpdatePolicy(
      revision: 'test',
      mode: mode,
      latestVersion: '2.0.3',
      latestBuild: latestBuild,
      minSupportedBuild: minSupportedBuild,
      storeUrl: 'https://example.test/store',
    ),
    installedVersion: '2.0.2',
    installedBuild: installedBuild,
  );
}

Future<void> _pumpGate(
  WidgetTester tester, {
  required MobileUpdateDecision decision,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        extensions: const [AppColorsTheme.dark],
        brightness: Brightness.dark,
      ),
      home: MobileUpdateGate(
        client: _FakeClient(decision),
        child: const Scaffold(body: Text('app-body')),
      ),
    ),
  );
  await tester.pump(); // post-frame policy load
  await tester.pump();
}

void main() {
  testWidgets('soft optional shows Update Now, Later, and close', (tester) async {
    await _pumpGate(
      tester,
      decision: _decision(
        mode: MobileUpdateMode.optional,
        installedBuild: 420,
        latestBuild: 425,
      ),
    );

    expect(find.text('Update Now'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.textContaining('Available'), findsOneWidget);
  });

  testWidgets('force update hides Later and close', (tester) async {
    await _pumpGate(
      tester,
      decision: _decision(
        mode: MobileUpdateMode.optional,
        installedBuild: 410,
        latestBuild: 425,
        minSupportedBuild: 414,
      ),
    );

    expect(find.text('Update Now'), findsOneWidget);
    expect(find.text('Later'), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);
  });
}
