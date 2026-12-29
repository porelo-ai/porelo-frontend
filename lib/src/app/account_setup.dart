import 'dart:io';

import 'connection_trial.dart';
import 'identity.dart' show IdentityCard;
import 'machine_setup.dart';
import 'machines.dart';
import 'setup_work.dart';

/// ssh says no more than its errors, so its last line does not name the server's address.
const withoutFarewell = <String>['-o', 'LogLevel=ERROR'];

/// The account that runs work on a machine Porelo is installed on: the person's key let in, its daemon started, what a
/// task needs registered, and the machine tried the way watching it will.
class AccountSetup {
  /// Constructor taking the account [user], the machine's [name] and the `Host` entry [alias] it gets.
  AccountSetup({
    required this.name,
    required this.user,
    required this.alias,
    required this.setup,
    required this.letIn,
    this.hostKeys,
    this.card,
    this.trying,
    this.onLine,
  });

  /// What the machine is called.
  final String name;

  /// The account that runs work there.
  final String user;

  /// The `Host` entry it is reached through.
  final String alias;

  /// Runs the commands there.
  final MachineSetup setup;

  /// Reads the person's card, whose key logs in.
  final Future<IdentityCard> Function()? card;

  /// Tries the prepared machine the way watching it will, or null where nothing can.
  final Future<Trial> Function(Machine machine)? trying;

  /// Called after each line of [log].
  final void Function()? onLine;

  /// Lets the person's public key in as [user] by a way to root of its own.
  final Future<void> Function(String publicKey) letIn;

  /// The only host keys it is reached with from now on; null where ssh's own configuration says which.
  final List<String>? hostKeys;

  /// The public key let in, once it is known.
  String publicKey = '';

  /// What reaching it as the work user did, line by line.
  final List<String> log = <String>[];

  /// What `porelo doctor` refused, line by line, when it did not pass; null when it passed or was
  /// not asked. **A machine that answers but fails `doctor` can be watched, and cannot run a task**:
  /// the setup script's exit says only that its steps ran, and `doctor` is the check.
  List<String>? doctorFound;

  /// Lets the person's key in as [user] on [host], and answers the machine as it will be watched.
  Future<Machine> reach(String host) async {
    log.clear();
    final identity = await setup.identityFromAgent(card);
    final userKey = identity.publicFile;
    publicKey = identity.publicKey;
    await letIn(publicKey);
    _logged('$user logs in with your key.');
    _logged(await setup.addHostEntry(alias: alias, host: host, user: user, keyFile: userKey, hostKeys: hostKeys));
    final started = await setup.asUser(alias, 'systemctl --user enable --now porelod');
    if (started.exitCode != 0) {
      throw MachineSetupFailed('Porelo did not start as $user: ${both(started)}');
    }
    _logged('Porelo runs as $user.');
    // The work user's step, never root's: podman reads its hook descriptors per user, so only
    // that account knows whose configuration to write. Without it a task runs with no firewall
    // until the first start registers them, and `porelo doctor` says so.
    final registered = await setup.asUser(alias, 'porelo setup');
    if (registered.exitCode != 0) {
      throw MachineSetupFailed('porelo setup did not register what a task needs: ${both(registered)}');
    }
    _logged("Porelo's hooks are registered for $user.");
    final uid = await setup.asUser(alias, 'id -u');
    final id = '${uid.stdout}'.trim();
    if (uid.exitCode != 0 || int.tryParse(id) == null) {
      throw MachineSetupFailed('Which uid $user has could not be asked: ${both(uid)}');
    }
    final doctor = await askDoctor();
    _logged('porelo doctor${doctor.exitCode == 0 ? '' : ' (ended with ${doctor.exitCode})'}:');
    _logged(both(doctor));
    messages = await _canCarryMessages(both(doctor));
    final machine = Machine(
      name: name,
      socketPath: Machine.endpointFor(name),
      host: alias,
      remoteSocket: '/run/user/$id/porelo/porelod.sock',
    );
    final trying = this.trying;
    if (trying != null) {
      final trial = await trying(machine);
      _logged(trial.words);
      if (!trial.reached) throw MachineSetupFailed('It does not answer yet: ${trial.words}');
    }
    return machine;
  }

  /// Asks `porelo doctor`, and keeps what it refused.
  Future<ProcessResult> askDoctor() async {
    final doctor = await setup.asUser(alias, 'porelo doctor');
    doctorFound = refusedBy(doctor);
    return doctor;
  }

  /// Whether the machine can carry its projects' messages, in one sentence: the Matrix transport as
  /// `porelo doctor` lists it, and a homeserver on the machine as its unit says; null where neither
  /// could be asked.
  String? messages;

  Future<String?> _canCarryMessages(String doctorSaid) async {
    final transport = doctorSaid.split('\n').where((line) => line.contains('transports')).join(' ');
    final hasMatrix = transport.contains('matrix');
    final unit = await setup.asUser(alias, 'systemctl --user show porelo-matrix-homeserver -p LoadState --value');
    final homeserver = unit.exitCode == 0 && '${unit.stdout}'.trim() == 'loaded';
    return switch ((hasMatrix, homeserver)) {
      (true, true) =>
        'It can carry its projects’ messages: the Matrix transport is installed, and a homeserver can '
            'run here; the first task of a project with messages starts it.',
      (true, false) =>
        'The Matrix transport is installed, but no homeserver is: a project’s messages need one '
            'named in its project.yml, or the package porelo-matrix-homeserver here.',
      (false, _) =>
        'It cannot carry messages: no transport is installed. Choose the Matrix transport (and a '
            'homeserver) when preparing it, or install them later.',
    };
  }

  /// Whether tasks can run there, in one sentence.
  String get readiness => doctorFound == null
      ? 'Ready to watch.'
      : 'It answers and can be watched, but tasks cannot run there yet: see what porelo doctor found.';

  /// What [doctor] refused, or null when it passed: the lines it marks MISSING, UNKNOWN, FAILED or
  /// ERROR, each with the advice that follows it, or everything it said when none is marked.
  /// DEGRADED is left out: a fresh machine is always that for its configuration key, and passes.
  static List<String>? refusedBy(ProcessResult doctor) {
    if (doctor.exitCode == 0) return null;
    final lines = both(doctor).split('\n');
    final marked = RegExp(r'\s(MISSING|UNKNOWN|FAILED|ERROR)\b');
    final found = <String>[];
    for (var i = 0; i < lines.length; i++) {
      if (!marked.hasMatch(lines[i])) continue;
      found.add(lines[i].trimRight());
      while (i + 1 < lines.length && lines[i + 1].trimLeft().startsWith('->')) {
        found.add(lines[++i].trimRight());
      }
    }
    if (found.isNotEmpty) return found;
    final said = lines.where((line) => line.trim().isNotEmpty).toList();
    return said.isEmpty ? <String>['porelo doctor ended with ${doctor.exitCode} and said nothing.'] : said;
  }

  void _logged(String line) {
    log.add(line);
    onLine?.call();
  }
}
