import 'package:material_ui/material_ui.dart';

/// Puts it to the person that a page was asked whether it may be left and gave no answer; [closing] where the window
/// is closing rather than the page left. Answers whether to go on anyway.
Future<bool> askToLeaveAnyway(BuildContext context, {required bool closing}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('block-leave-anyway'),
        title: Text(closing ? 'Close the window?' : 'Leave the page?'),
        content: const Text(
          'A page was asked whether it may be left and gave no answer. What it has not saved is lost.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Stay')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(closing ? 'Close anyway' : 'Leave anyway'),
          ),
        ],
      ),
    ) ??
    false;

/// [page] staying built beneath [start], where one is open.
class BeneathTheStart extends StatelessWidget {
  /// Constructor taking the operation open over the page, if any, and the page.
  const BeneathTheStart({required this.start, required this.page, super.key});

  /// The operation open over the page, or null.
  final Widget? start;

  /// The page kept built.
  final Widget page;

  @override
  Widget build(BuildContext context) {
    final start = this.start;
    // One shape whether or not it is open, so the screen is never built anew beneath it.
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Beneath the operation the board takes no keys and runs no animation, though it stays built.
        Offstage(
          offstage: start != null,
          child: ExcludeFocus(
            excluding: start != null,
            child: TickerMode(enabled: start == null, child: page),
          ),
        ),
        ?start,
      ],
    );
  }
}
