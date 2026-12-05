import 'link.dart';

/// Who the person is in each project's chat room.
class MessageSettings {
  /// Keeps the people, saving through [_link].
  MessageSettings(this._link);

  final SettingsLink _link;

  final _messagePeople = <String, Map<String, String>>{};

  static bool _isConversationName(String name) => name.trim().isNotEmpty && !name.contains('\x00');

  static bool _isMessagePerson(String person) => RegExp(r'^[a-z0-9._=\-]+$').hasMatch(person);

  /// The name this computer joined a machine's project room as, subject to its member list.
  String? messagePerson(String machine, String project) => _messagePeople[machine]?[project];

  /// Keeps only a confirmed person's name, or forgets a member the daemon no longer lists.
  Future<void> rememberMessagePerson(String machine, String project, String? person) async {
    if (!_isConversationName(machine) ||
        !_isConversationName(project) ||
        (person != null && !_isMessagePerson(person))) {
      throw ArgumentError('A machine, project, and valid chat name are required.');
    }
    if (messagePerson(machine, project) == person) return;
    // An invitation belongs to the account it invited: another person, or none, is not invited.
    _messageInvited.remove((machine, project));
    if (person == null) {
      final projects = _messagePeople[machine]!;
      projects.remove(project);
      if (projects.isEmpty) _messagePeople.remove(machine);
    } else {
      (_messagePeople[machine] ??= <String, String>{})[project] = person;
    }
    await _link.write();
  }

  final _messageInvited = <(String, String)>{};

  /// Whether the remembered person of a machine's project room was invited with an account they had, rather than
  /// made one: such an account keeps its own password, and nothing here offers it a new one.
  bool messageInvited(String machine, String project) => _messageInvited.contains((machine, project));

  /// Keeps whether the remembered person's join invited an account they had; ignored where nobody is remembered.
  Future<void> rememberMessageInvited(String machine, String project, {required bool invited}) async {
    if (messagePerson(machine, project) == null || messageInvited(machine, project) == invited) return;
    if (invited) {
      _messageInvited.add((machine, project));
    } else {
      _messageInvited.remove((machine, project));
    }
    await _link.write();
  }

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    _messagePeople.clear();
    final people = stored['messagePeople'];
    if (people is Map) {
      for (final entry in people.entries) {
        final machine = entry.key;
        final projects = entry.value;
        if (machine is! String || !_isConversationName(machine) || projects is! Map) continue;
        for (final entry in projects.entries) {
          final project = entry.key;
          final person = entry.value;
          if (project is String && _isConversationName(project) && person is String && _isMessagePerson(person)) {
            (_messagePeople[machine] ??= <String, String>{})[project] = person;
          }
        }
      }
    }
    // Absent in settings written before it: nobody is invited there.
    _messageInvited.clear();
    final invited = stored['messageInvited'];
    if (invited is Map) {
      for (final MapEntry(key: machine, value: projects) in invited.entries) {
        if (machine is! String || projects is! List) continue;
        for (final project in projects) {
          if (project is String && messagePerson(machine, project) != null) _messageInvited.add((machine, project));
        }
      }
    }
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'messagePeople': {for (final entry in _messagePeople.entries) entry.key: Map<String, String>.of(entry.value)},
    'messageInvited': <String, List<String>>{
      for (final (machine, _) in _messageInvited)
        machine: [
          for (final (each, project) in _messageInvited)
            if (each == machine) project,
        ],
    },
  };
}
