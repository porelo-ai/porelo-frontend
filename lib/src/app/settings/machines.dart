import 'dart:convert';

import 'package:porelo_host/porelo_host.dart' show HostCardSsh, HostFilesRefused;

import '../machines.dart';
import 'link.dart';

/// The machines the interface watches and the homeservers it keeps forwarded.
class MachineSettings {
  /// Keeps the machines, saving through [_link].
  MachineSettings(this._link);

  final SettingsLink _link;

  /// The machines an earlier run was watching.
  Future<List<Machine>> machines() async {
    final stored = (await _link.read())['machines'];
    if (stored is! List) {
      // None stored is read whole too: nothing is set aside, and no mark of a notice can name what is.
      _setAside = const [];
      _olderMachines = false;
      _machinesRead = true;
      return const <Machine>[];
    }
    // One unusable entry is dropped and the rest are kept. A machine with no name cannot be told apart
    // from another, and losing every
    // other machine over it would be the worse answer. An entry with a kind is kept even without a
    // socket: a WSL distribution has none, and a kind this version does not know is not its to drop.
    // A second entry of a name already read is dropped too: every machine is told apart by its name,
    // and two of one would send one's calls through the other's way in.
    //
    // An entry whose host card does not read is set aside whole, kept in the file and said, never read as a machine:
    // it names a host this build will not reach, and losing it, or every other machine, would be worse.
    final machines = <Machine>[];
    final setAside = <Map<String, Object?>>[];
    var older = false;
    for (final each in stored) {
      if (each is! Map<String, Object?>) continue;
      final Machine machine;
      try {
        machine = Machine.fromStored(each);
      } on HostFilesRefused {
        setAside.add(each);
        continue;
      }
      // One with neither host nor socket is kept: its card names the missing field, which a silent drop could not.
      if (machine.name.isEmpty) continue;
      if (machines.any((kept) => kept.name == machine.name)) continue;
      // A card saved by an older build, with its uid, its return socket or an account's own daemon socket.
      final card = each['hostCard'];
      older |=
          card is Map &&
          (card.containsKey('uid') ||
              card.containsKey('return_socket') ||
              each['remoteSocket'] != machine.remoteSocket);
      machines.add(machine);
    }
    _setAside = List.unmodifiable(setAside);
    _olderMachines = older;
    _machinesRead = true;
    return machines;
  }

  /// Whether [machines] has read the stored machines, so [machinesSetAside] is whole.
  bool get machinesRead => _machinesRead;
  bool _machinesRead = false;

  List<Map<String, Object?>> _setAside = const [];
  bool _olderMachines = false;

  /// The names of stored machines whose host card did not read at the last [machines], kept in the file unread.
  List<String> get machinesSetAside => [
    for (final each in _setAside) each['name'] is String ? each['name'] as String : '(unnamed)',
  ];

  /// Whether the last [machines] read a card an older build saved, so the list is saved again in today's form.
  bool get olderMachines => _olderMachines;

  /// Remembers which machines to open next time.
  Future<void> rememberMachines(List<Machine> machines) async {
    final cards = <HostCardSsh>[];
    for (final machine in machines) {
      final card = machine.hostCard;
      if (card == null) continue;
      card.checkAgainst(cards);
      cards.add(card);
    }
    _machines = <Map<String, Object?>>[
      for (final machine in machines) machine.stored,
      // What did not read stays as it was, unless a machine of its name took its place.
      for (final each in _setAside)
        if (!machines.any((machine) => machine.name == each['name'])) each,
    ];
    _olderMachines = false;
    await _link.write();
  }

  List<Map<String, Object?>> _machines = const <Map<String, Object?>>[];

  /// Whether the store itself holds [machine] as it is: a file store says nothing of a write that failed.
  Future<bool> holdsMachine(Machine machine) async {
    final stored = (await _link.read())['machines'];
    // The entry as it is now, not an older one of the same name a failed write left in its place.
    final wanted = jsonEncode(machine.stored);
    return stored is List && stored.any((each) => each is Map && jsonEncode(each) == wanted);
  }

  /// The homeservers a person joined from this computer, kept forwarded while the window runs and
  /// raised again when it starts: each a machine, a project and the port its homeserver listens on.
  List<({String machine, String project, int port})> get homeservers => List.unmodifiable(_homeservers);

  /// Remembers [machine]'s homeserver for [project] on [port], replacing what was kept for them.
  Future<void> rememberHomeserver(String machine, String project, int port) async {
    _homeservers = <({String machine, String project, int port})>[
      for (final each in _homeservers)
        if (each.machine != machine || each.project != project) each,
      (machine: machine, project: project, port: port),
    ];
    await _link.write();
  }

  List<({String machine, String project, int port})> _homeservers =
      const <({String machine, String project, int port})>[];

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    final homeservers = stored['homeservers'];
    if (homeservers is List) {
      _homeservers = <({String machine, String project, int port})>[
        for (final each in homeservers.whereType<Map<String, dynamic>>())
          if (each['machine'] is String && each['project'] is String && each['port'] is int)
            (machine: each['machine'] as String, project: each['project'] as String, port: each['port'] as int),
      ];
    }
    final machines = stored['machines'];
    if (machines is List) {
      _machines = machines.whereType<Map<String, Object?>>().toList();
    }
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'machines': _machines,
    'homeservers': <Map<String, Object?>>[
      for (final each in _homeservers)
        <String, Object?>{'machine': each.machine, 'project': each.project, 'port': each.port},
    ],
  };
}
