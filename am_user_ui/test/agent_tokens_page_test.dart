import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_user_ui/am_user_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api implements McpTokensApi {
  _Api({this.revokeFails = false});

  final bool revokeFails;
  final calls = <String>[];

  @override
  Future<List<McpTokenModel>> listTokens() async => const [
        McpTokenModel(
          tokenId: 'old',
          label: 'laptop',
          scope: 'openid mcp:read',
          status: 'active',
          createdAt: 0,
          expiresAt: 30 * 86400,
        ),
      ];

  @override
  Future<String> createToken({
    required String label,
    required McpTokenAccess access,
    required int ttlDays,
  }) async {
    calls.add('create $label ${access.tier} $ttlDays');
    return 'amt_new_secret';
  }

  @override
  Future<void> revokeToken(String tokenId) async {
    calls.add('revoke $tokenId');
    if (revokeFails) throw Exception('down');
  }

  @override
  Future<List<McpTokenOwner>> findUsers(String query) async => const [];

  @override
  Future<List<McpTokenModel>> listUserTokens(String userId) async => const [];

  @override
  Future<void> revokeUserToken(String userId, String tokenId) async {}
}

void main() {
  Future<void> pump(WidgetTester tester, _Api api, {bool admin = false}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: AgentTokensPage(api: api, canManageOthers: admin),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> regenerate(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Regenerate laptop'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Regenerate'));
    await tester.pumpAndSettle();
  }

  testWidgets('regenerate creates before revoking and shows the secret once',
      (tester) async {
    final api = _Api();
    await pump(tester, api);
    await regenerate(tester);
    expect(api.calls, ['create laptop read 30', 'revoke old']);
    expect(find.text('amt_new_secret'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('amt_new_secret'), findsNothing);
  });

  testWidgets('says the old token still works when revoke fails', (tester) async {
    await pump(tester, _Api(revokeFails: true));
    await regenerate(tester);
    expect(find.textContaining('still works'), findsOneWidget);
  });

  testWidgets('only an admin sees other users', (tester) async {
    await pump(tester, _Api());
    expect(find.text("Another user's tokens"), findsNothing);
    await pump(tester, _Api(), admin: true);
    expect(find.text("Another user's tokens"), findsOneWidget);
  });
}
