import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/add_machine.dart';
import '../app/found_machine.dart';
import '../app/machine_look.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// The step *The machine* where another program connects it: only what it is called, since that socket is its Porelo's.
List<Widget> forwardedPage(BuildContext context, AddMachine adding) => <Widget>[
  Text(
    'Another program connects this machine. This window adds it and changes nothing there.',
    style: Theme.of(context).textTheme.bodySmall,
  ),
  _name(adding),
];

Widget _name(AddMachine adding) => TextFormField(
  key: const Key('machine-name'),
  initialValue: adding.name,
  onChanged: (value) => adding.name = value,
  decoration: InputDecoration(
    labelText: 'Name',
    helperText: adding.place == MachinePlace.thisLinux
        ? 'The machine stands under this name in My machines. The computer’s own name stays.'
        : 'The machine stands under this name in My machines.',
    border: const OutlineInputBorder(),
  ),
);

/// The step *The machine*: whether it is the right one, what is there, and what it is called in this window.
List<Widget> machinePage(BuildContext context, MachineLook look, AddMachine adding) {
  final theme = Theme.of(context);
  final key = look.key;
  final found = look.found;
  Widget heading(String words) => Padding(
    padding: const EdgeInsets.only(bottom: Space.small),
    child: Text(words, style: theme.textTheme.labelLarge),
  );
  return <Widget>[
    if (found != null)
      Text(
        found.standing == FoundStanding.runs
            ? 'Porelo runs on this machine already. Nothing is installed or changed there.'
            : 'The window looked at the machine and changed nothing.',
        style: theme.textTheme.bodySmall,
      ),
    if (key != null && key.fingerprints.isNotEmpty)
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          heading('Is it the right machine?'),
          if (key.changed) ...<Widget>[
            Text(
              'A different key is known for this address. That is usual when the address was given to a new machine. '
              'Otherwise somebody may be answering in its place.',
              key: const Key('host-key-changed'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
            const SizedBox(height: Space.small),
          ],
          const Text('It shows this SSH host key. Compare it with the one your provider or the machine itself names:'),
          const SizedBox(height: Space.small),
          ShellLines(key.fingerprints.map(_bare).join('\n'), key: const Key('host-key-fingerprints')),
          CheckboxListTile(
            key: const Key('host-key-compared'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('I compared this key'),
            value: look.compared,
            onChanged: look.busy || !look.asksForTheKey && !look.compared
                ? null
                : (compared) => unawaited(compared ?? false ? look.trustTheKey() : look.dropTheKey()),
          ),
        ],
      ),
    if (look.busy) const ShortWait('Looking at the machine…'),
    if (found != null)
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          heading('What is there'),
          CheckLine(
            mark: CheckMark.of(passed: found.answer.supported && found.answer.systemd),
            words: found.machineWords,
            wordsKey: const Key('found-machine'),
          ),
          if (found.standing != FoundStanding.runs)
            CheckLine(
              mark: CheckMark.of(passed: look.mayInstall),
              words: look.loginWords,
              wordsKey: const Key('found-login'),
            ),
          for (final (index, line) in found.poreloLines.indexed)
            CheckLine(
              mark: switch (line.fits) {
                true => CheckMark.passed,
                false => CheckMark.toCome,
                null => CheckMark.unknown,
              },
              words: line.words,
              wordsKey: Key('found-porelo $index'),
            ),
        ],
      ),
    if (found != null && look.whyNot == null) _name(adding),
  ];
}

/// The fingerprint alone, without the key's length, comment and kind `ssh-keygen` prints around it.
String _bare(String printed) => RegExp(r'SHA256:\S+').stringMatch(printed) ?? printed;
