import 'package:flutter/foundation.dart';
import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;

import 'machines.dart' show Machine;
import 'porelo_setup.dart' show poreloAgents;
import 'wanted_parts.dart';

/// Where a machine is that is added.
enum MachinePlace {
  /// In a VM or a WSL distribution of this computer.
  here,

  /// This Linux computer itself.
  thisLinux,

  /// Reached over SSH.
  overSsh,

  /// Connected by another program, which leaves its socket on this computer.
  forwarded,
}

/// Who works on a machine, which decides what of it is changed.
enum MachineUse {
  /// Somebody works on it: its SSH settings, its firewall and its name stay.
  workedOn,

  /// A server for one person's work with Porelo.
  ownServer,

  /// A server for several people of an organization.
  organization,
}

/// One step of adding a machine.
enum AddStep {
  /// Where the machine is.
  where('Where'),

  /// The VM on this computer.
  vm('The VM'),

  /// What the window found on the machine.
  machine('The machine'),

  /// Who works on it.
  use('Its use'),

  /// What is installed besides Porelo.
  gets('What it gets'),

  /// Root's login, handed to the card of a Machine Admin.
  login('Its login'),

  /// Everything once more before anything is changed.
  review('Check and start'),

  /// The installation.
  install('Install'),

  /// The forge token an organization's server gets last.
  token('Forge token');

  const AddStep(this.title);

  /// What the step is called at its mark.
  final String title;
}

/// The organization whose machines the person may set up from this computer.
class OrganizationHere {
  /// Constructor taking its name, the machines that can be set up now, and otherwise why there are none.
  const OrganizationHere({required this.name, this.machines = const <String>[], this.whyNone});

  /// What it is called.
  final String name;

  /// Its machines the person is Machine Admin of and that are not set up yet or do not answer.
  final List<String> machines;

  /// Why none can be set up, where [machines] is empty.
  final String? whyNone;
}

/// What a person answered so far about the machine they add, and the steps that follow from it.
class AddMachine extends ChangeNotifier {
  /// Constructor taking where the machine is unless the person says otherwise, and the names the list of machines has
  /// already.
  AddMachine({
    this._place = MachinePlace.overSsh,
    this.taken = const <String>[],
    this.withoutPorelo = const <String>[],
    this.setAside = const <String>[],
  }) {
    _name = _firstFreeName();
  }

  /// The names on the list of machines.
  final Iterable<String> taken;

  /// The names there of this computer's entries that Porelo is still to be set up for: only this computer takes one.
  final Iterable<String> withoutPorelo;

  /// The names of saved machines that cannot be read and so are on no list.
  final Iterable<String> setAside;

  late String _name;

  /// What the machine is called in this window; *Porelo*, or the next one free, until the person says otherwise.
  String get name => _name;

  set name(String value) {
    final trimmed = value.trim();
    if (trimmed == _name) return;
    _name = trimmed;
    notifyListeners();
  }

  /// Why the name cannot be taken, or null.
  String? get whyNotName => _name.isEmpty
      ? 'Type a name.'
      : switch (_holderAmong(_listed, _name)) {
          null => whyNotBeside(setAside, _name),
          final holder => 'A machine called $holder is on the list already.',
        };

  /// Why no new machine is called [name] beside the saved machines called [setAside], which cannot be read, or null.
  static String? whyNotBeside(Iterable<String> setAside, String name) => switch (_holderAmong(setAside, name)) {
    null => null,
    final holder => 'A saved machine called $holder cannot be read. Choose another name.',
  };

  Iterable<String> get _listed => [
    ...taken,
    if (_place == MachinePlace.overSsh || _place == MachinePlace.forwarded) ...withoutPorelo,
  ];

  static String? _holderAmong(Iterable<String> names, String name) =>
      names.where((each) => Machine.isOneName(each, name)).firstOrNull;

  String _firstFreeName() {
    var name = 'Porelo';
    for (var next = 2; _holderAmong([..._listed, ...setAside], name) != null; next++) {
      name = 'Porelo $next';
    }
    return name;
  }

  MachinePlace _place;
  MachineUse _use = MachineUse.ownServer;
  bool _runsPorelo = false;
  String _address = '';
  String _login = '';
  String _socket = '';

  /// Where the machine is.
  MachinePlace get place => _place;

  set place(MachinePlace value) {
    if (value == _place) return;
    _place = value;
    // Found on another machine.
    _runsPorelo = false;
    _system = null;
    notifyListeners();
  }

  /// Who works on it.
  MachineUse get use => _use;

  set use(MachineUse value) {
    if (value == _use) return;
    _use = value;
    notifyListeners();
  }

  /// Whether several people of an organization work on it: only a server reached over SSH is one of theirs.
  bool get isForAnOrganization => _place == MachinePlace.overSsh && _use == MachineUse.organization;

  /// Whether its firewall is closed but for SSH and only keys log in: on a server of one person's own alone. On an
  /// organization's server `up` does that, and where somebody works nobody does.
  bool get closesTheServer => _place == MachinePlace.overSsh && _use == MachineUse.ownServer;

  /// Whether the memory is shared among a number of people, which the person is asked for: on a server with Ubuntu 26.04.
  bool get asksForPeople =>
      _place == MachinePlace.overSsh &&
      _use != MachineUse.workedOn &&
      _system?.id == 'ubuntu' &&
      _system?.version == '26.04';

  /// The number of people until another is typed.
  static const onePerson = '1';

  String _people = onePerson;

  /// How many people work on it, as typed.
  String get peopleTyped => _people;

  set peopleTyped(String value) {
    _people = value.trim();
    notifyListeners();
  }

  /// How many people work on it, or null where that is not asked or not a number that can be used.
  int? get people => asksForPeople && _isANumberOfPeople ? int.parse(_people) : null;

  bool get _isANumberOfPeople => RegExp(r'^[1-9][0-9]{0,3}$').hasMatch(_people);

  /// The organization this computer verified, or null where there is none.
  OrganizationHere? get organization => _organization;
  OrganizationHere? _organization;

  set organization(OrganizationHere? value) {
    _organization = value;
    notifyListeners();
  }

  String? _organizationMachine;

  /// Which of the organization's machines this is; never one that cannot be set up any more.
  String? get organizationMachine =>
      (_organization?.machines.contains(_organizationMachine) ?? false) ? _organizationMachine : null;

  set organizationMachine(String? value) {
    _organizationMachine = value;
    notifyListeners();
  }

  /// Why the step *Its use* cannot be left yet, or null.
  String? get whyNotUse {
    if (_use == MachineUse.organization) {
      final organization = _organization;
      if (organization == null) return 'This computer knows no organization whose Machine Admin you are.';
      if (organization.machines.isEmpty) {
        return organization.whyNone ??
            'You are Machine Admin of no machine of ${organization.name} that can be set up.';
      }
      if (organizationMachine == null) return 'Choose which of its machines this is.';
      if (!asksForPeople) {
        return 'A server for an organization needs Ubuntu 26.04, and this machine runs ${_system?.name ?? 'a system that is not known'}.';
      }
    }
    return asksForPeople && !_isANumberOfPeople ? 'Give the number of people, 1 or more.' : null;
  }

  /// What the machine runs, or null while that is not known.
  OperatingSystem? get system => _system;
  OperatingSystem? _system;

  set system(OperatingSystem? value) {
    _system = value;
    notifyListeners();
  }

  final _wanted = WantedParts();

  /// The packages of the agents wanted; on an organization's server every one, which is set up there whatever is ticked.
  List<String> get wantedAgents =>
      isForAnOrganization ? [for (final agent in poreloAgents) agent.package] : _wanted.agents;

  /// The parts that are installed besides, as the machine can have them.
  List<WantedPart> get wantedParts => _wanted.on(_system, organization: isForAnOrganization);

  /// Says whether the agent of [package] is wanted.
  void wantAgent(String package, {required bool wanted}) {
    _wanted.wantAgent(package, wanted: wanted);
    notifyListeners();
  }

  /// Says whether [part] is wanted.
  void want(WantedPart part, {required bool wanted}) {
    _wanted.want(part, wanted: wanted);
    notifyListeners();
  }

  /// The answers as they are kept for going on with a setup that was left: never a password, a passphrase or a token,
  /// and never what a machine said, which is asked anew.
  Map<String, Object?> get kept => {
    'place': _place.name,
    'name': _name,
    // The name `HidesAddresses` looks for.
    'host': _address,
    'login': _login,
    if (_socket.isNotEmpty) 'socket': _socket,
    'use': _use.name,
    'people': _people,
    'organizationMachine': ?_organizationMachine,
    'agents': _wanted.agents,
    'parts': _wanted.saidOfParts,
    if (setupRun case final run?) ...{'run': run.name, 'runFor': run.forWhat},
    if (partsRun case final run?) ...{'partsRun': run.name, 'partsRunFor': run.forWhat},
  };

  /// Takes answers that were [kept]; what is no such answer is left out, and refused later as if it was never given.
  void takeKept(Map<String, Object?> kept) {
    _place = MachinePlace.values.asNameMap()[kept['place']] ?? _place;
    _use = MachineUse.values.asNameMap()[kept['use']] ?? _use;
    if (kept['name'] case final String name when name.isNotEmpty) _name = name;
    if (kept['host'] case final String address) _address = address;
    if (kept['login'] case final String login) _login = login;
    if (kept['socket'] case final String socket) _socket = socket;
    if (kept['people'] case final String people) _people = people;
    if (kept['organizationMachine'] case final String machine) _organizationMachine = machine;
    if (kept['agents'] case final List<Object?> agents) {
      for (final each in poreloAgents) {
        _wanted.wantAgent(each.package, wanted: agents.contains(each.package));
      }
    }
    if (kept['parts'] case final Map<Object?, Object?> parts) {
      for (final part in WantedPart.values) {
        if (parts[part.name] case final bool wanted) _wanted.want(part, wanted: wanted);
      }
    }
    if ((kept['run'], kept['runFor']) case (final String name, final String forWhat)) {
      setupRun = (name: name, forWhat: forWhat);
    }
    if ((kept['partsRun'], kept['partsRunFor']) case (final String name, final String forWhat)) {
      partsRun = (name: name, forWhat: forWhat);
    }
    _runsPorelo = false;
    _system = null;
    notifyListeners();
  }

  /// The run of the setup script that was started, and the machine and options it was started for; null before one.
  ({String name, String forWhat})? setupRun;

  /// Keeps the answers now, before a run starts; null keeps nothing.
  Future<void> Function()? keep;

  /// Keeps that the run called [name] is started [forWhat].
  Future<void> startsRun(String name, {required String forWhat}) async {
    setupRun = (name: name, forWhat: forWhat);
    await keep?.call();
  }

  /// The run left that was started [forWhat], or null: with another machine, login or choice a new one starts.
  String? runLeftFor(String forWhat) => setupRun?.forWhat == forWhat ? setupRun!.name : null;

  /// The run that installs the parts, and the machine and parts it was started for; null before one and once it ended.
  ({String name, String forWhat})? partsRun;

  /// Keeps that the parts' run called [name] goes on [forWhat], or with null that it ended.
  Future<void> keepsPartsRun(String? name, {required String forWhat}) async {
    partsRun = name == null ? null : (name: name, forWhat: forWhat);
    await keep?.call();
  }

  /// The parts' run left that was started [forWhat], or null.
  String? partsRunLeftFor(String forWhat) => partsRun?.forWhat == forWhat ? partsRun!.name : null;

  /// Why the step *What it gets* cannot be left yet, or null.
  String? get whyNotGets => wantedAgents.isEmpty ? 'Choose at least one agent.' : null;

  /// Whether Porelo was found running on the machine, so nothing is installed there.
  bool get runsPorelo => _runsPorelo;

  set runsPorelo(bool value) {
    if (value == _runsPorelo) return;
    _runsPorelo = value;
    notifyListeners();
  }

  /// Its address, or a name from the person's SSH settings.
  String get address => _address;

  set address(String value) => _reachedBy(value.trim(), _login);

  /// The person's account there.
  String get login => _login;

  set login(String value) => _reachedBy(_address, value.trim());

  /// The socket another program leaves on this computer.
  String get socket => _socket;

  set socket(String value) {
    final trimmed = value.trim();
    if (trimmed == _socket) return;
    _socket = trimmed;
    notifyListeners();
  }

  void _reachedBy(String address, String login) {
    if (address == _address && login == _login) return;
    _address = address;
    _login = login;
    // Found on another machine, or for another account.
    _runsPorelo = false;
    _system = null;
    notifyListeners();
  }

  /// The steps, in their order, as the answers stand.
  List<AddStep> get steps => switch (_place) {
    MachinePlace.here => const [AddStep.where, AddStep.vm, AddStep.gets, AddStep.review, AddStep.install],
    // Behind a socket there is a Porelo already, and no way to install one.
    MachinePlace.forwarded => const [AddStep.where, AddStep.machine],
    _ when _runsPorelo => const [AddStep.where, AddStep.machine],
    // A person works on it, so its use is not asked.
    MachinePlace.thisLinux => const [AddStep.where, AddStep.machine, AddStep.gets, AddStep.review, AddStep.install],
    MachinePlace.overSsh => [
      AddStep.where,
      AddStep.machine,
      AddStep.use,
      AddStep.gets,
      if (_use == MachineUse.organization) AddStep.login,
      AddStep.review,
      AddStep.install,
      if (_use == MachineUse.organization) AddStep.token,
    ],
  };

  // Neither begins with a dash, or ssh would take it for an option.
  static final _addresses = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]*$');
  static final _logins = RegExp(r'^[A-Za-z_][A-Za-z0-9._-]*$');

  /// Why the first step cannot be left yet, or null.
  String? get whyNotWhere {
    if (_place == MachinePlace.forwarded) {
      return _socket.startsWith('/') ? null : 'Give the whole path of the forwarded socket, beginning with /.';
    }
    if (_place != MachinePlace.overSsh) return null;
    if (_address.isEmpty) return "Give the machine's address.";
    if (!_addresses.hasMatch(_address)) return 'An address is a name or an IP address, without a login or spaces.';
    if (_login.isEmpty) return 'Give your login there.';
    if (!_logins.hasMatch(_login)) return 'A login has letters, digits, dots, _ and -, and begins with a letter or _.';
    return null;
  }
}
