import 'dart:async';

import 'package:flutter/material.dart';

import '../app/commands.dart';
import '../app/templates.dart';
import 'command_menu.dart';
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

/// A saved job with its start command in a row menu.
class TemplateRow extends StatelessWidget {
  /// Constructor taking the job and what starting it does.
  const TemplateRow({
    required this.job,
    required this.onPressed,
    this.unavailable,
    this.highlighted = false,
    this.onShown,
    super.key,
  });

  /// The job.
  final Template job;

  /// Starts it.
  final VoidCallback onPressed;

  /// Why it cannot run now, or null.
  final String? unavailable;

  /// Whether the finder went here.
  final bool highlighted;

  /// Reports that the finder destination's row menu has opened.
  final VoidCallback? onShown;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey<String>('job ${job.project}/${job.name}'),
    title: Text(job.name),
    subtitle: unavailable == null ? Text('Saved job in ${job.project}') : Text(unavailable!),
    leading: const Icon(Icons.replay),
    trailing: CommandMenu(
      highlight: highlighted ? 'template.start/${job.project}/${job.name}' : null,
      onShown: onShown,
      commands: [
        Command(
          id: 'template.start/${job.project}/${job.name}',
          label: 'Run ${job.name}',
          group: 'Saved jobs',
          home: Home.templateTile,
          unavailable: unavailable,
          run: onPressed,
        ),
      ],
      tooltip: 'Saved job ${job.name}',
    ),
  );
}
