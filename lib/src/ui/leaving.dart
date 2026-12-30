import 'package:material_ui/material_ui.dart';

import '../app/host_runs.dart' show HostRuns;

import 'dialog_scroll.dart';
import 'tokens.dart';

/// Asks before leaving, naming what carries on without the window. What runs on the machines of [unread] is not known,
/// and is said so.
Future<bool> confirmQuit(
  BuildContext context, {
  required List<String> running,
  required int waiting,
  List<String> unread = const [],
  List<String> preparing = const [],
  List<String> continuingSetup = const [],
  List<String> keepingIdentities = const [],
  Future<void> Function()? onLeave,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) {
        var leaving = false;
        String? problem;
        return StatefulBuilder(
          builder: (context, setState) => PopScope(
            canPop: !leaving,
            child: AlertDialog(
              title: const Text('Close Porelo?'),
              content: SizedBox(
                width: Sizes.dialogSmall,
                child: DialogScroll(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        running.isEmpty && unread.isNotEmpty
                            ? 'What runs on ${_listed(unread)} is not known: ${_notRead(unread)}.'
                                  '${preparing.isEmpty && keepingIdentities.isEmpty ? ' Closing this changes nothing on any machine.' : ''}'
                            : running.isEmpty
                            ? preparing.isEmpty && keepingIdentities.isEmpty
                                  ? 'Nothing is running. Closing this changes nothing on any machine.'
                                  : 'No work is running.'
                            : 'The listed work keeps running without this window, whether on this machine or another.',
                        key: const Key('what-keeps-running'),
                      ),
                      if (running.isNotEmpty) ...<Widget>[
                        const SizedBox(height: Space.small),
                        for (final task in running)
                          Padding(
                            padding: const EdgeInsets.only(left: Space.normal, top: Space.tight),
                            child: Text(task, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                          ),
                        if (unread.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: Space.normal),
                            child: Text('What else runs on ${_listed(unread)} is not known: ${_notRead(unread)}.'),
                          ),
                      ],
                      if (preparing.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: Space.normal),
                          child: Text('Server preparations:'),
                        ),
                      for (final project in preparing)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.normal),
                          child: Text(
                            continuingSetup.contains(project)
                                ? '$project server: Setup runs on without the interface; it shows again when you start it'
                                : '$project server: Setup stops if it has not reached the server yet. Go on from Needs you.',
                            key: ValueKey('leaving-host $project'),
                          ),
                        ),
                      for (final host in keepingIdentities)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.normal),
                          child: Text(
                            'The identity of $host is being kept in your Porelo-Vault: closing waits for it, at most '
                            '${HostRuns.keepingLimit.inSeconds} seconds.',
                            key: ValueKey('leaving-identity $host'),
                          ),
                        ),
                      if (problem != null) Text(problem!),
                      // Questions with deadlines expire while the interface is closed.
                      if (waiting > 0) ...<Widget>[
                        const SizedBox(height: Space.normal),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(Space.normal),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Theme.of(context).colorScheme.outlineVariant,
                              width: Sizes.divider,
                            ),
                            color: Theme.of(context).colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(Radii.small),
                          ),
                          child: Text(
                            '$waiting ${waiting == 1 ? 'decision is' : 'decisions are'} waiting. '
                            'Nothing will be listening for them once this closes, and they run out on '
                            'their own.',
                            key: const Key('what-will-be-missed'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  key: const Key('quit-cancel'),
                  onPressed: leaving ? null : () => Navigator.of(context).pop(false),
                  child: Text(preparing.isEmpty ? 'Stay' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: leaving
                      ? null
                      : () async {
                          setState(() => leaving = true);
                          try {
                            await onLeave?.call();
                            if (context.mounted) Navigator.of(context).pop(true);
                          } on Exception {
                            if (context.mounted) {
                              setState(() {
                                leaving = false;
                                problem = 'Setup could not be stopped. Keep the interface open and try leaving again.';
                              });
                            }
                          }
                        },
                  child: Text(preparing.isEmpty ? 'Close it' : 'Leave'),
                ),
              ],
            ),
          ),
        );
      },
    ) ??
    false;

String _notRead(List<String> machines) => machines.length == 1 ? 'it was not read' : 'they were not read';

String _listed(List<String> names) =>
    names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

/// Says a newer build has been installed underneath, and offers to restart into it.
///
/// Declining leaves everything exactly as it was: nothing here restarts anything on its own.
class NewerVersionBanner extends StatelessWidget {
  /// Constructor taking what restarting does.
  const NewerVersionBanner({required this.onRestart, super.key});

  /// Restarts into the newer build.
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Theme.of(context).colorScheme.tertiaryContainer,
    padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
    child: Row(
      children: <Widget>[
        const Icon(Icons.upgrade, size: Sizes.rowIcon),
        const SizedBox(width: Space.small),
        const Expanded(
          child: Text(
            'A newer Porelo has been installed. This window is still running the old one.',
            key: Key('newer-version'),
          ),
        ),
        TextButton(onPressed: onRestart, child: const Text('Restart into it')),
      ],
    ),
  );
}
