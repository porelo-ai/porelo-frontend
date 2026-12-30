import 'package:material_ui/material_ui.dart';

import '../app/add_machine.dart';
import '../app/porelo_setup.dart' show poreloAgents;
import '../app/wanted_parts.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// The step *What it gets*: the agents, and the parts this machine can have.
List<Widget> getsPage(BuildContext context, AddMachine adding) {
  final theme = Theme.of(context).textTheme;
  final organization = adding.isForAnOrganization;
  final parts = adding.wantedParts;
  return <Widget>[
    Text(
      organization
          ? 'Porelo itself is always installed. Each of the parts can be added or taken out again later.'
          : 'Porelo itself is always installed. Everything here can be added or taken out again later.',
      style: theme.bodySmall,
    ),
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('The agents', style: theme.labelLarge),
        const SizedBox(height: Space.small),
        for (final (index, agent) in poreloAgents.indexed)
          _tick(
            Key('setup-agent ${agent.package}'),
            agent.name,
            organization
                ? 'Works on the tasks of the projects that choose it.'
                : index == 0
                ? 'Works on your tasks. At least one agent is needed.'
                : 'Another agent. You need an account with its provider.',
            on: adding.wantedAgents.contains(agent.package),
            onChanged: organization ? null : (wanted) => adding.wantAgent(agent.package, wanted: wanted),
          ),
        if (organization)
          Text(
            'An organization’s server gets every agent; each project chooses among them.',
            key: const Key('setup-every-agent'),
            style: theme.bodySmall,
          ),
      ],
    ),
    Folded(
      what: 'more parts',
      foldKey: const Key('setup-more-parts'),
      opens: organization || adding.system?.id != 'ubuntu',
      child: Column(
        children: <Widget>[
          for (final part in WantedPart.values)
            _tick(
              Key('setup-part ${part.name}'),
              part.title,
              part.whyNot(adding.system) ?? _words(part, people: organization ? null : adding.people),
              on: parts.contains(part),
              onChanged: part.whyNot(adding.system) == null ? (wanted) => adding.want(part, wanted: wanted) : null,
            ),
        ],
      ),
    ),
  ];
}

String _words(WantedPart part, {required int? people}) =>
    (people ?? 1) > 1 && (part == WantedPart.chat || part == WantedPart.forge)
    ? '${part.words} Without an organization only the first person, who sets the server up, can use it.'
    : part.words;

Widget _tick(Key key, String title, String words, {required bool on, required ValueChanged<bool>? onChanged}) =>
    CheckboxListTile(
      key: key,
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(title),
      subtitle: Text(words),
      value: on,
      onChanged: onChanged == null ? null : (yes) => onChanged(yes ?? false),
    );
