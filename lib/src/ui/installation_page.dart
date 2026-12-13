import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/installation.dart';
import '../app/installation_commands.dart';
import '../app/machines.dart';
import 'expandable_list_row.dart';
import 'filtered_list_section.dart';
import 'tokens.dart';

/// What one machine carries of Porelo: its installation, each feature as it stands, and the console line for each
/// change.
///
/// **An answer that could not be read is said as unread, never as absent**: the whole page when porelo could not
/// answer, and one feature when only its record could not be read.
class InstallationPage extends StatelessWidget {
  /// The page of [machine]'s [installation] under [head].
  const InstallationPage({
    required this.machine,
    required this.installation,
    required this.head,
    required this.onReadAgain,
    this.person,
    super.key,
  });

  /// The machine whose installation is shown.
  final Machine machine;

  /// What its porelo said.
  final MachineInstallation installation;

  /// Where the page sits.
  final LeafHead head;

  /// Reads it again.
  final VoidCallback onReadAgain;

  /// The login of the person who works on the machine, for the step to the full local installation; null where it is
  /// not known here, as for a WSL distribution.
  final String? person;

  @override
  Widget build(BuildContext context) {
    final said = installation.said;
    final features = said == null
        ? const <Feature>[]
        : [
            for (final name in featureOrder)
              said.features.where((each) => each.name == name).firstOrNull ??
                  Feature(name: name, state: FeatureState.unread, reason: 'Porelo did not name it.'),
          ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.normal),
      child: FilteredListSection(
        key: ValueKey<String>(head.id),
        storageId: head.id,
        title: 'Installation',
        leaf: true,
        collapsible: false,
        path: head.path,
        pathKey: head.pathKey,
        search: head.filter,
        searchHint: 'Filter the features',
        read: said != null,
        busy: installation.busy,
        problem: installation.problem == null ? null : 'Could not read what is installed. ${installation.problem}',
        staleRows: head.stale,
        subtitle: said == null ? null : installationTitle(said.kind),
        actions: <Widget>[
          OutlinedButton(
            key: const Key('installation-read-again'),
            onPressed: installation.busy ? null : onReadAgain,
            child: const Text('Read again'),
          ),
        ],
        beforeRows: <Widget>[...head.notices, if (said != null) ..._kind(context, said, features)],
        emptyWords: 'Porelo named no feature.',
        rows: <FilteredRow>[
          for (final feature in features)
            (
              words: '${featureTitle(feature.name)} ${feature.name} ${_stateWords(feature)}',
              child: _FeatureRow(machine: machine, kind: said!.kind, feature: feature, changing: _changing(features)),
            ),
        ],
      ),
    );
  }

  /// Whether a run changes the installation now, when no other change is offered.
  static bool _changing(List<Feature> features) =>
      features.any((each) => each.state == FeatureState.installing || each.state == FeatureState.removing);

  List<Widget> _kind(BuildContext context, Installation said, List<Feature> features) {
    final kind = said.kind;
    // The step to the full installation is porelo's own: its sentence and its command, so every part of Porelo that
    // names it says the same.
    final full = kind == InstallationKind.minimal && !_changing(features) ? said : null;
    final step = !_changing(features) && kind == InstallationKind.local && offersTheStep(machine)
        ? const MinimalInstallation()
        : null;
    final noneInstalled = features.every((each) => each.state == FeatureState.absent);
    return <Widget>[
      Text(installationTitle(kind), key: const Key('installation-kind'), style: Theme.of(context).textTheme.titleSmall),
      if (kind == InstallationKind.minimal)
        Padding(
          padding: const EdgeInsets.only(top: Space.tight),
          child: Text(
            noneInstalled
                ? 'No feature is installed. Chat and plans need the full installation.'
                : 'Chat and plans need the full installation.',
            key: const Key('installation-minimal-words'),
          ),
        ),
      if (full != null) ...[
        Padding(
          padding: const EdgeInsets.only(top: Space.small),
          child: Text(full.step ?? '', key: const Key('installation-step-words')),
        ),
        Padding(
          padding: const EdgeInsets.only(top: Space.tight),
          child: Text(switch (machine.kind) {
            'wsl' => 'Type it in a terminal inside the distribution ${machine.distribution}:',
            _ when machine.isThisComputer => 'Type it in a terminal on this computer:',
            _ => 'Type it in a terminal on ${machine.name}:',
          }),
        ),
        _Command(line: full.command ?? '', id: 'installation-step-command'),
        if (machine.kind == 'wsl')
          const Text(
            'The full installation is made for Ubuntu 26.04; on another system only the minimal one is offered.',
          ),
      ],
      if (step != null) ...[
        const Padding(
          padding: EdgeInsets.only(top: Space.small),
          child: Text('The step back to the minimal installation, on the console:'),
        ),
        _Command(line: consoleCommand(machine, step), id: 'installation-step-command'),
      ],
      const SizedBox(height: Space.small),
    ];
  }
}

String _stateWords(Feature feature) => switch (feature.state) {
  FeatureState.installed => 'installed',
  FeatureState.absent => 'absent',
  FeatureState.installing => 'being installed now',
  FeatureState.removing => 'being taken out now',
  FeatureState.partial => switch (feature.stopped) {
    'removing' => 'partial: its removal stopped halfway',
    'installing' => 'partial: its install stopped halfway',
    _ => 'partial: its package is not wholly installed',
  },
  FeatureState.unread => 'could not read',
};

/// One feature: how it stands, who holds it, and the console line that changes it.
class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.machine, required this.kind, required this.feature, required this.changing});

  final Machine machine;
  final InstallationKind kind;
  final Feature feature;

  /// Whether a run changes the installation now, when this feature offers no change of its own.
  final bool changing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, colour, tone) = switch (feature.state) {
      FeatureState.installed => (Icons.check_circle_outline, scheme.primary, 'ok'),
      FeatureState.absent => (Icons.remove_circle_outline, scheme.outline, 'absent'),
      FeatureState.installing || FeatureState.removing => (Icons.sync, scheme.tertiary, 'waiting'),
      FeatureState.partial => (Icons.warning_amber_outlined, scheme.error, 'degraded'),
      FeatureState.unread => (Icons.help_outline, scheme.error, 'not answering'),
    };
    // A minimal installation changes no feature: the step to the full one comes first.
    final action = kind == InstallationKind.minimal || changing
        ? null
        : switch (feature.state) {
            FeatureState.installed => RemoveFeature(feature.name),
            FeatureState.absent => InstallFeature(feature.name),
            FeatureState.partial =>
              feature.stopped == 'removing' ? RemoveFeature(feature.name) : InstallFeature(feature.name),
            FeatureState.installing || FeatureState.removing || FeatureState.unread => null,
          };
    return LeafListRow(
      key: ValueKey<String>('feature ${feature.name}'),
      leading: Icon(icon, size: Sizes.mark, color: colour),
      title: featureTitle(feature.name),
      titleKey: const Key('feature'),
      state: _stateWords(feature),
      toneWords: tone,
      subtitleMaxLines: null,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (feature.state == FeatureState.unread && feature.reason != null)
            Text(feature.reason!, key: const Key('feature-unread-reason')),
          if (feature.holders.isNotEmpty) ...[
            Text(
              feature.holders.length == 1 ? 'Held by:' : 'Held by ${feature.holders.length}:',
              key: const Key('feature-holders'),
            ),
            for (final holder in feature.holders) Text(holder.words),
          ],
          if (action != null) _Command(line: consoleCommand(machine, action), id: 'feature-command ${feature.name}'),
        ],
      ),
    );
  }
}

/// A console line, selectable and whole.
class _Command extends StatelessWidget {
  const _Command({required this.line, required this.id});

  final String line;
  final String id;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.tight),
    child: SelectableText(
      line,
      key: ValueKey<String>(id),
      style: const TextStyle(fontFamily: 'monospace'),
    ),
  );
}
