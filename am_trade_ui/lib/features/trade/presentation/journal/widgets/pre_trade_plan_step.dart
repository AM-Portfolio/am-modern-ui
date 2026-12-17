import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

import '../../../internal/domain/entities/journal_entry.dart';
import '../utils/journal_calc_helper.dart';
import '../utils/journal_entry_validation.dart';
import 'journal_form_surface.dart';
import 'journal_preset_or_custom_field.dart';
import 'journal_risk_amount_field.dart';
import 'journal_rr_ratio_taker.dart';
import 'journal_symbol_suggest_field.dart';
import 'journal_workflow_field_theme.dart';

class PreTradePlanStep extends StatefulWidget {
  const PreTradePlanStep({
    super.key,
    required this.entry,
    required this.onUpdate,
    this.applyDefaultChecklist = false,
    /// Mobile only — stack Symbol above Long/Short. Web default keeps one row.
    this.compactLayout = false,
    this.fillHeight = false,
    this.omitSurface = false,
  });

  final JournalEntry entry;
  final ValueChanged<JournalEntry> onUpdate;
  final bool applyDefaultChecklist;
  final bool compactLayout;
  final bool fillHeight;
  /// When true, skip [JournalFormSurface] (parent column owns the card).
  final bool omitSurface;

  @override
  State<PreTradePlanStep> createState() => PreTradePlanStepState();
}

class PreTradePlanStepState extends State<PreTradePlanStep> {
  final _formKey = GlobalKey<FormState>();

  /// Field validators + plan semantics (stop/target vs direction).
  bool validate() {
    final fieldsOk = _formKey.currentState?.validate() ?? true;
    if (!fieldsOk) return false;
    final semantic = JournalEntryValidation.validatePreTrade(widget.entry);
    return semantic == null;
  }

  String? validationMessage() =>
      JournalEntryValidation.validatePreTrade(widget.entry);
  static const _defaultChecklist = [
    'Trend aligned with setup',
    'Key level identified',
    'Volume confirmation',
    'Risk-reward > 2:1',
    'No major news risk',
    'Emotionally neutral',
    'Position size calculated',
    'Plan written down',
  ];

  late final TextEditingController _symbol;
  late final TextEditingController _entryPrice;
  late final TextEditingController _stop;
  late final TextEditingController _target;
  late final TextEditingController _qty;
  late final TextEditingController _setupDesc;
  late final TextEditingController _rationale;
  late final TextEditingController _risk;

  /// When true, keep the user's Risk / R:R instead of overwriting from prices.
  var _riskManual = false;
  var _rrManual = false;
  double? _rrValue;
  var _checklistExpanded = false;

  @override
  void initState() {
    super.initState();
    final plan = widget.entry.preTradePlan ?? const PreTradePlan();
    _symbol = TextEditingController(text: widget.entry.symbol ?? '');
    _entryPrice =
        TextEditingController(text: plan.plannedEntryPrice?.toString() ?? '');
    _stop = TextEditingController(text: plan.plannedStopLoss?.toString() ?? '');
    _target = TextEditingController(text: plan.plannedTarget?.toString() ?? '');
    _qty = TextEditingController(text: plan.plannedQuantity?.toString() ?? '');
    _setupDesc = TextEditingController(text: plan.setupDescription ?? '');
    _rationale = TextEditingController(text: plan.entryRationale ?? '');
    _risk = TextEditingController(
      text: plan.plannedRiskAmount?.toStringAsFixed(2) ?? '',
    );
    _rrValue = plan.plannedRRRatio;
    _riskManual = false;
    _rrManual = false;
    _syncDerivedFields(
      plan,
      forceRisk: _risk.text.isEmpty,
      forceRr: _rrValue == null,
    );
  }

  @override
  void didUpdateWidget(covariant PreTradePlanStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.id != widget.entry.id ||
        oldWidget.entry.updatedAt != widget.entry.updatedAt) {
      final plan = widget.entry.preTradePlan ?? const PreTradePlan();
      _symbol.text = widget.entry.symbol ?? '';
      _entryPrice.text = plan.plannedEntryPrice?.toString() ?? '';
      _stop.text = plan.plannedStopLoss?.toString() ?? '';
      _target.text = plan.plannedTarget?.toString() ?? '';
      _qty.text = plan.plannedQuantity?.toString() ?? '';
      _setupDesc.text = plan.setupDescription ?? '';
      _rationale.text = plan.entryRationale ?? '';
      _riskManual = false;
      _rrManual = false;
      _risk.text = plan.plannedRiskAmount?.toStringAsFixed(2) ?? '';
      _rrValue = plan.plannedRRRatio;
      _syncDerivedFields(
        plan,
        forceRisk: _risk.text.isEmpty,
        forceRr: _rrValue == null,
      );
    }
  }

  @override
  void dispose() {
    _symbol.dispose();
    _entryPrice.dispose();
    _stop.dispose();
    _target.dispose();
    _qty.dispose();
    _setupDesc.dispose();
    _rationale.dispose();
    _risk.dispose();
    super.dispose();
  }

  void _syncDerivedFields(
    PreTradePlan plan, {
    required bool forceRisk,
    required bool forceRr,
  }) {
    if (forceRisk) {
      final risk = JournalCalcHelper.plannedRiskAmount(
        entry: plan.plannedEntryPrice,
        stop: plan.plannedStopLoss,
        quantity: plan.plannedQuantity,
      );
      final next = risk?.toStringAsFixed(2) ?? '';
      if (_risk.text != next) _risk.text = next;
    }
    if (forceRr) {
      _rrValue = JournalCalcHelper.plannedRRRatio(
        entry: plan.plannedEntryPrice,
        stop: plan.plannedStopLoss,
        target: plan.plannedTarget,
      );
    }
  }

  void _updatePlan(PreTradePlan plan, {String? symbol, String? direction}) {
    if (!_riskManual || !_rrManual) {
      _syncDerivedFields(
        plan,
        forceRisk: !_riskManual,
        forceRr: !_rrManual,
      );
    }
    final risk = _riskManual
        ? double.tryParse(_risk.text.trim())
        : JournalCalcHelper.plannedRiskAmount(
            entry: plan.plannedEntryPrice,
            stop: plan.plannedStopLoss,
            quantity: plan.plannedQuantity,
          );
    final rr = _rrManual
        ? _rrValue
        : JournalCalcHelper.plannedRRRatio(
            entry: plan.plannedEntryPrice,
            stop: plan.plannedStopLoss,
            target: plan.plannedTarget,
          );
    if (!_rrManual) _rrValue = rr;
    widget.onUpdate(
      widget.entry.copyWith(
        symbol: symbol ?? widget.entry.symbol,
        tradeDirection: direction ?? widget.entry.tradeDirection,
        setup: plan.setup,
        preTradePlan: plan.copyWith(
          plannedRiskAmount: risk,
          plannedRRRatio: rr,
        ),
      ),
    );
  }

  PreTradePlan get _plan =>
      widget.entry.preTradePlan ?? const PreTradePlan();

  /// Room between border-labeled fields so floating titles are not cramped.
  Widget _gap() => const SizedBox(height: AppSpacing.md + 4);

  Widget _row(Widget left, Widget right) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 14),
        Expanded(child: right),
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required ValueChanged<String> onChanged,
    String? hintText,
    String? prefixText,
    TextInputType? keyboardType,
    FormFieldValidator<String>? validator,
    bool required = false,
  }) {
    final theme = Theme.of(context);
    return TextFormField(
      controller: controller,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: context.colors.textPrimary,
      ),
      keyboardType: keyboardType,
      validator: validator,
      decoration: journalWorkflowDecoration(
        context,
        label: label,
        required: required,
        hintText: hintText,
        prefixText: prefixText,
      ),
      onChanged: onChanged,
    );
  }

  /// Inline expandable checklist — stays inside the Pre card (no Overlay).
  Widget _buildInlineChecklist(
    BuildContext context, {
    required List<String> catalog,
    required List<String> confirmed,
    required ValueChanged<List<String>> onChanged,
  }) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    final label = confirmed.isEmpty
        ? 'Setup checklist'
        : 'Setup checklist (${confirmed.length})';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: colors.border.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _checklistExpanded = !_checklistExpanded),
            borderRadius: BorderRadius.circular(AppRadii.md),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + AppSpacing.xs,
                vertical: 14,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: confirmed.isEmpty
                            ? colors.textSecondary
                            : colors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Icon(
                    _checklistExpanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: accent,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          if (_checklistExpanded) ...[
            Divider(
              height: 1,
              thickness: 1,
              color: colors.border.withValues(alpha: 0.35),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: catalog.length,
                itemBuilder: (context, index) {
                  final item = catalog[index];
                  final selected = confirmed.contains(item);
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: accent,
                    value: selected,
                    title: Text(
                      item,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    onChanged: (checked) {
                      final next = [...confirmed];
                      if (checked == true) {
                        if (!next.contains(item)) next.add(item);
                      } else {
                        next.remove(item);
                      }
                      onChanged(next);
                    },
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final checklist = plan.setupChecklist.isNotEmpty
        ? plan.setupChecklist
        : (widget.applyDefaultChecklist ? _defaultChecklist : const <String>[]);
    final confirmed = [...plan.confirmedChecklistItems];
    final direction = (widget.entry.tradeDirection ?? 'LONG').toUpperCase();
    final colors = context.colors;
    final theme = Theme.of(context);

    final hasNotes = (_setupDesc.text.trim().isNotEmpty) ||
        (_rationale.text.trim().isNotEmpty);

    final isDark = theme.brightness == Brightness.dark;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    final directionBlock = SegmentedButton<String>(
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: WidgetStatePropertyAll(
          theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return colors.surface.withValues(alpha: 0.45);
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return theme.colorScheme.onPrimary;
          }
          return colors.textSecondary;
        }),
        side: WidgetStatePropertyAll(
          BorderSide(color: colors.border.withValues(alpha: isDark ? 0.45 : 0.4)),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.md)),
        ),
      ),
      segments: const [
        ButtonSegment(value: 'LONG', label: Text('Long')),
        ButtonSegment(value: 'SHORT', label: Text('Short')),
      ],
      selected: {direction},
      onSelectionChanged: (s) => _updatePlan(plan, direction: s.first),
    );

    final symbolField = JournalSymbolSuggestField(
      controller: _symbol,
      hintText: 'Search stocks, ETFs…',
      decoration: journalWorkflowDecoration(
        context,
        label: 'Symbol',
        required: true,
        hintText: 'Search stocks, ETFs…',
      ),
      validator: (v) =>
          JournalEntryValidation.requiredText(v, label: 'Symbol'),
      onChanged: (v) => _updatePlan(_plan, symbol: v),
      onSelected: (hit) => _updatePlan(_plan, symbol: hit.symbol),
    );

    final form = Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.disabled,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Web (incl. 3-col): Symbol | Long/Short one row.
          // Mobile [PreTradePlanStepMobile] sets compactLayout to stack.
          if (widget.compactLayout) ...[
            symbolField,
            _gap(),
            directionBlock,
          ] else
            _row(symbolField, directionBlock),
          _gap(),
          _row(
            JournalPresetOrCustomField(
              label: 'Strategy',
              presets: JournalPreTradePresets.strategies,
              value: plan.strategy,
              onChanged: (v) => _updatePlan(plan.copyWith(strategy: v)),
            ),
            JournalPresetOrCustomField(
              label: 'Setup',
              presets: JournalPreTradePresets.setups,
              value: plan.setup ?? widget.entry.setup,
              onChanged: (v) => _updatePlan(plan.copyWith(setup: v)),
            ),
          ),
          _gap(),
          JournalPresetOrCustomField(
            label: 'Market context',
            presets: JournalPreTradePresets.marketContexts,
            value: plan.marketContext,
            onChanged: (v) => _updatePlan(plan.copyWith(marketContext: v)),
          ),
          _gap(),
          _row(
            _field(
              controller: _entryPrice,
              label: 'Planned entry',
              required: true,
              prefixText: '₹ ',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) => JournalEntryValidation.positiveNumber(
                v,
                label: 'Planned entry',
              ),
              onChanged: (v) => _updatePlan(
                plan.copyWith(plannedEntryPrice: double.tryParse(v)),
              ),
            ),
            _field(
              controller: _stop,
              label: 'Planned stop',
              required: true,
              prefixText: '₹ ',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) => JournalEntryValidation.positiveNumber(
                v,
                label: 'Planned stop',
              ),
              onChanged: (v) => _updatePlan(
                plan.copyWith(plannedStopLoss: double.tryParse(v)),
              ),
            ),
          ),
          _gap(),
          _row(
            _field(
              controller: _target,
              label: 'Planned target',
              required: true,
              prefixText: '₹ ',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) => JournalEntryValidation.positiveNumber(
                v,
                label: 'Planned target',
              ),
              onChanged: (v) => _updatePlan(
                plan.copyWith(plannedTarget: double.tryParse(v)),
              ),
            ),
            _field(
              controller: _qty,
              label: 'Quantity',
              required: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (v) => JournalEntryValidation.positiveNumber(
                v,
                label: 'Quantity',
              ),
              onChanged: (v) => _updatePlan(
                plan.copyWith(plannedQuantity: double.tryParse(v)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              borderRadius: AppRadii.input,
              border: Border.all(
                color: accent.withValues(alpha: 0.2),
              ),
            ),
            // Always one row — Flexible + FittedBox keeps pills on a line without overflow.
            child: Row(
              children: [
                Flexible(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: JournalRiskAmountField(
                        controller: _risk,
                        onChanged: (v) {
                          _riskManual = true;
                          _updatePlan(
                            plan.copyWith(
                              plannedRiskAmount: double.tryParse(v),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: JournalRrRatioTaker(
                        value: _rrValue ?? plan.plannedRRRatio,
                        onChanged: (v) {
                          setState(() {
                            _rrManual = true;
                            _rrValue = v;
                          });
                          _updatePlan(plan.copyWith(plannedRRRatio: v));
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _gap(),
          _buildInlineChecklist(
            context,
            catalog: checklist.isNotEmpty ? checklist : _defaultChecklist,
            confirmed: confirmed,
            onChanged: (selected) {
              final catalog =
                  checklist.isNotEmpty ? checklist : _defaultChecklist;
              _updatePlan(
                plan.copyWith(
                  setupChecklist: catalog,
                  confirmedChecklistItems: selected,
                ),
              );
            },
          ),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: hasNotes,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: AppSpacing.sm),
              title: Text(
                'Notes',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              children: [
                TextFormField(
                  controller: _setupDesc,
                  maxLines: 3,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                  decoration: journalWorkflowDecoration(
                    context,
                    label: 'Setup description',
                    hintText: 'Describe the setup',
                    alignLabelWithHint: true,
                  ),
                  onChanged: (v) =>
                      _updatePlan(plan.copyWith(setupDescription: v)),
                ),
                _gap(),
                TextFormField(
                  controller: _rationale,
                  maxLines: 3,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                  decoration: journalWorkflowDecoration(
                    context,
                    label: 'Entry rationale',
                    hintText: 'Why take this trade?',
                    alignLabelWithHint: true,
                  ),
                  onChanged: (v) =>
                      _updatePlan(plan.copyWith(entryRationale: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.omitSurface) return form;
    return JournalFormSurface(
      fillHeight: widget.fillHeight,
      child: form,
    );
  }
}
