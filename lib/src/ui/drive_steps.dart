import 'package:material_ui/material_ui.dart';

import '../app/drive_setup.dart';
import '../app/session.dart';
import 'setup_work_view.dart';
import 'tokens.dart';
import 'typed_terminal.dart';

/// Setting up the person's own Tresorit drive on a machine, drawn from a [DriveSetup]: its install, the sign-in in a
/// terminal, and the one tresor that syncs.
class DriveSteps extends StatefulWidget {
  /// Constructor taking the work and how a terminal is opened.
  const DriveSteps({required this.drive, this.openTerminal, this.onRuns, super.key});

  /// What was done and what is being done.
  final DriveSetup drive;

  /// How a terminal is opened; null means a real pty.
  final OpenTerminal? openTerminal;

  /// Told whether the sign-in runs in its terminal.
  final ValueChanged<bool>? onRuns;

  @override
  State<DriveSteps> createState() => _DriveStepsState();
}

class _DriveStepsState extends State<DriveSteps> {
  final _email = TextEditingController();
  late final _tresor = TextEditingController(text: widget.drive.tresor);

  @override
  void dispose() {
    _email.dispose();
    _tresor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.drive,
    builder: (context, _) {
      final drive = widget.drive;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Tresorit, the one drive available today, in ${drive.workUser}\'s own account and nobody else\'s: its client '
            'is installed there, runs in the background and syncs one tresor of yours into that user\'s home.',
            key: const Key('drive-explained'),
          ),
          const SizedBox(height: Space.normal),
          if (!drive.installed) ...<Widget>[
            const Text(
              'Tresorit publishes no digest for its installer. It carries its own signature, which the machine checks '
              'against the pinned certificate of Tresorit\'s code signing before any of it runs.',
            ),
            const SizedBox(height: Space.small),
            FilledButton.icon(
              key: const Key('drive-install'),
              onPressed: drive.busy ? null : drive.install,
              icon: const Icon(Icons.download, size: Sizes.rowIcon),
              label: Text('Install Tresorit for ${drive.workUser}'),
            ),
          ] else if (drive.signedInAs == null) ...<Widget>[
            TextField(
              key: const Key('drive-email'),
              controller: _email,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Your Tresorit e-mail',
                helperText: 'Tresorit asks its password and code in the terminal below, never here.',
              ),
            ),
            const SizedBox(height: Space.small),
            TypedTerminal(
              task: 'drive',
              machine: drive.machine,
              command: () => drive.loginCommand(_email.text),
              openTerminal: widget.openTerminal,
              openWords: 'Open a terminal to sign in',
              enabled: !drive.busy && DriveSetup.isEmail(_email.text),
              onOver: (_) => drive.checkLogin(),
              onRuns: widget.onRuns,
            ),
          ] else ...<Widget>[
            Text('Signed in as ${drive.signedInAs}.', key: const Key('drive-signed-in')),
            const SizedBox(height: Space.small),
            TextField(
              key: const Key('drive-tresor'),
              controller: _tresor,
              onChanged: (value) {
                drive
                  ..tresor = value
                  ..changed();
              },
              decoration: InputDecoration(
                labelText: "The tresor's name in Tresorit",
                helperText: 'It syncs into ~/${drive.folder} of ${drive.workUser}.',
              ),
            ),
            const SizedBox(height: Space.small),
            FilledButton(
              key: const Key('drive-sync'),
              onPressed: drive.busy || !DriveSetup.isTresorName(_tresor.text) || drive.synced == drive.tresor.trim()
                  ? null
                  : drive.sync,
              child: const Text('Sync it'),
            ),
          ],
          WorkSaid(drive),
        ],
      );
    },
  );
}
