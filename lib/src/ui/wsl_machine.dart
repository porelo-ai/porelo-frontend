import 'dart:async';

import 'package:flutter/material.dart';

import '../app/machines.dart';
import '../app/this_computer.dart';
import '../app/wsl.dart';
import '../app/wsl_setup.dart';
import 'choice_field.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// The WSL way to a machine that has a Porelo, on Windows: the distributions of this Windows user and the checks before
/// one is watched.
///
/// It installs nothing and starts no distribution: one that lacks a Porelo, or systemd, is the wizard's.
class WslSteps extends StatefulWidget {
  /// Constructor taking what a ready machine does, what opens the wizard and, for a test, WSL and the checks.
  const WslSteps({required this.onReady, this.onSetUp, this.wsl, this.setupFor, this.layout = stepsAlone, super.key});

  /// Told the machine to watch once every check passed, or null while not.
  final ValueChanged<Machine?> onReady;

  /// Opens the wizard that sets Porelo up in a distribution, or asks for one for null, once this dialog is closed.
  final void Function(String? distribution)? onSetUp;

  /// How the distributions are read; null for `wsl.exe` itself.
  final Wsl? wsl;

  /// Makes the checks for a distribution; null for the real ones.
  final WslSetup Function(String distribution)? setupFor;

  /// Where the steps and the button that goes on stand.
  final SetupLayout layout;

  @override
  State<WslSteps> createState() => _WslStepsState();
}

class _WslStepsState extends State<WslSteps> {
  late final Wsl _wsl = widget.wsl ?? Wsl();
  List<WslDistribution>? _distributions;
  WslSetup? _setup;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _setup
      ?..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final found = await _wsl.distributions();
    if (mounted) setState(() => _distributions = found);
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final setup = _setup;
    widget.onReady(setup != null && setup.ready ? setup.machine : null);
  }

  void _choose(String? name) {
    final before = _setup;
    before?.removeListener(_changed);
    if (before != null) WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
    setState(() {
      _setup = name == null
          ? null
          : ((widget.setupFor?.call(name) ??
                  WslSetup(
                    distribution: name,
                    operatingSystemVersion: operatingSystemVersion,
                    wsl: _wsl,
                    answers: Machines.daemonAnswers,
                  ))
              ..addListener(_changed));
    });
    widget.onReady(null);
  }

  @override
  Widget build(BuildContext context) {
    final found = _distributions;
    final setup = _setup;
    return widget.layout(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (found == null)
            const ShortWait('Asking WSL which distributions there are…', key: Key('wsl-reading'))
          else if (found.isEmpty)
            const Text('There is no WSL distribution yet.', key: Key('wsl-none'))
          else
            ChoiceField<String>(
              id: const Key('wsl-distribution'),
              label: 'The WSL distribution',
              value: setup?.distribution,
              onChanged: _choose,
              choices: <Choice<String>>[
                for (final each in found)
                  Choice(
                    each.name,
                    '${each.name} — ${each.running ? 'running' : 'stopped'}, WSL${each.version == 0 ? '?' : each.version}',
                    id: Key('wsl-distribution ${each.name}'),
                    means: each.running
                        ? 'Reached through wsl.exe, with no ssh and no open port.'
                        : 'Stopped. The interface does not start it: start it yourself, then check it.',
                  ),
              ],
            ),
          if (setup != null) ...<Widget>[
            const SizedBox(height: Space.normal),
            for (final finding in setup.findings)
              CheckLine(
                // What the wizard installs is no fault.
                mark: !finding.passed && finding.check == WslCheck.porelo
                    ? CheckMark.toCome
                    : CheckMark.of(passed: finding.passed),
                words: checkWords(finding.check.title, finding.words, passed: finding.passed),
                wordsKey: Key('wsl-finding ${finding.check.name}'),
              ),
            if (setup.busy) ShortWait('Checking ${setup.distribution}…'),
          ],
        ],
      ),
      _next(found, setup),
    );
  }

  /// The one button that goes on from here, or null while something runs or the distribution can be watched.
  Widget? _next(List<WslDistribution>? found, WslSetup? setup) {
    final open = widget.onSetUp;
    if (found?.isEmpty ?? false) return open == null ? null : SetUpButton(onPressed: () => open(null));
    if (setup == null || setup.busy || setup.ready) return null;
    if (open != null && (setup.offersTheSetup || setup.asksForSystemd)) {
      return SetUpButton(onPressed: () => open(setup.distribution));
    }
    return FilledButton(
      key: const Key('wsl-check'),
      onPressed: () => unawaited(setup.check()),
      child: Text(setup.findings.isEmpty ? 'Check it' : 'Check again'),
    );
  }
}
