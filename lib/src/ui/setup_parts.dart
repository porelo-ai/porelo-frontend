import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/session.dart' show copyToClipboard;
import 'terminal_look.dart';
import 'tokens.dart';

/// Where the steps that set a computer up stand in their dialog: what they show, and the one button that goes on from
/// there, or null while something runs or the next step is a choice in what they show.
typedef SetupLayout = Widget Function(Widget steps, Widget? next);

/// The steps with the button right below them, outside a dialog.
Widget stepsAlone(Widget steps, Widget? next) =>
    Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [steps, ?next]);

/// Lines of a shell or a file, shown as a terminal shows them.
class ShellLines extends StatelessWidget {
  /// Constructor taking the lines.
  const ShellLines(this.words, {super.key});

  /// What is shown.
  final String words;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(Space.small),
    color: TerminalLook.background,
    child: SelectableText(
      words,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: TerminalLook.foreground),
    ),
  );
}

/// [ShellLines] with a button that copies them, for a person who runs them themselves.
class CopiedLines extends StatelessWidget {
  /// Constructor taking the lines and the automation targets of the lines and of the button.
  const CopiedLines(this.words, {required this.linesKey, required this.copyKey, super.key});

  /// What is shown and copied.
  final String words;

  /// The lines' automation target.
  final Key linesKey;

  /// The button's automation target.
  final Key copyKey;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Expanded(child: ShellLines(words, key: linesKey)),
      IconButton(
        key: copyKey,
        tooltip: 'Copy it',
        onPressed: () => unawaited(copyToClipboard(words)),
        icon: const Icon(Icons.copy_outlined, size: Sizes.rowIcon),
      ),
    ],
  );
}

/// Something long behind one line that opens it. It opens by itself once [opens] turns true, as where a step failed.
class Folded extends StatefulWidget {
  /// Constructor taking what it is called after *Show* and *Hide*, and what is folded.
  const Folded({
    required this.what,
    required this.foldKey,
    required this.child,
    this.opens = false,
    this.onOpened,
    super.key,
  });

  /// What is folded, in words.
  final String what;

  /// The automation target of what opens and folds it.
  final Key foldKey;

  /// Whether it is to be read now.
  final bool opens;

  /// Told when a person opens it, such as to ask for what stands in it.
  final VoidCallback? onOpened;

  /// What is folded.
  final Widget child;

  @override
  State<Folded> createState() => _FoldedState();
}

class _FoldedState extends State<Folded> {
  late bool _open = widget.opens;

  @override
  void didUpdateWidget(Folded old) {
    super.didUpdateWidget(old);
    // Another fold in this one's place does not take over whether it was open.
    if (widget.foldKey != old.foldKey) _open = widget.opens;
    if (widget.opens && !old.opens) _open = true;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      TextButton.icon(
        key: widget.foldKey,
        // Its words begin where the lines around it do.
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: () {
          setState(() => _open = !_open);
          if (_open) widget.onOpened?.call();
        },
        icon: Icon(_open ? Icons.expand_less : Icons.expand_more, size: Sizes.rowIcon),
        label: Text('${_open ? 'Hide' : 'Show'} ${widget.what}'),
      ),
      if (_open) widget.child,
    ],
  );
}

/// Work that takes minutes: what it is for, what happens now, and a bar that moves. It names no share done, since none
/// is known.
class LongWork extends StatelessWidget {
  /// Constructor taking what it is for and what happens now, or null where that is not known.
  const LongWork({required this.title, required this.nowKey, this.now, super.key});

  /// What is made, in words.
  final String title;

  /// What happens now, in words.
  final String? now;

  /// The automation target of [now].
  final Key nowKey;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      const SizedBox(height: Space.small),
      Text(title, style: Theme.of(context).textTheme.labelLarge),
      if (now case final words?) ...<Widget>[const SizedBox(height: Space.tight), Text(words, key: nowKey)],
      const SizedBox(height: Space.small),
      const LinearProgressIndicator(),
      const SizedBox(height: Space.small),
      const Text('This can take a few minutes.'),
    ],
  );
}

/// A short wait: a small circle and what is waited for.
class ShortWait extends StatelessWidget {
  /// Constructor taking what is waited for.
  const ShortWait(this.words, {super.key});

  /// What is waited for.
  final String words;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      const SizedBox.square(
        dimension: Sizes.mark,
        child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
      ),
      const SizedBox(width: Space.small),
      Expanded(child: Text(words)),
    ],
  );
}

/// How a check ended or how far a step is, as its mark shows it.
enum CheckMark {
  /// It passed.
  passed,

  /// It failed.
  failed,

  /// It is not known.
  unknown,

  /// What it asks for is made by the next step.
  toCome,

  /// It is worked on now.
  atWork,

  /// It waits on something outside.
  waiting;

  /// The mark of a check that [passed], failed, or for null is not known.
  static CheckMark of({required bool? passed}) => switch (passed) {
    true => CheckMark.passed,
    false => CheckMark.failed,
    null => CheckMark.unknown,
  };
}

/// What a check says: its [title] with what was found, or, where it failed, only what is wrong.
String checkWords(String title, String words, {required bool? passed}) => words.isEmpty
    ? title
    : passed == false
    ? words
    : '$title: $words';

/// Leaves the dialog it stands in for the wizard that sets Porelo up on this computer.
class SetUpButton extends StatelessWidget {
  /// Constructor taking what opens the wizard.
  const SetUpButton({required this.onPressed, super.key});

  /// Opens the wizard.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    key: const Key('setup-open-wizard'),
    onPressed: () {
      Navigator.of(context).pop();
      onPressed();
    },
    child: const Text('Set Porelo up in it…'),
  );
}

/// One check of a setup or one step of a start: its mark and its words.
class CheckLine extends StatelessWidget {
  /// Constructor taking the mark, the words and their key.
  const CheckLine({required this.mark, required this.words, required this.wordsKey, super.key});

  /// How it ended.
  final CheckMark mark;

  /// What was found.
  final String words;

  /// The words' automation target.
  final Key wordsKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (mark) {
      CheckMark.passed => (Icons.check_circle_outline, scheme.primary),
      CheckMark.failed => (Icons.error_outline, scheme.error),
      CheckMark.unknown => (Icons.help_outline, scheme.onSurfaceVariant),
      CheckMark.toCome => (Icons.radio_button_unchecked, scheme.onSurfaceVariant),
      CheckMark.atWork => (null, scheme.primary),
      CheckMark.waiting => (Icons.hourglass_empty, scheme.onSurfaceVariant),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.tight),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (icon == null)
            SizedBox.square(
              dimension: Sizes.rowIcon,
              child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke, color: color),
            )
          else
            Icon(icon, size: Sizes.rowIcon, color: color),
          const SizedBox(width: Space.small),
          Expanded(child: SelectableText(words, key: wordsKey)),
        ],
      ),
    );
  }
}
