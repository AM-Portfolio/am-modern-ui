import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:am_design_system/am_design_system.dart';
import '../providers/ai_chat_provider.dart';
import '../theme/ai_chat_theme.dart';

/// Human-in-the-loop confirmation card for Phase 3 write tools (T1, T2, T3).
///
/// Displays risk-tier badge & border styling, human summary, INR amount,
/// action parameters, and explicit Cancel / Confirm buttons.
class AiActionConfirmCard extends ConsumerStatefulWidget {
  final Map<String, dynamic> widgetParams;

  const AiActionConfirmCard({super.key, required this.widgetParams});

  @override
  ConsumerState<AiActionConfirmCard> createState() => _AiActionConfirmCardState();
}

class _AiActionConfirmCardState extends ConsumerState<AiActionConfirmCard> {
  bool _confirmed = false;
  bool _cancelled = false;
  bool _loading = false;
  String? _error;

  static final _currencyFmt =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

  String get _riskTier {
    final raw = (widget.widgetParams['riskTier'] ??
            widget.widgetParams['risk_tier'] ??
            widget.widgetParams['tier'] ??
            'T3')
        .toString()
        .trim()
        .toUpperCase();
    if (raw == 'T1' || raw == 'T2' || raw == 'T3') return raw;
    return 'T3';
  }

  _TierStyle _tierStyle(BuildContext context, String tier) {
    switch (tier) {
      case 'T1':
        return _TierStyle(
          label: 'T1 · Low Risk',
          color: ModuleColors.market,
          icon: Icons.edit_note_rounded,
          confirmLabel: 'Confirm Action',
        );
      case 'T2':
        return _TierStyle(
          label: 'T2 · Portfolio Change',
          color: const Color(0xFFF59E0B),
          icon: Icons.tune_rounded,
          confirmLabel: 'Confirm Change',
        );
      default:
        return _TierStyle(
          label: 'T3 · High Risk · Real Money',
          color: context.statusError,
          icon: Icons.gavel_rounded,
          confirmLabel: 'Confirm Order',
        );
    }
  }

  num? _extractAmount(Map<String, dynamic> params) {
    final data = (params['data'] is Map)
        ? Map<String, dynamic>.from(params['data'] as Map)
        : const <String, dynamic>{};
    final order = (data['order'] is Map)
        ? Map<String, dynamic>.from(data['order'] as Map)
        : (params['order'] is Map
            ? Map<String, dynamic>.from(params['order'] as Map)
            : const <String, dynamic>{});
    for (final candidate in [
      params['amount'],
      params['totalValue'],
      params['estimatedAmount'],
      data['amount'],
      data['totalValue'],
      order['totalValue'],
      order['amount'],
    ]) {
      if (candidate is num) return candidate;
      if (candidate is String) {
        final parsed = num.tryParse(candidate);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  Future<void> _handleConfirm() async {
    final token = (widget.widgetParams['confirmToken'] ??
            widget.widgetParams['confirm_token'])
        ?.toString();
    final userId = widget.widgetParams['userId']?.toString() ?? 'user';
    if (token == null || token.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final success = await ref.read(aiChatProvider.notifier).confirmAction(
            confirmToken: token,
            userId: userId,
          );
      if (!mounted) return;
      if (success) {
        setState(() {
          _confirmed = true;
          _loading = false;
        });
      } else {
        setState(() {
          _error = ref.read(aiChatProvider.notifier).lastConfirmError ??
              'Action was rejected or expired. Please try again.';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _handleCancel() {
    setState(() {
      _cancelled = true;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tier = _riskTier;
    final style = _tierStyle(context, tier);
    final summary = (widget.widgetParams['summary'] ??
            widget.widgetParams['title'] ??
            'Review and confirm action')
        .toString();
    final toolName = (widget.widgetParams['tool'] ??
            widget.widgetParams['toolName'] ??
            '')
        .toString();
    final amount = _extractAmount(widget.widgetParams);
    final token = (widget.widgetParams['confirmToken'] ??
            widget.widgetParams['confirm_token'])
        ?.toString();

    return Container(
      key: Key('ai_confirm_card_$tier'),
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: style.color.withValues(alpha: tier == 'T3' ? 0.75 : 0.45),
          width: tier == 'T3' ? 2.0 : 1.25,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: style.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(style.icon, color: style.color, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Action Confirmation',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: style.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: style.color.withValues(alpha: 0.45)),
                ),
                child: Text(
                  style.label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: style.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            summary,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.textPrimary,
            ),
          ),
          if (toolName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Action: $toolName',
              style: TextStyle(fontSize: 11, color: context.textSecondary),
            ),
          ],
          if (amount != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: context.surfaceColor.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: context.borderColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Estimated Amount',
                    style: TextStyle(fontSize: 11, color: context.textSecondary),
                  ),
                  Text(
                    _currencyFmt.format(amount),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(fontSize: 12, color: context.statusError),
            ),
          ],
          const SizedBox(height: 12),
          if (_confirmed)
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.colors.marketPositiveBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: context.marketPositive, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Action Confirmed & Executed',
                    style: TextStyle(
                      color: context.marketPositive,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            )
          else if (_cancelled)
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.surfaceColor.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.cancel_outlined, color: context.textSecondary, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Action Cancelled',
                    style: TextStyle(
                      color: context.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            )
          else if (token != null && token.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _loading ? null : _handleCancel,
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: style.color,
                      foregroundColor: context.aiOnPrimary,
                    ),
                    onPressed: _loading ? null : _handleConfirm,
                    child: _loading
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.aiOnPrimary,
                            ),
                          )
                        : Text(style.confirmLabel),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _TierStyle {
  final String label;
  final Color color;
  final IconData icon;
  final String confirmLabel;

  const _TierStyle({
    required this.label,
    required this.color,
    required this.icon,
    required this.confirmLabel,
  });
}
