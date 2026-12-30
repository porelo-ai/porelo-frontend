import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/egress.dart';
import '../app/shown_address.dart' show saidShown, withoutAddressSecrets;
import '../app/shown_text.dart' show lineWhole;
import 'image_settings_view.dart' show removedWords;
import 'panes.dart';
import 'reading.dart';
import 'start_work_view.dart' show StartAgentChoice;
import 'told_parts.dart';
import 'tokens.dart';

/// An address or a path stands whole: a cut one reads as another.
String _whole(String said) => lineWhole(withoutAddressSecrets(said));

/// What a project's work may reach, and where each address came from. **Shown, never changed here**: the project's
/// repository holds its project.yml, the one place it is changed.
class EgressView extends StatelessWidget {
  /// Constructor taking the egress.
  const EgressView({required this.egress, required this.onClose, super.key});

  /// What the project may reach.
  final Egress egress;

  /// Closes the view.
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final project = egress.project?.name ?? '';
    final repository = egress.repository;
    final subject = _whole(repository == null || repository == project ? project : '$project · $repository');
    final agent = egress.agents.where((each) => each.name == egress.agent).firstOrNull;
    final agentName = agent == null ? 'the agent' : saidShown(agent.label);
    final here = repository == null ? 'this project' : 'this repository';
    bool isAgents(EgressHost each) => each.origin.startsWith('agent ') || each.origin.startsWith('provider ');
    final agents = [
      for (final each in egress.reachable)
        if (isAgents(each)) each,
    ];
    final others = [
      for (final each in egress.reachable)
        if (!isAgents(each)) each,
    ];

    return Column(
      children: <Widget>[
        PaneHeader(
          page: true,
          title: 'What $subject may reach',
          trailing: IconButton(icon: const Icon(Icons.close), tooltip: 'Close (Esc)', onPressed: onClose),
        ),
        if (egress.busy)
          Reading(words: egress.read ? null : 'Asking the machine what $subject may reach…', inset: true),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(Space.normal),
            children: <Widget>[
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: Sizes.toldParts),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (egress.problem case final problem?)
                        ToldWarning(
                          title: 'What $subject may reach is not known now',
                          children: [SelectableText(problem, key: const Key('egress-problem'))],
                        )
                      else
                        Text(
                          'An agent at work in $subject reaches these addresses on the internet and no others.',
                          style: text.bodyLarge,
                        ),
                      if (egress.agents.length > 1)
                        ToldPart(icon: Icons.smart_toy_outlined, title: 'Which agent', children: [_choice()]),
                      if (egress.read) ...[
                        if (agents.isNotEmpty)
                          ToldPart(
                            key: const Key('egress-agents-own'),
                            icon: Icons.key_outlined,
                            title: 'What $agentName itself needs',
                            children: [for (final each in agents) _address(context, each)],
                          ),
                        ToldPart(
                          key: const Key('egress-needs'),
                          icon: Icons.public,
                          title: 'What $here needs',
                          children: [
                            for (final each in others) _address(context, each),
                            if (others.isEmpty) const Text('Nothing beside that.'),
                          ],
                        ),
                        if (egress.removed.isNotEmpty)
                          ToldPart(
                            icon: Icons.remove_circle_outline,
                            title: 'What $here does without',
                            children: [for (final each in egress.removed) SelectableText(_whole(removedWords(each)))],
                          ),
                        if (egress.refused.isNotEmpty)
                          ToldPart(
                            key: const Key('egress-refused'),
                            icon: Icons.block,
                            title: 'What $agentName asks for and does not get',
                            children: [
                              for (final each in egress.refused)
                                SelectableText(_whole(each), key: const Key('refused-host')),
                              Text('It is refused on purpose. Nobody forgot it.', style: text.bodySmall),
                            ],
                          ),
                        const ToldPart(
                          icon: Icons.edit_outlined,
                          title: 'How to change it',
                          children: [
                            Text(
                              'In the project’s settings file or the repository’s own, never here. Work already '
                              'running keeps what it started with.',
                              key: Key('egress-where-changed'),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.normal),
                        const Divider(height: Sizes.divider),
                        ..._details(context),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _choice() => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: Sizes.egressAgent),
    child: DropdownButtonFormField<String>(
      key: ValueKey(('egress-agent', egress.agent)),
      initialValue: egress.agent,
      isExpanded: true,
      itemHeight: null,
      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
      selectedItemBuilder: (context) => <Widget>[
        for (final agent in egress.agents)
          Text(
            saidShown(agent.version.isEmpty ? agent.label : '${agent.label} · ${agent.version}'),
            overflow: TextOverflow.ellipsis,
          ),
      ],
      items: [
        for (final agent in egress.agents)
          DropdownMenuItem(
            value: agent.name,
            child: StartAgentChoice(agent: agent),
          ),
      ],
      onChanged: egress.chooseAgent,
    ),
  );

  Widget _address(BuildContext context, EgressHost each) {
    if (egress.addedByTheRepository(each)) {
      return SelectableText(
        '${_whole(each.host)}, named only here',
        key: ValueKey<String>('added ${each.host}'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }
    final set = each.origin.startsWith('set ') ? each.origin.substring(4) : null;
    final from = switch (each.origin) {
      _ when each.origin.startsWith('agent ') => '',
      final said when said.startsWith('provider ') => ', for its model service',
      'upstream' => ', where its code comes from',
      'project' => ', named by the project',
      _ when set != null => ', from ${saidShown(_setCalled(set))}',
      final said => ', from ${saidShown(said)}',
    };
    return SelectableText('${_whole(each.host)}$from');
  }

  /// What the set [name] is called, or its name where the machine gives it no other.
  String _setCalled(String name) {
    final label = egress.sets.where((known) => known.name == name).firstOrNull?.label ?? '';
    return label.trim().isEmpty ? name : label;
  }

  List<Widget> _details(BuildContext context) {
    final using = <String>{
      for (final host in egress.reachable)
        if (host.origin.startsWith('set ')) host.origin.substring(4),
    };
    final small = Theme.of(context).textTheme.bodySmall;
    return [
      ToldDetail(
        key: const Key('egress-sets'),
        title: 'The groups of addresses this machine knows (${egress.sets.length})',
        children: [
          Text(
            'A project names each group it wants. A group that a later version of Porelo brings reaches no project '
            'before somebody names it there.',
            key: const Key('why-no-open-ended-sets'),
            style: small,
          ),
          const SizedBox(height: Space.small),
          if (egress.sets.isEmpty) const Text('None is installed. That is a state, not a failure.'),
          if (egress.sets.isNotEmpty)
            ToldBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final set in egress.sets) ...[
                    SelectableText(
                      '${_whole('${set.label} (${set.name})')}${using.contains(set.name) ? ', in use here' : ''}',
                    ),
                    for (final domain in set.domains) SelectableText('  ${_whole(domain)}'),
                  ],
                ],
              ),
            ),
        ],
      ),
      ToldDetail(
        key: const Key('egress-where-read'),
        title: 'Where this is read from',
        children: [
          Text(
            'Each address with the word the machine has for its source. The first source that names an address is the '
            'one shown.',
            style: small,
          ),
          const SizedBox(height: Space.small),
          ToldBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final each in egress.reachable) SelectableText(_whole('${each.host}  (${each.origin})'))],
            ),
          ),
          const SizedBox(height: Space.small),
          Text(
            'It is changed under egress, in project.yml in the project’s repository or in a repository’s own '
            'porelo.yml. The machine takes the change at its next look.',
            style: small,
          ),
          if (egress.locations.isNotEmpty) ...[
            const SizedBox(height: Space.small),
            Text(
              'The groups are read from these folders. A group in an earlier one wins over one of the same name in a '
              'later one, so the same name can mean different addresses on two machines.',
              style: small,
            ),
            const SizedBox(height: Space.small),
            ToldBox(child: SelectableText(egress.locations.map(_whole).join('\n'))),
          ],
        ],
      ),
    ];
  }
}
