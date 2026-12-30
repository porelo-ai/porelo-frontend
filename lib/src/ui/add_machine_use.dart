import 'package:material_ui/material_ui.dart';

import '../app/add_machine.dart';

/// Who works on the machine decides what of it is changed.
/// The step *Its use*: [bringBack] says how a server that was lost comes back, for an organization's.
List<Widget> usePage(BuildContext context, AddMachine adding, {Widget? bringBack}) {
  final small = Theme.of(context).textTheme.bodySmall;
  final organization = adding.organization;
  return <Widget>[
    Text('This decides what Porelo changes on the machine besides installing itself.', style: small),
    RadioGroup<MachineUse>(
      groupValue: adding.use,
      onChanged: (chosen) => adding.use = chosen ?? adding.use,
      child: Column(
        children: <Widget>[
          _use(
            MachineUse.workedOn,
            'Somebody works on it',
            'Its SSH settings, its firewall and its name stay as they are.',
          ),
          _use(
            MachineUse.ownServer,
            'It is a server for my work with Porelo',
            'Its firewall is closed but for SSH, and only keys can log in, no passwords.',
          ),
          _use(
            MachineUse.organization,
            'It is a server for several people of an organization',
            'The same, and the organization says who works there.',
          ),
        ],
      ),
    ),
    if (adding.asksForPeople)
      // Another machine of the organization fills in its own number.
      KeyedSubtree(
        key: Key('people-of ${adding.organizationMachine}'),
        child: TextFormField(
          key: const Key('machine-people'),
          initialValue: adding.peopleTyped,
          keyboardType: TextInputType.number,
          onChanged: (value) => adding.peopleTyped = value,
          decoration: const InputDecoration(
            labelText: 'How many people work on it',
            helperText: 'The machine’s memory is shared out by this number, so that nobody takes it all.',
            border: OutlineInputBorder(),
          ),
        ),
      ),
    if (adding.use == MachineUse.ownServer)
      Text(
        'It cannot join an organization later: for that, Porelo is taken off and the server is set up anew.',
        style: small,
      ),
    if (adding.isForAnOrganization && organization != null) ...<Widget>[
      InputDecorator(
        decoration: const InputDecoration(labelText: 'Organization', border: OutlineInputBorder()),
        child: Text(organization.name, key: const Key('machine-organization')),
      ),
      if (organization.machines.isNotEmpty)
        DropdownButtonFormField<String>(
          key: const Key('machine-of-organization'),
          initialValue: adding.organizationMachine,
          onChanged: (chosen) => adding.organizationMachine = chosen,
          items: <DropdownMenuItem<String>>[
            for (final each in organization.machines) DropdownMenuItem<String>(value: each, child: Text(each)),
          ],
          decoration: const InputDecoration(
            labelText: 'Which of its machines this is',
            helperText: 'The machines the organization lists, of which you are Machine Admin.',
            border: OutlineInputBorder(),
          ),
        ),
      ?bringBack,
    ],
  ];
}

Widget _use(MachineUse use, String title, String words) => RadioListTile<MachineUse>(
  key: Key('machine-use ${use.name}'),
  contentPadding: EdgeInsets.zero,
  value: use,
  title: Text(title),
  subtitle: Text(words),
);
