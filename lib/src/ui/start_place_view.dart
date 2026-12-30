import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/machines.dart';
import '../app/shown_address.dart';
import '../app/start_place.dart';
import 'reading.dart';
import 'start_parts.dart';
import 'tokens.dart';

/// The first step of a start: the machine the work runs on, and the project it is in, which waits for the machine.
class StartPlaceView extends StatelessWidget {
  /// Constructor taking where the start goes, and whether neither can be changed now.
  const StartPlaceView({required this.place, required this.held, super.key});

  /// Where the start goes.
  final StartPlace place;

  /// Whether a choice waits for something else to be answered.
  final bool held;

  @override
  Widget build(BuildContext context) {
    final machine = place.machine;
    final project = place.project;
    final waits = held || place.asking != null;
    final projects = <_Offered>[
      if (place.offersDefault)
        (id: defaultProject, name: 'Default', what: 'Any repository, with Porelo’s own settings', open: true),
      for (final each in place.projects)
        (id: each.name, name: saidShown(each.label), what: _howMany(each.project.workRepositories.length), open: true),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.normal,
      children: <Widget>[
        _PlaceField(
          id: 'start-machine',
          label: 'Machine',
          toChoose: 'Choose where the work runs',
          chosen: machine?.name,
          offered: <_Offered>[
            for (final (machine: each, :answers) in place.machines)
              (
                id: each.name,
                name: saidShown(each.name),
                what: answers
                    ? whereItRuns(each)
                    : '${whereItRuns(each)} · ${place.stoppedVm(each) ? 'Stopped' : 'does not answer now'}',
                open: answers || place.stoppedVm(each),
              ),
          ],
          onChosen: waits
              ? null
              : (name) => unawaited(
                  place.chooseMachine(place.machines.firstWhere((each) => each.machine.name == name).machine),
                ),
        ),
        _PlaceField(
          id: 'start-project',
          label: 'Project',
          toChoose: machine == null ? 'Choose the machine first' : 'Choose a project on ${saidShown(machine.name)}',
          chosen: project,
          offered: projects,
          onChosen: waits || machine == null ? null : (name) => unawaited(place.chooseProject(name)),
        ),
        if (place.asking case final asking?) Reading(words: asking),
        if (place.problem case final why?)
          Text(
            why,
            key: const Key('start-where-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }

  /// How many repositories a project has, or nothing where its machine did not say.
  static String _howMany(int repositories) => switch (repositories) {
    0 => '',
    1 => '1 repository',
    _ => '$repositories repositories',
  };
}

/// Where [machine] stands, seen from this computer.
String whereItRuns(Machine machine) => switch (machine) {
  Machine(kind: 'wsl') => 'WSL, on this computer',
  Machine(isLima: true) => 'Lima VM, on this computer',
  Machine(needsATunnel: true) || Machine(kind: 'host') => 'Remote, over SSH',
  Machine(isThisComputer: true) => 'Local, on this computer',
  _ => 'Over a socket on this computer',
};

/// One to choose: its name, what it is in a second line, and whether it can be chosen now.
typedef _Offered = ({String id, String name, String what, bool open});

/// One field of where the work goes, and under it the list it is chosen from.
class _PlaceField extends StatelessWidget {
  const _PlaceField({
    required this.id,
    required this.label,
    required this.toChoose,
    required this.chosen,
    required this.offered,
    required this.onChosen,
  });

  final String id;
  final String label;

  /// What stands in the field while nothing is chosen.
  final String toChoose;

  /// The one chosen, by its id; null while none is.
  final String? chosen;
  final List<_Offered> offered;

  /// Called with the id of the one chosen; null while it is locked.
  final ValueChanged<String>? onChosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: <Widget>[
        Text(label, style: theme.textTheme.titleSmall),
        LayoutBuilder(
          builder: (context, room) => DropDown(
            width: room.maxWidth,
            gap: Space.tight,
            height: Sizes.placeList(offered.length),
            field: (context, toggle, {required open}) => _field(context, toggle, open: open),
            list: (context, close) => ListView(
              key: Key('place-list $id'),
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: Space.small),
              children: <Widget>[for (final each in offered) _row(context, each, close)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _field(BuildContext context, VoidCallback toggle, {required bool open}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locked = onChosen == null;
    final shown = chosen == null
        ? null
        : offered.where((each) => each.id == chosen).firstOrNull ??
              (id: chosen!, name: saidShown(chosen!), what: '', open: true);
    return Semantics(
      button: true,
      enabled: !locked,
      label: label,
      child: Material(
        color: locked && shown == null ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.small),
          side: open
              ? BorderSide(color: scheme.primary, width: Sizes.waitingBorder)
              : BorderSide(color: locked && shown == null ? scheme.outlineVariant : scheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('place-field $id'),
          onTap: locked ? null : toggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.placeField),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
              child: Row(
                spacing: Space.normal,
                children: <Widget>[
                  Expanded(
                    child: shown == null
                        ? Text(toChoose, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant))
                        : _twoLines(context, shown),
                  ),
                  Icon(Icons.arrow_drop_down, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, _Offered each, VoidCallback close) {
    final scheme = Theme.of(context).colorScheme;
    final selected = each.id == chosen;
    return Semantics(
      button: true,
      enabled: each.open,
      selected: selected,
      child: InkWell(
        key: ValueKey<String>('place-choice $id ${each.id}'),
        onTap: each.open && onChosen != null
            ? () {
                close();
                onChosen!(each.id);
              }
            : null,
        child: Ink(
          color: selected ? scheme.primaryContainer.withValues(alpha: 0.4) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.placeRow),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
              child: Row(
                spacing: Space.normal,
                children: <Widget>[
                  Expanded(child: _twoLines(context, each)),
                  if (selected) Icon(Icons.check, color: scheme.primary, size: Sizes.placeMark),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _twoLines(BuildContext context, _Offered each) {
    final theme = Theme.of(context);
    final grey = each.open ? null : theme.disabledColor;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          each.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge?.copyWith(color: grey),
        ),
        if (each.what.isNotEmpty)
          Text(
            each.what,
            style: theme.textTheme.bodySmall?.copyWith(color: grey ?? theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}
