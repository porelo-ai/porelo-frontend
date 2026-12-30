import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Marks where the finder went: an outline around it, and a key the way there can be followed by.
class Highlight extends StatefulWidget {
  /// Constructor taking whether it is marked and what is.
  const Highlight({required this.active, required this.child, super.key});

  /// Whether the finder went here.
  final bool active;

  /// What is marked.
  final Widget child;

  @override
  State<Highlight> createState() => _HighlightState();
}

class _HighlightState extends State<Highlight> {
  @override
  void initState() {
    super.initState();
    if (widget.active) _bringIntoView();
  }

  @override
  void didUpdateWidget(Highlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _bringIntoView();
  }

  /// Scrolled to once, when it is marked: what the finder went to is on screen, wherever it is on a
  /// long page (walk 9: a project's points pushed its start below the fold).
  void _bringIntoView() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) {
      unawaited(Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
    }
  });

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return KeyedSubtree(
      key: const Key('highlighted'),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.tertiary, width: Sizes.highlightBorder),
          borderRadius: BorderRadius.circular(Radii.medium),
        ),
        child: widget.child,
      ),
    );
  }
}
