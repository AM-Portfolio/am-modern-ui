// Example integration code for adding template browser to journal workflow
// Add this to your journal entry creation flow

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../pages/template_browser_page.dart';

/// Example: Add this button to your journal entry creation UI
class UseTemplateButton extends ConsumerWidget {
  const UseTemplateButton({
        this.onTemplateSelected,
    super.key,
  });

    final Function(dynamic template)? onTemplateSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppButton(
      text: 'Use Template',
      icon: Icons.description_outlined,
      height: 40,
      backgroundColor:
          ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade,
      textColor: context.colors.actionPrimaryFg,
      onPressed: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => TemplateBrowserPage(
              onTemplateSelected: (template) {
                // Handle template selection
                onTemplateSelected?.call(template);
                Navigator.of(context).pop();
              },
            ),
          ),
        );
      },
    );
  }
}

/// Example usage in journal entry form:
/// 
/// ```dart
/// // In your journal entry creation widget
/// UseTemplateButton(
///   userId: currentUserId,
///   onTemplateSelected: (template) {
///     // Pre-fill form with template data
///     // or navigate to template form builder
///   },
/// )
/// ```
