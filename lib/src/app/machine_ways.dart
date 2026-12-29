import 'dart:convert';

import 'installation_run.dart' show StartEntry;
import 'machines.dart';
import 'organization_source.dart' show OrganizationView;
import 'root_way.dart';
import 'settings.dart';
import 'ssh_console.dart' show rootConsoleOffered;

/// The way to root on [machine] from this window, or why there is none, by what setting it up kept in [settings] and
/// what the organization in [view] says of this person.
({RootWay? way, String? why}) rootWayOf(Machine machine, Settings settings, OrganizationView? view) => RootWay.to(
  machine,
  record: machine.kind == 'host' ? settings.hostUp(machine.hostProject) : null,
  rootOffered: rootConsoleOffered(machine, view),
);

/// Why no further user can be added to [machine] from here, or null.
String? whyNoFurtherUser(Machine machine, Settings settings, OrganizationView? view) {
  if (machine.hostCard != null) return 'its accounts are those of the organization’s people: add the person there';
  final (:way, :why) = rootWayOf(machine, settings, view);
  if (way == null) return why;
  return machine.isLima || !machine.needsATunnel && machine.kind != 'host'
      ? 'this window reaches another account only over ssh, and it does not reach this machine that way'
      : null;
}

/// Why the encrypted drive cannot be set up on [machine] from here, or null.
String? whyNoDrive(Machine machine) =>
    machine.kind.isEmpty && machine.needsATunnel && !machine.isLima && !machine.host.startsWith('-')
    ? null
    : 'this window sets it up only on a machine it reaches with your own ssh login';

/// The account this window is logged in as on [machine], asked there; null where it does not say, and for a socket
/// somebody else forwards: asked, this computer would answer in its place.
Future<String?> accountOn(Machine machine, {StartEntry? start}) async {
  if (machine.kind != 'wsl' && !machine.needsATunnel && !machine.isThisComputer) return null;
  final ended = await RootWay.asItsLogin(machine).run(const ['id', '-un'], most: 4096, start: start);
  final said = utf8.decode(ended.printed, allowMalformed: true).trim().split('\n').last.trim();
  return ended.code == 0 && Settings.isUserName(said) ? said : null;
}

/// The machines of [machines] that are the computer [machine] is and are watched there as [account], each asked itself.
Future<List<Machine>> rowsOfAccount(Machines machines, Machine machine, String account, {StartEntry? start}) async {
  final candidates = rowsOfComputer(machines, machine);
  final accounts = await Future.wait([for (final each in candidates) accountOn(each, start: start)]);
  return [
    for (final (index, each) in candidates.indexed)
      if (accounts[index] == account) each,
  ];
}

/// The machines of [machines] that are the computer [machine] is, whatever account they are watched as.
List<Machine> rowsOfComputer(Machines machines, Machine machine) => [
  for (final each in machines.all)
    if (each == machine || _sameComputer(machines, machine, each)) each,
];

bool _sameComputer(Machines machines, Machine one, Machine other) {
  if (machines.sameNodeAs(one).contains(other)) return true;
  if (one.kind == 'host' && other.kind == 'host') {
    return one.hostProject.isNotEmpty && one.hostProject == other.hostProject ||
        one.hostCard != null && one.hostCard!.name == other.hostCard?.name;
  }
  String address(Machine each) {
    if (each.isLima || !each.needsATunnel) return '';
    final host = each.host.split('@').last;
    return machines.setup.addressWrittenFor(host) ?? host;
  }

  return address(one).isNotEmpty && address(one) == address(other);
}

/// Which machine [machine] is, in one line; [address] is where it answers and [organization] whose server it is.
String whichMachine(Machine machine, {String address = '', String? organization}) => [
  machine.name,
  if (machine.isLima)
    'the VM on this Mac'
  else if (machine.kind == 'wsl')
    'a WSL distribution on this computer'
  else if (machine.isThisComputer)
    'this computer'
  else if (address.isNotEmpty)
    address
  else if (machine.host.isNotEmpty)
    machine.host,
  if (organization != null) 'a server for the people of $organization',
].join(', ');
