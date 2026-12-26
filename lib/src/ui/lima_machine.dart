import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/connection_trial.dart';
import '../app/lima.dart';
import '../app/lima_setup.dart';
import '../app/machines.dart';
import '../app/product.dart';
import '../app/session.dart' show OpenTerminal;
import '../app/tunnel.dart' show Tunnels;
import 'choice_field.dart';
import 'terminal_look.dart';
import 'tokens.dart';
import 'unlock_terminal.dart';

/// The Lima way to a machine, on a Mac: Lima's VMs, the checks before one is connected to, a VM made where there is
/// none, and Porelo set up in one that lacks it.
///
/// **Making the VM and setting Porelo up in it are two yeses**, each to exactly the lines shown above it.
class LimaSteps extends StatefulWidget {
  /// Constructor taking what a ready VM does, Lima, how a machine is tried, the connections `porelo setup` goes over and,
  /// for a test, the channel.
  const LimaSteps({
    required this.onReady,
    required Lima this.lima,
    required Future<Trial> Function(Machine machine) this.trying,
    required this.tunnels,
    this.watched = const {},
    this.only,
    this.record,
    this.openTerminal,
    this.snapshots,
    super.key,
  }) : setupFor = null;

  /// The same with the whole setup and the terminal handed in.
  @visibleForTesting
  const LimaSteps.standingIn({
    required this.onReady,
    required LimaSetup Function() this.setupFor,
    this.openTerminal,
    this.snapshots,
    super.key,
  }) : lima = null,
       trying = null,
       tunnels = null,
       watched = const {},
       only = null,
       record = null;

  /// Told the machine to watch once every check passed, or null while not; its name is the caller's to give.
  final ValueChanged<Machine?> onReady;

  /// Lima on this Mac.
  final Lima? lima;

  /// Tries a machine before it is watched.
  final Future<Trial> Function(Machine machine)? trying;

  /// Raises the connection `porelo setup` goes over; without them it is refused.
  final Tunnels? tunnels;

  /// The VMs already watched, each with the name it is listed under.
  final Map<String, String> watched;

  /// The one VM this is about, chosen from the start, or null for any.
  final String? only;

  /// Records a line that ran on this Mac or in the VM, and what it answered.
  final void Function(String vm, String line, String said)? record;

  /// Whether Porelo is installed from `snapshots` rather than `releases`; the window's own channel when null.
  final bool? snapshots;

  /// Makes the setup; null for the real one.
  final LimaSetup Function()? setupFor;

  /// How the terminal for `porelo setup` is opened; null for the real way.
  final OpenTerminal? openTerminal;

  @override
  State<LimaSteps> createState() => _LimaStepsState();
}

class _LimaStepsState extends State<LimaSteps> {
  late final LimaSetup _setup;
  final _memory = TextEditingController();
  bool _proposed = false;
  bool _copied = false;
  ({String vm, String hostKey})? _told;

  @override
  void initState() {
    super.initState();
    final tunnels = widget.tunnels;
    _setup =
        widget.setupFor?.call() ??
        LimaSetup(
          lima: widget.lima!,
          trying: widget.trying!,
          wayIn: tunnels == null ? noLimaWayIn : limaWayIn(tunnels, widget.lima!),
          record: (line, said) => widget.record?.call(_setup.chosen ?? limaVmName, line, said),
        );
    _setup.addListener(_changed);
    _memory.addListener(_changed);
    unawaited(_firstLook());
  }

  Future<void> _firstLook() async {
    await _setup.look();
    if (mounted && (_setup.vms?.any((each) => each.name == widget.only) ?? false)) _choose(widget.only);
  }

  @override
  void dispose() {
    _setup
      ..removeListener(_changed)
      ..dispose();
    _memory.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final has = _setup.macMemoryGb;
    if (!_proposed && has != null) {
      _proposed = true;
      // Comes back here once, as the field's own change.
      _memory.text = '${has < 2 ? 1 : has ~/ 2}';
      return;
    }
    setState(() {});
    final ready = _setup.ready;
    if (_told == ready) return;
    _told = ready;
    widget.onReady(ready == null ? null : Machine.lima(name: ready.vm, vm: ready.vm, hostKey: ready.hostKey));
  }

  void _look() {
    setState(() => _copied = false);
    unawaited(_setup.look());
  }

  void _check() {
    setState(() => _copied = false);
    unawaited(_setup.check());
  }

  void _choose(String? name) {
    if (_setup.busy) return;
    setState(() => _copied = false);
    _setup.choose(name);
  }

  /// [lines] as shown and as copied: each runs only after the one before did, so a wrong key stops them.
  static String _chained(List<String> lines) => lines.join(' &&\n');

  /// The line a person runs who makes the VM: how it is started is said once what Lima made of it was compared.
  static final _create = LimaSetup.makes.sublist(0, 1);

  /// Copies [lines], as they are shown, for a person who runs them; [definition] is written first where they read it.
  Future<void> _copy(List<String> lines, {String? definition}) async {
    if (definition != null && !await _setup.keepDefinition(definition)) return;
    await Clipboard.setData(ClipboardData(text: _chained(lines)));
    if (mounted) setState(() => _copied = true);
  }

  /// Runs [line], `porelo setup`, in a terminal; answers its exit code, or null where none was seen.
  Future<int?> _inATerminal(SetupLine line) async {
    final vm = _setup.chosen;
    if (vm == null) return null;
    return _setup.wayIn(vm, line.command, (command) async {
      if (!mounted) return null;
      final end = await runInATerminal(
        context,
        title: 'Set Porelo up in $vm',
        explanation:
            'Porelo asks for a passphrase that opens its vault in this VM. Nobody can read it back to you, so keep it in '
            'your password manager.',
        machine: Machine(name: vm, socketPath: ''),
        command: command,
        open: widget.openTerminal,
      );
      return end.code;
    });
  }

  @override
  Widget build(BuildContext context) {
    final setup = _setup;
    final vms = setup.vms;
    final several = vms != null && vms.isNotEmpty && !setup.making && !setup.makingFailed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (several) ..._chosenVm(vms) else for (final finding in setup.findings) _finding(finding),
        if (setup.making) ...<Widget>[
          _busy('Making the VM $limaVmName with ${_memory.text.trim()} GB of memory…'),
          _said(),
        ] else if (several)
          const SizedBox.shrink()
        else if (!setup.busy && setup.lima.limactl == null)
          ..._noLima()
        else if (setup.offersAVm)
          ..._noVm()
        else if (setup.busy)
          const Text('Asking Lima which VMs there are…', key: Key('lima-reading'))
        else ...<Widget>[_said(), _stopped(), _again()],
      ],
    );
  }

  List<Widget> _noLima() => <Widget>[
    const SizedBox(height: Space.small),
    const Text(
      'Porelo runs in a Linux VM on a Mac, and Lima runs that VM. Install it in a terminal, then check again:',
    ),
    const SizedBox(height: Space.small),
    _lines(const Key('lima-install'), const <String>['brew install lima']),
    const SizedBox(height: Space.small),
    Wrap(
      spacing: Space.small,
      children: <Widget>[
        _checkButton(const Key('lima-again'), 'Check again', _look),
        TextButton(
          key: const Key('lima-copy-install'),
          onPressed: () => unawaited(_copy(const <String>['brew install lima'])),
          child: const Text('Copy the line'),
        ),
      ],
    ),
  ];

  List<Widget> _noVm() {
    final has = _setup.macMemoryGb;
    final refused = _setup.memoryRefused(_memory.text);
    final gb = refused == null ? int.parse(_memory.text.trim()) : null;
    final definition = _setup.definition(gb ?? 0);
    // A refused number stands in no definition.
    final shown = gb == null ? definition.replaceFirst('memory: 0GiB', 'memory: ?GiB') : definition;
    return <Widget>[
      const SizedBox(height: Space.normal),
      Text('Make a VM for Porelo?', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: Space.tight),
      Text(
        'It runs Ubuntu 26.04, uses all ${_setup.cpus} processors of this Mac and a disk that grows up to 80 GB. '
        'It sees no folder of this Mac, and none of its ports opens here.',
      ),
      const SizedBox(height: Space.normal),
      TextField(
        key: const Key('lima-memory'),
        controller: _memory,
        keyboardType: TextInputType.number,
        // The line copied read the definition as it was.
        onChanged: (_) => setState(() => _copied = false),
        decoration: InputDecoration(
          labelText: 'Memory for the VM, in GB',
          helperText: has == null ? null : 'This Mac has $has GB. Half of it is proposed.',
          errorText: refused,
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: Space.normal),
      const Text('The definition it is made from:'),
      const SizedBox(height: Space.tight),
      _lines(const Key('lima-definition'), shown.trimRight().split('\n')),
      const SizedBox(height: Space.small),
      Text(_copied ? 'This line runs on this Mac, as you:' : 'These lines run on this Mac, as you:'),
      const SizedBox(height: Space.tight),
      _lines(const Key('lima-makes'), [_chained(_copied ? _create : LimaSetup.makes)]),
      const SizedBox(height: Space.small),
      if (_copied) ...<Widget>[
        const Text('Copied. Run it in a terminal, then check again.'),
        const SizedBox(height: Space.small),
        _checkButton(const Key('lima-again'), 'Check again', _look),
      ] else
        _yesOrCopy(
          yes: gb == null || _setup.busy ? null : () => unawaited(_setup.make(definition)),
          copy: gb == null || _setup.busy ? null : () => unawaited(_copy(_create, definition: definition)),
        ),
      _stopped(),
    ];
  }

  List<Widget> _chosenVm(List<LimaVm> vms) => <Widget>[
    IgnorePointer(
      ignoring: _setup.busy,
      child: ChoiceField<String>(
        id: const Key('lima-vm'),
        label: 'The Lima VM',
        value: _setup.chosen,
        onChanged: _choose,
        choices: <Choice<String>>[
          for (final each in vms.where((each) => widget.only == null || each.name == widget.only))
            Choice(
              each.name,
              '${each.name} — ${each.status.toLowerCase()}',
              id: Key('lima-vm ${each.name}'),
              means: switch (each.status) {
                _ when each.running => 'Reached over an ssh connection of this window alone.',
                'Stopped' => 'Stopped. The interface does not start it: start it yourself, then check it.',
                _ => '',
              },
            ),
        ],
      ),
    ),
    if (widget.watched[_setup.chosen] case final listed?) ...<Widget>[
      const SizedBox(height: Space.normal),
      Text('${_setup.chosen} is on your list already, as $listed.', key: const Key('lima-watched')),
    ] else if (_setup.chosen case final vm?) ...<Widget>[
      const SizedBox(height: Space.normal),
      _checkButton(const Key('lima-check'), _setup.checks.findings.isEmpty ? 'Check it' : 'Check it again', _check),
      const SizedBox(height: Space.small),
      for (final finding in _setup.checks.findings) _finding(finding),
      if (_setup.network case final network?)
        _found('network', "Whether a task's network is shut off", network.passed, network.words),
      if (_setup.offersTheSetup) ..._offer(vm) else _stopped(),
    ],
  ];

  /// The offer to set Porelo up: the agents to choose, then every line shown, run only after a yes.
  List<Widget> _offer(String vm) {
    final setup = _setup;
    final lines = setup.setupLines(setup.user, snapshots: widget.snapshots ?? windowTakesSnapshots());
    final shown = <String>[for (final each in lines) each.shown];
    return <Widget>[
      const SizedBox(height: Space.normal),
      Text('Set Porelo up in $vm?', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: Space.tight),
      const Text('Which agents? None is chosen for you.'),
      for (final agent in poreloAgents)
        CheckboxListTile(
          key: Key('lima-agent ${agent.package}'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(agent.name),
          value: setup.agents.contains(agent.package),
          onChanged: setup.busy
              ? null
              : (yes) =>
                    setState(() => yes == true ? setup.agents.add(agent.package) : setup.agents.remove(agent.package)),
        ),
      const SizedBox(height: Space.tight),
      Text(
        'These lines run in $vm through limactl shell, porelo setup over ssh, those with sudo as root. The key is '
        'checked against '
        '$poreloKeyFingerprint before anything is written.',
      ),
      const SizedBox(height: Space.tight),
      _lines(const Key('lima-lines'), [_chained(shown)]),
      const SizedBox(height: Space.small),
      if (setup.settingUp)
        _busy('Setting Porelo up in $vm…')
      else
        _yesOrCopy(
          yes: setup.busy ? null : () => unawaited(setup.setUp(lines, inATerminal: _inATerminal)),
          copy: setup.busy ? null : () => unawaited(_copy(shown)),
        ),
      if (_copied) const Text('Copied. Run them in the VM, then check it again.'),
      _said(),
      _stopped(),
    ];
  }

  Widget _checkButton(Key key, String label, VoidCallback check) => OutlinedButton.icon(
    key: key,
    onPressed: _setup.busy || _setup.checks.busy ? null : check,
    icon: const Icon(Icons.fact_check_outlined, size: Sizes.rowIcon),
    label: Text(label),
  );

  Widget _again() => Padding(
    padding: const EdgeInsets.only(top: Space.small),
    child: _checkButton(const Key('lima-again'), 'Check again', _look),
  );

  Widget _yesOrCopy({required VoidCallback? yes, required VoidCallback? copy}) => Wrap(
    spacing: Space.small,
    children: <Widget>[
      FilledButton(key: const Key('lima-yes'), onPressed: yes, child: const Text('Yes, run these lines')),
      TextButton(key: const Key('lima-copy'), onPressed: copy, child: const Text('No, I run them myself')),
    ],
  );

  Widget _stopped() => switch (_setup.stopped ?? _setup.checks.noUser) {
    null => const SizedBox.shrink(),
    final why => Padding(
      padding: const EdgeInsets.only(top: Space.small),
      child: SelectableText(
        why,
        key: const Key('lima-stopped'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  };

  Widget _busy(String words) => Row(
    children: <Widget>[
      const SizedBox.square(
        dimension: Sizes.mark,
        child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
      ),
      const SizedBox(width: Space.small),
      Expanded(child: Text(words)),
    ],
  );

  Widget _said() => _setup.said.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: Space.small),
          child: SelectableText(
            _setup.said.join('\n'),
            key: const Key('lima-said'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        );

  Widget _lines(Key key, List<String> lines) => Container(
    key: key,
    width: double.infinity,
    padding: const EdgeInsets.all(Space.small),
    color: TerminalLook.background,
    child: SelectableText(
      lines.join('\n'),
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: TerminalLook.foreground),
    ),
  );

  Widget _finding(LimaFinding finding) =>
      _found(finding.check.name, finding.check.title, finding.passed, finding.words);

  /// One finding, [passed] null where it is not known.
  Widget _found(String name, String title, bool? passed, String words) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (passed) {
      true => (Icons.check_circle_outline, scheme.primary),
      false => (Icons.error_outline, scheme.error),
      null => (Icons.help_outline, scheme.onSurfaceVariant),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.tight),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: Sizes.rowIcon, color: color),
          const SizedBox(width: Space.small),
          Expanded(child: SelectableText(words.isEmpty ? title : '$title: $words', key: Key('lima-finding $name'))),
        ],
      ),
    );
  }
}
