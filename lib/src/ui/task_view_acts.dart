import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show Task;

import '../app/fleet_model.dart';
import '../app/machines.dart';
import '../app/task_view.dart';
import '../app/viewer_systems.dart' show ViewerInstall;
import 'command_to_copy.dart';
import 'tokens.dart';

/// Opens the screen of [task] on [machine] in the viewer; where that is missing, or the view ends at once, a dialog
/// says so.
Future<void> openTaskView(BuildContext context, TaskViews views, Machine machine, Task task) async {
  final missing = views.missing;
  final failed = missing == null ? await views.open(machine, task.name) : null;
  if (!context.mounted || (missing == null && failed == null)) return;
  await showDialog<void>(
    context: context,
    builder: (context) => missing != null ? ViewerMissing(missing) : ViewFailed(failed!),
  );
}

/// Closes the view of [task] on [machine], whoever opened it, and what this window holds of it: a login that keeps its
/// connection open would hold the viewer past the machine's answer.
Future<void> closeTaskView(TaskViews views, FleetModel fleet, Machine machine, Task task) async {
  await fleet.closeView(task.name);
  await views.close(machine, task.name);
}

/// Says that a view is open and whose state it shows, and closes it.
class ViewOpenLine extends StatelessWidget {
  /// Takes what closing does.
  const ViewOpenLine({required this.onClose, super.key});

  /// Closes the view.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: Sizes.rowIcon + Space.normal, bottom: Space.small),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.small,
      children: [
        Text(
          "Its view is open. You see the task's own working state there.",
          key: const Key('tile-view-open'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        TextButton(key: const Key('tile-view-close'), onPressed: onClose, child: const Text('Close the view')),
      ],
    ),
  );
}

/// Tells how the viewer is installed on this computer; the window installs nothing.
class ViewerMissing extends StatelessWidget {
  /// Takes how it is installed.
  const ViewerMissing(this.install, {super.key});

  /// The command, and what to do without it.
  final ViewerInstall install;

  @override
  Widget build(BuildContext context) => _ViewDialog(
    title: 'The viewer is not installed',
    children: [
      const Text(
        'A view opens in TigerVNC, which was not found on this computer. Install it with this command in a '
        'terminal, then press View again.',
      ),
      CommandToCopy(command: install.command),
      if (install.without.isNotEmpty) Text(install.without),
    ],
  );
}

/// Tells why a view ended at once, with what it said.
class ViewFailed extends StatelessWidget {
  /// Takes why.
  const ViewFailed(this.why, {super.key});

  /// What ended and what it said.
  final ViewNotOpened why;

  @override
  Widget build(BuildContext context) => _ViewDialog(
    title: 'The view did not open',
    children: [
      Text(why.sentence),
      if (why.said.isNotEmpty) CommandToCopy(command: why.said, tooltip: 'Copy what it said'),
    ],
  );
}

class _ViewDialog extends StatelessWidget {
  const _ViewDialog({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: SizedBox(
      width: Sizes.dialogMedium,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.normal,
        children: children,
      ),
    ),
    actions: [
      FilledButton(key: const Key('viewer-close'), onPressed: () => Navigator.pop(context), child: const Text('Close')),
    ],
  );
}
