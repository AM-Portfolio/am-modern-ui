import 'package:am_paper_ui/data/oms_models.dart';
import 'package:am_paper_ui/data/paper_oms_data_source.dart';
import 'package:am_paper_ui/presentation/paper_oms_cubit.dart';
import 'package:am_paper_ui/presentation/paper_oms_state.dart';
import 'package:am_paper_ui/presentation/widgets/paper_wallet_pane.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoopSource implements PaperOmsDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('wallet summary cards stay side by side on a narrow mobile',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cubit = PaperOmsCubit(_NoopSource());
    cubit.emit(const PaperOmsState(
      wallet: OmsWallet(
        walletId: 'w',
        kind: 'PAPER',
        currency: 'INR',
        available: '1000000',
        reserved: '0',
        portfolioId: '',
        portfolioUuid: '',
      ),
    ));

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const Scaffold(body: PaperWalletPane()),
        ),
      ),
    );

    final available = tester.getTopLeft(find.text('Available'));
    final reserved = tester.getTopLeft(find.text('Reserved'));
    expect((reserved.dy - available.dy).abs(), lessThan(20));
    expect(reserved.dx, greaterThan(available.dx));

    await cubit.close();
  });
}
