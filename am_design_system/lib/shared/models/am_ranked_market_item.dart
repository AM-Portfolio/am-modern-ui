/// Generic market movement data for [AmRankedMarketOverview].
///
/// Domain packages are responsible for mapping their own quote model into this
/// presentation-only contract.
class AmRankedMarketItem {
  const AmRankedMarketItem({
    required this.id,
    required this.label,
    required this.lastPrice,
    required this.valueChange,
    required this.percentageChange,
    this.hasMovement = true,
  });

  final String id;
  final String label;
  final double lastPrice;
  final double valueChange;
  final double percentageChange;
  final bool hasMovement;
}
