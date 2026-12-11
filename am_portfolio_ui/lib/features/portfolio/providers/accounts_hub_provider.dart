import 'package:am_common/am_common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../internal/data/dtos/accounts_hub_dto.dart';
import 'portfolio_providers.dart';

final accountsHubProvider =
    FutureProvider.autoDispose<AccountsHubDto>((ref) async {
  final refresh = PortfolioDataRefresh.instance;
  var gen = refresh.generation;
  var delRev = refresh.deleteRevision;
  void onRefresh() {
    if (gen != refresh.generation || delRev != refresh.deleteRevision) {
      gen = refresh.generation;
      delRev = refresh.deleteRevision;
      ref.invalidateSelf();
    }
  }

  refresh.addListener(onRefresh);
  ref.onDispose(() => refresh.removeListener(onRefresh));

  final ds = await ref.watch(portfolioRemoteDataSourceProvider.future);
  return ds.getAccountsHub();
});
