import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;

import 'porelo_setup.dart' show poreloAgents;

/// What a machine can get besides Porelo and its agents.
enum WantedPart {
  /// The message filter.
  filter('Message filter', 'Screens messages from outside before they reach an agent.'),

  /// A Matrix homeserver.
  chat('Chat', 'A Matrix homeserver, for the people and agents of this machine.'),

  /// A forge of the machine's own.
  forge('Forge', 'Keeps repositories and runs builds here. Takes memory and processors.'),

  /// KVM and a pool of VMs.
  vms('VMs in builds', 'KVM and a pool of VMs. Needs the forge.'),

  /// The gVisor runtime.
  gvisor('gVisor', 'A kernel of its own for tasks of projects that ask for it.');

  const WantedPart(this.title, this.words);

  /// What it is called.
  final String title;

  /// What it is for.
  final String words;

  /// Why it cannot be had on [system], or null. A system that is not known has only what every system has.
  String? whyNot(OperatingSystem? system) {
    if (this == filter) return null;
    if (system == null) return 'Not possible here: what this machine runs is not known.';
    final here = 'this machine runs ${system.name}';
    if (this == gvisor) {
      if (!const {'ubuntu', 'debian', 'fedora'}.contains(system.id)) {
        return 'Not possible here: it needs Ubuntu, Debian or Fedora, and $here.';
      }
    } else if (system.id != 'ubuntu' || system.version != '26.04') {
      return 'Not possible here: it needs Ubuntu 26.04, and $here.';
    }
    if ((this == gvisor || this == vms) && !const {'x86_64', 'amd64'}.contains(system.processor)) {
      return 'Not possible here: it needs an x86-64 processor, and this machine has ${system.processor}.';
    }
    return null;
  }
}

/// The agents and parts a person wants on a machine. What the machine cannot have is never among them, whatever was
/// ticked before its system was known.
class WantedParts {
  final Set<String> _agents = <String>{};
  final Map<WantedPart, bool> _said = <WantedPart, bool>{};

  /// The packages of the agents wanted, in the order they are offered. None is chosen in advance.
  List<String> get agents => [
    for (final each in poreloAgents)
      if (_agents.contains(each.package)) each.package,
  ];

  /// Says whether the agent of [package] is wanted. One this window does not offer is refused.
  void wantAgent(String package, {required bool wanted}) {
    if (!poreloAgents.any((each) => each.package == package)) {
      throw ArgumentError.value(package, 'package', 'is no agent of Porelo');
    }
    wanted ? _agents.add(package) : _agents.remove(package);
  }

  /// What was said of the parts, by their names, to be kept.
  Map<String, bool> get saidOfParts => {for (final MapEntry(:key, :value) in _said.entries) key.name: value};

  /// Says whether [part] is wanted. VMs bring the forge they need, and go with it.
  void want(WantedPart part, {required bool wanted}) {
    _said[part] = wanted;
    if (part == WantedPart.vms && wanted) _said[WantedPart.forge] = true;
    if (part == WantedPart.forge && !wanted) _said[WantedPart.vms] = false;
  }

  /// The parts that are installed on [system], in the order they are offered. Until the person says otherwise that is
  /// the message filter, and for an [organization] the chat.
  List<WantedPart> on(OperatingSystem? system, {required bool organization}) => [
    for (final part in WantedPart.values)
      if (part.whyNot(system) == null &&
          (_said[part] ?? (part == WantedPart.filter || organization && part == WantedPart.chat)))
        part,
  ];
}
