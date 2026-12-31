import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/default_sources.dart';
import '../app/fleet_backend.dart';
import '../app/lost_contact.dart';
import 'dialog_scroll.dart';
import 'reading.dart';
import 'tokens.dart';

/// Shows the repositories a machine works on in the Default project, to look at and to take out. Work starts on one
/// from the start form alone.
Future<void> showTheDefault(
  BuildContext context, {
  required FleetBackend machine,
  required String machineName,
  String Function(String container)? called,
}) => showDialog<void>(
  context: context,
  builder: (_) => DefaultDialog(machine: machine, machineName: machineName, called: called),
);

/// `default`: what a machine works on in the Default project, with Porelo's own settings, fixed.
class DefaultDialog extends StatefulWidget {
  /// Constructor taking the machine and what it is called.
  const DefaultDialog({required this.machine, required this.machineName, this.called, super.key});

  /// What a person calls the task whose container is named; null where the machine's tasks are not known.
  final String Function(String container)? called;

  /// The machine whose `default` this is.
  final FleetBackend machine;

  /// Its name, as the person reads it.
  final String machineName;

  @override
  State<DefaultDialog> createState() => _DefaultDialogState();
}

class _DefaultDialogState extends State<DefaultDialog> {
  List<DefaultRepository>? _repositories;
  String? _problem;
  String? _said;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() => _asking(() async {
    final found = await widget.machine.defaultRepositories();
    if (mounted) setState(() => _repositories = found);
  });

  Future<void> _remove(DefaultRepository repository) => _asking(() async {
    final done = await takeOutOfDefault(widget.machine, widget.machineName, repository.name, called: widget.called);
    if (done.refused) {
      _said = null;
      _problem = done.words;
    } else {
      _said = done.words;
    }
    final found = await widget.machine.defaultRepositories();
    if (mounted) setState(() => _repositories = found);
  });

  Future<void> _asking(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await action();
    } on DaemonRefusal catch (refusal) {
      _problem = '${widget.machineName} refused it: ${refusal.parameters['message'] ?? refusal.name}.';
    } on FeatureNotSupported {
      _problem = '${widget.machineName} runs a Porelo with no default project yet. Update Porelo there.';
    } on Disconnected catch (ex) {
      _problem = lostContact(ex, widget.machineName);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final repositories = _repositories;
    return AlertDialog(
      key: const Key('default-dialog'),
      title: const Text('Repositories of the Default project'),
      content: SizedBox(
        width: Sizes.dialog,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'A repository here is worked on without writing a project first, with Porelo’s own settings, '
                'which cannot be changed: guarded, the default image, no connection beyond what the agent '
                'needs to reach its provider, and no messages to or from other work. Approved work goes to '
                'the repository’s address, or back into the checkout it was added from. A start from a checkout may choose online instead. '
                'Whoever needs anything else makes a project repository.',
                key: const Key('default-fixed'),
                style: text.bodySmall,
              ),
              const SizedBox(height: Space.small),
              if (_problem != null)
                Text(
                  _problem!,
                  key: const Key('default-problem'),
                  style: TextStyle(color: scheme.error),
                ),
              if (_said != null) Text(_said!, key: const Key('default-said')),
              // The first read says once what it reads; the line below is for what is asked of the machine after it.
              if (repositories == null && _problem == null)
                Reading(words: 'Asking ${widget.machineName} which repositories default holds…')
              else if (_busy)
                const Text('Asking the machine… Any failure will appear here.'),
              if (repositories != null && repositories.isEmpty)
                const Text('No repository yet.', key: Key('default-none')),
              for (final each in repositories ?? const <DefaultRepository>[])
                ListTile(
                  key: ValueKey<String>('default-repository ${each.name}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(each.name),
                  subtitle: Text(each.comesFromAndGoes),
                  trailing: TextButton(
                    key: ValueKey<String>('default-remove ${each.name}'),
                    onPressed: _busy ? null : () => unawaited(_remove(each)),
                    child: const Text('Take it out'),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('default-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
