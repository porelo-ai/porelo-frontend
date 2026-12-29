import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/shown_address.dart' show withoutAddressSecrets;
import '../app/shown_text.dart';
import 'dialog_scroll.dart';
import 'told_parts.dart';
import 'tokens.dart';

/// Asks a person the first start's question in a checkout; true on a yes, anything else leaves it as it is.
Future<bool?> askFirstStart(BuildContext context, {required FirstStart first}) => showDialog<bool>(
  context: context,
  builder: (_) => FirstStartDialog(first: first),
);

/// The proposed setup, its network access, and the whole file a yes approves.
class FirstStartDialog extends StatelessWidget {
  /// Constructor taking what the machine answered.
  const FirstStartDialog({required this.first, super.key});

  /// What the machine answered.
  final FirstStart first;

  /// The machine's words whole, with no login of an address and nothing in them that would show as something else.
  static String _shown(String said) => lineWhole(withoutAddressSecrets(said));

  static const _unknown = 'unknown: ';

  String _findingWords(Finding finding) {
    final said = finding.value.startsWith(_unknown)
        ? 'could not be read: ${finding.value.substring(_unknown.length)}'
        : finding.value;
    // A real machine says `package.maven` with the value `maven`, and a setting it found with no value.
    final kind = finding.what.startsWith('package.') ? 'package' : finding.what;
    final what = kind.isEmpty
        ? said
        : said.isEmpty
        ? kind
        : '$kind: $said';
    final from = finding.source.isEmpty ? what : '$what  (${finding.source})';
    return finding.note.isEmpty ? from : '$from: ${finding.note}';
  }

  static String _joined(Iterable<String> words) {
    final all = words.toList();
    return all.length < 2 ? all.join() : '${all.take(all.length - 1).join(', ')} and ${all.last}';
  }

  List<String> _asks(List<FirstStartTool> tools) {
    final bySource = <String, Set<String>>{};
    for (final tool in tools) {
      for (final ask in tool.asks) {
        if (ask.value.isEmpty) continue;
        (bySource[ask.source.isEmpty ? 'The checkout' : ask.source] ??= <String>{}).add('${tool.name} ${ask.value}');
      }
    }
    return [for (final entry in bySource.entries) _shown('${entry.key} asks for ${_joined(entry.value)}')];
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final isNew = first.outcome == FirstStart.askNew;
    final marked = first.marked.toSet();
    final others = [
      for (final each in first.hosts)
        if (!marked.contains(each)) each,
    ];
    final tools = [
      for (final each in first.tools)
        if (each.failure == null) each,
    ];
    final problems = first.problems;
    final kinds = _shown(_joined(first.kinds.map((each) => each.name)));
    return AlertDialog(
      key: const Key('first-start'),
      title: Text(
        isNew
            ? 'Set up this ${kinds.isEmpty ? '' : '$kinds '}project for work?'
            : 'Use the ${first.fileWords} in this checkout?',
      ),
      content: SizedBox(
        width: Sizes.firstStartDialog,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isNew
                    ? 'Porelo proposes the file ${first.fileWords}, with which an agent can build and test here.'
                    : 'It says what an agent needs to build and test here. This machine has not approved it yet.',
                key: const Key('first-start-proposal'),
                style: text.bodyLarge,
              ),
              if (marked.isNotEmpty)
                ToldWarning(
                  key: const Key('first-start-addresses'),
                  title: marked.length == 1
                      ? 'Only this checkout names this address'
                      : 'Only this checkout names these addresses',
                  children: [
                    for (final each in marked)
                      SelectableText(lineWhole(each), key: ValueKey<String>('first-start-address $each')),
                    const Text('Work could send data there. Say yes only if you know it.'),
                  ],
                ),
              if (problems.isNotEmpty)
                ToldWarning(
                  key: const Key('first-start-failures'),
                  title: 'Not everything could be read',
                  children: [for (final each in problems) SelectableText(_shown(each))],
                ),
              if (tools.isNotEmpty)
                ToldPart(
                  key: const Key('first-start-setup'),
                  icon: Icons.build_outlined,
                  title: 'What is set up',
                  children: [
                    Text(
                      _shown(
                        _joined([
                          for (final each in tools)
                            [
                              each.name,
                              if (each.version case final version? when version.isNotEmpty) version,
                            ].join(' '),
                        ]),
                      ),
                    ),
                    for (final each in _asks(tools)) Text(each, style: text.bodySmall),
                  ],
                ),
              ToldPart(
                key: const Key('first-start-network'),
                icon: Icons.public,
                title: 'What work may reach',
                children: [
                  for (final each in others) SelectableText(lineWhole(each)),
                  for (final each in marked)
                    SelectableText(
                      '${lineWhole(each)}, named only here',
                      key: ValueKey<String>('first-start-marked $each'),
                      style: TextStyle(color: scheme.error),
                    ),
                  Text(
                    others.isEmpty && marked.isEmpty
                        ? 'Only what the agent itself needs.'
                        : 'Beside that, only what the agent itself needs.',
                    style: text.bodySmall,
                  ),
                ],
              ),
              ToldPart(
                key: const Key('first-start-explained'),
                icon: Icons.help_outline,
                title: 'What your answer does',
                children: [
                  Text(
                    isNew
                        ? 'Yes writes the file into the checkout, for you to commit, and starts.'
                        : 'Yes approves the file as it is now, and starts.',
                  ),
                  const Text('No starts without it. The next start asks again.'),
                ],
              ),
              const SizedBox(height: Space.normal),
              const Divider(height: Sizes.divider),
              if (first.found.isNotEmpty || first.notes.isNotEmpty)
                ToldDetail(
                  key: const Key('first-start-found'),
                  title: first.found.isEmpty
                      ? 'Everything that was found'
                      : 'Everything that was found (${first.found.length})',
                  children: [
                    ToldBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final each in first.found) SelectableText(_shown(_findingWords(each))),
                          if (first.found.isNotEmpty && first.notes.isNotEmpty) const Text(''),
                          for (final (at, note) in first.notes.indexed)
                            SelectableText(_shown(note), key: ValueKey<String>('first-start-note $at')),
                        ],
                      ),
                    ),
                  ],
                ),
              ToldDetail(
                key: const Key('first-start-file-detail'),
                title: isNew || first.fileWords != 'porelo.yml'
                    ? 'The whole file ${first.fileWords}'
                    : 'The whole file',
                copy: first.file,
                copyKey: const Key('first-start-copy'),
                children: [
                  ToldBox(
                    child: SelectableText(
                      writtenOut(first.file, keep: const {0x09}),
                      key: const Key('first-start-file'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (marked.isNotEmpty) ...[
          FilledButton(
            key: const Key('first-start-no'),
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('No, start without it'),
          ),
          TextButton(
            key: const Key('first-start-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(isNew ? 'Yes, write it and start' : 'Yes, use it and start'),
          ),
        ] else ...[
          TextButton(
            key: const Key('first-start-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('No, start without it'),
          ),
          FilledButton(
            key: const Key('first-start-yes'),
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(isNew ? 'Yes, write it and start' : 'Yes, use it and start'),
          ),
        ],
      ],
    );
  }
}
