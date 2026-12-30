import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/folder_choice.dart';
import '../app/shown_address.dart';
import '../telemetry/press_binding.dart';
import 'branch_sign.dart';
import 'reading.dart';
import 'selection_list.dart';
import 'start_parts.dart';
import 'tokens.dart';

/// Lets the person choose a checkout among the folders of the machine called [machine], and answers what that machine
/// said of it; null when the dialog was put away.
Future<CheckoutReading?> chooseACheckout(
  BuildContext context, {
  required SourcesApi sources,
  required String machine,
  required bool thisComputer,
}) => showDialog<CheckoutReading>(
  context: context,
  builder: (context) => _ChooseFolderDialog(
    sources: sources,
    machine: machine,
    thisComputer: thisComputer,
    ofACheckout: true,
    use: (choice) => Navigator.pop(context, choice.checkout),
  ),
);

/// Lets the person choose the folder of the machine called [machine] in which the checkout [making] is made, and
/// answers its path; null when the dialog was put away.
Future<String?> chooseAFolder(
  BuildContext context, {
  required SourcesApi sources,
  required String machine,
  required bool thisComputer,
  required String making,
}) => showDialog<String>(
  context: context,
  builder: (context) => _ChooseFolderDialog(
    sources: sources,
    machine: machine,
    thisComputer: thisComputer,
    ofACheckout: false,
    making: making,
    use: (choice) => Navigator.pop(context, choice.usable),
  ),
);

/// The folders of the machine work runs on, whichever way the window reaches it.
class _ChooseFolderDialog extends StatefulWidget {
  const _ChooseFolderDialog({
    required this.sources,
    required this.machine,
    required this.thisComputer,
    required this.ofACheckout,
    required this.use,
    this.making = '',
  });

  final SourcesApi sources;
  final String machine;
  final bool thisComputer;
  final bool ofACheckout;

  /// The checkout made in the folder chosen; empty where one is chosen, or while it has no name.
  final String making;

  /// Closes the dialog with what is chosen.
  final void Function(FolderChoice choice) use;

  @override
  State<_ChooseFolderDialog> createState() => _ChooseFolderDialogState();
}

class _ChooseFolderDialogState extends State<_ChooseFolderDialog> {
  /// The path line keeps its height whether a step of it can be pressed or not.
  static const _stepHeight = Space.loose;

  late final FolderChoice _choice = FolderChoice(
    widget.sources,
    machineName: widget.thisComputer ? 'This machine' : saidShown(widget.machine),
    ofACheckout: widget.ofACheckout,
  );
  final _field = TextEditingController();
  final _list = FocusNode();

  @override
  void initState() {
    super.initState();
    unawaited(_choice.open(null));
  }

  @override
  void dispose() {
    _choice.dispose();
    _field.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _choice,
    builder: (context, _) {
      if (_field.text != _choice.filter) _field.text = _choice.filter;
      final what = widget.ofACheckout ? 'checkout' : 'folder';
      final where = widget.thisComputer ? 'this machine' : saidShown(widget.machine);
      return AlertDialog(
        key: const Key('choose-folder'),
        insetPadding: const EdgeInsets.all(Space.wide),
        title: Text('Choose a $what on $where'),
        contentPadding: const EdgeInsets.fromLTRB(Space.loose, Space.wide, Space.loose, Space.loose),
        content: SizedBox(
          width: Sizes.startWizard,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _filter(context),
              const SizedBox(height: Space.small),
              _steps(context),
              const SizedBox(height: Space.small),
              Flexible(
                child: SizedBox(
                  height: Sizes.folderList,
                  child: StartCard(padding: EdgeInsets.zero, child: _folders(context)),
                ),
              ),
              const SizedBox(height: Space.wide),
              _chosen(context),
              const SizedBox(height: Space.wide),
              _ends(context, what),
            ],
          ),
        ),
      );
    },
  );

  Widget _filter(BuildContext context) => CallbackShortcuts(
    bindings: <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.arrowDown): () {
        final first = _choice.shown.firstOrNull;
        if (first == null) return;
        _list.requestFocus();
        if (_choice.at == null) _choice.moveTo(first.path);
      },
    },
    child: TextField(
      key: const Key('folder-filter'),
      controller: _field,
      autofocus: true,
      decoration: InputDecoration(
        hintText: 'Filter these folders, or type a path',
        prefixIcon: const Icon(Icons.search),
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
        errorText: _choice.typedProblem,
        errorMaxLines: 3,
      ),
      onChanged: _choice.type,
      // The keyboard stays in the field: a path typed is gone on with, and a filter changed.
      onEditingComplete: () => onEnter(_choice.openTyped),
    ),
  );

  Widget _steps(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final steps = _choice.steps;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (final (index, step) in steps.indexed) ...<Widget>[
          if (index > 0)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Space.small),
              child: Text('›'),
            ),
          if (index < steps.length - 1)
            TextButton(
              key: ValueKey<String>('folder-step ${step.path}'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(Space.normal, _stepHeight),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => unawaited(_choice.open(step.path)),
              child: Text(step.name),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _stepHeight),
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(step.name, key: const Key('folder-open'), style: text.labelLarge),
              ),
            ),
        ],
      ],
    );
  }

  Widget _folders(BuildContext context) {
    final theme = Theme.of(context);
    if (_choice.problem case final why?) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(Space.loose),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.folderListInside),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: Space.normal,
            children: <Widget>[
              Text(
                why,
                key: const Key('folder-problem'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error),
              ),
              if (_choice.silent)
                Text(
                  'The folders are read on that machine, so none can be shown.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
              OutlinedButton(
                key: const Key('folder-again'),
                onPressed: () => unawaited(_choice.again()),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      children: <Widget>[
        SelectionList<FolderEntry>(
          items: _choice.shown,
          idOf: (each) => each.path,
          selected: _choice.at,
          onSelect: _choice.moveTo,
          onPress: _choice.press,
          onActivate: _choice.press,
          focusNode: _list,
          divided: true,
          markedWith: theme.colorScheme.primaryContainer.withValues(alpha: Opacities.chosenRow),
          // Nothing is called empty that was not read to its end.
          emptyMessage: _choice.reading ? '' : 'No folder here.',
          emptyAt: Alignment.topLeft,
          rowOf: _row,
        ),
        if (_choice.reading) const Reading(),
      ],
    );
  }

  Widget _row(BuildContext context, FolderEntry each, bool selected) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final grey = each.readable ? null : theme.disabledColor;
    return Semantics(
      button: true,
      enabled: each.readable,
      selected: selected,
      child: SizedBox(
        key: ValueKey<String>('folder ${each.path}'),
        height: Sizes.folderRow,
        child: Row(
          spacing: Space.normal,
          children: <Widget>[
            if (each.checkout)
              BranchSign(color: grey ?? scheme.primary)
            else
              Icon(Icons.folder_outlined, color: grey ?? scheme.onSurfaceVariant),
            Expanded(
              child: Text(
                folderShown(each.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(color: grey),
              ),
            ),
            if (!each.readable)
              Text('no access', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))
            else if (each.checkout)
              const _CheckoutChip()
            else
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _chosen(BuildContext context) {
    final theme = Theme.of(context);
    final (first, second, :wrong) = _saidOfTheChosen();
    return StartCard(
      shownOnly: true,
      padding: const EdgeInsets.symmetric(horizontal: Space.wide, vertical: Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.tight,
        children: <Widget>[
          Text(first, key: const Key('folder-chosen'), style: theme.textTheme.bodyLarge),
          Text(
            second,
            key: const Key('folder-chosen-said'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: wrong ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  (String, String, {bool wrong}) _saidOfTheChosen() {
    if (!widget.ofACheckout) {
      final folder = _choice.usable;
      if (folder == null) return ('No folder chosen', 'The folder that stands open is the one chosen.', wrong: false);
      final making = saidShown(widget.making);
      return (
        folderShown(folder),
        'The new checkout ${making.isEmpty ? '' : '$making '}is made in here.',
        wrong: false,
      );
    }
    final chosen = _choice.chosen;
    if (chosen == null) return ('No checkout chosen', 'Choose one marked “checkout”.', wrong: false);
    if (_choice.checkoutProblem case final why?) return (folderShown(chosen), why, wrong: true);
    final said = _choice.checkout;
    if (said == null) return (folderShown(chosen), 'Asking for its branch and its origin…', wrong: false);
    final on = said.branch == null ? 'On no branch' : 'On branch ${folderShown(said.branch!)}';
    final from = said.origin.isEmpty ? 'no origin' : 'origin ${addressInShort(said.origin)}';
    return (folderShown(said.path), '$on · $from', wrong: false);
  }

  Widget _ends(BuildContext context, String what) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: Space.small,
      children: <Widget>[
        MergeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Checkbox(
                key: const Key('folder-hidden'),
                value: _choice.hidden,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: const VisualDensity(
                  horizontal: VisualDensity.minimumDensity,
                  vertical: VisualDensity.minimumDensity,
                ),
                onChanged: (shown) => unawaited(_choice.showHidden(shown: shown ?? false)),
              ),
              const SizedBox(width: Space.small),
              Flexible(
                child: GestureDetector(
                  onTap: () => unawaited(_choice.showHidden(shown: !_choice.hidden)),
                  child: const Text('Show hidden folders'),
                ),
              ),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Space.small,
          runSpacing: Space.small,
          children: <Widget>[
            TextButton(
              key: const Key('folder-cancel'),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('folder-use'),
              onPressed: _choice.usable == null ? null : () => widget.use(_choice),
              child: Text('Use this $what'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Says that a folder holds a checkout.
class _CheckoutChip extends StatelessWidget {
  const _CheckoutChip();

  @override
  Widget build(BuildContext context) {
    final tone = StateColours.of(Theme.of(context).colorScheme).working;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.tight),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: Opacities.stateChip),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Text('checkout', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: tone)),
    );
  }
}
