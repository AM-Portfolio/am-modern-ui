import 'package:am_dashboard_ui/presentation/providers/dashboard_paper_wallet_provider.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Segmented Paper Wallet Balance | Advanced control for the dashboard header.
///
/// Shows the live paper wallet cash from OMS when available and navigates to
/// `/app/market/paper` on tap. Matches the sibling toolbar pill height & shape.
class PaperTradingNavChip extends ConsumerWidget {
  const PaperTradingNavChip({
    required this.onTap,
    this.onAdvanced,
    this.compact = false,
    this.paperSelected = true,
    super.key,
  });

  /// Opens the paper desk.
  final VoidCallback onTap;

  /// Opens Users / Advanced accounts. When null, Advanced is omitted.
  final VoidCallback? onAdvanced;

  /// Narrow layout: shorter labels.
  final bool compact;

  /// Visual selection — Paper segment is the default highlighted segment.
  final bool paperSelected;

  static const double _height = 36;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paperWallet = ref.watch(dashboardPaperWalletProvider).asData?.value;
    final paperLabel = paperWallet != null
        ? (compact
            ? 'Paper · ${formatPaperWalletCash(paperWallet.availableValue, compact: true)}'
            : 'Paper cash · ${formatPaperWalletCash(paperWallet.availableValue)}')
        : (compact ? 'Paper' : 'Paper cash');

    final accent = ModuleColors.dashboard;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onAccent = context.colors.actionPrimaryFg;
    final track = isDark
        ? context.colors.cardSurface
        : context.colors.cardSurface.withValues(alpha: 0.95);
    final border = accent.withValues(alpha: isDark ? 0.35 : 0.28);

    Widget segment({
      required Key key,
      required bool selected,
      required IconData icon,
      required String label,
      required VoidCallback onPressed,
    }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          onTap: onPressed,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: _height - 4,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
            ),
            decoration: BoxDecoration(
              color: selected ? accent : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: selected ? onAccent : context.textPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? onAccent : context.textPrimary,
                    fontSize: compact ? 11.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      height: _height,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          segment(
            key: const Key('dashboard-paper-chip'),
            selected: true,
            icon: Icons.account_balance_wallet_rounded,
            label: paperLabel,
            onPressed: onTap,
          ),
        ],
      ),
    );
  }
}
