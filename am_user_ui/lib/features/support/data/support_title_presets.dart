/// Product-surface registry for Support default titles (UI SoT, not gitops).
class SupportTitlePreset {
  const SupportTitlePreset({
    required this.id,
    required this.title,
    this.hintDescription = '',
  });

  final String id;
  final String title;
  final String hintDescription;
}

class SupportModuleGroup {
  const SupportModuleGroup({
    required this.id,
    required this.label,
    required this.presets,
  });

  final String id;
  final String label;
  final List<SupportTitlePreset> presets;
}

const List<SupportModuleGroup> kSupportModuleGroups = [
  SupportModuleGroup(
    id: 'dashboard',
    label: 'Dashboard',
    presets: [
      SupportTitlePreset(
        id: 'dashboard.overview',
        title: 'Dashboard overview issue',
        hintDescription: 'Something looks wrong on the home/overview screen.',
      ),
    ],
  ),
  SupportModuleGroup(
    id: 'portfolio',
    label: 'Portfolio',
    presets: [
      SupportTitlePreset(id: 'portfolio.overview', title: 'Portfolio Overview'),
      SupportTitlePreset(id: 'portfolio.holdings', title: 'Portfolio Holdings'),
      SupportTitlePreset(id: 'portfolio.analysis', title: 'Portfolio Analysis'),
      SupportTitlePreset(id: 'portfolio.heatmap', title: 'Portfolio Heatmap'),
      SupportTitlePreset(id: 'portfolio.baskets', title: 'Portfolio Baskets'),
      SupportTitlePreset(
        id: 'portfolio.add_asset',
        title: 'Add Asset Class',
      ),
    ],
  ),
  SupportModuleGroup(
    id: 'trade',
    label: 'Trade',
    presets: [
      SupportTitlePreset(id: 'trade.portfolios', title: 'Trade Portfolios'),
      SupportTitlePreset(id: 'trade.holdings', title: 'Trade Holdings'),
      SupportTitlePreset(id: 'trade.calendar', title: 'Trade Calendar'),
      SupportTitlePreset(id: 'trade.trades', title: 'Trades list'),
      SupportTitlePreset(id: 'trade.journal', title: 'Trade Journal'),
      SupportTitlePreset(id: 'trade.analysis', title: 'Trade Analysis'),
      SupportTitlePreset(id: 'trade.unified', title: 'Unified Trade View'),
      SupportTitlePreset(id: 'trade.templates', title: 'Trade Templates'),
      SupportTitlePreset(id: 'trade.add', title: 'Add Trade'),
      SupportTitlePreset(id: 'trade.order', title: 'Place New Order'),
    ],
  ),
  SupportModuleGroup(
    id: 'market',
    label: 'Market',
    presets: [
      SupportTitlePreset(id: 'market.dashboard', title: 'Market Dashboard'),
      SupportTitlePreset(id: 'market.paper', title: 'Paper Trading'),
      SupportTitlePreset(id: 'market.analysis', title: 'Market Analysis'),
      SupportTitlePreset(id: 'market.chart', title: 'Chart'),
      SupportTitlePreset(id: 'market.equity_insider', title: 'Equity Insider'),
      SupportTitlePreset(id: 'market.fo', title: 'Futures & Options'),
      SupportTitlePreset(id: 'market.watchlist', title: 'Watch List'),
      SupportTitlePreset(id: 'market.indices', title: 'All Indices'),
    ],
  ),
  SupportModuleGroup(
    id: 'news',
    label: 'News',
    presets: [
      SupportTitlePreset(id: 'news.market', title: 'Market News'),
    ],
  ),
  SupportModuleGroup(
    id: 'ai_chat',
    label: 'AI Chat',
    presets: [
      SupportTitlePreset(id: 'ai.chat', title: 'AI Chat'),
    ],
  ),
  SupportModuleGroup(
    id: 'account',
    label: 'Account',
    presets: [
      SupportTitlePreset(id: 'account.profile', title: 'Profile'),
      SupportTitlePreset(id: 'account.subscription', title: 'Subscription'),
      SupportTitlePreset(id: 'account.referral', title: 'Referral'),
      SupportTitlePreset(id: 'account.login', title: 'Login / Auth'),
    ],
  ),
  SupportModuleGroup(
    id: 'other',
    label: 'Other',
    presets: [
      SupportTitlePreset(
        id: 'other.custom',
        title: 'Custom title',
        hintDescription: 'Describe your issue in your own words.',
      ),
    ],
  ),
];

SupportModuleGroup? supportModuleById(String id) {
  for (final g in kSupportModuleGroups) {
    if (g.id == id) return g;
  }
  return null;
}

SupportTitlePreset? supportPresetById(String id) {
  for (final g in kSupportModuleGroups) {
    for (final p in g.presets) {
      if (p.id == id) return p;
    }
  }
  return null;
}
