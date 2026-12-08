import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Controller for presenting an overlay scoped strictly to a module's content
/// pane while leaving navigation rails and sidebars uncovered and interactive.
class ScopedContentOverlayController extends ChangeNotifier {
  WidgetBuilder? _builder;
  Color? _barrierColor;
  bool _barrierDismissible = true;

  /// Whether an overlay is currently visible in the host pane.
  bool get isShowing => _builder != null;

  /// Presents [builder] inside the nearest [ScopedContentOverlayHost].
  void show(
    WidgetBuilder builder, {
    Color? barrierColor,
    bool barrierDismissible = true,
  }) {
    _builder = builder;
    _barrierColor = barrierColor;
    _barrierDismissible = barrierDismissible;
    notifyListeners();
  }

  /// Dismisses the active overlay, if any.
  void dismiss() {
    if (_builder == null) return;
    _builder = null;
    _barrierColor = null;
    notifyListeners();
  }
}

/// Hosts an overlay above [child] bounded strictly to this widget's layout box.
class ScopedContentOverlayHost extends StatefulWidget {
  const ScopedContentOverlayHost({
    required this.child,
    super.key,
    this.controller,
  });

  final Widget child;
  final ScopedContentOverlayController? controller;

  /// Returns the [ScopedContentOverlayController] from the nearest ancestor
  /// without subscribing to rebuilds, or `null` outside a host.
  static ScopedContentOverlayController? maybeOf(BuildContext context) {
    final element = context
        .getElementForInheritedWidgetOfExactType<_ScopedContentOverlayScope>();
    final scope = element?.widget as _ScopedContentOverlayScope?;
    return scope?.controller;
  }

  @override
  State<ScopedContentOverlayHost> createState() =>
      _ScopedContentOverlayHostState();
}

class _ScopedContentOverlayHostState extends State<ScopedContentOverlayHost> {
  ScopedContentOverlayController? _ownedController;

  ScopedContentOverlayController get _activeController =>
      widget.controller ??
      (_ownedController ??= ScopedContentOverlayController());

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _activeController;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _ScopedContentOverlayScope(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        child: widget.child,
        builder: (context, baseChild) {
          final builder = controller._builder;
          if (builder == null) return baseChild!;
          final scrimColor = controller._barrierColor ??
              Colors.black.withValues(alpha: isDark ? 0.52 : 0.28);

          return Stack(
            fit: StackFit.expand,
            children: [
              baseChild!,
              Positioned.fill(
                child: _ScopedOverlayPanel(
                  onDismiss: controller.dismiss,
                  scrimColor: scrimColor,
                  barrierDismissible: controller._barrierDismissible,
                  child: builder(context),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScopedOverlayPanel extends StatefulWidget {
  const _ScopedOverlayPanel({
    required this.onDismiss,
    required this.scrimColor,
    required this.barrierDismissible,
    required this.child,
  });

  final VoidCallback onDismiss;
  final Color scrimColor;
  final bool barrierDismissible;
  final Widget child;

  @override
  State<_ScopedOverlayPanel> createState() => _ScopedOverlayPanelState();
}

class _ScopedOverlayPanelState extends State<_ScopedOverlayPanel> {
  final _focusNode = FocusNode(debugLabel: 'ScopedContentOverlayFocus');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onDismiss,
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ModalBarrier(
              color: widget.scrimColor,
              dismissible: widget.barrierDismissible,
              onDismiss: widget.barrierDismissible ? widget.onDismiss : null,
            ),
            Material(
              type: MaterialType.transparency,
              child: widget.child,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScopedContentOverlayScope extends InheritedWidget {
  const _ScopedContentOverlayScope({
    required this.controller,
    required super.child,
  });

  final ScopedContentOverlayController controller;

  @override
  bool updateShouldNotify(_ScopedContentOverlayScope oldWidget) =>
      controller != oldWidget.controller;
}
