import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_backend.dart';
import '../app/forge_records.dart' show forgeHostOf;
import '../app/start_sources.dart';
import 'dialog_scroll.dart';
import 'start_parts.dart' show MoreOrAgain;
import 'start_sources_view.dart' show forgeShown, nameShown;
import 'tokens.dart';

/// Lets the person pick one of the repositories their accounts on [machine] reach, and answers it, or null where they
/// left it. [machine] is null while the one called [machineName] is not reached.
Future<ReachedRepository?> pickARepository(
  BuildContext context, {
  required FleetBackend? machine,
  required String machineName,
}) => showDialog<ReachedRepository>(
  context: context,
  builder: (_) => RepositoriesDialog(machine: machine, machineName: machineName),
);

/// The repositories a person's accounts on one machine reach, to pick one of.
class RepositoriesDialog extends StatefulWidget {
  /// Constructor taking the machine asked and its name.
  const RepositoriesDialog({required this.machine, required this.machineName, super.key});

  /// The machine asked, or null while it is not reached.
  final FleetBackend? machine;

  /// What the person calls it.
  final String machineName;

  @override
  State<RepositoriesDialog> createState() => _RepositoriesDialogState();
}

class _RepositoriesDialogState extends State<RepositoriesDialog> {
  late final StartSources? _sources = switch (widget.machine) {
    final machine? => StartSources(machine),
    null => null,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_sources?.readTheForgeNames());
      unawaited(_sources?.reached.read());
    });
  }

  @override
  void dispose() {
    _sources?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('repositories-dialog'),
    title: const Text('Work on a repository you have'),
    content: SizedBox(
      width: Sizes.dialog,
      child: DialogScroll(
        child: switch (_sources) {
          final sources? => ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[sources.reached, sources.forgeNames]),
            builder: (context, _) => _list(context, sources.reached),
          ),
          null => Text(
            '${widget.machineName} is not reached, so no repository is shown.',
            key: const Key('repositories-not-reached'),
          ),
        },
      ),
    ),
    actions: <Widget>[
      TextButton(
        key: const Key('repositories-close'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );

  Widget _list(BuildContext context, SearchedRows<ForgeListing, ReachedRepository> reached) {
    final text = Theme.of(context).textTheme;
    final refused = reached.answer?.refused ?? const <ForgeRefusal>[];
    final seen = <String>{};
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: <Widget>[
        TextField(
          key: const Key('repositories-search'),
          decoration: const InputDecoration(labelText: 'Search', prefixIcon: Icon(Icons.search)),
          onChanged: reached.searchFor,
        ),
        for (final (at, each) in refused.indexed)
          Text(
            forgeRefusalWords(each),
            key: ValueKey<String>('repositories-refused $at'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        for (final each in reached.rows)
          // Two forges may hold repositories of one name.
          if (seen.add(each.https))
            KeyedSubtree(key: ValueKey<String>('repository-served ${each.https}'), child: _row(each, text)),
        if (reached.asking) Text('Asking ${widget.machineName} what your forges serve…', style: text.bodySmall),
        if (reached.answer != null)
          Text(
            reached.rows.isNotEmpty
                ? howManyShown(reached, one: 'repository', many: 'repositories')
                : reached.rowsFor.isNotEmpty
                ? 'Nothing ${refused.isEmpty ? 'here' : 'in the forges that answered'} matches.'
                : refused.isEmpty && reached.complete
                ? 'Your forges serve no repository to the credentials kept on ${widget.machineName}.'
                : 'No repository could be listed.',
            key: const Key('repositories-count'),
            style: text.bodySmall,
          ),
        MoreOrAgain(anew: false, list: reached, id: 'repositories'),
      ],
    );
  }

  Widget _row(ReachedRepository each, TextTheme text) => LayoutBuilder(
    builder: (context, constraints) => _rowWithin(each, text, narrow: constraints.maxWidth < Sizes.repositoryBeside),
  );

  /// The button beside the name leaves a narrow page no room for it, so there it stands below.
  Widget _rowWithin(ReachedRepository each, TextTheme text, {required bool narrow}) {
    final empty = each.defaultBranch == null;
    final pick = FilledButton(
      key: ValueKey<String>('pick ${each.fullName}'),
      onPressed: empty ? null : () => Navigator.of(context).pop(each),
      child: const Text('Work on it in the Default project'),
    );
    final tile = ListTile(
      key: ValueKey<String>('repository ${each.fullName}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(each.private ? Icons.lock_outline : Icons.public, size: Sizes.mark),
      title: Text(nameShown(each.fullName)),
      subtitle: Text(
        <String>[
          forgeShown(
            forgeHostOf(each.instance) ?? each.instance,
            _sources?.forgeNames.value ?? const <String, String>{},
          ),
          if (empty) 'empty, so nothing can start from it',
          if (each.push == true) 'you can push to it',
          if (each.push == false) 'you may not push there',
        ].join(' · '),
        style: text.bodySmall,
      ),
      trailing: narrow ? null : pick,
    );
    return narrow ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[tile, pick]) : tile;
  }
}
