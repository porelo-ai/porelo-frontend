import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart' hide Terminal;

import '../app/hidden_values.dart';
import '../app/machine_setup.dart';
import '../app/session.dart';
import '../app/setup_run.dart';
import 'hidden_text.dart';
import 'host_key_dialog.dart';
import 'session_terminal.dart';
import 'terminal_copy.dart';
import 'terminal_look.dart';
import 'tokens.dart';

/// The steps of a new machine, or of a new user on a machine prepared before, drawn from a
/// [SetupRun]. **The run holds everything**, so this can be rebuilt, left and come back to without
/// losing a word; going back, on and finishing are the dialog's buttons.
class NewMachineSteps extends StatefulWidget {
  /// Constructor taking the run and what to do when something new is printed.
  const NewMachineSteps({required this.run, this.onGrew, this.openTerminal, super.key});

  /// What was said and done, and what is being done.
  final SetupRun run;

  /// Called when output grew, so the dialog can scroll to it.
  final VoidCallback? onGrew;

  /// How a terminal is opened; null means a real pty.
  final OpenTerminal? openTerminal;

  @override
  State<NewMachineSteps> createState() => _NewMachineStepsState();
}

class _NewMachineStepsState extends State<NewMachineSteps> {
  late final _host = TextEditingController(text: widget.run.host);
  int _grown = 0;

  /// The terminal the vault's passphrase is typed into, while it is open.
  Session? _vault;
  Session? _drive;
  final _driveEmail = TextEditingController();
  late final _tresor = TextEditingController(text: widget.run.tresor);
  final _selection = TerminalController();

  SetupRun get run => widget.run;

  @override
  void initState() {
    super.initState();
    _letGoOfTheAddress = hiddenValues.follow(() => [run.host]);
    _host.addListener(() {
      if (run.host == _host.text) return;
      run.host = _host.text;
      run.changed();
    });
    run.addListener(_follow);
  }

  late final void Function() _letGoOfTheAddress;

  /// Keeps the fields in step with the run, and scrolls when something new was printed.
  void _follow() {
    if (!mounted) return;
    final grown = run.output.length + run.log.length + (run.said == null ? 0 : 1);
    if (grown != _grown) {
      _grown = grown;
      widget.onGrew?.call();
    }
    setState(() {});
  }

  /// Opens the terminal for `porelo vault init`. **The passphrase goes keyboard → terminal → ssh →
  /// porelo**; this program never holds it. When the terminal ends, the daemon is asked.
  void _openVault() {
    final machine = run.ready;
    if (machine == null) return;
    final session = Session(task: 'vault', machine: machine, open: widget.openTerminal, run: run.vaultCommand);
    var asked = false;
    session.addListener(() {
      if (!mounted) return;
      setState(() {});
      if (session.state == SessionState.over && !asked) {
        asked = true;
        run.checkVault();
      }
    });
    // Opening it again replaces the one before, which is closed rather than left holding its terminal.
    final before = _vault;
    setState(() => _vault = session);
    before?.dispose();
    _selection.clearSelection();
  }

  /// Opens the terminal for Tresorit's own sign-in, as the work user. **The password goes keyboard → terminal → ssh →
  /// Tresorit's client**; this program never holds it. When the terminal ends, the client is asked who is signed in.
  void _openDrive() {
    final machine = run.ready;
    if (machine == null || !SetupRun.isEmail(_driveEmail.text)) return;
    final session = Session(
      task: 'drive',
      machine: machine,
      open: widget.openTerminal,
      run: run.driveLoginCommand(_driveEmail.text),
    );
    var asked = false;
    session.addListener(() {
      if (!mounted) return;
      setState(() {});
      if (session.state == SessionState.over && !asked) {
        asked = true;
        run.checkDriveLogin();
      }
    });
    final before = _drive;
    setState(() => _drive = session);
    before?.dispose();
    _selection.clearSelection();
  }

  @override
  void dispose() {
    _vault?.dispose();
    _drive?.dispose();
    _driveEmail.dispose();
    _tresor.dispose();
    _selection.dispose();
    _letGoOfTheAddress();
    run.removeListener(_follow);
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      ...switch (run.step) {
        SetupStep.key => run.addingAUser ? _knownKeyStep(context) : _keyStep(context),
        SetupStep.where => _whereStep(context),
        SetupStep.prepare => _prepareStep(context),
        SetupStep.reach => _reachStep(context),
        SetupStep.vault => _vaultStep(context),
        SetupStep.drive => _driveStep(context),
        SetupStep.harden => _hardenStep(context),
      },
      if (run.busy) ...<Widget>[
        const SizedBox(height: Space.normal),
        Row(
          children: <Widget>[
            const SizedBox.square(
              dimension: Sizes.mark,
              child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
            ),
            const SizedBox(width: Space.small),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    run.step == SetupStep.prepare || run.progress == null ? run.doing! : _progressWords(run.progress!),
                    key: const Key('setup-doing'),
                  ),
                  if (run.progress case final progress? when run.step == SetupStep.prepare) ...<Widget>[
                    const SizedBox(height: Space.tight),
                    Text(progress.phase, key: const Key('setup-progress')),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
      if (run.said != null) ...<Widget>[
        const SizedBox(height: Space.normal),
        SelectableText(
          run.said!,
          key: const Key('setup-said'),
          style: TextStyle(color: run.saidIsBad ? Theme.of(context).colorScheme.error : null),
        ),
      ],
    ],
  );

  String _progressWords(SetupProgress progress) {
    final done = progress.done;
    if (done == null) return '${progress.phase}…';
    const mb = 1024 * 1024;
    final total = progress.total;
    return '${progress.phase}: ${done ~/ mb}${total == null ? '' : ' of ${total ~/ mb}'} MB';
  }

  Widget _title(BuildContext context, String words) => Text(words, style: Theme.of(context).textTheme.labelLarge);

  List<Widget> _knownKeyStep(BuildContext context) => _keyStep(context);

  List<Widget> _keyStep(BuildContext context) => <Widget>[
    _title(context, '1. Your person identity'),
    const SizedBox(height: Space.small),
    const Text('Use the identity selected by Core through your local SSH agent. Unlock it in your key manager.'),
    FilledButton.tonal(
      key: const Key('use-person-identity'),
      onPressed: run.busy ? null : run.useIdentity,
      child: const Text('Use my identity'),
    ),
  ];

  List<Widget> _whereStep(BuildContext context) => <Widget>[
    _title(context, '2. Where it is'),
    const SizedBox(height: Space.small),
    const Text(
      'Once the server exists, its name or address. The wizard logs in as root with the key '
      'above, and here only checks that this works.',
    ),
    const SizedBox(height: Space.normal),
    HidesFields(
      child: TextField(
        key: const Key('new-host'),
        controller: _host,
        decoration: const InputDecoration(
          labelText: 'Server name or IP address',
          hintText: '203.0.113.10',
          border: OutlineInputBorder(),
        ),
      ),
    ),
    const SizedBox(height: Space.normal),
    OutlinedButton.icon(
      key: const Key('try-root-login'),
      onPressed: run.busy || _host.text.trim().isEmpty
          ? null
          : () => run.tryRoot((check) => confirmHostKey(context, check)),
      icon: const Icon(Icons.login, size: Sizes.rowIcon),
      label: const Text('Try logging in as root'),
    ),
  ];

  List<Widget> _prepareStep(BuildContext context) => <Widget>[
    _title(context, '3. Preparing it'),
    const SizedBox(height: Space.small),
    Text(
      run.addingAUser
          ? "Porelo's setup script runs as root. Porelo is there already, so it creates the user "
                '${run.workUser} beside the others, with its own daemon and vault, and adds what is missing of the '
                'packages and of Porelo’s package source.\n\n'
                '“Show what it would do” puts the script into root’s folder and may refresh the package lists. The '
                'rest happens only when you run it.'
          : "Porelo's setup script runs as root. It creates the user ${run.workUser}, which runs "
                'work, and installs Porelo and whatever you choose below: agents, and for messages '
                'between work the Matrix transport and a homeserver of the machine’s own.\n\n'
                '“See what it can install” already changes the machine: it puts the script into root’s folder, '
                'refreshes the package lists, installs the base packages Porelo needs where they are missing, such as '
                'crun and passt, and sets up Porelo’s package source. Then the script shows what else it would do, '
                'and does it only when you run it.',
    ),
    const SizedBox(height: Space.normal),
    if (!run.addingAUser)
      OutlinedButton.icon(
        key: const Key('list-packages'),
        onPressed: run.busy || run.prepared ? null : run.listPackages,
        icon: const Icon(Icons.checklist, size: Sizes.rowIcon),
        label: const Text('See what it can install'),
      ),
    if (run.offered != null || run.addingAUser) ...<Widget>[
      const SizedBox(height: Space.small),
      for (final package in run.offered ?? const <InstallablePackage>[])
        CheckboxListTile(
          key: Key('package ${package.name}'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: package.installed || run.chosen.contains(package.name),
          // Already there is shown, ticked and fixed, rather than hidden: a person should see
          // what the machine has.
          onChanged: package.installed || run.prepared
              ? null
              : (on) {
                  on == true ? run.chosen.add(package.name) : run.chosen.remove(package.name);
                  run.changed();
                },
          title: Text(
            <String>[
              package.name,
              if (package.version.isNotEmpty) package.version,
              if (package.installed) 'installed',
            ].join(' · '),
          ),
          subtitle: Text(
            <String>[
              if (package.kind.isNotEmpty) package.kind,
              if (package.description.isNotEmpty) package.description,
            ].join(': '),
          ),
        ),
      if (run.choiceLacks case final lacks?)
        Text(
          lacks,
          key: const Key('setup-choice-lacks'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      const SizedBox(height: Space.normal),
      Terminal(text: MachineSetup.show(run.workUser, run.chosen.toList()..sort()), id: const Key('fetch-script')),
      const SizedBox(height: Space.small),
      OutlinedButton.icon(
        key: const Key('show-setup'),
        onPressed: run.busy || run.prepared ? null : run.show,
        icon: const Icon(Icons.visibility_outlined, size: Sizes.rowIcon),
        label: const Text('Show what it would do'),
      ),
    ],
    if (run.shown != null) ...<Widget>[
      const SizedBox(height: Space.normal),
      Terminal(text: run.shown!, id: const Key('setup-shown')),
      const SizedBox(height: Space.small),
      if (run.shownFor != run.choice && !run.prepared)
        const Text('The choice changed since this was shown. Show it again before it runs.', key: Key('show-again'))
      else
        FilledButton.icon(
          key: const Key('run-setup'),
          onPressed: run.busy || run.prepared ? null : run.prepare,
          icon: const Icon(Icons.play_arrow_outlined, size: Sizes.rowIcon),
          label: const Text('Run it as root'),
        ),
    ],
    // Lines as they arrive while it is asking; once it has answered, the answer is shown where
    // it belongs — the packages above, the commands in their box — and not a second time.
    if (run.busy &&
        run.output.isNotEmpty &&
        (run.outputOf == RootAction.list || run.outputOf == RootAction.show)) ...<Widget>[
      const SizedBox(height: Space.normal),
      Terminal(text: run.output.join('\n'), id: const Key('asking-output')),
    ],
    // What running it printed: nothing until it was run, and kept once it has.
    if (run.outputOf == RootAction.prepare && run.output.isNotEmpty) ...<Widget>[
      const SizedBox(height: Space.normal),
      Terminal(text: run.output.join('\n'), id: const Key('setup-output')),
    ],
  ];

  List<Widget> _reachStep(BuildContext context) => <Widget>[
    _title(context, '4. Reaching it as ${run.workUser}'),
    const SizedBox(height: Space.small),
    Text(
      'Your person identity reaches ${run.workUser} through your local SSH agent. The commands below allow its key '
      'there; then the wizard starts Porelo’s daemon and runs porelo setup, both as ${run.workUser}.',
    ),
    const SizedBox(height: Space.normal),
    Terminal(
      text: MachineSetup.authorize(
        run.workUser,
        run.userPublicKey.isEmpty ? '<the public key of ${run.workUser}>' : run.userPublicKey,
      ),
      id: const Key('authorize-script'),
    ),
    const SizedBox(height: Space.small),
    FilledButton.icon(
      key: const Key('finish-setup'),
      onPressed: run.busy || run.ready != null ? null : run.reach,
      icon: const Icon(Icons.link, size: Sizes.rowIcon),
      label: const Text('Set it up and connect'),
    ),
    if (run.doctorFound != null) ...<Widget>[
      const SizedBox(height: Space.normal),
      Text(
        'It answers and can be watched, but tasks cannot run there yet. porelo doctor found:',
        key: const Key('doctor-found'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      const SizedBox(height: Space.tight),
      Terminal(text: run.doctorFound!.join('\n'), id: const Key('doctor-found-lines')),
      const SizedBox(height: Space.small),
      OutlinedButton.icon(
        key: const Key('ask-doctor-again'),
        onPressed: run.busy ? null : run.askDoctorAgain,
        icon: const Icon(Icons.refresh, size: Sizes.rowIcon),
        label: const Text('Ask porelo doctor again'),
      ),
    ],
    if (run.messages case final messages?) ...<Widget>[
      const SizedBox(height: Space.normal),
      Text(messages, key: const Key('setup-messages')),
    ],
    if (run.log.isNotEmpty) ...<Widget>[
      const SizedBox(height: Space.normal),
      Terminal(text: run.log.join('\n'), id: const Key('setup-log')),
    ],
  ];

  List<Widget> _vaultStep(BuildContext context) {
    final vault = _vault;
    return <Widget>[
      _title(context, '5. The vault'),
      const SizedBox(height: Space.small),
      Text(
        'Credentials for work live in a vault on the machine, made with a passphrase you choose. '
        "You type it twice into a terminal below, as ${run.workUser} — it goes straight to the "
        'machine and never through this program. It opens later with that passphrase, or from '
        'this device once it is enrolled.',
      ),
      const SizedBox(height: Space.normal),
      Terminal(text: run.vaultCommand.join(' '), id: const Key('vault-command')),
      const SizedBox(height: Space.small),
      if (vault == null || vault.state == SessionState.over)
        OutlinedButton.icon(
          key: const Key('open-vault-terminal'),
          onPressed: run.busy || (run.hasVault ?? false) ? null : _openVault,
          icon: const Icon(Icons.terminal, size: Sizes.rowIcon),
          label: Text(vault == null ? 'Open a terminal to make the vault' : 'Open it again'),
        ),
      if (vault != null) ...<Widget>[
        const SizedBox(height: Space.small),
        SizedBox(
          height: Sizes.terminal,
          child: ColoredBox(
            color: TerminalLook.background,
            child: CopiesAsShown(
              terminal: vault.terminal,
              controller: _selection,
              child: SessionTerminal(
                session: vault,
                viewKey: const Key('vault-terminal'),
                controller: _selection,
                theme: TerminalLook.theme,
                // A passphrase is typed here blind: the cursor at least says where it goes.
                alwaysShowCursor: vault.live,
                padding: const EdgeInsets.all(Space.small),
                textStyle: const TerminalStyle(fontSize: 12),
              ),
            ),
          ),
        ),
        const TerminalPasteHint(),
        TerminalCopyAsk(session: vault),
      ],
    ];
  }

  List<Widget> _driveStep(BuildContext context) {
    final drive = _drive;
    return <Widget>[
      _title(context, '6. Your own drive (optional)'),
      const SizedBox(height: Space.small),
      Text(
        'Tresorit, the one drive available today, in ${run.workUser}\'s own account and nobody else\'s: its client '
        'is installed there, runs in the background and syncs one tresor of yours into that user\'s home. Leave it out with Next; nothing '
        'here is needed for the machine to work.',
        key: const Key('drive-explained'),
      ),
      const SizedBox(height: Space.normal),
      if (!run.driveInstalled) ...<Widget>[
        const Text(
          'Tresorit publishes no digest for its installer. It carries its own signature, which the machine checks '
          'against the pinned certificate of Tresorit\'s code signing before any of it runs.',
        ),
        const SizedBox(height: Space.small),
        FilledButton.icon(
          key: const Key('drive-install'),
          onPressed: run.busy ? null : run.installDrive,
          icon: const Icon(Icons.download, size: Sizes.rowIcon),
          label: Text('Install Tresorit for ${run.workUser}'),
        ),
      ] else if (run.driveSignedInAs == null) ...<Widget>[
        TextField(
          key: const Key('drive-email'),
          controller: _driveEmail,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Your Tresorit e-mail',
            helperText: 'Tresorit asks its password and code in the terminal below, never here.',
          ),
        ),
        const SizedBox(height: Space.small),
        if (drive == null || drive.state == SessionState.over)
          OutlinedButton.icon(
            key: const Key('open-drive-terminal'),
            onPressed: run.busy || run.ready == null || !SetupRun.isEmail(_driveEmail.text) ? null : _openDrive,
            icon: const Icon(Icons.terminal, size: Sizes.rowIcon),
            label: Text(drive == null ? 'Open a terminal to sign in' : 'Open it again'),
          ),
        if (drive != null) ...<Widget>[
          const SizedBox(height: Space.small),
          SizedBox(
            height: Sizes.terminal,
            child: ColoredBox(
              color: TerminalLook.background,
              child: CopiesAsShown(
                terminal: drive.terminal,
                controller: _selection,
                child: SessionTerminal(
                  session: drive,
                  viewKey: const Key('drive-terminal'),
                  controller: _selection,
                  theme: TerminalLook.theme,
                  alwaysShowCursor: drive.live,
                  padding: const EdgeInsets.all(Space.small),
                  textStyle: const TerminalStyle(fontSize: 12),
                ),
              ),
            ),
          ),
          const TerminalPasteHint(),
          TerminalCopyAsk(session: drive),
        ],
      ] else ...<Widget>[
        Text('Signed in as ${run.driveSignedInAs}.', key: const Key('drive-signed-in')),
        const SizedBox(height: Space.small),
        TextField(
          key: const Key('drive-tresor'),
          controller: _tresor,
          onChanged: (value) {
            run.tresor = value;
            setState(() {});
          },
          decoration: InputDecoration(
            labelText: "The tresor's name in Tresorit",
            helperText: 'It syncs into ~/${run.driveFolder} of ${run.workUser}.',
          ),
        ),
        const SizedBox(height: Space.small),
        FilledButton(
          key: const Key('drive-sync'),
          onPressed: run.busy || !SetupRun.isTresorName(_tresor.text) || run.driveSynced == run.tresor.trim()
              ? null
              : run.syncDrive,
          child: const Text('Sync it'),
        ),
      ],
    ];
  }

  List<Widget> _hardenStep(BuildContext context) => <Widget>[
    _title(context, '7. Closing the way root came in (optional)'),
    const SizedBox(height: Space.small),
    Text(
      'This writes two lines into the ssh server\'s configuration there and reloads it: root can '
      'no longer log in over ssh at all, with any key, and nobody can log in with a password. '
      'No user and no key is deleted; ${run.workUser} keeps logging in with its key.\n\n'
      'Afterwards the wizard cannot add another user to this machine, because that needs root: '
      "it would take the provider's console. Leave it for later if more users are to come.",
      key: const Key('harden-explained'),
    ),
    const SizedBox(height: Space.normal),
    Terminal(text: MachineSetup.harden, id: const Key('harden-script')),
    const SizedBox(height: Space.small),
    OutlinedButton.icon(
      key: const Key('harden'),
      onPressed: run.busy || run.hardened ? null : run.harden,
      icon: const Icon(Icons.shield_outlined, size: Sizes.rowIcon),
      label: const Text('Turn off root and password login'),
    ),
    if (run.outputOf == RootAction.harden && run.output.isNotEmpty) ...<Widget>[
      const SizedBox(height: Space.normal),
      Terminal(text: run.output.join('\n'), id: const Key('harden-output')),
    ],
  ];
}

/// A script, or what one printed, shown the way a terminal shows it: light on dark, whatever the
/// theme — it is the far machine's shell, not a part of this window.
class Terminal extends StatelessWidget {
  /// Constructor taking the text and a key for it.
  const Terminal({required this.text, required this.id, super.key});

  /// What is shown.
  final String text;

  /// The key the text is found by.
  final Key id;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(maxHeight: Sizes.terminal),
    decoration: BoxDecoration(color: TerminalLook.background, borderRadius: BorderRadius.circular(Radii.small)),
    padding: const EdgeInsets.all(Space.small),
    child: SingleChildScrollView(
      reverse: true,
      child: SelectableText(
        text.trim(),
        key: id,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: TerminalLook.foreground),
      ),
    ),
  );
}
