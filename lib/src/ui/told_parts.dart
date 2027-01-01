import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// One thing a person wants to know before an answer: an icon, a title and what is said of it.
class ToldPart extends StatelessWidget {
  /// Constructor taking the icon, the title and what stands below it.
  const ToldPart({required this.icon, required this.title, required this.children, super.key});

  /// Tells the parts of one dialog apart at a glance.
  final IconData icon;

  /// What the part is about.
  final String title;

  /// What is said of it.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.normal),
    child: _Beside(icon: icon, color: Theme.of(context).colorScheme.primary, title: title, children: children),
  );
}

/// What a person must see before anything else: never inside a part that is closed.
class ToldWarning extends StatelessWidget {
  /// Constructor taking the title and what is said below it.
  const ToldWarning({
    required this.title,
    required this.children,
    this.icon = Icons.warning_amber,
    this.iconColor,
    super.key,
  });

  /// The sign beside the title.
  final IconData icon;

  /// The sign's color, where not the warning's own.
  final Color? iconColor;

  /// What is wrong.
  final String title;

  /// What it means, in the warning's own color.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: Space.normal),
      padding: const EdgeInsets.all(Space.normal),
      decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(Radii.medium)),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: scheme.onErrorContainer),
        child: _Beside(
          icon: icon,
          color: iconColor ?? scheme.onErrorContainer,
          titleColor: scheme.onErrorContainer,
          title: title,
          children: children,
        ),
      ),
    );
  }
}

/// The sign of a choice that is potentially insecure, which says so to a pointer and to a screen reader.
class PotentiallyInsecureSign extends StatelessWidget {
  /// The sign.
  const PotentiallyInsecureSign({super.key});

  static const _words = 'Potentially insecure';

  @override
  Widget build(BuildContext context) => Tooltip(
    message: _words,
    // The sign says it itself, once.
    excludeFromSemantics: true,
    child: Icon(
      Icons.warning_amber,
      semanticLabel: _words,
      size: Sizes.rowIcon,
      color: Theme.of(context).colorScheme.error,
    ),
  );
}

class _Beside extends StatelessWidget {
  const _Beside({
    required this.icon,
    required this.color,
    required this.title,
    required this.children,
    this.titleColor,
  });

  final IconData icon;
  final Color color;
  final Color? titleColor;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.normal,
    children: [
      Icon(icon, color: color),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.tight,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: titleColor)),
            ...children,
          ],
        ),
      ),
    ],
  );
}

/// What only some want to know: closed at first, and opened by its title.
class ToldDetail extends StatelessWidget {
  /// Constructor taking the title, what opens below it, and the text to copy where there is one.
  const ToldDetail({required this.title, required this.children, this.copy, this.copyKey, super.key});

  /// What it holds.
  final String title;

  /// Shown once opened.
  final List<Widget> children;

  /// Copied whole by the button beside the title, which opens nothing; without it there is no button.
  final String? copy;

  /// The key of that button.
  final Key? copyKey;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: Space.small),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    shape: const Border(),
    title: Text(title, style: Theme.of(context).textTheme.titleSmall),
    controlAffinity: ListTileControlAffinity.leading,
    trailing: copy == null
        ? null
        : TextButton.icon(
            key: copyKey,
            onPressed: () => Clipboard.setData(ClipboardData(text: copy!)),
            icon: const Icon(Icons.copy_outlined, size: Sizes.rowIcon),
            label: const Text('Copy'),
          ),
    children: children,
  );
}

/// A box for text shown exactly as it is, whose long lines stay whole and are scrolled to, or go on in the next line.
class ToldBox extends StatefulWidget {
  /// Constructor taking what it holds.
  const ToldBox({required this.child, this.wraps = false, super.key});

  /// The text.
  final Widget child;

  /// Whether it is read rather than copied into a file, so that nobody has to scroll for the rest of a sentence.
  final bool wraps;

  @override
  State<ToldBox> createState() => _ToldBoxState();
}

class _ToldBoxState extends State<ToldBox> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final said = DefaultTextStyle.merge(
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      child: widget.child,
    );
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: widget.wraps
          ? Padding(padding: const EdgeInsets.all(Space.normal), child: said)
          : Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _scroll,
                primary: false,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(Space.normal),
                child: said,
              ),
            ),
    );
  }
}
