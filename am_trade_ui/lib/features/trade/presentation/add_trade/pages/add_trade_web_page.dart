
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:am_common/am_common.dart';
import '../../../internal/domain/entities/trade_controller_entities.dart';
import '../../cubit/trade_controller_cubit.dart';
import '../../cubit/trade_controller_state.dart';
import '../../web/trade_web_screen.dart'; // For types
import 'package:am_design_system/am_design_system.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import '../components/add_trade_form.dart';

/// Web page for adding new trades with responsive design
/// Streamlined 4-step process with click-and-select focus
class AddTradeWebPage extends StatefulWidget {
  const AddTradeWebPage({required this.portfolioId, super.key, this.portfolioName, this.onTradeAdded, this.onCancel, this.existingTrade});

  final String portfolioId;
  final String? portfolioName;
  final VoidCallback? onTradeAdded;
  final VoidCallback? onCancel;
  final TradeDetails? existingTrade;

  @override
  State<AddTradeWebPage> createState() => _AddTradeWebPageState();
}

class _AddTradeWebPageState extends State<AddTradeWebPage> {
  bool _isLoading = false;
  bool _isSaving = false; // Guard against double-tap / double-submission

  String _editFormKey(TradeDetails? trade) {
    if (trade == null || trade.tradeId.isEmpty) return 'new-trade';
    final broker = trade.tradeExecutions
        ?.map((e) => e.basicInfo?.brokerType?.name)
        .whereType<String>()
        .join(',');
    final order = trade.tradeExecutions
        ?.map((e) => e.executionInfo?.orderType?.name)
        .whereType<String>()
        .join(',');
    return 'edit-${trade.tradeId}'
        '-${trade.instrumentInfo.exchange?.name}'
        '-${trade.instrumentInfo.segment?.name}'
        '-${trade.entryInfo.price}'
        '-$broker-$order';
  }

  @override
  void initState() {
    super.initState();
    AppLogger.info(
      '[AddTradeWebPage] ✅ Page initialized - portfolioId: ${widget.portfolioId}, portfolioName: ${widget.portfolioName}',
      tag: 'AddTradeWebPage',
    );
  }

  void _handleSave(TradeDetails tradeDetails) {
    AppLogger.methodEntry('_handleSave', tag: 'AddTradeWebPage');

    // CRITICAL: Prevent double-tap / double-submission
    // _isSaving is set synchronously before any async work, so there is no
    // race window between two rapid taps on the Save button.
    if (_isSaving) {
      AppLogger.warning('⚠️ _handleSave called while already saving — ignoring duplicate.', tag: 'AddTradeWebPage');
      return;
    }
    _isSaving = true;

    AppLogger.info(
      '💾 Starting trade save process - portfolioId: ${widget.portfolioId}, symbol: ${tradeDetails.instrumentInfo.symbol}',
      tag: 'AddTradeWebPage',
    );

    setState(() => _isLoading = true);

    // Get userId from AuthCubit
    final authState = context.read<AuthCubit>().state;
    final userId = authState is Authenticated ? authState.user.id : null;

    if (userId == null || userId.isEmpty) {
      AppLogger.error('🚨 CRITICAL: Cannot save trade - userId is null or empty!', tag: 'AddTradeWebPage');
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Authentication error. Please log in again.',
            style: TextStyle(color: context.colors.actionPrimaryFg),
          ),
          backgroundColor: context.colors.statusError,
        ),
      );
      return;
    }

    // CRITICAL: Set portfolioId and userId from widget/auth since they're not included in the form
    final tradeToSave = tradeDetails.copyWith(
      portfolioId: widget.portfolioId,
      userId: userId,
    );

    AppLogger.debug('📋 Trade Details (with portfolioId & userId): ${tradeToSave.toString()}', tag: 'AddTradeWebPage');
    AppLogger.info('🚀 Calling TradeControllerCubit.addNewTrade() with userId: $userId', tag: 'AddTradeWebPage');

    // Call the TradeControllerCubit to save the trade
    if (widget.existingTrade != null) {
      final tradeToUpdate = tradeToSave.copyWith(tradeId: widget.existingTrade!.tradeId);
      context.read<TradeControllerCubit>().updateExistingTrade(tradeId: tradeToUpdate.tradeId, tradeDetails: tradeToUpdate);
    } else {
      context.read<TradeControllerCubit>().addNewTrade(tradeToSave);
    }

    AppLogger.methodExit('_handleSave', tag: 'AddTradeWebPage');
  }

  void _handleCancel() {
    AppLogger.info('❌ User initiated cancel', tag: 'AddTradeWebPage');

    // Show confirmation dialog
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard Trade?'),
        content: const Text('Are you sure you want to discard this trade? All entered data will be lost.'),
        actions: [
          AppButton(
            text: 'Continue Editing',
            type: AppButtonType.text,
            textColor: context.colors.textSecondary,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            text: 'Discard',
            type: AppButtonType.primary,
            backgroundColor: context.colors.statusError,
            textColor: context.colors.actionPrimaryFg,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    ).then((confirmed) {
      if (confirmed == true) {
        AppLogger.info('✅ User confirmed discard, navigating back', tag: 'AddTradeWebPage');
        _navigateBack();
      } else {
        AppLogger.info('↩️ User chose to continue editing', tag: 'AddTradeWebPage');
      }
    });
  }

  void _navigateBack() {
    AppLogger.methodEntry('_navigateBack', tag: 'AddTradeWebPage');
    AppLogger.info('🔙 Navigating back', tag: 'AddTradeWebPage');

    if (widget.onCancel != null) {
      widget.onCancel!();
    } else {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).pushReplacementNamed('/');
      }
    }

    AppLogger.methodExit('_navigateBack', tag: 'AddTradeWebPage');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Get user info from auth state (not used for layout anymore but maybe needed for logic?)
    // UnifiedSidebarScaffold handles layout structure.

    return BlocListener<TradeControllerCubit, TradeControllerState>(
      listener: (context, state) {
        state.when(
          initial: () {
            AppLogger.debug('[TradeControllerCubit] State: Initial', tag: 'AddTradeWebPage');
          },
          loading: () {
            AppLogger.debug('[TradeControllerCubit] State: Loading trades', tag: 'AddTradeWebPage');
          },
          loaded: (trades, portfolioId) {
            AppLogger.info('[TradeControllerCubit] State: Loaded ${trades.length} trades', tag: 'AddTradeWebPage');
          },
          adding: () {
            AppLogger.info('[TradeControllerCubit] State: Adding trade...', tag: 'AddTradeWebPage');
            setState(() => _isLoading = true);
          },
          addSuccess: (trade) {
            AppLogger.info(
              '✅ [TradeControllerCubit] Trade added successfully - tradeId: ${trade.tradeId}',
              tag: 'AddTradeWebPage',
            );
            setState(() {
              _isLoading = false;
              _isSaving = false; // Reset guard on success
            });

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Trade added successfully!',
                  style: TextStyle(color: context.colors.actionPrimaryFg),
                ),
                backgroundColor: context.colors.statusSuccess,
              ),
            );

            widget.onTradeAdded?.call();
            _navigateBack();
          },
          updating: () {
            AppLogger.debug('[TradeControllerCubit] State: Updating trade', tag: 'AddTradeWebPage');
            setState(() => _isLoading = true);
          },
          updateSuccess: (trade) {
            AppLogger.info('[TradeControllerCubit] State: Trade updated successfully', tag: 'AddTradeWebPage');
            setState(() {
              _isLoading = false;
              _isSaving = false; // Reset guard on success
            });

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Trade updated successfully!',
                  style: TextStyle(color: context.colors.actionPrimaryFg),
                ),
                backgroundColor: context.colors.statusSuccess,
              ),
            );

            widget.onTradeAdded?.call();
            _navigateBack();
          },
          deleting: () {
            AppLogger.debug('[TradeControllerCubit] State: Deleting trade', tag: 'AddTradeWebPage');
          },
          deleteSuccess: (tradeId) {
            AppLogger.info('[TradeControllerCubit] State: Trade deleted successfully', tag: 'AddTradeWebPage');
          },
          error: (message, error) {
            AppLogger.error('❌ [TradeControllerCubit] Error: $message', tag: 'AddTradeWebPage', error: error);
            setState(() {
              _isLoading = false;
              _isSaving = false; // Reset guard on error so user can retry
            });

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Failed to save trade: $message',
                  style: TextStyle(color: context.colors.actionPrimaryFg),
                ),
                backgroundColor: context.colors.statusError,
              ),
            );
          },
        );
      },
      child: Scaffold(
        backgroundColor: theme.colorScheme.surfaceContainerLowest,
        body: Column(
          children: [
            // Compact title only — cancel lives in the form footer.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                boxShadow: [
                  BoxShadow(
                    color: context.shadow(0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.existingTrade != null ? 'Edit Trade' : 'Add Trade',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      height: 1.1,
                    ),
                  ),
                  if (widget.existingTrade == null)
                    Text(
                      'Buy or sell an asset',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.65),
                      ),
                    ),
                ],
              ),
            ),

            // Form
            Expanded(
              child: AddTradeForm(
                // Remount when switching New ↔ Edit, between trades, or when
                // richer edit payload arrives (exchange/broker backfill).
                key: ValueKey(_editFormKey(widget.existingTrade)),
                onSave: _handleSave,
                onCancel: _handleCancel,
                isLoading: _isLoading,
                initialData: widget.existingTrade,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

