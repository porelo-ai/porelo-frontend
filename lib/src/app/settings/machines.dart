import 'dart:convert';

import 'package:porelo_host/porelo_host.dart' show HostCardSsh, HostFilesRefused;

import '../machines.dart';
import 'link.dart';

/// Whether [port] may be a person's own Matrix port: never a system one.
bool isMatrixPort(int port) => port >= 1024 && port <= 65535;

/// The machines the interface watches and the homeservers it keeps forwarded.
class MachineSettings {
  /// Keeps the machines, saving through [_link].
  MachineSettings(this._link);

  final SettingsLink _link;

  /// The machines an earlier run was watching.
  Future<List<Machine>> machines() async {
    final file = await _link.read();
    _unknownVersion = _versionNotRead(file);
    if (_unknownVersion != null) {
      // A list a later version wrote is not this version's to read: read as this one's and saved back, it would lose
      // what that version keeps in it. It is left as it is, and only this computer's own machine is shown.
      _setAside = const [];
      _olderMachines = false;
      _machinesRead = true;
      return const <Machine>[];
    }
    final stored = file['machines'];
    // The list as the file holds it now, so a save before the next remember writes it back unchanged: the file may have
    // changed since it was loaded, from a list this window did not read to one it reads.
    _machines = stored is List ? stored.whereType<Map<String, Object?>>().toList() : const <Map<String, Object?>>[];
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

  /// The stored list's version as the file writes it, when it is not the one this window reads, else null: such a
  /// list is neither read nor written.
  String? get machinesOfUnknownVersion => _unknownVersion;
  String? _unknownVersion;

  /// The file's machinesVersion as it writes it when this window does not read that version, else null. Absent, or
  /// the number 1 in any form JSON writes it (1, 1.0, 1e0), is the version this window reads.
  static String? _versionNotRead(Map<String, Object?> file) {
    if (!file.containsKey('machinesVersion')) return null;
    final version = file['machinesVersion'];
    return version is num && version == 1 ? null : jsonEncode(version);
  }

  /// Whether the last [machines] read a card an older build saved, so the list is saved again in today's form.
  bool get olderMachines => _olderMachines;

  /// Remembers which machines to open next time.
  Future<void> rememberMachines(List<Machine> machines) async {
    // A list of another version stays as it is: nothing about machines is saved over it.
    if (_unknownVersion != null) return;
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

  /// The homeservers of the machines whose chats were opened from this computer, kept forwarded while the window runs
  /// and raised again when it starts: each a machine and the person's Matrix port there, one for each machine.
  List<({String machine, int port, int? here})> get homeservers => List.unmodifiable(_homeservers);

  /// Remembers [machine]'s homeserver on [port], replacing what was kept for it.
  Future<void> rememberHomeserver(String machine, int port, {int? here}) async {
    final local = here ?? _homeservers.where((each) => each.machine == machine).firstOrNull?.here;
    if (here == null && _homeservers.contains((machine: machine, port: port, here: local))) return;
    final before = _homeservers;
    final kept = _homeservers = <({String machine, int port, int? here})>[
      for (final each in _homeservers)
        if (each.machine != machine) each,
      (machine: machine, port: port, here: local),
    ];
    await _link.write();
    if (here != null) {
      // A file store may leave an unsuccessful write unsaid for ordinary preferences. A client's address must survive
      // a restart: do not hand it out as kept until the store itself says it was saved.
      final saved = await _link.read();
      final ports = saved['matrixPorts'];
      final locals = saved['matrixLocalPorts'];
      if (ports is! Map || ports[machine] != port || locals is! Map || locals[machine] != here) {
        // Not kept here either, unless changed since: a later call must not find it and take it for saved.
        if (identical(_homeservers, kept)) _homeservers = before;
        throw StateError('The homeserver local address could not be saved.');
      }
    }
  }

  /// Forgets [machine]'s homeserver.
  Future<void> forgetHomeserver(String machine) async {
    if (!_homeservers.any((each) => each.machine == machine)) return;
    _homeservers = [
      for (final each in _homeservers)
        if (each.machine != machine) each,
    ];
    await _link.write();
  }

  List<({String machine, int port, int? here})> _homeservers = const [];

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    final ports = stored['matrixPorts'];
    final local = stored['matrixLocalPorts'];
    _homeservers = <({String machine, int port, int? here})>[
      if (ports is Map)
        for (final MapEntry(key: machine, value: port) in ports.entries)
          if (machine is String && port is int && isMatrixPort(port))
            (
              machine: machine,
              port: port,
              here: local is Map && local[machine] is int && isMatrixPort(local[machine] as int)
                  ? local[machine] as int
                  : null,
            ),
    ];
    _unknownVersion = _versionNotRead(stored);
    final machines = stored['machines'];
    if (_unknownVersion == null && machines is List) {
      _machines = machines.whereType<Map<String, Object?>>().toList();
    }
  }

  /// What this part adds to the settings file.
  /// Without the machines while the file's list is of another version, so the write keeps the file's own.
  Map<String, Object?> get known => <String, Object?>{
    if (_unknownVersion == null) 'machines': _machines,
    'matrixPorts': <String, int>{for (final each in _homeservers) each.machine: each.port},
    'matrixLocalPorts': <String, int>{for (final each in _homeservers) each.machine: ?each.here},
  };
}
