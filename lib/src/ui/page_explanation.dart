import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/settings.dart';
import 'tokens.dart';
import 'window_size.dart';

/// Says that a page's explanation has its `i` on the list titled [title], which draws it beside its title; or, with
/// [onHead], on the `PaneHeader` of a page opened over the frame, which then draws [parts] under it.
class PageExplanationScope extends InheritedWidget {
  /// Constructor taking the list's title, the page's name and where it is kept.
  const PageExplanationScope({
    required this.title,
    required this.id,
    required this.settings,
    required super.child,
    this.parts = const [],
    this.onHead = false,
    super.key,
  });

  /// Whether the head of a page opened over the frame draws the `i` and the words, whatever its title.
  final bool onHead;

  /// The one above [context] that the head of a page opened over the frame draws, if any.
  static PageExplanationScope? onHeadOf(BuildContext context) => switch (of(context)) {
    final scope? when scope.onHead => scope,
    _ => null,
  };

  /// The one above [context] that a list draws, if any; never one for a page opened over the frame.
  static PageExplanationScope? listOf(BuildContext context) => switch (of(context)) {
    final scope? when !scope.onHead => scope,
    _ => null,
  };

  /// Words drawn under the leaf head.
  final List<({String title, String words})> parts;

  /// The title of the list that draws the `i`.
  final String title;

  /// The name of the page's explanation.
  final String id;

  /// Where what was seen is kept.
  final Settings settings;

  /// The one above [context], if any.
  static PageExplanationScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageExplanationScope>();

  @override
  bool updateShouldNotify(PageExplanationScope oldWidget) =>
      title != oldWidget.title || id != oldWidget.id || onHead != oldWidget.onHead;
}

/// The `i` beside a page's title, which opens its explanation.
class PageExplanationButton extends StatelessWidget {
  /// Constructor taking which page's.
  const PageExplanationButton({required this.id, required this.settings, super.key});

  /// The name of the page's explanation.
  final String id;

  /// Where it is told to open.
  final Settings settings;

  @override
  Widget build(BuildContext context) => IconButton(
    key: ValueKey<String>('explanation-open $id'),
    tooltip: 'What this page is',
    visualDensity: VisualDensity.compact,
    onPressed: () => settings.setExplanationOpen(id, open: !settings.explanationOpen(id)),
    icon: const Icon(Icons.info_outline, size: Sizes.pageInfo),
  );
}

/// What a page is for. It stands open once, the first time the page is opened, which is kept across a
/// restart; after that only its [PageExplanationButton] opens it, until it is closed or the page is left.
class PageExplanation extends StatefulWidget {
  /// Constructor taking which page's, its parts, and where what was seen is kept.
  const PageExplanation({required this.id, required this.settings, required this.parts, super.key});

  /// The name it is kept under.
  final String id;

  /// Where what was seen is kept.
  final Settings settings;

  /// The parts, each a question or a heading and its words.
  final List<({String title, String words})> parts;

  @override
  State<PageExplanation> createState() => _PageExplanationState();
}

class _PageExplanationState extends State<PageExplanation> {
  @override
  void initState() {
    super.initState();
    widget.settings.showExplanationTheFirstTime(widget.id);
  }

  @override
  void didUpdateWidget(PageExplanation oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another page's explanation drawn in this one's place: it is that page's first time, not this one's.
    if (oldWidget.id != widget.id) {
      oldWidget.settings.forgetExplanationOpen(oldWidget.id);
      widget.settings.showExplanationTheFirstTime(widget.id);
    }
  }

  @override
  void dispose() {
    widget.settings.forgetExplanationOpen(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      if (!widget.settings.explanationOpen(widget.id)) return const SizedBox.shrink();
      final text = Theme.of(context).textTheme;
      Widget said(({String title, String words}) part) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(part.title, style: text.titleSmall),
          Text(part.words),
        ],
      );
      return Padding(
        padding: const EdgeInsets.only(left: Space.normal, top: Space.small, right: Space.normal),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.normal),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: Space.normal,
                    runSpacing: Space.small,
                    children: <Widget>[
                      for (final part in widget.parts)
                        if (widget.parts.length == 1)
                          said(part)
                        else
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: Sizes.dialogSmall),
                            child: said(part),
                          ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey<String>('explanation-fold ${widget.id}'),
                  tooltip: 'Close this explanation',
                  onPressed: () => widget.settings.setExplanationOpen(widget.id, open: false),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// A leaf's filter field, asking for the width its [hint] needs beside its search and clear icons, so a head with
/// room gives it that width; a narrower place still shrinks it.
class FilterWidth extends StatelessWidget {
  /// Constructor taking the field's hint and the field.
  const FilterWidth({required this.hint, required this.child, super.key});

  /// The words shown in the empty field.
  final String hint;

  /// The field.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: hint, style: Theme.of(context).textTheme.bodyLarge),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + 2 * kMinInteractiveDimension + 2 * Space.normal;
    painter.dispose();
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: width),
      child: child,
    );
  }
}

/// A count with its noun, the singular for exactly one: *1 card*, *2 cards*.
String counted(int count, String one, String many) => '$count ${count == 1 ? one : many}';

/// One ancestor in a leaf's path; the current page is added by the head.
typedef LeafPathStep = ({String label, VoidCallback? go});

/// A leaf's wrapping path, title, total, tools and main action.
class PageHead extends StatelessWidget {
  /// Presents the page's identity before its list.
  const PageHead({
    required this.title,
    this.id,
    this.settings,
    this.path = const [],
    this.subtitle,
    this.subtitleKey,
    this.status,
    this.titleKey,
    this.titleInAppBar = true,
    this.controls,
    this.action,
    this.menu,
    this.pathKeys = const {},
    this.pathKey = const Key('leaf-path'),
    this.beside = const [],
    this.pathEnd,
    this.actionAtEdge = false,
    super.key,
  });

  /// Whether [action] stands at the page's edge instead of sharing the free room with the title.
  final bool actionAtEdge;

  /// The path's last word, where it is not the title.
  final String? pathEnd;

  /// What stands right beside the title at every width, as a machine's own information button and menu.
  final List<Widget> beside;

  /// The path line's automation target.
  final Key pathKey;

  /// Whether the phone app bar already names this exact page.
  final bool titleInAppBar;

  /// The full page name.
  final String title;

  /// The explanation identity, when the page has one.
  final String? id;

  /// Where the explanation's fold is kept.
  final Settings? settings;

  /// Ancestors linking back to their pages.
  final List<LeafPathStep> path;

  /// Stable targets for existing ancestor navigation.
  final Map<String, Key> pathKeys;

  /// Counts the whole list, independent of its filter.
  final String? subtitle;

  /// The total's automation target.
  final Key? subtitleKey;

  /// The person's role or access state, independent of the list total.
  final Widget? status;

  /// The title's automation target.
  final Key? titleKey;

  /// The filter and sort menu.
  final Widget? controls;

  /// The page's main action and any retained secondary actions.
  final Widget? action;

  /// The page's menu, at the end of its head at every width.
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final phone = WindowSize.fromContext(context) == WindowSize.compact;
    final text = Theme.of(context).textTheme;
    final info = id != null && settings != null ? PageExplanationButton(id: id!, settings: settings!) : null;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!phone || !titleInAppBar)
          Row(
            children: [
              Flexible(
                child: Text(title, key: titleKey ?? const Key('leaf-title'), style: text.headlineSmall),
              ),
              if (beside.isNotEmpty) const SizedBox(width: Space.small),
              ...beside,
              if (!phone) ?info,
            ],
          ),
        if (subtitle != null || phone && info != null)
          Row(
            children: [
              Expanded(
                child: Text(subtitle ?? '', key: subtitleKey, style: text.bodySmall),
              ),
              if (phone) ?info,
            ],
          ),
        ?status,
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (path.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.small),
              child: Wrap(
                key: pathKey,
                crossAxisAlignment: WrapCrossAlignment.center,
                // The links carry no padding of their own, so each separator has the same space on both sides.
                spacing: Space.small,
                children: [
                  for (final step in path) ...[
                    if (step.go != null)
                      TextButton(
                        key: pathKeys[step.label],
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size(
                            0,
                            WindowSize.fromContext(context).showsTwoPanes ? Sizes.leafSort : Sizes.touchTarget,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: step.go,
                        child: Text(step.label),
                      )
                    else
                      Text(step.label),
                    const Text('›'),
                  ],
                  Text(pathEnd ?? title),
                ],
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              if (phone) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (menu == null)
                      heading
                    else
                      Row(
                        children: [
                          Expanded(child: heading),
                          menu!,
                        ],
                      ),
                    if (action != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.small),
                        child: action,
                      ),
                    if (controls != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.small),
                        child: controls,
                      ),
                  ],
                );
              }
              final inline = WindowSize.leafHeadFits(constraints.maxWidth);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: heading),
                      // As wide as the filter's hint needs where there is room, never narrower than before.
                      if (inline && controls != null)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: Sizes.leafTools,
                            maxWidth: max(Sizes.leafTools, constraints.maxWidth * Sizes.leafToolsShare),
                          ),
                          child: IntrinsicWidth(child: controls),
                        ),
                      if (action != null) ...[
                        const SizedBox(width: Space.small),
                        // Right beside the menu, taking no share of the free room.
                        if (menu == null && !actionAtEdge) Flexible(child: action!) else action!,
                      ],
                      if (menu != null) ...[const SizedBox(width: Space.small), menu!],
                    ],
                  ),
                  if (!inline && controls != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.small),
                      child: controls,
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
