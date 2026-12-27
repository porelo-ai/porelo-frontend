import 'dart:async';

import 'package:flutter/material.dart';

import '../app/lima.dart';
import '../app/lima_setup.dart';
import '../app/machines.dart';
import 'choice_field.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// The Lima way to a machine that has a Porelo, on a Mac: Lima's VMs and the checks before one is watched.
///
/// It makes and installs nothing: a VM that lacks a Porelo, or a Mac without a VM, is the wizard's.
class LimaSteps extends StatefulWidget {
  /// Constructor taking what a ready VM does, how the setup is made and what opens the wizard.
  const LimaSteps({
    required this.onReady,
    required this.setupFor,
    this.onSetUp,
    this.watched = const {},
    this.layout = stepsAlone,
    super.key,
  });

  /// Told the machine to watch once every check passed, or null while not; its name is the caller's to give.
  final ValueChanged<Machine?> onReady;

  /// Makes what looks at Lima.
  final LimaSetup Function() setupFor;

  /// Opens the wizard that sets Porelo up in a VM, or in a new one for null, once this dialog is closed.
  final void Function(String? vm)? onSetUp;

  /// The VMs already watched, each with the name it is listed under.
  final Map<String, String> watched;

  /// Where the steps and the button that goes on stand.
  final SetupLayout layout;

  @override
  State<LimaSteps> createState() => _LimaStepsState();
}

class _LimaStepsState extends State<LimaSteps> {
  late final LimaSetup _setup = widget.setupFor();
  ({String vm, String hostKey})? _told;

  @override
  void initState() {
    super.initState();
    _setup.addListener(_changed);
    unawaited(_setup.look());
  }

  @override
  void dispose() {
    _setup
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final ready = _setup.ready;
    if (_told == ready) return;
    _told = ready;
    widget.onReady(ready == null ? null : Machine.lima(name: ready.vm, vm: ready.vm, hostKey: ready.hostKey));
  }

  bool get _busy => _setup.busy || _setup.checks.busy;

  @override
  Widget build(BuildContext context) {
    final vms = _setup.vms;
    final chosen = _setup.chosen;
    return widget.layout(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (vms != null && vms.isNotEmpty) ...<Widget>[
            _choice(vms),
            const SizedBox(height: Space.normal),
            if (widget.watched[chosen] case final listed?)
              Text('$chosen is on your list already, as $listed.', key: const Key('lima-watched'))
            else if (chosen != null) ...<Widget>[
              for (final finding in _setup.checks.findings) _finding(finding),
              if (_setup.network case final network?)
                CheckLine(
                  mark: CheckMark.of(passed: network.passed),
                  words: checkWords(taskNetworkCheck, network.words, passed: network.passed),
                  wordsKey: const Key('lima-finding network'),
                ),
              if (_busy) ShortWait('Checking $chosen…'),
              if (_setup.checks.noUser case final why?) SelectableText(why, key: const Key('lima-stopped')),
            ],
          ] else if (_busy)
            const ShortWait('Asking Lima which VMs there are…', key: Key('lima-reading'))
          else
            for (final finding in _setup.findings) _finding(finding),
        ],
      ),
      _next(vms, chosen),
    );
  }

  /// The one button that goes on from here, or null while something runs or the VM can be watched.
  Widget? _next(List<LimaVm>? vms, String? chosen) {
    if (_busy || _setup.ready != null) return null;
    final none = vms?.isEmpty ?? _setup.lima.limactl == null;
    if (!none && vms != null && (chosen == null || widget.watched.containsKey(chosen))) return null;
    if (widget.onSetUp case final open? when none || _setup.offersTheSetup) {
      return SetUpButton(onPressed: () => open(none ? null : chosen));
    }
    return FilledButton(
      key: const Key('lima-check'),
      onPressed: () => unawaited(chosen == null ? _setup.look() : _setup.check()),
      child: Text(chosen == null || _setup.checks.findings.isNotEmpty ? 'Check again' : 'Check it'),
    );
  }

  Widget _choice(List<LimaVm> vms) => IgnorePointer(
    ignoring: _setup.busy,
    child: ChoiceField<String>(
      id: const Key('lima-vm'),
      label: 'The Lima VM',
      value: _setup.chosen,
      onChanged: _setup.choose,
      choices: <Choice<String>>[
        for (final each in vms)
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
  );

  Widget _finding(LimaFinding finding) => CheckLine(
    // What the wizard makes is no fault.
    mark:
        !finding.passed &&
            (finding.check == LimaCheck.there || finding.check == LimaCheck.porelo && _setup.offersTheSetup)
        ? CheckMark.toCome
        : CheckMark.of(passed: finding.passed),
    words: checkWords(finding.check.title, finding.words, passed: finding.passed),
    wordsKey: Key('lima-finding ${finding.check.name}'),
  );
}
