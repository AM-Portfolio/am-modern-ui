class FeatureFlagKeys {
  static const subscriptionPageEnabled = 'subscription-page-enabled';
  static const ipoPageEnabled = 'ipo-page-enabled';
  /// Trade mobile Metrics pill (TradeAnalysisPage). Default OFF when unset.
  static const tradeMetricsMobileEnabled = 'trade-metrics-mobile-enabled';

  /// Journal hub Weekly Review tab (web + mobile). Default OFF until ready.
  static const journalWeeklyReviewEnabled = 'journal-weekly-review-enabled';

  /// Paper trading Pay Later (via MTF) product option. Default OFF until ready.
  static const paperMtfEnabled = 'paper-mtf-enabled';
  static const offlineReadsV1 = 'offline_reads_v1';
  static const offlineWritesV1 = 'offline_writes_v1';
  static const securityAlertBannerEnabled = 'security-alert-banner-enabled';

  /// Portfolio Intelligence overview (master kill switch).
  /// Child intel keys default ON when this is on and they are unset in GB.
  static const portfolioIntelligenceOverviewV1 =
      'portfolio-intelligence-overview-v1';
  static const portfolioIntelHealthV1 = 'portfolio-intel-health-v1';
  static const portfolioIntelRiskV1 = 'portfolio-intel-risk-v1';
  static const portfolioIntelXrayV1 = 'portfolio-intel-xray-v1';
  static const portfolioIntelStressV1 = 'portfolio-intel-stress-v1';
  static const portfolioIntelWhatIfV1 = 'portfolio-intel-whatif-v1';
}
