import 'package:material_ui/material_ui.dart';

import '../../app/machines.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../shell_services.dart';
import '../status_line.dart';
import '../tokens.dart';

/// A page of [machine] while it is listed and not watched yet, as while it reconnects: nothing of it is read, and the
/// page says so under its [title], with its way back and its status line. It is drawn anew once the machine is
/// watched.
class NotWatchedYetPage extends StatelessWidget {
  /// A page titled [title] of [machine], reached by [path], with the explanation [explanationId] where one is given.
  NotWatchedYetPage({
    required this.machine,
    required this.title,
    required this.path,
    required this.services,
    this.explanationId,
  }) : super(key: ValueKey('not-watched-yet-page ${machine.name}'));

  /// The machine, listed and not watched.
  final Machine machine;

  /// What the page is titled.
  final String title;

  /// The way back from the page.
  final List<LeafPathStep> path;

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The explanation the head carries, if any.
  final String? explanationId;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.all(Space.normal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHead(
              title: title,
              path: path,
              pathKey: ValueKey('machine-section-path ${machine.name}'),
              id: explanationId,
              settings: explanationId == null ? null : services.settings,
            ),
            if (explanationId != null)
              PageExplanation(id: explanationId!, settings: services.settings, parts: pageWords[explanationId]!),
            Text(
              services.machines.takingOff(machine)
                  ? 'Porelo is being taken off ${machine.name}. If this fails, the window connects to it again.'
                  : '${machine.name} is not answering yet: it is being opened. This page is read once it answers.',
            ),
          ],
        ),
      ),
      const Spacer(),
      StatusLine(
        fleet: null,
        operations: services.operations,
        machine: machine.name,
        takingOff: services.machines.takingOff(machine),
        cannotNotify: services.notifications.problem,
        onShowOperations: services.shell.openOperations,
      ),
    ],
  );
}
