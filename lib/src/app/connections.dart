import 'package:flutter/foundation.dart';
import 'package:porelo_host/porelo_host.dart' show inTheLoginShell, quoteForAShell;

import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'desk.dart';
import 'lost_contact.dart';
import 'machines.dart';
import 'new_connection.dart';
import 'vault.dart' show StoreAnswers;
import 'wsl.dart';

export 'package:porelo_host/porelo_host.dart' show inTheLoginShell, quoteForAShell;

/// How one machine connects out: the credentials it is configured with, described without a
/// secret, and the declaring and removing of them.
///
/// **The description travels, the value never does.** Declaring writes what a credential is for and
/// where its value lives; the value is stored on the machine by the command the machine names.
class Connections extends ChangeNotifier {
  /// The answers it shares with the same machine's vault; its own where it stands alone.
  StoreAnswers answers = StoreAnswers();

  /// Shows [answer] of [machine], which another reader of the same store was given, or its [problem].
  void take(String machine, VaultState? answer, String? problem) {
    if (machine != this.machine) return;
    if (answer != null) _show(answer);
    this.problem = problem;
    notifyListeners();
  }

  void _show(VaultState store) {
    all = store.records;
    read = true;
    vaultOpen = store.readable;
    // Still recorded, or recorded anew: its secret belongs to that record and is no leftover.
    _lefts = [
      for (final each in _lefts)
        if (!all.any((one) => one.id == each.id)) (id: each.id, why: each.why, sure: true),
    ];
  }

  int _asked = 0;

  /// Whether a removal runs, which reads the machine itself once it is done.
  bool _removing = false;

  /// Whether the machine is no longer watched, so that nothing more is removed: another one may answer in its place.
  bool _letGo = false;

  /// Removes nothing that is not on its way already.
  void letGo() => _letGo = true;

  /// Drops another machine's rows before a connection or a read can wait.
  void prepareFor(String machine) {
    if (this.machine == machine) return;
    _asked++;
    this.machine = machine;
    all = const [];
    adapters = const [];
    read = false;
    vaultOpen = false;
    declared = null;
    removedWords = '';
    _lefts = const [];
    _removing = false;
    problem = null;
    busy = false;
    notifyListeners();
  }

  /// Which machine, by name, once looked at.
  String machine = '';

  /// The credentials it holds, by their records. Read with the vault shut too.
  List<CredentialRecord> all = const <CredentialRecord>[];

  /// The adapters it has and the instances its project files name, which the wizard offers.
  List<AdapterInfo> adapters = const <AdapterInfo>[];

  /// Whether [all] is an answer of this machine, and not merely nothing asked yet.
  bool read = false;

  /// Whether the vault could be read, which is what `present` means anything beside.
  bool vaultOpen = false;

  /// What the last declaring wrote, and how its value is stored.
  CredentialDeclared? declared;

  /// What the last removal did, in one line; empty where none was asked for.
  String removedWords = '';

  /// Whether [removedWords] says that nothing was removed.
  bool removalRefused = false;

  /// The credential whose secret may still lie in the vault after its removal, why it does, and whether its record is
  /// known to be gone.
  ({String id, String why, bool sure})? get left => _lefts.lastOrNull;

  List<({String id, String why, bool sure})> _lefts = const [];

  void _stays(String id, String why, {bool sure = true}) => _lefts = [
    for (final each in _lefts)
      if (each.id != id) each,
    (id: id, why: why, sure: sure),
  ];

  /// What [left] means for a person; empty where nothing is left.
  String get leftWords => switch (left) {
    null => '',
    (:final id, :final why, sure: true) => 'Porelo no longer uses $id, but its secret still lies in the vault. $why',
    (:final id, :final why, sure: false) =>
      '$why Whether $id was removed is not known, and its secret may still lie in the vault.',
  };

  /// Whether the machine is being asked right now.
  bool busy = false;

  /// Why it could not be asked, in words.
  String? problem;

  /// Reads what [backend]'s machine connects out with; false where a removal runs, which reads it itself.
  Future<bool> lookAt(ManagesConnections backend, String machine) async {
    prepareFor(machine);
    if (_removing) return false;
    final asked = ++_asked;
    declared = null;
    removedWords = '';
    await _asking(() => _read(backend, asked), asked: asked);
    return true;
  }

  /// Reads the adapters [backend]'s machine has, for the wizard to offer their instances and services.
  Future<void> lookAtAdapters(ManagesConnections backend) async {
    final asked = _asked;
    await _asking(() async {
      final answer = await backend.adapters();
      if (asked != _asked) return;
      adapters = answer;
    }, asked: asked);
  }

  /// Declares a credential; its value, if it has one to store, is stored next by the command the answer names.
  Future<void> declare(ManagesConnections backend, NewCredential credential) async {
    final asked = _asked;
    removedWords = '';
    await _asking(() async {
      final answer = await credential.declareOn(backend);
      if (asked != _asked) return;
      declared = answer;
      answers.changed();
      await _read(backend, asked);
    }, asked: asked);
  }

  /// Removes [record], and its secret where the vault holds it; a file, a variable or a key in the agent is the
  /// person's own and stays.
  Future<void> remove(ManagesConnections backend, CredentialRecord record) async {
    final asked = _asked;
    declared = null;
    removedWords = '';
    removalRefused = false;
    final inTheVault = record.source == 'VAULT';
    await _removal(() async {
      // Read anew: with the vault shut the record would go and its secret stay.
      final now = await _read(backend, asked);
      if (asked != _asked || _letGo) return;
      if (now == null) {
        _notRemoved('The machine was read again meanwhile. Try it once more.');
        return;
      }
      final same = now.records.where((each) => each.id == record.id).firstOrNull;
      if (same == null || !_sameSecret(same, record)) {
        _notRemoved('${record.id} changed on the machine meanwhile.');
        return;
      }
      if (inTheVault && !now.readable) {
        _notRemoved('The vault is locked. Open it first, so that the secret of ${record.id} goes too.');
        return;
      }
      try {
        await backend.credentialForget(record.id);
      } on Disconnected {
        // Whether the record went is not known; the next read clears this where it still stands.
        if (asked == _asked && inTheVault) {
          _stays(record.id, 'Contact with the machine was lost.', sure: false);
        }
        rethrow;
      } on DaemonRefusal catch (refused) {
        if (asked == _asked) _notRemoved('${_wordsFor(refused)}');
        return;
      }
      if (asked != _asked) return;
      answers.changed();
      if (!inTheVault) {
        removedWords = 'Removed ${record.id}. ${staysWords(record)}';
      } else if (!await _removeTheSecret(backend, record.id, asked)) {
        return;
      }
      await _read(backend, asked);
    }, asked: asked);
  }

  /// Tries again to delete the secret of [left].
  Future<void> removeWhatIsLeft(ManagesConnections backend) async {
    final id = left?.id;
    if (id == null) return;
    final asked = _asked;
    await _removal(() async {
      if (await _removeTheSecret(backend, id, asked)) await _read(backend, asked);
    }, asked: asked);
  }

  /// Deletes the secret of the forgotten record [id], and keeps in [left] why it did not go; false where this model
  /// went on to another machine.
  Future<bool> _removeTheSecret(ManagesConnections backend, String id, int asked) async {
    String? why;
    try {
      await backend.credentialRemove('credential/$id');
    } on DaemonRefusal catch (refused) {
      // Gone already is what was asked for.
      if (refused.parameters['reason'] != 'NO_SUCH_CREDENTIAL') why = _wordsFor(refused);
    } on Object catch (error) {
      why = _wordsFor(error);
      if (why == null) {
        if (asked == _asked) _stays(id, 'Deleting it failed in this window.');
        rethrow;
      }
    }
    if (asked != _asked) return false;
    answers.changed();
    if (why == null) {
      _lefts = [
        for (final each in _lefts)
          if (each.id != id) each,
      ];
      removalRefused = false;
      removedWords = 'Removed $id. Its secret is deleted from the vault.';
    } else {
      _stays(id, why);
    }
    return true;
  }

  void _notRemoved(String why) {
    removedWords = 'Nothing was removed. $why';
    removalRefused = true;
  }

  static bool _sameSecret(CredentialRecord one, CredentialRecord other) =>
      one.source == other.source &&
      one.location == other.location &&
      one.kind == other.kind &&
      one.instance == other.instance &&
      one.holder.kind == other.holder.kind &&
      one.holder.identity == other.holder.identity &&
      one.account?.login == other.account?.login &&
      one.exception?.words == other.exception?.words;

  /// What stays of [record] once it is removed, for one whose secret lies outside the vault.
  static String staysWords(CredentialRecord record) => switch (record.source) {
    'FILE' when record.location.isNotEmpty => 'The file ${record.location} stays.',
    'FILE' => 'The file stays.',
    'AGENT' => 'The key stays in the ssh agent.',
    'ENVIRONMENT' => 'The variable ${record.location} stays.',
    _ => 'The secret stays where it is.',
  };

  /// Puts what the last act answered away.
  void letItBe() {
    declared = null;
    removedWords = '';
    notifyListeners();
  }

  /// Reads the store and shows it here and in the vault; null where this model was asked for something else meanwhile,
  /// or the store was read anew.
  Future<VaultState?> _read(ManagesConnections backend, int asked) async {
    final order = answers.begin();
    final VaultState store;
    try {
      store = await backend.credentials();
    } on Object catch (error) {
      final words = _wordsFor(error);
      // A failure of an earlier read says nothing of what a later one was answered.
      if (words != null && asked == _asked && !answers.failed(this, machine, order, words)) return null;
      rethrow;
    }
    if (asked != _asked) return null;
    if (!answers.isNewest(order)) return null;
    _show(store);
    answers.share(this, machine, order, store);
    return store;
  }

  /// What a person is told of [error], or null for one that is a fault of this program.
  static String? _wordsFor(Object error) => switch (error) {
    DaemonRefusal(:final name, :final parameters) => switch ((parameters['message'], parameters['reason'])) {
      (final String said, _) when said.isNotEmpty => said,
      (_, 'VAULT_LOCKED') => 'The vault is locked. Open it first.',
      (_, 'GRANTED') => 'The service that granted it has to be told first, which only the machine can do.',
      (_, 'RECORDED') => 'A credential of that name is recorded again.',
      (_, final String reason) when reason.isNotEmpty => 'Refused: $name, $reason.',
      _ => 'Refused: $name.',
    },
    Disconnected() => lostContact(error),
    FeatureNotSupported() => '$error',
    // Asked before the machine's socket was open: said, never an unhandled error.
    StateError() => 'The machine has not answered yet. Ask again once it does.',
    _ => null,
  };

  Future<void> _removal(Future<void> Function() remove, {required int asked}) async {
    _removing = true;
    try {
      await _asking(remove, asked: asked);
    } finally {
      if (asked == _asked) _removing = false;
    }
  }

  Future<void> _asking(Future<void> Function() ask, {required int asked}) async {
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await ask();
    } on Object catch (error) {
      final words = _wordsFor(error);
      if (words == null) rethrow;
      if (asked != _asked) return;
      problem = words;
    } finally {
      if (asked == _asked) {
        busy = false;
        notifyListeners();
      }
    }
  }
}

/// [command], as the machine named it, run on [machine]: over ssh for a machine this interface
/// reaches that way, here for this computer's own daemon, and nowhere for a socket somebody else
/// forwards — a command run here would reach a different machine's vault. [terminal] asks ssh for
/// one, which a command that prompts needs and one fed on standard input must not have.
List<String>? onTheMachine(Machine machine, List<String> command, {required bool terminal}) {
  if (command.isEmpty || machine.host.startsWith('-')) return null;
  if (machine.relay?.kind == 'wsl') return Wsl.runIn(machine.distribution, command);
  if (machine.needsATunnel) {
    // ssh joins what follows the host into one line for the far shell, so each word is quoted.
    return <String>[
      openSsh('ssh'),
      ...machine.loginSshOptions,
      if (terminal) '-t',
      if (!terminal && desk.isWindows && machine.kind != 'host') ...<String>['-o', 'BatchMode=yes'],
      machine.host,
      inTheLoginShell(command.map(quoteForAShell).join(' ')),
    ];
  }
  if (machine.host.isEmpty && machine.socketPath == Backend.local().socketPath) return command;
  return null;
}

/// Why [value] is not a private ssh key, or null when it is one. Only the private key is sent: the
/// machine works out the public half from it, and a public one stored in its place fails at the
/// first fetch as a refused login, far from where the wrong file was chosen.
String? notAPrivateKey(String value) {
  final text = value.trim();
  if (text.isEmpty) return 'There is nothing in it to send.';
  if (RegExp(r'^-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----').hasMatch(text) &&
      RegExp(r'-----END [A-Z0-9 ]*PRIVATE KEY-----$').hasMatch(text)) {
    return null;
  }
  if (RegExp(r'^(ssh-|ecdsa-|sk-)\S+ ').hasMatch(text) || text.contains('PUBLIC KEY-----')) {
    return 'That is the public half of a key. Send the private one — usually the same name '
        'without .pub; the machine works out the public half from it.';
  }
  return 'That is not a private key: a private key begins with -----BEGIN … PRIVATE KEY----- '
      'and ends with -----END … PRIVATE KEY-----.';
}

/// [line], exactly as the machine wrote it, run there by its own shell: over ssh, whose far end
/// hands one line to the shell, or here with `sh -c`. **Never split here** — a line this end did not
/// write is not one it may take apart. Null where nothing here reaches that machine.
List<String>? onTheMachineAsWritten(Machine machine, String line) {
  if (line.trim().isEmpty || machine.host.startsWith('-')) return null;
  if (machine.relay?.kind == 'wsl') return Wsl.runIn(machine.distribution, <String>['sh', '-c', line]);
  if (machine.needsATunnel) {
    return <String>[openSsh('ssh'), ...machine.loginSshOptions, '-t', machine.host, inTheLoginShell(line)];
  }
  if (machine.host.isEmpty && machine.socketPath == Backend.local().socketPath) {
    return <String>['sh', '-c', line];
  }
  return null;
}
