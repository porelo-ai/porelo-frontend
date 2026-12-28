import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/connections.dart' show onTheMachine;
import '../app/lima.dart';
import '../app/lima_setup.dart';
import '../app/machines.dart';
import '../app/product.dart';
import '../app/session.dart' show OpenTerminal;
import '../app/this_computer.dart';
import '../app/wsl.dart';
import '../app/wsl_setup.dart';
import 'setup_parts.dart';
import 'tokens.dart';
import 'unlock_terminal.dart';
import 'wizard.dart';

/// One of the five matters of setting Porelo up on this computer.
enum SetupMatter {
  /// Which Linux it runs in: a VM made or chosen, or a WSL distribution.
  where,

  /// That Linux is made, or looked at.
  making,

  /// Which agents work there.
  agents,

  /// Porelo is installed.
  installing,

  /// What came of it.
  done,
}

/// What a step shows: its name, its words, its content, the button that goes on and why that cannot be pressed.
typedef _Step = ({String title, String words, List<Widget> content, Widget? next, String? why});

/// Sets Porelo up on this computer, one matter per step; [W] says in which kind of Linux.
abstract class _ThisComputerState<W extends StatefulWidget> extends State<W> {
  /// The step shown.
  SetupMatter at = SetupMatter.where;

  final _name = TextEditingController();
  bool _asking = false;

  /// Whether the person took the lines to run them.
  bool _taken = false;

  /// The names already on the list, or an empty one where the name is not to be given.
  Iterable<String> get taken;

  /// The machine set up anew, whose name stays; null for one not on the list.
  Machine? get kept;

  /// The setup of the Linux chosen, or null while none is.
  PoreloSetup? get setup;

  /// Whether Porelo is installed from `snapshots`; the window's own channel when null.
  bool? get snapshots;

  /// How a terminal is opened; null for the real way.
  OpenTerminal? get openTerminal;

  /// The user Porelo is set up for.
  String get user;

  /// What the Linux is called in a sentence.
  String get place;

  /// Brings what the first step chose to what is there now, before *Back* shows it.
  void beforeWhere() {}

  /// What a step shows that depends on the kind of Linux.
  _Step whereStep();

  /// The same of the second step.
  _Step makingStep();

  /// What is wrong and what to do where Porelo is installed and silent.
  static const doesNotAnswer =
      'Porelo is installed, but it does not answer. Go back and install it once more: that '
      'starts it.';

  /// Every check with its mark.
  List<Widget> checks();

  /// The machine to add, once every check passed, by the name typed.
  Machine? get machine;

  /// Looks once more at the Linux chosen.
  Future<void> checkAgain();

  /// Looks at the Linux chosen from the second step on, as if it had just been chosen.
  Future<void> lookAtIt();

  /// Runs `porelo setup` in a terminal by [run], and answers its exit code.
  Future<int?> reach(SetupLine line, Future<int?> Function(List<String> command) run);

  /// What stays when the wizard is left now, or null where nothing was done.
  String? get stays;

  @override
  void initState() {
    super.initState();
    _name
      ..text = kept?.name ?? _firstFreeName()
      ..selection = TextSelection(baseOffset: 0, extentOffset: _name.text.length)
      ..addListener(changed);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Draws anew.
  void changed() {
    if (mounted) setState(() {});
  }

  /// Goes to [to].
  void go(SetupMatter to) {
    if (!mounted || at == to) return;
    setState(() {
      at = to;
      _taken = false;
    });
  }

  String? _holderOf(String name) => taken.where((each) => Machine.slug(each) == Machine.slug(name.trim())).firstOrNull;

  String _firstFreeName() {
    var name = 'Porelo';
    for (var next = 2; _holderOf(name) != null; next++) {
      name = 'Porelo $next';
    }
    return name;
  }

  /// Why the name typed is none, or null.
  String? get whyNoName => kept != null
      ? null
      : _name.text.trim().isEmpty
      ? 'Type a name.'
      : switch (_holderOf(_name.text)) {
          null => null,
          final holder => 'A machine called $holder is on the list already.',
        };

  /// The field of the name, empty for a machine that has one.
  List<Widget> nameField({required String label, required String helper}) => kept != null
      ? const <Widget>[]
      : <Widget>[
          TextField(
            key: const Key('machine-name'),
            controller: _name,
            autofocus: true,
            decoration: InputDecoration(labelText: label, helperText: helper, border: const OutlineInputBorder()),
          ),
        ];

  List<SetupLine> _lines(PoreloSetup setup) => setup.setupLines(user, snapshots: snapshots ?? windowTakesSnapshots());

  _Step _agentsStep(PoreloSetup setup) => (
    title: 'The agents',
    words: 'Porelo has coding agents do your work. Choose at least one to install.',
    content: <Widget>[
      Column(
        children: <Widget>[
          for (final agent in poreloAgents)
            CheckboxListTile(
              key: Key('setup-agent ${agent.package}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              visualDensity: const VisualDensity(vertical: VisualDensity.minimumDensity),
              title: Text(agent.name),
              value: setup.agents.contains(agent.package),
              onChanged: (yes) => setState(() {
                yes == true ? setup.agents.add(agent.package) : setup.agents.remove(agent.package);
                _taken = false;
              }),
            ),
        ],
      ),
      Folded(
        what: 'the lines that will run',
        foldKey: const Key('setup-show-lines'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.small,
          children: <Widget>[
            Text(
              'They run in $place, those with sudo as root. The key of Porelo\'s packages is checked against '
              '$poreloKeyFingerprint before anything is written.',
            ),
            ShellLines(_shown(setup), key: const Key('setup-lines')),
          ],
        ),
      ),
      if (_taken)
        Text('Copied. Run them in $place, then check again.')
      else
        TextButton(
          key: const Key('setup-copy'),
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: setup.agents.isEmpty || user.isEmpty ? null : () => _takeTheLines(setup),
          child: const Text('Run the lines myself'),
        ),
    ],
    next: _taken
        ? FilledButton(key: const Key('setup-check-again'), onPressed: lookAtIt, child: const Text('Check again'))
        : FilledButton(
            key: const Key('setup-install'),
            onPressed: setup.agents.isEmpty || user.isEmpty ? null : _install,
            child: const Text('Install Porelo'),
          ),
    why: setup.agents.isEmpty
        ? 'Choose at least one agent.'
        : user.isEmpty
        ? 'The user of $place is not known.'
        : null,
  );

  /// The lines as shown and as copied: each runs only after the one before did, so a wrong key stops them.
  String _shown(PoreloSetup setup) => _lines(setup).map((each) => each.shown).join(' &&\n');

  void _takeTheLines(PoreloSetup setup) {
    unawaited(Clipboard.setData(ClipboardData(text: _shown(setup))));
    setState(() => _taken = true);
  }

  Future<void> _install() async {
    final setup = this.setup;
    if (setup == null) return;
    go(SetupMatter.installing);
    await setup.setUp(_lines(setup), inATerminal: _inATerminal);
    if (mounted && this.setup == setup && setup.stopped == null) go(SetupMatter.done);
  }

  Future<int?> _inATerminal(SetupLine line) => reach(line, (command) async {
    if (!mounted) return null;
    final end = await runInATerminal(
      context,
      title: 'Choose a passphrase',
      explanation: _passphraseWords,
      machine: Machine(name: place, socketPath: ''),
      command: command,
      shownCommand: line.shown,
      open: openTerminal,
    );
    return end.code;
  });

  static const _passphraseWords =
      'The passphrase opens the vault in which Porelo keeps your sign-ins, and nothing shows while you type it. Nobody '
      'can read it back to you, so keep it in your password manager.';

  _Step _installingStep(PoreloSetup setup) => (
    title: 'Installing Porelo',
    words: '',
    content: <Widget>[
      if (setup.stopped == null)
        LongWork(
          title: 'Installing Porelo in $place',
          now: setup.now?.why ?? (setup.busy ? 'Looking whether it answers.' : null),
          nowKey: const Key('setup-doing'),
        ),
      if (setup.stopped == null) const Text('At the end a terminal opens and asks for a passphrase of your choice.'),
      ...stopAndOutput(setup),
    ],
    next: setup.stopped == null || setup.busy
        ? null
        : FilledButton(key: const Key('setup-again'), onPressed: _installAgain, child: const Text('Try again')),
    why: null,
  );

  /// Tries again, from what the Linux says of itself now.
  Future<void> _installAgain() async {
    await checkAgain();
    final setup = this.setup;
    if (!mounted || setup == null) return;
    if (setup.offersTheSetup) return _install();
    go(SetupMatter.done);
  }

  /// Why [setup] stopped, and what its lines printed: folded until one failed.
  List<Widget> stopAndOutput(PoreloSetup setup) => <Widget>[
    if (setup.stopped case final why?)
      SelectableText(
        why,
        key: const Key('setup-stopped'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    if (setup.said.isNotEmpty)
      Folded(
        what: 'the output',
        foldKey: const Key('setup-show-output'),
        opens: setup.stopped != null,
        child: ShellLines(setup.said.join('\n'), key: const Key('setup-said')),
      ),
  ];

  _Step _doneStep(PoreloSetup setup) {
    final machine = this.machine;
    return (
      title: machine == null && !setup.busy ? 'Not ready yet' : 'Done',
      words: machine == null
          ? setup.busy
                ? ''
                : 'One check failed. What to do stands beside it; then check again.'
          : 'Porelo runs on this computer.',
      content: <Widget>[
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: checks()),
        if (setup.busy) ShortWait('Checking $place…'),
      ],
      next: setup.busy
          ? null
          : machine != null
          ? FilledButton(
              key: const Key('setup-open'),
              onPressed: whyNoName == null ? () => Navigator.of(context).pop(machine) : null,
              child: const Text('Open Porelo'),
            )
          : _checkAgainButton(),
      why: machine == null ? null : whyNoName,
    );
  }

  Widget _checkAgainButton() => FilledButton(
    key: const Key('setup-check-again'),
    onPressed: () => unawaited(checkAgain()),
    child: const Text('Check again'),
  );

  /// Where *Back* leads from the step shown, or null where there is no way back.
  SetupMatter? get back => switch (at) {
    _ when setup?.busy ?? false => null,
    SetupMatter.where => null,
    SetupMatter.done => setup?.offersTheSetup ?? false ? SetupMatter.agents : null,
    // What the second step does by itself is not done again.
    SetupMatter.making || SetupMatter.agents => kept == null ? SetupMatter.where : null,
    SetupMatter.installing => SetupMatter.agents,
  };

  Future<void> _leave() async {
    if (_asking) return;
    final stays = this.stays;
    if (stays != null) {
      _asking = true;
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave the setup?'),
          content: SizedBox(
            width: Sizes.dialogMedium,
            child: Text(stays, key: const Key('setup-stays')),
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('wizard-stay'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Stay'),
            ),
            FilledButton(
              key: const Key('wizard-confirm leave'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      _asking = false;
      if (leave != true) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final setup = this.setup;
    final step = switch (at) {
      SetupMatter.agents when setup != null => _agentsStep(setup),
      SetupMatter.installing when setup != null => _installingStep(setup),
      SetupMatter.done when setup != null => _doneStep(setup),
      SetupMatter.making => makingStep(),
      _ => whereStep(),
    };
    return WizardFrame(
      title: const Text('Set up Porelo on this computer'),
      at: Text('Step ${at.index + 1} of ${SetupMatter.values.length} — ${step.title}', key: const Key('setup-at')),
      scrollKey: ValueKey<SetupMatter>(at),
      onLeave: () => unawaited(_leave()),
      said: step.why,
      buttons: Wrap(
        alignment: WrapAlignment.end,
        spacing: Space.small,
        runSpacing: Space.small,
        children: <Widget>[
          // Once Porelo runs, nothing is left to cancel.
          if (at != SetupMatter.done || machine == null)
            TextButton(
              key: const Key('wizard-leave'),
              onPressed: () => unawaited(_leave()),
              child: const Text('Cancel'),
            ),
          if (back case final to?)
            TextButton(
              key: const Key('wizard-back'),
              onPressed: () {
                if (to == SetupMatter.where) beforeWhere();
                go(to);
              },
              child: const Text('Back'),
            ),
          ?step.next,
        ],
      ),
      children: <Widget>[if (step.words.isNotEmpty) Text(step.words), ...step.content],
    );
  }
}

/// Sets Porelo up on a Mac, in a Lima VM made here or one that is there.
class LimaWizard extends StatefulWidget {
  /// Constructor taking how the setup is made, the names on the list, the VMs on it and, for one of them that is set up
  /// anew, that machine.
  const LimaWizard({
    required this.setupFor,
    this.taken = const <String>[],
    this.watched = const <String>{},
    this.kept,
    this.vm,
    this.snapshots,
    this.openTerminal,
    super.key,
  });

  /// Makes the setup.
  final LimaSetup Function() setupFor;

  /// The names on the list of machines.
  final Iterable<String> taken;

  /// The VMs on that list.
  final Set<String> watched;

  /// The machine on the list whose VM Porelo is set up in, or null.
  final Machine? kept;

  /// The VM chosen before the wizard opened, or null.
  final String? vm;

  /// Whether Porelo is installed from `snapshots`; the window's own channel when null.
  final bool? snapshots;

  /// How a terminal is opened; null for the real way.
  final OpenTerminal? openTerminal;

  @override
  State<LimaWizard> createState() => _LimaWizardState();
}

class _LimaWizardState extends _ThisComputerState<LimaWizard> {
  late final LimaSetup _lima = widget.setupFor();
  final _memory = TextEditingController();
  bool _proposed = false;
  bool _copied = false;

  /// The VM chosen in place of a new one, or null for a new one.
  String? _there;
  bool _made = false;

  @override
  Iterable<String> get taken => widget.taken;
  @override
  Machine? get kept => widget.kept;
  @override
  PoreloSetup get setup => _lima;
  @override
  bool? get snapshots => widget.snapshots;
  @override
  OpenTerminal? get openTerminal => widget.openTerminal;
  @override
  String get user => _lima.user;
  @override
  String get place => 'the VM ${_lima.chosen ?? _lima.vmName}';

  @override
  void initState() {
    super.initState();
    _lima.addListener(_followed);
    _memory.addListener(changed);
    unawaited(_look());
  }

  @override
  void dispose() {
    _lima
      ..removeListener(_followed)
      ..dispose();
    _memory.dispose();
    super.dispose();
  }

  void _followed() {
    final has = _lima.macMemoryGb;
    if (!_proposed && has != null) {
      _proposed = true;
      _memory.text = '${has < 2 ? 1 : has ~/ 2}';
    }
    changed();
  }

  /// Looks which VMs there are. The one this wizard makes, or the one it is about, is gone on with at once.
  Future<void> _look() async {
    await _lima.look();
    if (!mounted) return;
    // One that is not the VM shown is not gone on with.
    if (_lima.makingFailed) return changed();
    final vms = _lima.vms ?? const <LimaVm>[];
    final open = kept?.vm ?? widget.vm ?? (widget.watched.contains(limaVmName) ? null : limaVmName);
    if (vms.any((each) => each.name == open)) {
      _there = open;
      return _use(open!);
    }
    _there = null;
    go(SetupMatter.where);
    if (_lima.vms != null) await _lima.readMemory();
  }

  /// The VM made here that is not the one shown, which is never offered.
  final _refused = <String>{};

  @override
  void beforeWhere() {
    _there = _lima.chosen;
    // Before Lima is asked again, so it is not offered while the answer is waited for.
    if (_there == null && _lima.makingFailed) _refused.add(_lima.vmName);
    unawaited(_there == null ? _lookForAnother() : _lima.readMemory());
  }

  /// After a VM that was not made, or not as shown: looks what became of it, and has the next one made under a name of
  /// its own.
  Future<void> _lookForAnother() async {
    await _lima.look();
    if (!mounted || _lima.vms == null) return;
    final exists = _lima.vms!.any((each) => each.name == _lima.vmName);
    if (!exists || !_lima.makingFailed) _refused.remove(_lima.vmName);
    if (!exists) return changed();
    _lima.makeAnother();
    changed();
  }

  @override
  Future<void> lookAtIt() => _use(_there = _lima.chosen!);

  Future<void> _use(String vm) async {
    _lima.choose(vm);
    go(SetupMatter.making);
    await _lima.check();
    _goOn();
  }

  Future<void> _make(int gb) async {
    go(SetupMatter.making);
    await _lima.make(_lima.definition(gb));
    _made = _lima.vms?.any((each) => each.name == _lima.vmName) ?? false;
    _goOn();
  }

  /// From what the checks found: to the agents where Porelo is missing, to the end where it answers.
  void _goOn() {
    if (!mounted || _lima.stopped != null) return changed();
    if (_lima.ready != null) return go(SetupMatter.done);
    if (_lima.offersTheSetup) return go(SetupMatter.agents);
    changed();
  }

  @override
  Future<void> checkAgain() async {
    if (_lima.chosen == null) return _look();
    await _lima.check();
    if (at == SetupMatter.making) _goOn();
  }

  @override
  Machine? get machine => switch (_lima.ready) {
    null => null,
    final ready => Machine.lima(name: _name.text.trim(), vm: ready.vm, hostKey: ready.hostKey),
  };

  @override
  Future<int?> reach(SetupLine line, Future<int?> Function(List<String> command) run) =>
      _lima.wayIn(_lima.chosen!, line.command, run);

  @override
  String? get stays => _lima.making
      ? 'The line that runs now goes on to its end. A VM it makes stays in Lima, and the setup goes on from it when you '
            'open it again.'
      : _lima.settingUp
      ? 'The line that runs now goes on to its end, and none follows it. The VM stays in Lima, and the setup goes on '
            'from it when you open it again.'
      : _made
      ? 'The VM ${_lima.vmName} stays in Lima. The setup goes on from it when you open it again.'
      : null;

  @override
  List<Widget> checks() => <Widget>[
    for (final finding in _lima.checks.findings) _finding(finding),
    if (_lima.network case final network?)
      CheckLine(
        mark: CheckMark.of(passed: network.passed),
        words: checkWords(taskNetworkCheck, network.words, passed: network.passed),
        wordsKey: const Key('lima-finding network'),
      ),
  ];

  Widget _finding(LimaFinding finding) => CheckLine(
    mark: CheckMark.of(passed: finding.passed),
    words: !finding.passed && finding.check == LimaCheck.daemon && _lima.offersTheSetup
        ? _ThisComputerState.doesNotAnswer
        : checkWords(finding.check.title, finding.words, passed: finding.passed),
    wordsKey: Key('lima-finding ${finding.check.name}'),
  );

  @override
  _Step whereStep() {
    const title = 'The VM';
    final vms = _lima.vms;
    if (!_lima.busy && _lima.lima.limactl == null) return _withoutLima(title);
    if (_lima.busy && vms == null || !_proposed && vms != null && _lima.busy) {
      return (
        title: title,
        words: '',
        content: const [ShortWait('Asking Lima which VMs there are…')],
        next: null,
        why: null,
      );
    }
    if (vms == null) {
      return (
        title: title,
        words: 'Lima did not say which VMs there are.',
        content: <Widget>[for (final finding in _lima.findings) _finding(finding)],
        next: FilledButton(
          key: const Key('setup-look-again'),
          onPressed: () => unawaited(_look()),
          child: const Text('Check again'),
        ),
        why: null,
      );
    }
    final others = vms.where((each) => !widget.watched.contains(each.name) && !_refused.contains(each.name)).toList();
    final refused = _there == null ? _lima.memoryRefused(_memory.text) : null;
    final gb = _there == null && refused == null ? int.parse(_memory.text.trim()) : null;
    return (
      title: title,
      words:
          'Porelo needs Linux, so on a Mac it runs in a VM, a computer of its own inside this one, which sees none of '
          'your folders.',
      content: <Widget>[
        ...nameField(
          label: 'Name of the VM',
          helper: 'The VM is listed under this name in My machines. Any name will do.',
        ),
        if (others.isNotEmpty) _choice(others),
        if (_there == null) ..._newVm(refused, gb),
      ],
      next: FilledButton(
        key: const Key('setup-make'),
        onPressed: whyNoName != null || refused != null
            ? null
            : () => unawaited(_there == null ? _make(gb!) : _use(_there!)),
        child: Text(_there == null ? 'Make the VM' : 'Use this VM'),
      ),
      why: whyNoName ?? refused,
    );
  }

  Widget _choice(List<LimaVm> others) => RadioGroup<String>(
    groupValue: _there ?? '',
    onChanged: (chosen) {
      if (chosen == '') _lima.makeAnother();
      setState(() => _there = chosen == '' ? null : chosen);
    },
    child: Column(
      children: <Widget>[
        const RadioListTile<String>(
          key: Key('setup-new-vm'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: '',
          title: Text('Make a new VM'),
        ),
        for (final each in others)
          RadioListTile<String>(
            key: Key('setup-vm ${each.name}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: each.name,
            title: Text('Use ${each.name}, which Lima has already (${each.status.toLowerCase()})'),
          ),
      ],
    ),
  );

  List<Widget> _newVm(String? refused, int? gb) {
    final has = _lima.macMemoryGb;
    final definition = _lima.definition(gb ?? 0);
    return <Widget>[
      TextField(
        key: const Key('lima-memory'),
        controller: _memory,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Memory for the VM, in GB',
          helperText: has == null ? null : 'This Mac has $has GB. Half of it is proposed.',
          border: const OutlineInputBorder(),
        ),
      ),
      Folded(
        what: 'the definition it is made from',
        foldKey: const Key('lima-show-definition'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.small,
          children: <Widget>[
            ShellLines(
              // A refused number stands in no definition.
              (gb == null ? definition.replaceFirst('memory: 0GiB', 'memory: ?GiB') : definition).trimRight(),
              key: const Key('lima-definition'),
            ),
            const Text('These lines run on this Mac, as you:'),
            ShellLines(_lima.makes.join('\n'), key: const Key('lima-makes')),
          ],
        ),
      ),
    ];
  }

  _Step _withoutLima(String title) => (
    title: title,
    words:
        'Porelo needs Linux, so on a Mac it runs in a VM, and the program Lima runs that VM. Lima is not installed yet. '
        'Run this line in a terminal, then check again:',
    content: <Widget>[
      const ShellLines('brew install lima', key: Key('lima-install')),
      TextButton(
        key: const Key('lima-copy-install'),
        onPressed: () {
          unawaited(Clipboard.setData(const ClipboardData(text: 'brew install lima')));
          setState(() => _copied = true);
        },
        child: Text(_copied ? 'Copied' : 'Copy the line'),
      ),
    ],
    next: FilledButton(
      key: const Key('setup-look-again'),
      onPressed: () => unawaited(_look()),
      child: const Text('Check again'),
    ),
    why: null,
  );

  @override
  _Step makingStep() {
    final checking = _lima.chosen != null;
    final failed = !_lima.busy && !_lima.checks.busy;
    return (
      title: _there == null ? 'Making the VM' : 'Checking the VM',
      words: failed
          ? checking
                ? 'The VM is not ready for Porelo.'
                : 'The VM was not made.'
          : '',
      content: <Widget>[
        if (!failed)
          _there == null
              ? LongWork(
                  title: 'Making the VM ${_lima.vmName} with ${_memory.text.trim()} GB of memory',
                  now: _lima.making ? '${_lima.makingNow}…' : 'Looking whether it is ready…',
                  nowKey: const Key('setup-doing'),
                )
              : ShortWait('Checking $place…'),
        if (failed && checking) Column(crossAxisAlignment: CrossAxisAlignment.start, children: checks()),
        if (failed && _lima.checks.noUser != null) SelectableText(_lima.checks.noUser!),
        ...stopAndOutput(_lima),
      ],
      next: failed
          ? FilledButton(
              key: const Key('setup-check-again'),
              onPressed: () => unawaited(checkAgain()),
              child: const Text('Check again'),
            )
          : null,
      why: null,
    );
  }
}

/// Sets Porelo up on Windows, in a WSL distribution.
class WslWizard extends StatefulWidget {
  /// Constructor taking the names on the list, the record and, for a test, WSL and the setup.
  const WslWizard({
    this.taken = const <String>[],
    this.distribution,
    this.record,
    this.wsl,
    this.setupFor,
    this.snapshots,
    this.openTerminal,
    super.key,
  });

  /// The names on the list of machines.
  final Iterable<String> taken;

  /// The distribution chosen before the wizard opened, or null.
  final String? distribution;

  /// Records a line that ran in a distribution, and what it answered.
  final void Function(String distribution, String line, String said)? record;

  /// How the distributions are read; null for `wsl.exe` itself.
  final Wsl? wsl;

  /// Makes the setup of a distribution; null for the real one.
  final WslSetup Function(String distribution)? setupFor;

  /// Whether Porelo is installed from `snapshots`; the window's own channel when null.
  final bool? snapshots;

  /// How a terminal is opened; null for the real way.
  final OpenTerminal? openTerminal;

  @override
  State<WslWizard> createState() => _WslWizardState();
}

class _WslWizardState extends _ThisComputerState<WslWizard> {
  late final Wsl _wsl = widget.wsl ?? Wsl();
  List<WslDistribution>? _distributions;
  String? _chosen;
  WslSetup? _setup;
  String _user = '';
  bool _restarted = false;

  @override
  Iterable<String> get taken => widget.taken;
  @override
  Machine? get kept => null;
  @override
  PoreloSetup? get setup => _setup;
  @override
  bool? get snapshots => widget.snapshots;
  @override
  OpenTerminal? get openTerminal => widget.openTerminal;
  @override
  String get user => _user;
  @override
  String get place => _chosen ?? 'the distribution';

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _setup
      ?..removeListener(changed)
      ..dispose();
    super.dispose();
  }

  Future<void> _read() async {
    setState(() => _distributions = null);
    final found = await _wsl.distributions();
    if (!mounted) return;
    setState(() {
      _distributions = found;
      // The only one there is no choice.
      _chosen = found.length == 1 ? found.single.name : null;
    });
    final given = widget.distribution;
    if (given == null || !found.any((each) => each.name == given)) return;
    _chosen = given;
    await _use(given);
  }

  Future<void> _use(String name) async {
    if (_setup?.distribution != name) {
      final before = _setup;
      before?.removeListener(changed);
      if (before != null) WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
      _setup =
          (widget.setupFor?.call(name) ??
                WslSetup(
                  distribution: name,
                  operatingSystemVersion: operatingSystemVersion,
                  wsl: _wsl,
                  answers: Machines.daemonAnswers,
                  record: (line, said) => widget.record?.call(name, line, said),
                ))
            ..addListener(changed);
      _user = '';
    }
    go(SetupMatter.making);
    await checkAgain();
  }

  @override
  Future<void> checkAgain() async {
    final setup = _setup;
    if (setup == null) return;
    await setup.check();
    if (setup.offersTheSetup) _user = await setup.user();
    if (!mounted || _setup != setup) return;
    if (at != SetupMatter.making) return changed();
    if (setup.ready) return go(SetupMatter.done);
    if (setup.offersTheSetup) return go(SetupMatter.agents);
    changed();
  }

  @override
  Future<void> lookAtIt() => _use(_setup!.distribution);

  @override
  Machine? get machine => switch (_setup) {
    final setup? when setup.ready => Machine(
      name: _name.text.trim(),
      socketPath: '',
      kind: 'wsl',
      distribution: setup.distribution,
    ),
    _ => null,
  };

  @override
  Future<int?> reach(SetupLine line, Future<int?> Function(List<String> command) run) =>
      run(onTheMachine(_setup!.machine, line.command, terminal: true)!);

  @override
  String? get stays => _setup?.settingUp ?? false
      ? 'The line that runs now goes on to its end, and none follows it. What was installed in $place stays.'
      : _restarted
      ? 'systemd stays turned on in $place.'
      : null;

  @override
  List<Widget> checks() => <Widget>[
    for (final finding in _setup?.findings ?? const <WslFinding>[])
      CheckLine(
        mark: CheckMark.of(passed: finding.passed),
        words: !finding.passed && finding.check == WslCheck.daemon
            ? _ThisComputerState.doesNotAnswer
            : checkWords(finding.check.title, finding.words, passed: finding.passed),
        wordsKey: Key('wsl-finding ${finding.check.name}'),
      ),
  ];

  @override
  _Step whereStep() {
    const title = 'The WSL distribution';
    final found = _distributions;
    if (found == null) {
      return (
        title: title,
        words: '',
        content: const [ShortWait('Asking WSL which distributions there are…')],
        next: null,
        why: null,
      );
    }
    if (found.isEmpty) {
      return (
        title: title,
        words:
            'Porelo needs Linux, so on Windows it runs in WSL. There is no WSL distribution yet. Run this line in '
            'PowerShell, then check again:',
        content: const [ShellLines('wsl --install -d Ubuntu-26.04', key: Key('wsl-none'))],
        next: FilledButton(
          key: const Key('setup-look-again'),
          onPressed: () => unawaited(_read()),
          child: const Text('Check again'),
        ),
        why: null,
      );
    }
    final chosen = _chosen;
    return (
      title: title,
      words:
          'Porelo needs Linux, so on Windows it runs in WSL, in one of the distributions there. Next, the one you '
          'choose is checked; then you choose the agents, and Porelo is installed with them.',
      content: <Widget>[
        ...nameField(
          label: 'Name of the WSL machine',
          helper: 'The WSL distribution is listed under this name in My machines. Any name will do.',
        ),
        RadioGroup<String>(
          groupValue: chosen,
          onChanged: (name) => setState(() => _chosen = name),
          child: Column(
            children: <Widget>[
              for (final each in found)
                RadioListTile<String>(
                  key: Key('wsl-distribution ${each.name}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: each.name,
                  title: Text('${each.name} (${each.running ? 'running' : 'stopped'})'),
                ),
            ],
          ),
        ),
      ],
      next: FilledButton(
        key: const Key('setup-use'),
        onPressed: chosen == null || whyNoName != null ? null : () => unawaited(_use(chosen)),
        child: const Text('Use this distribution'),
      ),
      why: whyNoName ?? (chosen == null ? 'Choose a distribution.' : null),
    );
  }

  @override
  _Step makingStep() {
    final setup = _setup;
    final failed = setup != null && !setup.busy && setup.failed != null;
    final systemd = failed && setup.asksForSystemd;
    return (
      title: 'Checking the distribution',
      words: !failed
          ? ''
          : systemd
          ? 'Porelo runs as a service, which needs systemd, and systemd is off in $place. Turning it on restarts '
                '$place: everything running in it ends.'
          : '$place is not ready for Porelo.',
      content: <Widget>[
        if (!failed) ShortWait('Checking $place…'),
        if (systemd)
          ShellLines('${WslSetup.turnSystemdOn.shown}\nwsl.exe --terminate $place', key: const Key('wsl-systemd-lines'))
        else if (failed)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: checks()),
        if (setup != null && (setup.stopped != null || setup.said.isNotEmpty)) ...stopAndOutput(setup),
      ],
      next: !failed
          ? null
          : systemd
          ? FilledButton(
              key: const Key('wsl-restart'),
              onPressed: () => unawaited(_turnSystemdOn(setup)),
              child: const Text('Turn systemd on and restart it'),
            )
          : _checkAgainButton(),
      why: null,
    );
  }

  Future<void> _turnSystemdOn(WslSetup setup) async {
    await setup.turnOnSystemdAndRestart(wslExe: (arguments) async => (await Wsl.runWslExe(arguments)).code);
    if (setup.stopped != null) return changed();
    _restarted = true;
    await checkAgain();
  }
}
