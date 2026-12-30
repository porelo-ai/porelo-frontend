import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/folder_choice.dart' show folderShown;
import '../app/shown_address.dart';
import '../app/start_sources.dart';
import '../app/start_work.dart' show CheckoutHere;
import 'reading.dart';
import 'start_sources_view.dart' show defaultBranchWords, nameShown;
import 'tokens.dart';

/// [panel] with fields of the lightest ground, as they stand on the dialog's darker one.
Widget onLightFields(BuildContext context, WidgetBuilder panel) {
  final theme = Theme.of(context);
  return Theme(
    data: theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: theme.colorScheme.surfaceContainerLowest,
      ),
    ),
    child: Builder(builder: panel),
  );
}

/// The tabs a start's first step is chosen by, one of them shown.
class StartTabs extends StatelessWidget {
  /// Constructor taking each tab: its key, its words, whether it is the one shown, and what pressing it does.
  const StartTabs({required this.tabs, super.key});

  /// The tabs, in their order.
  final List<({String id, String words, bool shown, VoidCallback? choose})> tabs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Wrap(
        children: <Widget>[
          for (final tab in tabs)
            Semantics(
              selected: tab.shown,
              button: true,
              child: InkWell(
                key: Key('start-way ${tab.id}'),
                onTap: tab.choose,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Space.wide, vertical: Space.normal),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: tab.shown ? scheme.primary : Colors.transparent,
                        width: Sizes.waitingBorder,
                      ),
                    ),
                  ),
                  child: Text(
                    tab.words,
                    style: text.labelLarge?.copyWith(color: tab.shown ? scheme.primary : scheme.onSurfaceVariant),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The light card the first step's lists and choices stand in.
class StartCard extends StatelessWidget {
  /// Constructor taking what stands in it.
  const StartCard({
    required this.child,
    this.padding = const EdgeInsets.all(Space.normal),
    this.shownOnly = false,
    super.key,
  });

  /// What stands in it.
  final Widget child;

  /// The room around it.
  final EdgeInsets padding;

  /// Whether it only shows what is chosen elsewhere: on a darker ground than a field, within a line.
  final bool shownOnly;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: shownOnly ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.small),
        side: shownOnly ? BorderSide(color: scheme.outlineVariant) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// The checkout on the machine a start goes out from, with the way to choose one.
class CheckoutCard extends StatelessWidget {
  /// Constructor taking its folder, what the machine said of it, and what choosing does; null while it cannot be chosen.
  const CheckoutCard({required this.folder, required this.checkout, required this.onChoose, this.branch, super.key});

  /// The fields of the branch the start goes out from and of its pull request; null where none are offered.
  final Widget? branch;

  /// Its folder; null while none was chosen.
  final String? folder;

  /// What the machine said of it.
  final CheckoutHere? checkout;

  /// Asks for one.
  final VoidCallback? onChoose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final origin = checkout?.origin ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: <Widget>[
        StartCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.small,
            children: <Widget>[
              WithItsButton(
                button: OutlinedButton(
                  key: const Key('default-checkout'),
                  onPressed: onChoose,
                  child: const Text('Choose checkout'),
                ),
                child: Row(
                  spacing: Space.normal,
                  children: <Widget>[
                    Icon(Icons.folder_outlined, color: Theme.of(context).colorScheme.primary),
                    Expanded(
                      child: switch (folder) {
                        null => const Text('No checkout chosen yet.'),
                        final at => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(folderName(at), style: text.bodyLarge),
                            Text(
                              <String>[
                                folderShown(at),
                                if (origin.isNotEmpty) 'origin ${addressInShort(origin)}',
                              ].join(' · '),
                              key: const Key('default-checkout-chosen'),
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                      },
                    ),
                  ],
                ),
              ),
              ?branch,
            ],
          ),
        ),
      ],
    );
  }
}

/// The last part of [folder], as it is shown.
String folderName(String folder) => folderShown(folder.split(RegExp(r'[/\\]')).last);

/// A field that opens a list right under itself, over what follows it; put away by a press beside it.
class DropDown extends StatefulWidget {
  /// Constructor taking the field, given how it opens and closes the list, and the list, given how it is closed.
  const DropDown({
    required this.field,
    required this.list,
    this.width = Sizes.dropDown,
    this.endsWithItsField = false,
    this.gap = 0,
    this.height = Sizes.repositoryPicker,
    super.key,
  });

  /// The field, told whether the list is open; its call opens the list, or closes the open one.
  final Widget Function(BuildContext context, VoidCallback toggle, {required bool open}) field;

  /// The list; its call closes it.
  final Widget Function(BuildContext context, VoidCallback close) list;

  /// How wide the list is.
  final double width;

  /// Whether the list ends where its field does, for a field at the end of its row.
  final bool endsWithItsField;

  /// How far the list stands from its field.
  final double gap;

  /// How high the list can get: it opens above its field only where that does not fit below.
  final double height;

  @override
  State<DropDown> createState() => _DropDownState();
}

class _DropDownState extends State<DropDown> {
  final _over = OverlayPortalController();
  final _link = LayerLink();

  /// The list and its field are one to a press: one on the field is no press beside the list.
  final _group = Object();

  bool _above = false;
  double _aside = 0;
  double _width = Sizes.dropDown;
  double _height = Sizes.repositoryPicker;

  void _toggle() {
    if (_over.isShowing) return _close();
    final box = context.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(Offset.zero);
    final window = MediaQuery.sizeOf(context);
    final below = window.height - at.dy - box.size.height - Space.normal;
    final above = at.dy - Space.normal;
    setState(() {
      final wanted = math.min(widget.height, Sizes.repositoryPicker);
      _above = below < wanted && above > below;
      // Whole on the screen, however narrow, and wherever its field stands.
      _width = math.min(widget.width, window.width - Space.normal * 2);
      final from = widget.endsWithItsField ? at.dx + box.size.width - _width : at.dx;
      _aside = from.clamp(Space.normal, window.width - Space.normal - _width) - at.dx;
      _height = math.min(_above ? above : below, Sizes.repositoryPicker);
    });
    _over.show();
  }

  void _close() {
    if (_over.isShowing) setState(_over.hide);
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      groupId: _group,
      onTapOutside: (_) => _close(),
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _over,
          overlayChildBuilder: (context) => Align(
            alignment: Alignment.topLeft,
            child: CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: _above ? Alignment.topLeft : Alignment.bottomLeft,
              followerAnchor: _above ? Alignment.bottomLeft : Alignment.topLeft,
              offset: Offset(_aside, _above ? -widget.gap : widget.gap),
              child: TapRegion(
                groupId: _group,
                child: Material(
                  elevation: Space.small,
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(Radii.small),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: BoxConstraints.tightFor(width: _width).copyWith(maxHeight: _height),
                    child: widget.list(context, _close),
                  ),
                ),
              ),
            ),
          ),
          child: widget.field(context, _toggle, open: _over.isShowing),
        ),
      ),
    );
  }
}

/// A field or a line with its button beside it, or under it where the window is narrow.
class WithItsButton extends StatelessWidget {
  /// Constructor taking both.
  const WithItsButton({required this.child, required this.button, super.key});

  /// The field or the line.
  final Widget child;

  /// Its button.
  final Widget button;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => room.maxWidth < Sizes.sideBySide
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: Space.small, children: <Widget>[child, button])
        : Row(
            spacing: Space.small,
            children: <Widget>[
              Expanded(child: child),
              button,
            ],
          ),
  );
}

/// A field with its label above it.
class LabelledField extends StatelessWidget {
  /// Constructor taking the label, the field and what stands beside the field.
  const LabelledField({required this.label, required this.child, super.key});

  /// What the field is for.
  final String label;

  /// The field.
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: <Widget>[
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        child,
      ],
    ),
  );
}

/// The branch of one repository: a field in its row that opens the searched list of its branches.
class BranchField extends StatelessWidget {
  /// Constructor taking the repository's address, its branches, the one chosen and what choosing does; null chooses
  /// the default one.
  const BranchField({
    required this.address,
    required this.branches,
    required this.chosen,
    required this.defaultBranch,
    required this.onChosen,
    this.width = Sizes.branchField,
    this.label,
    super.key,
  });

  /// How wide the field is, and with a [label] its list too.
  final double width;

  /// What the field says it is, in its border; null where that stands beside it.
  final String? label;

  /// The repository's address, by which the field is found.
  final String address;

  /// Its branches, read once the list is opened.
  final SearchedRows<BranchListing, BranchRow> branches;

  /// The branch chosen; null for the default one.
  final String? chosen;

  /// The default branch, where the forge's list named it.
  final String? defaultBranch;

  /// Called with the branch chosen, null for the default one.
  final ValueChanged<String?> onChosen;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: DropDown(
      endsWithItsField: true,
      width: label == null ? Sizes.dropDown : width,
      field: (context, toggle, {required open}) => open
          ? _BranchSearch(branches: branches)
          : InkWell(
              key: ValueKey<String>('start-source-branch $address'),
              onTap: toggle,
              child: InputDecorator(
                decoration: InputDecoration(
                  isDense: true,
                  labelText: label,
                  border: const OutlineInputBorder(),
                  suffixIcon: const Icon(Icons.arrow_drop_down),
                ),
                child: ListenableBuilder(
                  listenable: branches,
                  builder: (_, _) => Text(
                    switch (chosen ?? branches.answer?.defaultBranch ?? defaultBranch) {
                      final name? => nameShown(name),
                      _ when whyNoDefaultBranch(branches, defaultBranch) != null => 'Not read',
                      _ => 'Reading…',
                    },
                    semanticsLabel: chosen == null ? 'Branch: the default one' : null,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
      list: (context, close) => _Branches(
        branches: branches,
        chosen: chosen,
        defaultBranch: defaultBranch,
        onChosen: (branch) {
          close();
          onChosen(branch);
        },
      ),
    ),
  );
}

/// Why the default branch of [branches]' repository is not known, or null where it is, or is still being read.
String? whyNoDefaultBranch(SearchedRows<BranchListing, BranchRow> branches, String? named) {
  if (named != null || branches.asking || branches.answer?.defaultBranch != null) return null;
  return branches.why ?? (branches.answer == null ? null : 'the machine named none');
}

/// The field of a branch while its list is open: what is typed narrows the list.
class _BranchSearch extends StatefulWidget {
  const _BranchSearch({required this.branches});

  final SearchedRows<BranchListing, BranchRow> branches;

  @override
  State<_BranchSearch> createState() => _BranchSearchState();
}

class _BranchSearchState extends State<_BranchSearch> {
  late final TextEditingController _search = TextEditingController(text: widget.branches.search);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: const Key('start-branches-search'),
    controller: _search,
    focusNode: _focus,
    decoration: const InputDecoration(
      isDense: true,
      border: OutlineInputBorder(),
      prefixIcon: Icon(Icons.search, size: Sizes.rowIcon),
    ),
    onChanged: widget.branches.searchFor,
  );
}

class _Branches extends StatefulWidget {
  const _Branches({required this.branches, required this.chosen, required this.defaultBranch, required this.onChosen});

  final SearchedRows<BranchListing, BranchRow> branches;
  final String? chosen;
  final String? defaultBranch;
  final ValueChanged<String?> onChosen;

  @override
  State<_Branches> createState() => _BranchesState();
}

class _BranchesState extends State<_Branches> {
  @override
  void initState() {
    super.initState();
    if (widget.branches.answer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.branches.read());
      });
    }
  }

  /// [name] with what was looked for in it standing out.
  Widget _found(String name) {
    final shown = nameShown(name);
    final looked = widget.branches.rowsFor;
    final at = looked.isEmpty ? -1 : shown.toLowerCase().indexOf(looked.toLowerCase());
    if (at < 0) return Text(shown);
    final end = at + looked.length;
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(text: shown.substring(0, at)),
          TextSpan(
            text: shown.substring(at, end),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(text: shown.substring(end)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.branches,
    builder: (context, _) {
      final branches = widget.branches;
      final byDefault = branches.answer?.defaultBranch ?? widget.defaultBranch;
      final scheme = Theme.of(context).colorScheme;
      final ground = scheme.primaryContainer.withValues(alpha: Opacities.chosenRow);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: <Widget>[
                // A repository without a branch has no default one either.
                if (byDefault != null || branches.rows.isNotEmpty || !branches.complete || branches.search.isNotEmpty)
                  ListTile(
                    key: const Key('start-branch-default'),
                    dense: true,
                    selected: widget.chosen == null,
                    selectedColor: scheme.onSurface,
                    selectedTileColor: ground,
                    title: byDefault == null ? Text(defaultBranchWords(null)) : _found(byDefault),
                    trailing: byDefault == null
                        ? null
                        : Text('default', style: TextStyle(color: scheme.onSurfaceVariant)),
                    onTap: () => widget.onChosen(null),
                  ),
                for (final each in branches.rows)
                  // The default one stands above, unless it was chosen by its name.
                  if (each.name != byDefault || each.name == widget.chosen)
                    ListTile(
                      key: ValueKey<String>('start-branch ${each.name}'),
                      dense: true,
                      selected: each.name == widget.chosen,
                      selectedColor: scheme.onSurface,
                      selectedTileColor: ground,
                      title: _found(each.name),
                      onTap: () => widget.onChosen(each.name),
                    ),
                if (branches.asking) const Reading(words: 'Asking for the branches…'),
                MoreOrAgain(list: branches, id: 'start-branches'),
              ],
            ),
          ),
          if (branches.answer != null) ...<Widget>[
            const Divider(height: Sizes.divider),
            Padding(
              padding: const EdgeInsets.all(Space.small),
              child: Text(
                branches.rows.isEmpty && branches.rowsFor.isEmpty
                    ? 'This repository has no branch.'
                    : howManyShown(branches, one: 'branch', many: 'branches'),
                key: const Key('start-branches-count'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// Why a list could not be read, with the way to try it again, or the way to the rest of it.
class MoreOrAgain extends StatelessWidget {
  /// Constructor taking the list and what its buttons are found by.
  const MoreOrAgain({required this.list, required this.id, this.anew = true, super.key});

  /// The list.
  final SearchedRows<Object?, Object?> list;

  /// What the keys of its parts begin with.
  final String id;

  /// Whether a list that was read is offered to be read anew.
  final bool anew;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      if (list.problem case final problem?)
        Text(
          problem,
          key: Key('list-problem $id'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      Wrap(
        spacing: Space.small,
        children: <Widget>[
          if (list.more)
            TextButton(
              key: Key('list-more $id'),
              onPressed: list.asking ? null : () => unawaited(list.readOn()),
              child: Text(list.problem == null ? 'Show more' : 'Try again'),
            )
          else if (list.problem != null)
            TextButton(
              key: Key('list-again $id'),
              onPressed: list.asking ? null : () => unawaited(list.read()),
              child: const Text('Try again'),
            ),
          if (anew && list.answer != null)
            TextButton(
              key: Key('list-afresh $id'),
              onPressed: list.asking ? null : () => unawaited(list.read(afresh: true)),
              child: const Text('Read it anew'),
            ),
        ],
      ),
    ],
  );
}
