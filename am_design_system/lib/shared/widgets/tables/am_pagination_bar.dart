import 'package:flutter/material.dart';

/// Theme-aware Previous / Next pager for server-paged or client-paged lists.
///
/// Shows `page/totalPages` plus an optional [totalItems] count, and disables
/// the arrows at the ends. Use [pageSize] + [pageSizeOptions] to add a rows
/// selector; omit them for a plain pager.
class AmPaginationBar extends StatelessWidget {
  const AmPaginationBar({
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
    super.key,
    this.totalItems,
    this.pageSize,
    this.pageSizeOptions,
    this.onPageSizeChanged,
    this.previousTooltip = 'Previous page',
    this.nextTooltip = 'Next page',
  });

  /// Zero-based current page.
  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  /// Optional total count shown after the page label.
  final int? totalItems;

  /// Optional rows-per-page selector. Both must be set to show it.
  final int? pageSize;
  final List<int>? pageSizeOptions;
  final ValueChanged<int>? onPageSizeChanged;

  final String previousTooltip;
  final String nextTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final pages = totalPages < 1 ? 1 : totalPages;
    final countLabel = totalItems == null
        ? '${currentPage + 1}/$pages'
        : '${currentPage + 1}/$pages · $totalItems';

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Text(countLabel, style: labelStyle),
          const Spacer(),
          if (pageSize != null &&
              pageSizeOptions != null &&
              onPageSizeChanged != null) ...[
            Text('Rows', style: labelStyle),
            const SizedBox(width: 8),
            SizedBox(
              width: 88,
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: pageSize,
                  isDense: true,
                  style: labelStyle,
                  items: pageSizeOptions!
                      .map((s) => DropdownMenuItem(value: s, child: Text('$s')))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) onPageSizeChanged!(value);
                  },
                ),
              ),
            ),
          ],
          IconButton(
            tooltip: previousTooltip,
            icon: const Icon(Icons.chevron_left, size: 20),
            onPressed: currentPage > 0
                ? () => onPageChanged(currentPage - 1)
                : null,
          ),
          IconButton(
            tooltip: nextTooltip,
            icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: currentPage < pages - 1
                ? () => onPageChanged(currentPage + 1)
                : null,
          ),
        ],
      ),
    );
  }
}
