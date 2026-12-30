import 'package:material_ui/material_ui.dart';

import '../app/shown_text.dart';
import '../app/start_work.dart';
import '../client/models.dart';
import 'told_parts.dart';
import 'tokens.dart';

/// What a file's settings are about, by the first part of their names; the last takes what is left.
const _subjects = [
  ('egress', Icons.public, 'What work may reach'),
  ('image', Icons.build_outlined, 'What is set up'),
  ('containers', Icons.inventory_2_outlined, 'Which containers it may start'),
  ('', Icons.tune, 'What else it sets'),
];

bool _under(SettingToAllow each, String part) =>
    each.key == part || each.key.startsWith('$part.') || each.key.startsWith('$part[');

List<SettingToAllow> _of(Readiness answer, String part) => [
  for (final each in answer.settingsToAllow)
    if (part.isEmpty ? !_subjects.any((one) => one.$1.isNotEmpty && _under(each, one.$1)) : _under(each, part)) each,
];

/// One setting: a name or an address speaks for itself, everything else is said with what it sets.
class _OneSetting extends StatelessWidget {
  const _OneSetting(this.each, this.part);

  final SettingToAllow each;
  final String part;

  @override
  Widget build(BuildContext context) {
    final said = each.removed ? each.was : each.value;
    final bare = each.key.startsWith('egress.domains[') || each.key.startsWith('containers.images[');
    final entry = '[$said]';
    var name = part.isEmpty ? each.key : each.key.substring(part.length).replaceFirst('.', '');
    if (name.endsWith(entry)) name = name.substring(0, name.length - entry.length);
    if (name.startsWith('env.')) name = name.substring(4);
    name = lineWhole(name);
    final small = Theme.of(context).textTheme.bodySmall;
    if (said.contains('\n') || each.was.contains('\n')) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.tight,
        children: [
          Text(name == 'run' ? 'More steps when it is built:' : '$name:'),
          _Written(said),
          if (each.removed)
            Text('no longer asked for', style: small)
          else if (each.was.isNotEmpty) ...[
            Text('before:', style: small),
            _Written(each.was),
          ],
        ],
      );
    }
    return Text.rich(
      TextSpan(
        text: bare ? lineWhole(said) : '$name: ${lineWhole(said)}',
        children: [
          if (each.removed)
            TextSpan(text: '  no longer asked for', style: small)
          else if (each.was.isNotEmpty)
            TextSpan(text: '  before: ${lineWhole(each.was)}', style: small),
        ],
      ),
    );
  }
}

const _answers = 'It allows exactly these settings on this machine. If the file changes, the next start asks again.';

/// Lines of a file, exactly as they stand there.
class _Written extends StatelessWidget {
  const _Written(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
    child: SelectableText(
      writtenOut(text.endsWith('\n') ? text.substring(0, text.length - 1) : text, keep: const {0x09, 0x0A}),
    ),
  );
}

/// Every setting by its name in the file, with its value before and after.
class _AsTheFileNamesThem extends StatelessWidget {
  const _AsTheFileNamesThem(this.answer);

  final Readiness answer;

  static String _words(SettingToAllow setting) => switch (setting) {
    SettingToAllow(removed: true, :final key, :final was) => '$key  removed${was.isEmpty ? '' : ' (was $was)'}',
    SettingToAllow(:final key, :final value, was: '') => '$key  $value  (new)',
    SettingToAllow(:final key, :final value, :final was) => '$key  $value  (was $was)',
  };

  @override
  Widget build(BuildContext context) => ToldBox(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final each in answer.settingsToAllow)
          SelectableText(
            writtenOut(_words(each), keep: const {0x09, 0x0A}),
            key: ValueKey<String>('start-setting ${each.key}'),
          ),
      ],
    ),
  );
}

/// What a repository's file asks this machine to allow, by what it is about, and the button that allows exactly that.
class StartSettingsStep extends StatelessWidget {
  /// Constructor taking the start whose settings are asked about, and what follows once the machine answered.
  const StartSettingsStep({required this.starting, required this.onAnswered, super.key});

  /// Called when the machine answered anew after the button was pressed, also once this step or its dialog is gone.
  final VoidCallback onAnswered;

  /// The start that asks.
  final StartWork starting;

  @override
  Widget build(BuildContext context) {
    final answer = starting.settingsQuestion;
    if (answer == null) return const SizedBox.shrink();
    Widget? told(int at) {
      final (part, icon, title) = _subjects[at];
      final all = _of(answer, part);
      return all.isEmpty ? null : ToldPart(icon: icon, title: title, children: [_FirstOnes(all, part)]);
    }

    return LayoutBuilder(
      builder: (context, room) {
        final beside = room.maxWidth >= 600;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (starting.problem case final problem?) StartProblem(problem),
            Text(answer.whatToDo, key: const Key('not-ready')),
            if (beside)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.normal,
                children: [
                  Expanded(child: told(0) ?? const SizedBox.shrink()),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [?told(2), ?told(3)]),
                  ),
                ],
              )
            else ...[
              ?told(0),
              ?told(2),
              ?told(3),
            ],
            ?told(1),
            const ToldPart(icon: Icons.help_outline, title: 'What your answer does', children: [Text(_answers)]),
            const SizedBox(height: Space.small),
            _Fold(
              icon: Icons.description_outlined,
              title: 'The settings as the file names them (${answer.settingsToAllow.length})',
              children: [_AsTheFileNamesThem(answer)],
            ),
            const SizedBox(height: Space.small),
            if (answer.settingsHash.isNotEmpty)
              FilledButton(
                key: const Key('start-allow-settings'),
                onPressed: starting.allowing || starting.readiness == null
                    ? null
                    : () async {
                        await starting.allowTheSettings(answer);
                        // This step may be gone by now.
                        onAnswered();
                      },
                child: const Text('Allow these settings on this machine, and ask again'),
              ),
          ],
        );
      },
    );
  }
}

/// The first of a subject's settings, and the rest once asked for.
class _FirstOnes extends StatefulWidget {
  const _FirstOnes(this.all, this.part);

  final List<SettingToAllow> all;
  final String part;

  @override
  State<_FirstOnes> createState() => _FirstOnesState();
}

class _FirstOnesState extends State<_FirstOnes> {
  static const _first = 3;
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.all;
    final folds = all.length > _first && !_open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: [
        for (final each in folds ? all.take(_first) : all) _OneSetting(each, widget.part),
        if (folds)
          InkWell(
            key: ValueKey<String>('start-settings-more ${widget.part}'),
            onTap: () => setState(() => _open = true),
            child: Text(
              'and ${all.length - _first} more',
              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}

/// A part unfolded by its title.
class _Fold extends StatefulWidget {
  const _Fold({required this.icon, required this.title, required this.children});

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: const Key('start-settings-names'),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.tight),
            child: Row(
              spacing: Space.small,
              children: [
                Icon(widget.icon, color: theme.colorScheme.primary, size: Sizes.foldIcon),
                Expanded(child: Text(widget.title, style: theme.textTheme.titleSmall)),
                Icon(_open ? Icons.expand_less : Icons.expand_more, size: Sizes.foldIcon),
              ],
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(left: Sizes.foldStart, bottom: Space.small),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.tight,
              children: widget.children,
            ),
          ),
      ],
    );
  }
}

/// Why something about the start failed, in a box of its own.
class StartProblem extends StatelessWidget {
  /// Constructor taking what is said.
  const StartProblem(this.words, {super.key});

  /// What is said.
  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.normal),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.normal),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Sizes.divider),
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Text(words, key: const Key('start-problem')),
    ),
  );
}
