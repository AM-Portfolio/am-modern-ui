import 'dart:ui';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../internal/domain/entities/journal_template.dart';
import '../../../journal_template_providers.dart';

/// Dynamic form builder for template fields
class TemplateFormBuilder extends ConsumerStatefulWidget {
  const TemplateFormBuilder({
    required this.template,
        required this.onSubmit,
    super.key,
  });

  final JournalTemplate template;
    final Function(Map<String, dynamic>) onSubmit;

  @override
  ConsumerState<TemplateFormBuilder> createState() =>
      _TemplateFormBuilderState();
}

class _TemplateFormBuilderState extends ConsumerState<TemplateFormBuilder> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, dynamic> _fieldValues = {};
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    // Initialize controllers for text fields
    for (final field in widget.template.fields) {
      final type = field.fieldType.value;
      if (type == 'TEXT' || type == 'TEXTAREA') {
        _controllers[field.fieldId] = TextEditingController(
          text: field.defaultValue ?? '',
        );
      }
      // Always seed checkboxes so untouched boxes are sent as false
      // (otherwise required CHECKBOX fields are omitted → server errors).
      if (type == 'CHECKBOX') {
        _fieldValues[field.fieldId] = field.defaultValue == 'true';
      } else if (field.defaultValue != null) {
        _fieldValues[field.fieldId] = field.defaultValue;
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 700, maxHeight: 800),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Theme.of(context).colorScheme.surface.withOpacity(0.9),
                    Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.8),
                  ],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
                  width: 1.5,
                ),
              ),
              child: Column(
                children: [
                  _buildHeader(context),
                  Expanded(
                    child: Form(
                      key: _formKey,
                      child: ListView(
                        padding: const EdgeInsets.all(24),
                        children: widget.template.fields.map((field) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _buildField(context, field),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  _buildActions(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outline.withOpacity(0.1),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.template.name,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Fill in the template fields',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                      ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildField(BuildContext context, field) {
    final fieldType = field.fieldType.value;
    
    switch (fieldType) {
      case 'TEXT':
        return _buildTextField(context, field, maxLines: 1);
      case 'TEXTAREA':
        return _buildTextField(context, field, maxLines: 5);
      case 'CHECKBOX':
        return _buildCheckboxField(context, field);
      case 'NUMBER':
        return _buildNumberField(context, field);
      default:
        return _buildTextField(context, field, maxLines: 1);
    }
  }

  Widget _buildTextField(BuildContext context, field, {required int maxLines}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              field.fieldLabel,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            if (field.required)
              Text(
                ' *',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        if (field.helpText != null) ...[
          const SizedBox(height: 4),
          Text(
            field.helpText!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                ),
          ),
        ],
        const SizedBox(height: 8),
        TextFormField(
          controller: _controllers[field.fieldId],
          maxLines: maxLines,
          decoration: InputDecoration(
            hintText: field.placeholder,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
          ),
          validator: (value) {
            if (field.required && (value == null || value.isEmpty)) {
              return 'This field is required';
            }
            return null;
          },
          onChanged: (value) {
            _fieldValues[field.fieldId] = value;
          },
        ),
      ],
    );
  }

  Widget _buildCheckboxField(BuildContext context, field) {
    final colors = context.colors;
    return CheckboxListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        field.fieldLabel,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
      subtitle: field.helpText != null
          ? Text(
              field.helpText!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
            )
          : null,
      value: _fieldValues[field.fieldId] as bool? ??
          (field.defaultValue == 'true'),
      checkColor: colors.actionPrimaryFg,
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
        }
        return null;
      }),
      onChanged: (value) {
        setState(() {
          _fieldValues[field.fieldId] = value ?? false;
        });
      },
    );
  }

  Widget _buildNumberField(BuildContext context, field) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              field.fieldLabel,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            if (field.required)
              Text(
                ' *',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        if (field.helpText != null) ...[
          const SizedBox(height: 4),
          Text(
            field.helpText!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                ),
          ),
        ],
        const SizedBox(height: 8),
        TextFormField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: field.placeholder,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
          ),
          validator: (value) {
            if (field.required && (value == null || value.isEmpty)) {
              return 'This field is required';
            }
            if (value != null && value.isNotEmpty && double.tryParse(value) == null) {
              return 'Please enter a valid number';
            }
            return null;
          },
          onChanged: (value) {
            _fieldValues[field.fieldId] = value;
          },
        ),
      ],
    );
  }

  Widget _buildActions(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.3),
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outline.withOpacity(0.1),
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AppButton(
            text: 'Cancel',
            type: AppButtonType.text,
            height: 40,
            textColor: context.colors.textSecondary,
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 12),
          AppButton(
            text: 'Create Entry',
            icon: Icons.check,
            height: 40,
            backgroundColor:
                ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade,
            textColor: context.colors.actionPrimaryFg,
            onPressed: _submitForm,
          ),
        ],
      ),
    );
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    for (final entry in _controllers.entries) {
      _fieldValues[entry.key] = entry.value.text;
    }

    final messenger = ScaffoldMessenger.maybeOf(context);

    try {
      final cubit = await ref.read(journalTemplateCubitProvider.future);
      await cubit.useTemplate(
        templateId: widget.template.id,
        fieldValues: _fieldValues,
      );

      if (!mounted) return;

      // Parent handles snackbar / tab switch — pop this dialog once only
      // (a second pop was blanking the journal route).
      widget.onSubmit(_fieldValues);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Could not create entry: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}
