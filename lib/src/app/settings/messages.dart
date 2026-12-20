import 'link.dart';

/// The name a person goes by in the chats of each machine: one for each machine, whatever the project or plan.
class MessageSettings {
  /// Keeps the names, saving through [_link].
  MessageSettings(this._link);

  final SettingsLink _link;

  final _names = <String, String>{};

  static final _name = RegExp(r'^[a-z0-9._=\-]+$');

  /// Whether [name] can be a name in a chat.
  static bool isChatName(String name) => _name.hasMatch(name);

  /// The name the person goes by in the chats of [machine], or null where it is not known yet.
  String? chatName(String machine) => _names[machine];

  /// Keeps [name] for [machine], once the machine let it in; null forgets it.
  Future<void> rememberChatName(String machine, String? name) async {
    if (name != null && !isChatName(name)) throw ArgumentError('A valid chat name is required.');
    if (_names[machine] == name) return;
    if (name == null) {
      _names.remove(machine);
    } else {
      _names[machine] = name;
    }
    await _link.write();
  }

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    _names.clear();
    if (stored['chatNames'] case final Map<Object?, Object?> names) {
      for (final MapEntry(key: machine, value: name) in names.entries) {
        if (machine is String && name is String && isChatName(name)) _names[machine] = name;
      }
    }
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{'chatNames': Map<String, String>.of(_names)};
}
