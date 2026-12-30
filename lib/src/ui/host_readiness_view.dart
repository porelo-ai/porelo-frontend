import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/clean_up.dart';
import '../app/host_readiness.dart';
import '../app/shown_address.dart';
import 'expandable_list_row.dart';
import 'filtered_list_section.dart';
import 'page_explanation.dart' show counted;
import 'tokens.dart';

/// Whether this machine can run anything, and what it is short of.
///
/// **What is not fine comes first, and everything else is below it.** Somebody opening this has a
/// question — *can this machine do the thing I am about to ask of it* — and a list of twelve
/// green lines with one red one in the middle answers it slowly.
class HostReadinessView extends StatefulWidget {
  /// Constructor taking what the machine said, how to ask again, and the page's head.
  const HostReadinessView({
    required this.readiness,
    required this.machine,
    required this.onCheckAgain,
    required this.head,
    required this.cleanUp,
    required this.onLookForLeftovers,
    required this.onRemoveLeftovers,
    super.key,
  });

  /// What the machine said about itself.
  final HostReadiness readiness;

  /// Which machine was asked, because the answer belongs to one.
  final String machine;

  /// Asks again. **Not polled** — it runs external programs and takes a moment.
  final VoidCallback onCheckAgain;

  /// Where the page sits and what its head says beside the checks' own words.
  final LeafHead head;

  /// What the last clean-up did, and whether one runs.
  final CleanUp cleanUp;

  /// Asks what would go, removing nothing; null where there is nothing to agree to.
  final Future<Leftovers?> Function() onLookForLeftovers;

  /// Removes what is left over, after a yes to what was shown, and reads the checks again.
  final Future<void> Function(Leftovers shown) onRemoveLeftovers;

  @override
  State<HostReadinessView> createState() => _HostReadinessViewState();
}

class _HostReadinessViewState extends State<HostReadinessView> {
  Future<void> _cleanUp() async {
    // The machine asked first is the one that removes, whichever page stands here by then.
    final remove = widget.onRemoveLeftovers;
    final machine = widget.machine;
    final found = await widget.onLookForLeftovers();
    if (found == null || !mounted || widget.machine != machine) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => _LeftoversQuestion(machine: machine, found: found),
    );
    if (sure ?? false) await remove(found);
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.cleanUp, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final readiness = widget.readiness;
    final head = widget.head;
    final cleanUp = widget.cleanUp;
    final health = readiness.health;
    final probes = readiness.probes;
    final states = [for (final probe in probes) probe.label];
    final notFine = probes.where((probe) => !probe.fine).length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.normal),
      child: FilteredListSection(
        key: ValueKey<String>('list ${head.id}'),
        storageId: head.id,
        title: 'Health',
        leaf: true,
        collapsible: false,
        path: head.path,
        pathKey: head.pathKey,
        search: head.filter,
        searchHint: 'Filter the checks',
        read: health != null,
        busy: readiness.busy,
        problem: readiness.problem,
        staleRows: head.stale,
        subtitle: health == null
            ? null
            : '${counted(probes.length, 'check', 'checks')} · ${notFine == 0 ? 'all fine' : '$notFine not fine'}',
        actions: <Widget>[
          FilledButton(
            key: const Key('check-again'),
            onPressed: readiness.busy ? null : widget.onCheckAgain,
            child: const Text('Check whether this machine can run anything'),
          ),
        ],
        beforeRows: <Widget>[
          ...head.notices,
          if (readiness.ready != null && readiness.problem == null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.small),
              child: Text(
                readiness.verdict,
                key: const Key('readiness-verdict'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          if (cleanUp.said.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.small),
              child: Column(
                key: const Key('clean-up-said'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (at, words) in cleanUp.said.indexed)
                    Text(
                      words,
                      style: at == 0 && cleanUp.troubled ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                    ),
                ],
              ),
            ),
        ],
        emptyWords: 'The machine reported no check.',
        // What is not fine comes first.
        rows: <FilteredRow>[
          for (final probe in <Probe>[...probes.where((each) => !each.fine), ...probes.where((each) => each.fine)])
            (
              words: '${probe.name} ${probe.label} ${probe.detail}',
              child: _ProbeRow(
                probe: probe,
                states: states,
                cleanUp: probe.name == 'leftovers' && probe.state == 'DEGRADED' && !cleanUp.notOffered
                    ? (head.stale || readiness.busy || cleanUp.busy ? null : () => unawaited(_cleanUp()), true)
                    : (null, false),
              ),
            ),
        ],
        afterRows: <Widget>[
          if (readiness.ready != null)
            // **Said rather than left as a missing button.** Preparing a machine means
            // installing packages and writing under `/etc`, which is root on the node — and a
            // machine that is not ready usually has no daemon to ask in the first place, so a
            // check delivered over this socket could never have reached the case worth fixing.
            Padding(
              padding: const EdgeInsets.only(top: Space.wide),
              child: Text(
                'Except for Clean up…, nothing here changes the machine: each line above names the one thing to do, '
                'and it is done there.',
                key: const Key('nothing-is-fixed-here'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// What would go and what stays, before anything is removed.
class _LeftoversQuestion extends StatelessWidget {
  const _LeftoversQuestion({required this.machine, required this.found});

  final String machine;
  final Leftovers found;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget line(String words, [String under = '']) => Padding(
      padding: const EdgeInsets.only(top: Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(words),
          if (under.isNotEmpty) Text(under, style: text.bodySmall),
        ],
      ),
    );
    return AlertDialog(
      title: Text('Clean up $machine?'),
      scrollable: true,
      content: SizedBox(
        width: Sizes.dialogMedium,
        child: Column(
          key: const Key('clean-up-question'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This is removed and cannot be had back', style: text.titleSmall),
            for (final each in found.removes) line(leftoverWords(each)),
            if (found.keeps.isNotEmpty) ...[
              const SizedBox(height: Space.wide),
              Text('This stays, since it holds work nobody has looked at', style: text.titleSmall),
              for (final each in found.keeps) line(leftoverWords(each), saidShown(each.holds)),
            ],
            if (found.unchecked.isNotEmpty) ...[
              const SizedBox(height: Space.wide),
              Text('This could not be looked at', style: text.titleSmall),
              for (final each in found.unchecked) line(saidShown(each)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('clean-up-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep it all'),
        ),
        FilledButton(
          key: const Key('clean-up-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Remove'),
        ),
      ],
    );
  }
}

/// One thing that was checked, its state as a chip.
class _ProbeRow extends StatelessWidget {
  const _ProbeRow({required this.probe, required this.states, required this.cleanUp});

  final Probe probe;

  /// The states of all the rows, which stand in one column.
  final List<String> states;

  /// What *Clean up…* does, and whether it is offered at all.
  final (VoidCallback?, bool) cleanUp;

  @override
  Widget build(BuildContext context) {
    final (icon, colour) = probeLook(probe.state, Theme.of(context).colorScheme);
    return LeafListRow(
      key: ValueKey<String>('probe ${probe.name}'),
      leading: Icon(icon, size: Sizes.mark, color: colour),
      title: probe.name,
      titleKey: const Key('probe'),
      state: probe.label,
      ends: RowEnds(states: states),
      toneWords: switch (probe.state) {
        'OK' => 'ok',
        'MISSING' => 'missing',
        _ => 'degraded',
      },
      subtitleMaxLines: null,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (probe.detail.isNotEmpty) Text(probe.detail),
          // Never empty on anything but OK, and the Porelo side refuses to construct one without
          // it — so this renders without checking whether there is something to render.
          // Left out beside *Clean up…*, which does what it says.
          if (probe.action.isNotEmpty && !cleanUp.$2)
            Padding(
              padding: const EdgeInsets.only(top: Space.tight),
              child: Text(
                probe.action,
                key: const Key('what-to-do'),
                style: TextStyle(color: colour, fontFamily: 'monospace'),
              ),
            ),
          if (cleanUp case (final run, true))
            Padding(
              padding: const EdgeInsets.only(top: Space.small),
              child: OutlinedButton(key: const Key('clean-up'), onPressed: run, child: const Text('Clean up…')),
            ),
        ],
      ),
    );
  }
}

/// How a probe's state is drawn, as `porelo doctor` colours it on a terminal: `OK` green, `DEGRADED`
/// and `UNKNOWN` yellow, `MISSING` red. Each with a shape of its own, so it reads without colour too,
/// and an unknown state never draws as the good case.
(IconData, Color) probeLook(String state, ColorScheme scheme) => switch (state) {
  'OK' => (Icons.check_circle_outline, StateColours.of(scheme).working),
  'MISSING' => (Icons.error_outline, scheme.error),
  'DEGRADED' => (Icons.warning_amber_outlined, StateColours.of(scheme).waiting),
  _ => (Icons.help_outline, StateColours.of(scheme).waiting),
};
