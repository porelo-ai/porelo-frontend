import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'connection_trial.dart' show Trial;
import 'machine_setup.dart' show MachineSetup, MachineSetupFailed;
import 'machines.dart' show Machine;
import 'settings.dart' show Settings;
import 'setup_on_machine.dart' show RunThere;
import 'shown_text.dart' show oneLineShown;

/// One check of a machine Porelo was just installed on; `passed` is null where it is not known, and without words where
/// it is only to come.
typedef StartCheck = ({String title, bool? passed, String words});

/// The first start of Porelo on a machine, as the account tasks run as: the person's key let in where they log in as
/// root, the passphrase of the vault typed in a terminal, and the checks at the end.
class FirstStart extends ChangeNotifier {
  /// Constructor taking the account, what runs a command as it, the packages of the agents, how the machine is watched
  /// given the account's number, how it is tried and how its vault's passphrases are counted. [asRoot] is given where
  /// the person logged in as root, whose key is then let in for the account.
  FirstStart({
    required this.account,
    required this.asTheAccount,
    required this.agents,
    required this.machineFor,
    required this.trying,
    required this.countKeyslots,
    this.asRoot,
  });

  /// The account tasks run as.
  final String account;

  /// Runs a command as the account.
  final RunThere asTheAccount;

  /// Runs a command as root, over the login of the person.
  final RunThere? asRoot;

  /// The packages of the agents that were installed, with their names.
  final Map<String, String> agents;

  /// The machine as this window watches it, with the account's number there.
  final Machine Function(int uid) machineFor;

  /// Tries a machine the way watching it would.
  final Future<Trial> Function(Machine machine) trying;

  /// How many ways into the vault there are, or null where that could not be asked.
  final Future<int?> Function(Machine machine) countKeyslots;

  bool _left = false;

  /// What was found, in its order.
  List<StartCheck> get checks => _checks;
  List<StartCheck> _checks = const [];

  /// Whether something runs now.
  bool get busy => _busy;
  bool _busy = false;

  /// Why it cannot go on, or null.
  String? get problem => _problem;
  String? _problem;

  /// The machine, once the account could be reached.
  Machine? get machine => _machine;
  Machine? _machine;

  /// Whether the vault is there; false until it was seen.
  bool get hasVault => _hasVault;
  bool _hasVault = false;

  /// Whether every check that must pass did. What is not known yet, as the network before the first task image is
  /// built, stops nobody.
  bool get isDone => _hasVault && _checks.isNotEmpty && _checks.every((check) => check.passed != false);

  /// What the person runs in a terminal: it starts Porelo for the account and asks for the vault's passphrase.
  static const command = ['porelo', 'setup'];

  /// Lets the person in as the account and asks for its number. It changes nothing where they log in as the account.
  Future<void> prepare() => _working(() async {
    if (!Settings.isUserName(account) || account == 'root') {
      throw MachineSetupFailed('"$account" cannot be an account for work.');
    }
    if (asRoot case final asRoot?) {
      final ran = await asRoot(_letIn, input: account);
      if (ran.exitCode != 0) throw MachineSetupFailed(_why('Your key could not be let in for $account', ran));
    }
    final ran = await asTheAccount('id -u');
    final uid = int.tryParse('${ran.stdout}'.trim());
    if (ran.exitCode != 0 || uid == null) {
      throw MachineSetupFailed(_why('The machine could not be reached as $account', ran));
    }
    _machine = machineFor(uid);
  });

  // The key that logged in is the one sshd wrote down for this very connection; root's file may hold other people's.
  // It is written as the account, so root follows no link the account could have put there, and nothing of sshd's own
  // rules or of the account's password is touched.
  static const _letIn = r'''
set -eu
read -r account || [ -n "$account" ]
set -- $SSH_CONNECTION
print=$(journalctl -b -q --no-pager -o cat -t sshd -t sshd-session |
    grep -F "Accepted publickey for root from $1 port $2 " | tail -n 1 | grep -o 'SHA256:[A-Za-z0-9+/]*')
key=$(while IFS= read -r line; do
    if printf '%s\n' "$line" | ssh-keygen -lf - 2>/dev/null | grep -qF " $print "; then printf '%s\n' "$line"; break; fi
done < /root/.ssh/authorized_keys)
[ -n "$print" ] && [ -n "$key" ] || { echo "which key logged in as root could not be told" >&2; exit 1; }
printf '%s\n' "$key" | runuser -u "$account" -- sh -c '
    umask 077; cd; read -r key; mkdir -p .ssh
    if ! grep -qxF -- "$key" .ssh/authorized_keys 2>/dev/null; then printf "%s\n" "$key" >> .ssh/authorized_keys; fi'
''';

  /// Looks whether everything is there, after the terminal ended or the person asks again. What the terminal said is
  /// never read: the machine says what is true.
  Future<void> check() => _working(() async {
    final machine = _machine;
    if (machine == null) return;
    final trial = await trying(machine);
    final found = <StartCheck>[
      (title: 'Porelo is installed and runs', passed: trial.reached, words: trial.reached ? '' : trial.words),
    ];
    if (trial.reached) {
      final slots = await countKeyslots(machine);
      _hasVault = (slots ?? 0) > 0;
      found.add((
        title: 'The vault is set up',
        passed: slots == null ? null : _hasVault,
        words: switch (slots) {
          null => 'Whether there is a vault could not be asked.',
          0 => 'There is no vault yet. Choose its passphrase in the terminal.',
          _ => '',
        },
      ));
      found
        ..addAll(await _agentsThere())
        ..add(await _network());
    } else {
      _hasVault = false;
    }
    _checks = found;
  });

  Future<List<StartCheck>> _agentsThere() async {
    final names = agents.keys.where(MachineSetup.isPackageName).toList();
    final ran = await asTheAccount(
      'for p in ${names.join(' ')}; do '
      'if command -v dpkg-query >/dev/null; then dpkg-query -W -f "\\\${db:Status-Status}" "\$p" 2>/dev/null | grep -qx installed; '
      'else rpm -q "\$p" >/dev/null 2>&1; fi && echo "\$p"; done; true',
    );
    final there = const LineSplitter().convert('${ran.stdout}').toSet();
    return [
      for (final name in names)
        (
          title: '${agents[name]} is installed',
          passed: ran.exitCode != 0 ? null : there.contains(name),
          words: ran.exitCode != 0
              ? 'Whether it is there could not be asked.'
              : there.contains(name)
              ? ''
              : '${agents[name]} is not installed.',
        ),
    ];
  }

  // `porelo doctor` gives this answer no code of its own, so it is told by how its words begin.
  static const _noImageYet = 'no task image is built here yet';

  Future<StartCheck> _network() async {
    const title = 'The network of a task is shut off';
    try {
      // Its exit code says only that some finding is not good; what it found is in the answer.
      final ran = await asTheAccount('porelo doctor --json');
      final findings = (jsonDecode('${ran.stdout}') as Map<String, Object?>)['findings']! as List<Object?>;
      final block = findings.cast<Map<String, Object?>>().firstWhere((each) => each['check'] == 'network block');
      final words = [block['detail'], block['remedy']].nonNulls.join('. ');
      return switch (block['state']) {
        'OK' => (title: title, passed: true, words: ''),
        'UNKNOWN' when '${block['detail']}'.startsWith(_noImageYet) => (
          title:
              'Whether a task’s network is shut off is checked when the first task image is built. There is nothing to do '
              'now.',
          passed: null,
          words: '',
        ),
        'UNKNOWN' => (title: title, passed: null, words: 'Not known yet: $words'),
        _ => (title: title, passed: false, words: words),
      };
    } on Object {
      return (title: title, passed: null, words: 'Not known: porelo doctor could not be read.');
    }
  }

  static String _why(String what, ProcessResult ran) {
    final last = '${ran.stderr}'.trim().split('\n').last.trim();
    return '$what (exit ${ran.exitCode})${last.isEmpty ? '.' : ': ${oneLineShown(last, most: 200)}'}';
  }

  Future<void> _working(Future<void> Function() work) async {
    if (_busy) return;
    _busy = true;
    _problem = null;
    _said();
    try {
      await work();
    } on MachineSetupFailed catch (failed) {
      _problem = failed.message;
    } on ProcessException catch (failed) {
      _problem = '${failed.executable} could not be run on this computer.';
    } finally {
      _busy = false;
      _said();
    }
  }

  void _said() {
    if (!_left) notifyListeners();
  }

  @override
  void dispose() {
    _left = true;
    super.dispose();
  }
}
