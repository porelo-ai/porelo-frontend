import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/add_machine.dart';
import '../app/machines.dart' show Machine;
import '../app/wsl.dart' show Wsl;
import '../app/wsl_answers.dart';
import '../app/wsl_setup.dart';
import '../app/wsl_there.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// The step *The VM* on Windows: the WSL distribution Porelo runs in.
List<Widget> wslPage(BuildContext context, WslAnswers wsl, AddMachine adding) {
  Widget words(String said) => Text(said, style: Theme.of(context).textTheme.bodySmall);
  final hasAny = wsl.hasAny;
  if (hasAny == null || wsl.busy && wsl.offered.isEmpty) {
    return const <Widget>[ShortWait('Asking WSL which distributions there are…')];
  }
  if (!hasAny) {
    return <Widget>[
      words(
        'Porelo needs Linux, so on Windows it runs in WSL. There is no WSL distribution yet. Run this line in '
        'PowerShell, then check again:',
      ),
      const CopiedLines('wsl --install -d Ubuntu-26.04', linesKey: Key('wsl-none'), copyKey: Key('wsl-copy-install')),
    ];
  }
  if (wsl.offered.isEmpty) {
    return const <Widget>[
      Text(
        'Every WSL distribution of this computer is in My machines already. To add another one, install it in '
        'PowerShell, then check again.',
        key: Key('wsl-all-added'),
      ),
    ];
  }
  final chosen = wsl.chosen;
  return <Widget>[
    words('Porelo needs Linux, so on Windows it runs in WSL, in one of the distributions there.'),
    TextFormField(
      key: const Key('machine-name'),
      initialValue: adding.name,
      onChanged: (value) => adding.name = value,
      decoration: const InputDecoration(
        labelText: 'Name',
        helperText: 'The machine stands under this name in My machines.',
        border: OutlineInputBorder(),
      ),
    ),
    RadioGroup<String>(
      groupValue: chosen,
      // A restart said yes to is seen to its end.
      onChanged: (name) => wsl.restarts ? null : wsl.choose(name),
      child: Column(
        children: <Widget>[
          for (final each in wsl.offered)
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
    if (wsl.busy)
      ShortWait(wsl.restarts ? 'Turning systemd on and restarting $chosen…' : 'Checking $chosen…')
    else if (wsl.asksForSystemd) ...<Widget>[
      Text(
        'Porelo runs as a service, which needs systemd, and systemd is off in $chosen. Turning it on restarts '
        '$chosen: everything running in it ends.',
      ),
      ShellLines('${WslSetup.turnSystemdOn.shown}\nwsl.exe --terminate $chosen', key: const Key('wsl-systemd-lines')),
    ] else
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final finding in [
            ...?wsl.setup?.findings.where(
              // It advises the setup, while Porelo may be set up in another account.
              (each) => wsl.elsewhere == null || each.check != WslCheck.daemon,
            ),
          ])
            CheckLine(
              // What the installation sees to is no fault.
              mark: !finding.passed && (wsl.setup?.offersTheSetup ?? false)
                  ? CheckMark.toCome
                  : CheckMark.of(passed: finding.passed),
              words: checkWords(finding.check.title, finding.words, passed: finding.passed),
              wordsKey: Key('wsl-finding ${finding.check.name}'),
            ),
          if (wsl.elsewhere case final found?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.normal),
              child: SelectableText(Wsl.notSetUpWords(found), key: const Key('wsl-elsewhere')),
            ),
          if (wsl.whyNoUser case final why?) SelectableText(why, key: const Key('wsl-no-user')),
        ],
      ),
    if (!wsl.busy)
      if (wsl.problem ?? wsl.setup?.stopped case final why?)
        SelectableText(
          why,
          key: const Key('wsl-stopped'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
  ];
}

/// Has a new Porelo set up in the distribution chosen though another account may have one, and shows the next step.
Future<void> setUpANewOneIn(WslAnswers wsl, {required VoidCallback next}) async {
  wsl.setUpANewOne();
  if (await wsl.goOn()) next();
}

/// The button of the step *The VM* on Windows, or null while WSL is asked. [why] says what is missing, [next] shows the
/// next step, [onAdd] takes a machine Porelo runs on already, and [onOtherAccount] asks which other account of the
/// distribution has the person's Porelo.
Widget? wslButton(
  WslAnswers wsl,
  AddMachine adding, {
  required String? why,
  required VoidCallback next,
  required ValueChanged<Machine> onAdd,
  required VoidCallback onOtherAccount,
}) {
  if (wsl.busy) return null;
  if (wsl.elsewhere != null) {
    return Wrap(
      spacing: Space.small,
      children: <Widget>[
        // For root none is set up.
        if (wsl.user == 'root')
          TextButton(
            key: const Key('setup-look-again'),
            onPressed: () => unawaited(wsl.lookAtIt()),
            child: const Text('Check again'),
          )
        else
          TextButton(
            key: const Key('wsl-new-one'),
            onPressed: why == null ? () => unawaited(setUpANewOneIn(wsl, next: next)) : null,
            child: const Text('Set up a new one…'),
          ),
        FilledButton(
          key: const Key('wsl-other-account'),
          onPressed: why == null ? onOtherAccount : null,
          child: const Text('Use another account…'),
        ),
      ],
    );
  }
  if (wsl.ready) {
    return FilledButton(
      key: const Key('wizard-add'),
      onPressed: why == null ? () => onAdd(wslMachine(adding.name, wsl.chosen!)) : null,
      child: const Text('Add it'),
    );
  }
  if (wsl.asksForSystemd) {
    return FilledButton(
      key: const Key('wsl-restart'),
      onPressed: () => unawaited(wsl.turnSystemdOn()),
      child: const Text('Turn systemd on and restart it'),
    );
  }
  if (wsl.offered.isEmpty || wsl.refused) {
    return FilledButton(
      key: const Key('setup-look-again'),
      onPressed: () => unawaited(wsl.offered.isEmpty ? wsl.look() : wsl.lookAtIt()),
      child: const Text('Check again'),
    );
  }
  return FilledButton(
    key: const Key('wizard-next'),
    onPressed: why == null
        ? () async {
            if (await wsl.goOn()) next();
          }
        : null,
    child: const Text('Next'),
  );
}
