import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/folder_choice.dart';
import '../app/hand_in.dart' show HandingIn;
import '../app/shown_address.dart';
import '../app/take_out.dart' show FileDownload;
import '../telemetry/press_binding.dart';
import 'branch_sign.dart';
import 'reading.dart';
import 'selection_list.dart';
import 'start_parts.dart';
import 'told_parts.dart';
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

/// Lets the person choose the folder of the machine called [machine] that is given to a task, and answers its path; null
/// when the dialog was put away.
Future<String?> chooseAFolderToGive(
  BuildContext context, {
  required SourcesApi sources,
  required String machine,
  required bool thisComputer,
}) => showDialog<String>(
  context: context,
  builder: (context) => _ChooseFolderDialog(
    sources: sources,
    machine: machine,
    thisComputer: thisComputer,
    ofACheckout: false,
    saidOfTheOpen: 'This folder and everything in it is given to the task.',
    use: (choice) => Navigator.pop(context, choice.usable),
  ),
);

/// Reminds the person of the risk and lets them choose a file of [task], whose folders [reads] lists and whose files may
/// have [limit] bytes, and answers whether [begin] got its first part. What [begin] says instead stands below the list,
/// and the dialog stays open. [giveUp] is told where another file is chosen before [begin] answered.
Future<bool> chooseAFileToTakeOut(
  BuildContext context, {
  required String task,
  required ReadsFolder reads,
  required int? limit,
  required Future<String?> Function(String path) begin,
  required VoidCallback giveUp,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => _ChooseFolderDialog(
        reads: reads,
        limit: limit,
        begin: begin,
        giveUp: giveUp,
        machine: task,
        thisComputer: false,
        ofACheckout: false,
        use: (_) => Navigator.pop(context, true),
      ),
    ) ??
    false;

/// The folders of the machine work runs on, whichever way the window reaches it.
class _ChooseFolderDialog extends StatefulWidget {
  const _ChooseFolderDialog({
    required this.machine,
    required this.thisComputer,
    required this.ofACheckout,
    required this.use,
    this.sources,
    this.reads,
    this.begin,
    this.giveUp,
    this.limit,
    this.making = '',
    this.saidOfTheOpen,
  });

  /// Where the machine's folders come from; null for a task's files, which [reads] lists.
  final SourcesApi? sources;
  final ReadsFolder? reads;

  /// The most bytes a file of the task may have; null where the machine did not say.
  final int? limit;

  /// Asks for the first part of the file chosen, answering why not.
  final Future<String?> Function(String path)? begin;

  /// Lets go of what [begin] was asked for.
  final VoidCallback? giveUp;
  final String machine;
  final bool thisComputer;
  final bool ofACheckout;

  /// The checkout made in the folder chosen; empty where one is chosen, or while it has no name.
  final String making;

  /// What is said under the open folder; null for the new checkout [making].
  final String? saidOfTheOpen;

  /// Closes the dialog with what is chosen.
  final void Function(FolderChoice choice) use;

  @override
  State<_ChooseFolderDialog> createState() => _ChooseFolderDialogState();
}

class _ChooseFolderDialogState extends State<_ChooseFolderDialog> {
  /// The path line keeps its height whether a step of it can be pressed or not.
  static const _stepHeight = Space.loose;

  late final FolderChoice _choice = switch (widget.reads) {
    final reads? => FolderChoice.ofATask(reads, machineName: saidShown(widget.machine), limit: widget.limit),
    null => FolderChoice(
      widget.sources!,
      machineName: widget.thisComputer ? 'This machine' : saidShown(widget.machine),
      ofACheckout: widget.ofACheckout,
    ),
  };

  /// The file the machine refused, and why.
  (String, String)? _refused;

  /// The file whose first part is awaited; null while none is.
  String? _asking;

  /// Counts the presses, so that the answer to one given up is not taken for the next one's.
  int _press = 0;

  /// Asks for the first part of the file chosen: the person's yes to the reminder.
  Future<void> _takeOut() async {
    final path = _choice.usable!;
    final press = ++_press;
    setState(() {
      _asking = path;
      _refused = null;
    });
    final why = await widget.begin!(path);
    // Put away, it stands for a moment more while it fades: closed again, it would close the page behind it.
    if (!mounted || press != _press || !(ModalRoute.of(context)?.isActive ?? true)) return;
    if (why == null) return widget.use(_choice);
    setState(() {
      _asking = null;
      _refused = (path, why);
    });
  }

  /// Gives up the file asked for once another is chosen, or none.
  void _whereAsked() {
    if (_asking == null || _choice.usable == _asking) return;
    _press++;
    _asking = null;
    widget.giveUp!();
  }

  final _field = TextEditingController();
  final _fieldFocus = FocusNode();
  final _list = FocusNode();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _choice.addListener(_whereAsked);
    unawaited(_choice.open(null));
    if (!_choice.ofAFile) return;
    // Where the reminder scrolls, the field would come into sight with the focus and take the reminder out of it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.position.maxScrollExtent == 0) _fieldFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _choice.dispose();
    _field.dispose();
    _fieldFocus.dispose();
    _list.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _choice,
    builder: (context, _) {
      if (_field.text != _choice.filter) _field.text = _choice.filter;
      final what = _choice.ofAFile
          ? 'file'
          : widget.ofACheckout
          ? 'checkout'
          : 'folder';
      final where = widget.thisComputer ? 'this machine' : saidShown(widget.machine);
      return AlertDialog(
        key: const Key('choose-folder'),
        insetPadding: const EdgeInsets.all(Space.wide),
        title: Text(_choice.ofAFile ? 'Download a file out of $where' : 'Choose a $what on $where'),
        contentPadding: const EdgeInsets.fromLTRB(Space.loose, Space.wide, Space.loose, Space.loose),
        content: SizedBox(
          width: Sizes.startWizard,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (_choice.ofAFile)
                Flexible(child: _reminderAndFolders(context))
              else ...<Widget>[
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
              ],
              if (_choice.more)
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  child: Text(
                    'The first ${_grouped(_choice.entries.length)} are shown, and there are more.',
                    key: const Key('folder-more'),
                    style: Theme.of(context).textTheme.bodySmall,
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

  /// The reminder, the field and the list. Where a window is too low for a few rows of the list below the others, all of
  /// it scrolls, and what stands under it stays in sight.
  Widget _reminderAndFolders(BuildContext context) => CustomScrollView(
    key: const Key('folder-scroll'),
    controller: _scroll,
    shrinkWrap: true,
    slivers: <Widget>[
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const ToldWarning(
              title: 'This is potentially insecure',
              children: [
                Text(
                  'Nobody reviewed the file. The agent, or anything it loaded, may have made it to harm this '
                  'computer, and it may hold secrets. Open it only if you trust it.',
                ),
              ],
            ),
            const SizedBox(height: Space.wide),
            _filter(context),
            const SizedBox(height: Space.small),
            _steps(context),
            const SizedBox(height: Space.small),
          ],
        ),
      ),
      SliverLayoutBuilder(
        builder: (context, room) => SliverToBoxAdapter(
          child: SizedBox(
            height: (room.viewportMainAxisExtent - room.precedingScrollExtent).clamp(
              Sizes.folderListLow,
              Sizes.folderList,
            ),
            child: StartCard(padding: EdgeInsets.zero, child: _folders(context)),
          ),
        ),
      ),
    ],
  );

  static String _grouped(int count) => '$count'.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',');

  Widget _filter(BuildContext context) => CallbackShortcuts(
    bindings: <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.arrowDown): () {
        final first = _choice.shown.firstOrNull;
        if (first == null) return;
        _list.requestFocus();
        if (_choice.at == null) _choice.moveTo(first.row);
      },
    },
    child: TextField(
      key: const Key('folder-filter'),
      controller: _field,
      focusNode: _fieldFocus,
      autofocus: !_choice.ofAFile,
      decoration: InputDecoration(
        hintText: _choice.ofAFile ? 'Filter this list, or type a folder' : 'Filter these folders, or type a path',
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
          idOf: (each) => each.row,
          selected: _choice.at,
          onSelect: _choice.moveTo,
          onPress: _choice.press,
          onActivate: _choice.press,
          focusNode: _list,
          divided: true,
          markedWith: theme.colorScheme.primaryContainer.withValues(alpha: Opacities.chosenRow),
          // Nothing is called empty that was not read to its end.
          emptyMessage: _choice.reading
              ? ''
              : _choice.ofAFile
              ? 'Nothing here.'
              : 'No folder here.',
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
    final grey = each.usable ? null : theme.disabledColor;
    return Semantics(
      button: true,
      enabled: each.usable,
      selected: selected,
      child: SizedBox(
        key: ValueKey<String>('folder ${each.row}'),
        height: Sizes.folderRow,
        child: Row(
          spacing: Space.normal,
          children: <Widget>[
            if (each.checkout)
              BranchSign(color: grey ?? scheme.primary)
            else if (each.kind != FolderEntryKind.folder)
              Icon(Icons.insert_drive_file_outlined, color: grey ?? scheme.onSurfaceVariant)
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
            if (each.path == null)
              Text('unreadable name', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))
            else if (!each.usable)
              Text('no access', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))
            else if (each.checkout)
              const _CheckoutChip()
            else if (each.bytes case final bytes?)
              Text(HandingIn.inWords(bytes), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))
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
    final path = Text(first, key: const Key('folder-chosen'), style: theme.textTheme.bodyLarge);
    return StartCard(
      shownOnly: true,
      padding: const EdgeInsets.symmetric(horizontal: Space.wide, vertical: Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.tight,
        children: <Widget>[
          // A task decides how long its path is: it is there whole, and takes no more of the dialog than a few lines.
          if (_choice.ofAFile)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: Sizes.chosenPath),
              child: SingleChildScrollView(child: path),
            )
          else
            path,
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
    if (_choice.ofAFile) {
      if (_choice.file case FolderEntry(path: final file?, :final bytes?)) {
        if (_choice.tooLarge) {
          return (folderShown(file), FileDownload.tooLarge(bytes, _choice.limit!), wrong: true);
        }
        if (_refused case (final path, final why) when path == file) return (folderShown(file), why, wrong: true);
        return (folderShown(file), HandingIn.inWords(bytes), wrong: false);
      }
      return ('No file chosen', 'Open its folder and choose it in the list.', wrong: false);
    }
    if (!widget.ofACheckout) {
      final folder = _choice.usable;
      if (folder == null) return ('No folder chosen', 'The folder that stands open is the one chosen.', wrong: false);
      final making = saidShown(widget.making);
      return (
        folderShown(folder),
        widget.saidOfTheOpen ?? 'The new checkout ${making.isEmpty ? '' : '$making '}is made in here.',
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
                  child: Text(_choice.ofAFile ? 'Show hidden files' : 'Show hidden folders'),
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
              onPressed: _choice.usable == null || _asking != null
                  ? null
                  : _choice.ofAFile
                  ? () => unawaited(_takeOut())
                  : () => widget.use(_choice),
              child: Text(_choice.ofAFile ? 'Download it all the same…' : 'Use this $what'),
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
