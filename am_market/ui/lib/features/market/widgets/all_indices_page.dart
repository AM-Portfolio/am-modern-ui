import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart' as provider_pkg;
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/indices_region.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_common/providers/market_provider.dart';
import 'package:am_market_ui/features/market/widgets/drawer_index_card.dart';
import 'package:am_market_ui/features/market/widgets/market_colors.dart';
import 'package:am_market_ui/features/market/widgets/market_region_toggle.dart';
import 'package:am_market_ui/features/market/widgets/ranked_index_helpers.dart';
import 'package:am_market_ui/features/market/widgets/ranked_indices_list_body.dart';

/// Matches [UnifiedSidebarScaffold.tabletBreakpoint] — mobile pills vs web chrome.
const double kAllIndicesMobileBreakpoint = 1100;

/// Full-page All Indices: ranked list on mobile; Indian|Global card grid on web.
class AllIndicesPage extends ConsumerStatefulWidget {
  const AllIndicesPage({super.key});

  @override
  ConsumerState<AllIndicesPage> createState() => _AllIndicesPageState();
}

class _AllIndicesPageState extends ConsumerState<AllIndicesPage> {
  IndicesListFilter _filter = IndicesListFilter.indian;
  String? _selectedSymbol;
  String _lastPublishedSymbols = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final mp =
          provider_pkg.Provider.of<MarketProvider>(context, listen: false);
      final tf = ref.read(appTimeFrameProvider).code;
      if (mp.selectedIndicesTimeframe != tf) {
        mp.setIndicesTimeframe(tf);
      }
    });
  }

  String _istClock() {
    final now =
        DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return '${DateFormat('HH:mm').format(now)} IST';
  }

  List<StockIndicesMarketData> _activeForSurface(
    MarketProvider provider, {
    required bool isMobile,
  }) {
    if (!isMobile) {
      return provider.indicesRegion == IndicesRegion.global
          ? provider.globalIndicesData
          : provider.allIndicesData;
    }
    switch (_filter) {
      case IndicesListFilter.indian:
        return provider.allIndicesData;
      case IndicesListFilter.global:
        return provider.globalIndicesData;
      case IndicesListFilter.all:
        return [...provider.allIndicesData, ...provider.globalIndicesData];
    }
  }

  void _publishActiveSymbols(
    MarketProvider provider, {
    required bool isMobile,
  }) {
    final symbols = _activeForSurface(provider, isMobile: isMobile)
        .map((item) => item.indexSymbol)
        .toList();
    final key = symbols.join('|');
    if (key == _lastPublishedSymbols) return;
    _lastPublishedSymbols = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      provider.setSurfaceSymbols(
        MarketProvider.allIndicesSurface,
        symbols,
        indexSymbols: symbols,
      );
    });
  }

  double _displayPChange(StockIndicesMarketData data) {
    return data.pChange;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TimeFrame>(appTimeFrameProvider, (previous, next) {
      final mp =
          provider_pkg.Provider.of<MarketProvider>(context, listen: false);
      if (mp.selectedIndicesTimeframe != next.code) {
        mp.setIndicesTimeframe(next.code);
      }
    });

    final timeframe = ref.watch(appTimeFrameProvider).code;
    final isMobile =
        MediaQuery.sizeOf(context).width < kAllIndicesMobileBreakpoint;

    return provider_pkg.Consumer<MarketProvider>(
      builder: (context, provider, _) {
        _publishActiveSymbols(provider, isMobile: isMobile);
        if (provider.isLoading && provider.allIndicesData.isEmpty) {
          return Center(
            child: CircularProgressIndicator(color: ModuleColors.market),
          );
        }

        if (isMobile) {
          return ColoredBox(
            color: MarketColors.drawerBg(context),
            child: RankedIndicesListBody(
              filter: _filter,
              onFilterChanged: (f) {
                setState(() => _filter = f);
                if (f == IndicesListFilter.global ||
                    f == IndicesListFilter.all) {
                  if (provider.globalIndicesData.isEmpty) {
                    provider.loadGlobalIndicesData();
                  }
                }
              },
              timeframe: timeframe,
              indian: provider.allIndicesData,
              global: provider.globalIndicesData,
              availableIndices: provider.availableIndices,
              selectedSymbol: _selectedSymbol ?? provider.selectedIndex,
              clockLabel: _istClock(),
              onIndexSelected: (data) {
                setState(() => _selectedSymbol = data.indexSymbol);
                if (!provider.isGlobalSymbol(data.indexSymbol)) {
                  provider.selectIndex(data.indexSymbol);
                }
              },
            ),
          );
        }

        return _buildWebCardGrid(context, provider, timeframe);
      },
    );
  }

  Widget _buildWebCardGrid(
    BuildContext context,
    MarketProvider provider,
    String timeframe,
  ) {
    final active = List<StockIndicesMarketData>.from(
      _activeForSurface(provider, isMobile: false),
    )
      ..sort(
        (a, b) => _displayPChange(b).compareTo(_displayPChange(a)),
      );

    return ColoredBox(
      color: MarketColors.drawerBg(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              'All Indices',
              style: TextStyle(
                fontSize: 16,
                color: MarketColors.textPrimary(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: MarketRegionToggle(
                    value: provider.indicesRegion,
                    onChanged: (region) {
                      provider.setIndicesRegion(region);
                      if (region == IndicesRegion.global &&
                          provider.globalIndicesData.isEmpty) {
                        provider.loadGlobalIndicesData();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                const GlobalTimeFrameBar(
                  variant: GlobalTimeFrameVariant.dropdown,
                  dropdownWidth: 72,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: active.isEmpty
                  ? Center(
                      child: Text(
                        provider.indicesRegion == IndicesRegion.global
                            ? 'No global indices available'
                            : 'No indices available',
                        style: TextStyle(
                          fontSize: 13,
                          color: MarketColors.textMuted(context),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.only(bottom: 16),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 1.35,
                      ),
                      itemCount: active.length,
                      itemBuilder: (context, index) {
                        final data = active[index];
                        final selected = data.indexSymbol ==
                            (_selectedSymbol ?? provider.selectedIndex ?? '');
                        return DrawerIndexCard(
                          data: data,
                          isSelected: selected,
                          timeframe: timeframe,
                          onTap: () {
                            setState(() => _selectedSymbol = data.indexSymbol);
                            if (!provider.isGlobalSymbol(data.indexSymbol)) {
                              provider.selectIndex(data.indexSymbol);
                            }
                          },
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
