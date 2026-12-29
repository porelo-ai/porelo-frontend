import 'add_machine.dart';
import 'parts_there.dart' show featureOf;
import 'porelo_setup.dart' show poreloAgents;
import 'setup_options.dart';
import 'wanted_parts.dart';

/// What the person answered, once more, before anything is changed. On this computer Porelo runs in [vm], named with
/// where it is, and only what is [inside] changes.
List<({String label, String words})> reviewOf(
  AddMachine adding, {
  required String login,
  required String computer,
  String? vm,
  String inside = 'the VM',
}) {
  final organization = adding.isForAnOrganization ? adding.organization?.name : null;
  final people = adding.people;
  final account = switch ((adding.place, login)) {
    (MachinePlace.overSsh, 'root') => 'Tasks run as the account $accountForRoot, since none may run as root',
    _ => null,
  };
  return [
    (
      label: 'Machine',
      words: switch (adding.place) {
        MachinePlace.here => '${adding.name}, ${vm ?? 'a VM on $computer'}',
        MachinePlace.thisLinux => '${adding.name}, this computer itself',
        // An organization's server has the name the organization lists it by.
        _ =>
          '${adding.isForAnOrganization ? adding.organizationMachine ?? adding.name : adding.name}, ${adding.address}',
      },
    ),
    if (adding.place == MachinePlace.overSsh)
      (
        label: 'Its use',
        words: switch (adding.use) {
          MachineUse.workedOn => 'Somebody works on it',
          MachineUse.ownServer => [
            'A server for my work with Porelo',
            if (people != null) 'for ${_counted(people)}',
          ].join(', '),
          MachineUse.organization => 'A server for ${_counted(people ?? 1)} of ${organization ?? 'an organization'}',
        },
      ),
    (
      label: 'Installed',
      words: _listed([
        'Porelo',
        for (final agent in poreloAgents)
          if (adding.wantedAgents.contains(agent.package)) agent.name,
        for (final part in adding.wantedParts)
          switch (part) {
            WantedPart.filter => 'the message filter',
            WantedPart.chat => 'the chat',
            WantedPart.forge => 'the forge',
            WantedPart.vms => 'VMs for builds',
            WantedPart.gvisor => 'gVisor',
          },
      ]),
    ),
    // Left out by the person, so it is said and not only missing from the line above.
    if (!adding.wantedParts.contains(WantedPart.filter))
      (label: 'Left out', words: 'The message filter: messages from outside reach the agents unscreened'),
    if (account != null) (label: 'Account', words: account),
    switch (adding.place) {
      MachinePlace.here => (label: 'Stays as it is', words: 'Everything on $computer outside $inside'),
      _ when adding.isForAnOrganization => (
        label: 'Changed',
        words: 'Its name, its firewall and who may log in over SSH',
      ),
      _ when adding.closesTheServer => (label: 'Changed', words: 'Its firewall and how one logs in over SSH'),
      _ => (label: 'Stays as it is', words: 'Its SSH settings, its firewall and its name'),
    },
  ];
}

/// What runs as root on the machine after the setup script, in words, or null where nothing does: its lines are known
/// only there.
String? afterTheSetup(AddMachine adding) {
  if (adding.isForAnOrganization) return null;
  final people = adding.people;
  final parts = [
    for (final part in adding.wantedParts)
      if (featureOf(part) != null) part.title,
    if (people != null && people > 1) 'the sharing of its memory among $people people',
  ];
  if (parts.isEmpty) {
    return people == null ? null : 'After it, as root as well, Porelo sets the server up for one person.';
  }
  return 'After it, as root as well, Porelo sets up: ${_listed(parts)}.';
}

String _counted(int people) => people == 1 ? '1 person' : '$people people';

String _listed(List<String> words) =>
    words.length < 2 ? words.join() : '${words.take(words.length - 1).join(', ')} and ${words.last}';
