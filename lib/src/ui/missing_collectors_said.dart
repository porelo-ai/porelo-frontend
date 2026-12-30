import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/missing_collectors.dart';

/// Its child, with each collector that does not answer said at the window's lower edge, one after the other, until its
/// cross is pressed or a minute has passed.
class MissingCollectorsSaid extends StatefulWidget {
  /// Takes what is to be said, null for nothing, and the window.
  const MissingCollectorsSaid({required this.missing, required this.child, super.key});

  /// The collectors to say.
  final MissingCollectors? missing;

  /// The window.
  final Widget child;

  @override
  State<MissingCollectorsSaid> createState() => _MissingCollectorsSaidState();
}

class _MissingCollectorsSaidState extends State<MissingCollectorsSaid> {
  var _saying = false;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  void _follow() {
    widget.missing?.addListener(_sayNext);
    // The window's scaffold, which shows it, stands only once the frame is drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sayNext());
  }

  @override
  void didUpdateWidget(MissingCollectorsSaid old) {
    super.didUpdateWidget(old);
    if (old.missing == widget.missing) return;
    old.missing?.removeListener(_sayNext);
    _follow();
  }

  @override
  void dispose() {
    widget.missing?.removeListener(_sayNext);
    super.dispose();
  }

  // One at a time: a second one handed over at once would still be shown after traces were turned off.
  void _sayNext() {
    if (!mounted || _saying) return;
    final collector = widget.missing?.takeNext();
    if (collector == null) return;
    _saying = true;
    final shown = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        key: const Key('traces-no-collector'),
        content: Text(
          'Traces are on, but no collector answers at $collector. The window works as before and looks again every '
          'minute.',
        ),
        duration: const Duration(minutes: 1),
        showCloseIcon: true,
      ),
    );
    unawaited(
      shown.closed.then((_) {
        _saying = false;
        _sayNext();
      }),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
