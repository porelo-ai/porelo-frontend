import 'dart:async';

import 'package:flutter/material.dart';

import '../app/connection_trial.dart';
import '../app/lima.dart';
import '../app/lima_checks.dart';
import '../app/machines.dart';
import 'choice_field.dart';
import 'lima_machine.dart';
import 'tokens.dart';

/// The Lima way to a machine, on a Mac: the VMs of this account and the checks before one is watched. Where there is no
/// VM, or no Porelo in the chosen one, [LimaSteps] follows.
class LimaChoice extends StatefulWidget {
  /// Constructor taking what a ready VM does, how one is tried, and Lima itself.
  const LimaChoice({
    required this.onReady,
    required this.trying,
    required this.lima,
    this.watched = const {},
    this.record,
    super.key,
  });

  /// Told the machine to watch once every check passed, or null while not; its name is the caller's to give.
  final ValueChanged<Machine?> onReady;

  /// Tries a machine before it is watched.
  final Future<Trial> Function(Machine machine) trying;

  /// The Lima VMs of this Mac.
  final Lima lima;

  /// The VMs already watched, each with the name it is listed under.
  final Map<String, String> watched;

  /// Records a line that ran on this Mac or in a VM, and what it answered.
  final void Function(String vm, String line, String said)? record;

  @override
  State<LimaChoice> createState() => _LimaChoiceState();
}

class _LimaChoiceState extends State<LimaChoice> {
  late final LimaChecks _checks = LimaChecks(lima: widget.lima, trying: widget.trying)..addListener(_changed);
  List<LimaVm>? _vms;
  String? _problem;

  // What the steps below last named: an answer about an earlier one is dropped.
  int _named = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _checks
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  Future<void> _read() async {
    List<LimaVm> found = const [];
    String? problem;
    try {
      // Without Lima there is no VM either, and the steps below say how to get both.
      if (widget.lima.limactl != null) found = await widget.lima.list();
    } on Exception catch (failed) {
      problem = '$failed';
    }
    if (!mounted) return;
    setState(() {
      _vms = found;
      _problem = problem;
    });
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _tell(_checks.ready);
  }

  void _tell(({String vm, String hostKey})? ready) =>
      widget.onReady(ready == null ? null : Machine.lima(name: ready.vm, vm: ready.vm, hostKey: ready.hostKey));

  /// The steps below made [vm] ready: it is watched with the key it has now.
  Future<void> _setUp(String? vm) async {
    final named = ++_named;
    _tell(null);
    if (vm == null) return;
    try {
      final key = await widget.lima.hostKey(await widget.lima.running(vm));
      if (mounted && named == _named) _tell((vm: vm, hostKey: key));
    } on Exception catch (failed) {
      if (mounted && named == _named) setState(() => _problem = '$failed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final vms = _vms;
    if (vms == null) return const Text('Asking Lima which VMs there are…', key: Key('lima-reading'));
    final problem = _problem;
    final chosen = _checks.chosen;
    final listed = widget.watched[chosen];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (problem != null) SelectableText(problem, key: const Key('lima-problem')),
        if (vms.isNotEmpty)
          ChoiceField<String>(
            id: const Key('lima-vm'),
            label: 'The Lima VM',
            value: chosen,
            onChanged: (vm) {
              _named++;
              _checks.choose(vm);
            },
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
        if (listed != null) ...<Widget>[
          const SizedBox(height: Space.normal),
          Text('$chosen is on your list already, as $listed.', key: const Key('lima-watched')),
        ] else if (chosen != null) ...<Widget>[
          const SizedBox(height: Space.normal),
          OutlinedButton.icon(
            key: const Key('lima-check'),
            onPressed: _checks.busy ? null : () => unawaited(_checks.check()),
            icon: const Icon(Icons.fact_check_outlined, size: Sizes.rowIcon),
            label: Text(_checks.findings.isEmpty ? 'Check it' : 'Check it again'),
          ),
          const SizedBox(height: Space.small),
          for (final finding in _checks.findings) _finding(context, finding),
        ],
        if (vms.isEmpty && problem == null || _checks.lacksPorelo)
          LimaSteps(onReady: (vm) => unawaited(_setUp(vm)), lima: widget.lima, record: widget.record),
      ],
    );
  }

  Widget _finding(BuildContext context, LimaFinding finding) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.tight),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            finding.passed ? Icons.check_circle_outline : Icons.error_outline,
            size: Sizes.rowIcon,
            color: finding.passed ? scheme.primary : scheme.error,
          ),
          const SizedBox(width: Space.small),
          Expanded(
            child: SelectableText(
              finding.words.isEmpty ? finding.check.title : '${finding.check.title}: ${finding.words}',
              key: Key('lima-finding ${finding.check.name}'),
            ),
          ),
        ],
      ),
    );
  }
}
