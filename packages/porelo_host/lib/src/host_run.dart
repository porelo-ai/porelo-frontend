import 'dart:async';

import 'host_command.dart';

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import 'collection.dart';
import 'carried_identity.dart';
import 'host_check.dart';
import 'given_server.dart';
import 'remote.dart';
import 'steps.dart';
import 'state.dart';
import 'host_record.dart';
import 'server_contract.dart';

/// What one given server is set up from, or taken down by.
class HostPlan {
  /// Constructor taking the server's name, its choices and the files that go up.
  const HostPlan({
    required this.hostName,
    required this.publicKey,
    this.preparationSettings = const HostPreparationSettings(),
    this.collection,
    this.collectionSha256,
    this.distribution = 'snapshots',
    this.machineFile,
  });

  /// The server's name, by which this computer locks its setup too.
  final String hostName;

  /// The person's public key, which logs in as root.
  final String publicKey;

  /// The features, runner limits and local forwarding choices supplied to preparation.
  final HostPreparationSettings preparationSettings;

  /// A test collection's tarball; absent to use the carried collection.
  final String? collection;

  /// The expected digest, required with a test collection.
  final String? collectionSha256;

  /// Where Porelo's package comes from: `releases` or `snapshots`, and `snapshots` unless given. The command
  /// passes the channel it was built for, so a released `porelo-host` needs a released Porelo that carries what
  /// the host's plays ask.
  final String distribution;

  /// This desktop's `machine.yml`, uploaded into the setup's place on the host; it holds the organization's part.
  final String? machineFile;

  /// The name of the lock that keeps two commands off the server called [hostName].
  static String lockNameFor(String hostName) => 'host-$hostName';

  /// Checks the name and the channel before anything is reached.
  void check() {
    checkHostName(hostName);
    if (!const ['snapshots', 'releases'].contains(distribution)) {
      throw const FormatException('Unknown host distribution.');
    }
  }
}

/// Where everything goes on the host.
const _workdir = '/var/tmp/porelo-host';

/// The host's own check of the copied collection, right before `ansible-galaxy` reads it: [expected] is 64 hex digits,
/// validated before it reaches this line.
String _collectionCheck(String expected) =>
    'found=\$(sha256sum < $_workdir/collection.tar.gz | cut -d " " -f 1)\n'
    'if [ "\$found" != $expected ]; then\n'
    '  printf "The collection on the host has SHA-256 %s, expected %s; it was not installed.\\n" "\$found" $expected >&2\n'
    '  exit ${Exit.refused}\n'
    'fi\n';

const _collections = '/usr/share/ansible/collections';

/// Rejects shell input and service accounts before a purge can reach the host.
void checkPurgeLogin(String login) {
  if (RegExp(r'^[a-z][a-z0-9-]{0,31}$').stringMatch(login) != login ||
      login == 'porelo' ||
      login.startsWith('porelo-')) {
    throw const FormatException('A purge needs a person login, excluding porelo and porelo- service accounts.');
  }
}

/// A person whose server account still holds organization memberships, or who is locked with a purge day.
class HostMembership {
  const HostMembership._(this.login, this.hostAdmin, this.projects, {this.state = 'active', this.purgeOn});

  /// The account that an explicit purge may remove.
  final String login;

  /// Whether this person administers the host.
  final bool hostAdmin;

  /// Each project and the role this person holds there.
  final List<({String project, String role})> projects;

  /// The host's word on the account: `active`, `locked` or `pending`.
  final String state;

  /// The day the host deletes the account by itself, as `YYYY-MM-DD`, where it is locked.
  final String? purgeOn;

  /// Why the host's `person purge` refuses this person on [today] (`YYYY-MM-DD`), or null where it purges them: it
  /// purges only a person locked, listed in no project, no Machine Admin, and past their purge day.
  String? whyNotPurged(String today) {
    if (hostAdmin) return 'a Machine Admin is never purged';
    if (projects.isNotEmpty) return 'a person still listed in a project is never purged';
    if (state != 'locked') return 'only a locked account is purged';
    final day = purgeOn;
    if (day == null) return 'the machine names no purge day';
    if (today.compareTo(day) < 0) return 'it is purged only from its purge day, and it is kept until $day';
    return null;
  }

  /// Validates every person before returning any holders; missing data is never an empty answer.
  static List<HostMembership> readStatus(String answer) {
    const malformed = FormatException('The host membership status is malformed or incomplete.');
    final Object? decoded;
    try {
      decoded = jsonDecode(answer);
    } on FormatException {
      throw malformed;
    }
    if (decoded is! Map<String, Object?> || decoded['persons'] is! List<Object?>) throw malformed;
    final holders = <HostMembership>[];
    final logins = <String>{};
    for (final person in decoded['persons'] as List<Object?>) {
      if (person is! Map<String, Object?>) throw malformed;
      final login = person['login'];
      final state = person['state'];
      final admin = person['host_admin'];
      final projects = person['projects'];
      if (login is! String ||
          state is! String ||
          admin is! bool ||
          projects is! List<Object?> ||
          !const ['active', 'locked', 'pending', 'purged', 'named'].contains(state) ||
          person.containsKey('purge_on') && (person['purge_on'] is! String || (person['purge_on'] as String).isEmpty)) {
        throw malformed;
      }
      checkPurgeLogin(login);
      if (!logins.add(login)) throw malformed;
      final roles = <({String project, String role})>[];
      for (final entry in projects) {
        if (entry case {'project': final String project, 'role': final String role}
            when project.trim().isNotEmpty && role.trim().isNotEmpty) {
          roles.add((project: project, role: role));
        } else {
          throw malformed;
        }
      }
      final purgeOn = person['purge_on'] as String?;
      if (admin || roles.isNotEmpty || (state == 'locked' && purgeOn != null)) {
        holders.add(HostMembership._(login, admin, List.unmodifiable(roles), state: state, purgeOn: purgeOn));
      }
    }
    return List.unmodifiable(holders);
  }
}

/// What a machine whose root is closed by its cloud image is told: the command is the dialog's to show.
/// How a refused host key begins, so a window can offer to enter another.
const hostKeyNotFiled = 'The machine holds another SSH host key than the one filed';

const rootStillClosed = 'root is still closed: run the command above.';

/// `up` and `down`, in their order.
///
/// **This does no step of the playbook.** It copies, starts `ansible-playbook` on the host and relays what the
/// collection's callback says; the plays do the work.
class HostRun {
  /// Constructor taking the server, the way to it, and where the lines go.
  HostRun({
    required this.server,
    required this.remote,
    required this.emit,
    this.trust,
    this.collectionRelease = hostCollection,
    this.resolvedExecutable,
    this.environment,
  });

  /// The server the person gave.
  final GivenServer server;

  /// How commands reach it.
  final Remote remote;

  /// Where each step's line goes.
  final void Function(Step step) emit;

  /// This command's steps, before the collection can announce its own.
  static const upSteps = [
    PlannedStep('given', 'Take the server as given', seconds: 5),
    PlannedStep('ssh', 'Reach the server over SSH', seconds: 780),
    PlannedStep('copy', 'Copy the server setup files', seconds: 30),
    PlannedStep('ansible', 'Install the server setup tools', seconds: 120),
  ];

  /// Said once the collection's own teardown has finished.
  static const downSteps = [PlannedStep('take-off', 'Confirm that Porelo is off', seconds: 5)];
  List<PlannedStep> _ownSteps = const [];

  /// Writes this command's own words on its own steps; collection words remain verbatim.
  void _write(Step step) {
    final own = _ownSteps.where((each) => each.task == step.step).firstOrNull;
    if (own == null || step.state == StepState.plan) {
      emit(step);
      return;
    }
    emit(
      Step(
        step.step,
        step.state,
        text: own.text,
        seconds: own.seconds,
        fix: step.fix,
        words: step.words,
        needs: step.needs,
        address: step.address,
        account: step.account,
        admin: step.admin,
        socket: step.socket,
      ),
    );
  }

  /// Makes a host key the one a host is trusted by, before the first login.
  final Future<void> Function(String address, String hostKey)? trust;

  /// The carried release's identity, replaceable with a fixture in tests.
  final ({String version, String fileName, String sha256}) collectionRelease;

  /// The command's executable path; defaults to Platform.resolvedExecutable.
  final String? resolvedExecutable;

  /// State directory settings for this run; defaults to the process environment.
  final Map<String, String>? environment;

  /// Brings [plan]'s host up; run again after the person has completed the stop on the host.
  ///
  /// [identity] is the host's identity the person's vault kept: the server is set up with its keys, and once set up is
  /// pinned by its ed25519 host key instead of the one given for the first login.
  Future<int> up(HostPlan plan, {CarriedIdentity? identity}) => _withLock(plan, () => _up(plan, identity));

  Future<int> _withLock(HostPlan plan, Future<int> Function() run) async {
    final File file;
    try {
      plan.check();
      file = File(poreloHostProjectLock(HostPlan.lockNameFor(plan.hostName), environment: environment));
    } on FormatException catch (error) {
      _write(Step('lock', StepState.refused, fix: error.message));
      return Exit.refused;
    }
    await file.parent.create(recursive: true);
    if (!Platform.isWindows) {
      final permissions = await Process.run('chmod', ['700', '--', file.parent.path]);
      if (permissions.exitCode != 0 || ((await file.parent.stat()).mode & 0x1ff) != 0x1c0) {
        throw FileSystemException('Cannot keep the host state directory private (0700)', file.parent.path);
      }
    }
    final handle = await file.open(mode: FileMode.append);
    try {
      try {
        await handle.lock(FileLock.exclusive);
      } on FileSystemException {
        _write(
          Step(
            'lock',
            StepState.refused,
            words: 'setup of ${plan.hostName} is still running from before',
            fix: 'wait for it, or end it',
          ),
        );
        return Exit.waiting;
      }
      return await run();
    } finally {
      // Keep the inode in place so every contender locks the same file, including after a crash.
      await handle.close();
    }
  }

  Future<int> _up(HostPlan plan, CarriedIdentity? identity) async {
    Directory? checkedCollection;
    // Where the identity may lie on the host until the play took it, or this run removed it.
    String? identityAt;
    _ownSteps = upSteps;
    _write(Step('plan', StepState.plan, steps: _ownSteps));
    try {
      plan.preparationSettings.check();
      // Validate the endpoint before it reaches SSH, not only after setup has changed it.
      PreparedHost.read({
        'name': plan.hostName,
        'address': server.address,
        'ssh_port': 22,
        'ssh_host_key': server.hostKey,
        'services': plan.preparationSettings.localServices,
      });
      final source =
          plan.collection ??
          path.join(File(resolvedExecutable ?? Platform.resolvedExecutable).parent.path, collectionRelease.fileName);
      final expected = plan.collectionSha256 ?? (plan.collection == null ? collectionRelease.sha256 : '');
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(expected)) {
        throw const FormatException('The collection needs its expected SHA-256.');
      }
      if (FileSystemEntity.typeSync(source, followLinks: false) != FileSystemEntityType.file) {
        throw const FormatException('The collection must be a regular file.');
      }
      final bytes = await File(source).readAsBytes();
      final found = sha256.convert(bytes).toString();
      if (found != expected.toLowerCase()) {
        throw FormatException(
          'The collection has SHA-256 $found, expected ${expected.toLowerCase()}; nothing was copied.',
        );
      }
      final machineFile = plan.machineFile == null ? null : _uploadFile(plan.machineFile!);
      checkedCollection = await Directory.systemTemp.createTemp('porelo-collection-');
      final checkedSource = File(path.join(checkedCollection.path, 'collection.tar.gz'));
      await checkedSource.writeAsBytes(bytes);
      if (!await _reach()) return Exit.unreachable;
      final address = server.address;
      // The check, where the collection holds one: before this run's first change, and so on any way in.
      if (readHostCheckFiles(bytes) case final check?) {
        final answer = await askHostCheck(
          check,
          choices: hostCheckChoices(plan.preparationSettings),
          send: hostCheckSender(remote, address),
        );
        if (!answer.passed) {
          _write(Step('copy', StepState.refused, fix: answer.refusalWords));
          return Exit.refused;
        }
      }
      _write(const Step('copy', StepState.started));
      var result = await remote.run(
        address,
        'root',
        'work=$_workdir\n'
            r'''set -e
refuse_path() {
  printf 'Expected %s at %s; got: ' "$2" "$1" >&2
  stat -c '%F owner=%u mode=%a links=%h' -- "$1" >&2
  exit 1
}
if test ! -e "$work" && test ! -L "$work"; then
  mkdir -m 0700 "$work"
fi
test -d "$work" && test ! -L "$work" &&
  test "$(stat -c '%u:%a' "$work")" = '0:700' ||
  refuse_path "$work" 'a plain root-owned directory with mode 0700'
for file in "$work/collection.tar.gz" "$work/inventory.yml" "$work/machine.yml"; do
  test ! -L "$file" || refuse_path "$file" 'a plain root-owned single-link file'
  if test -e "$file"; then
    test -f "$file" && test "$(stat -c '%u:%h' "$file")" = '0:1' ||
      refuse_path "$file" 'a plain root-owned single-link file'
  fi
done''',
      );
      if (result.exitCode != 0) return _refused('copy', result, 'The host refused the preparation folder.');
      result = await remote.copy(address, 'root', checkedSource.path, '$_workdir/collection.tar.gz');
      if (result.exitCode != 0) return _refused('copy', result, 'The collection could not be copied.');
      result = await remote.run(address, 'root', 'cat > $_workdir/inventory.yml', input: _inventory(plan));
      if (result.exitCode != 0) return _refused('copy', result, 'The inventory could not be copied.');
      if (identity != null) {
        // Checked before the machine file's step makes the folder: nothing may go through a link placed there.
        result = await remote.run(address, 'root', _identityFolder);
        if (result.exitCode != 0) {
          return _refused('copy', result, "The host's setup folder is not root's alone: no identity was sent.");
        }
      }
      if (machineFile != null) {
        result = await remote.copy(address, 'root', machineFile.path, '$_workdir/machine.yml');
        if (result.exitCode != 0) return _refused('copy', result, 'The machine file could not be copied.');
        const place = '/etc/porelo-host/setup';
        result = await remote.run(
          address,
          'root',
          'set -e\n'
              'install -d -o root -g root -m 0755 ${path.posix.dirname(place)}\n'
              'install -d -o root -g root -m 0700 $place\n'
              'install -o root -g root -m 0600 $_workdir/machine.yml $place/machine.yml\n'
              'rm -f $_workdir/machine.yml\n'
              'sha256sum -c - >/dev/null',
          input: '${machineFile.digest}  $place/machine.yml\n',
        );
        if (result.exitCode != 0) return _refused('copy', result, 'The machine file did not arrive as it was sent.');
      }
      if (identity != null) {
        // Counted as there once its folder is checked: a send that broke off may have left a part of it.
        identityAt = address;
        result = await remote.run(address, 'root', _identityInstall(identity.digest), input: identity.text);
        if (result.exitCode != 0) return _refused('copy', result, 'The host identity did not arrive as it was sent.');
      }
      _write(const Step('copy', StepState.done));
      _write(const Step('ansible', StepState.started));
      result = await remote.run(
        address,
        'root',
        "set -e; if command -v cloud-init >/dev/null; then cloud-init status --wait >/dev/null || [ \$? -le 2 ]; fi\n"
            'DEBIAN_FRONTEND=noninteractive apt-get update -q >/dev/null\n'
            'DEBIAN_FRONTEND=noninteractive apt-get install -y -q ansible-core >/dev/null\n'
            'install -d -o root -g root -m 0755 /usr/share/ansible\n'
            '${_collectionCheck(expected.toLowerCase())}'
            'env LC_ALL=C.UTF-8 LANG=C.UTF-8 ansible-galaxy collection install --force -p $_collections $_workdir/collection.tar.gz >/dev/null',
      );
      if (result.exitCode != 0) return _refused('ansible', result, 'Ansible or the collection did not install.');
      _write(const Step('ansible', StepState.done));
      final played = await _play(address, plan, 'porelo.host.up');
      if (played.code != Exit.done) return played.code;
      final completed = played.host;
      // Set up with an identity, the host answers with the identity's host key now, and only with that one.
      final pinned = identity?.ed25519 ?? server.hostKey;
      if (completed == null || completed.sshHostKey != pinned) {
        throw FormatException(
          identity == null
              ? 'The host did not confirm completion with its pinned SSH key.'
              : "The host did not confirm completion with its identity's SSH host key; nothing was pinned anew.",
        );
      }
      if (identity != null) {
        // The play took the identity and removed it itself.
        identityAt = null;
        await trust?.call(address, identity.ed25519);
      }
      _write(Step('up', StepState.done, address: address, admin: 'root'));
      _write(Step('host', StepState.host, host: completed));
      return Exit.done;
    } on FormatException catch (error) {
      _write(Step('up', StepState.refused, fix: error.message));
      return Exit.refused;
    } on Exception {
      _write(const Step('up', StepState.refused, fix: 'Preparation could not be confirmed; the host was kept.'));
      return Exit.refused;
    } finally {
      await checkedCollection?.delete(recursive: true);
      if (identityAt case final address?) await _removeIdentity(address);
    }
  }

  static const _identityPlace = '/etc/porelo-host/setup/identity.json';

  /// Makes the setup folder root's alone where it is missing, and refuses one that is a link, or another's: checked
  /// before anything is made, so nothing goes through a link another account placed.
  static const _identityFolder = r'''set -e
test ! -L /etc/porelo-host && test ! -L /etc/porelo-host/setup
install -d -o root -g root -m 0755 /etc/porelo-host
install -d -o root -g root -m 0700 /etc/porelo-host/setup
test -d /etc/porelo-host/setup && test ! -L /etc/porelo-host/setup
test "$(stat -c '%u:%a' /etc/porelo-host/setup)" = '0:700'
''';

  /// The checks that the setup folder is still root's alone, in a shell where `$place` names it.
  static const _placeIsRoots =
      r'''test -d "$place" && test ! -L "$place" && test ! -L "$(dirname "$place")" && '''
      r'''test "$(stat -c '%u:%a' "$place")" = '0:700' ''';

  /// Writes the identity from standard input as root's alone, into the folder checked again, and checks it by its
  /// [digest]: never through a file on this computer, and never as an argument.
  static String _identityInstall(String digest) =>
      'place=${path.posix.dirname(_identityPlace)}\n'
      'file=$_identityPlace\n'
      'set -e\n'
      'umask 077\n'
      '$_placeIsRoots\n'
      r'''test ! -L "$file"
rm -f "$file"
cat > "$file"
chown root:root "$file"
chmod 0600 "$file"
'''
      'test "\$(sha256sum < "\$file" | cut -d " " -f 1)" = $digest\n';

  /// Removes the identity only where its folder is still root's alone, so a removal never goes through a link.
  static const _identityRemoval =
      'place=/etc/porelo-host/setup\n'
      'if $_placeIsRoots; then rm -f $_identityPlace; else exit 3; fi\n';

  /// Removes the identity a run that did not finish left on the host, once; where that fails, says so as a note.
  Future<void> _removeIdentity(String address) async {
    try {
      final removed = await remote.run(address, 'root', _identityRemoval);
      if (removed.exitCode == 0) return;
    } on Exception {
      // Said below, as a removal that did not happen.
    }
    _write(
      const Step(
        'note',
        StepState.note,
        words: 'The host identity may still lie in $_identityPlace on the host: remove it there as root.',
      ),
    );
  }

  /// Takes Porelo off [plan]'s server by the collection's down play. The server itself stays the person's.
  ///
  /// **Nothing is said to be off before that play finished**: a copy that failed may have left the only copy of its
  /// data there. The play's own line says what failed. [purge] removes only the named accounts, before the play.
  Future<int> down(HostPlan plan, {List<String> purge = const []}) async {
    try {
      for (final login in purge) {
        checkPurgeLogin(login);
      }
    } on FormatException catch (error) {
      _write(Step('purge', StepState.refused, fix: error.message));
      return Exit.usage;
    }
    return _withLock(plan, () => _down(plan, purge.toSet()));
  }

  /// Reads memberships as root over the pinned host key, without running a play or changing the host.
  Future<int> memberships(HostPlan plan) async {
    const step = 'org-status';
    try {
      plan.check();
      _write(const Step(step, StepState.started));
      final address = server.address;
      await trust?.call(address, server.hostKey);
      final answer = StringBuffer();
      final result = await remote.run(address, 'root', poreloHostCommand('org status --json'), onLine: answer.writeln);
      final words = [result.stderr, answer.toString()].where((part) => part.isNotEmpty).join('\n');
      if (result.exitCode == 255) return _unreachable(step, words);
      if (result.exitCode != 0) {
        // A missing porelo-host is said by its own words alone: env's lines name another fault on uutils env.
        if (missingPoreloHost(address, result.exitCode) case final missing?) {
          return _refused(step, RemoteResult(result.exitCode, ''), missing);
        }
        return _refused(step, RemoteResult(result.exitCode, words), 'The host refused the membership read.');
      }
      HostMembership.readStatus(answer.toString());
      _write(Step(step, StepState.done, words: answer.toString().trim()));
      return Exit.done;
    } on FormatException catch (error) {
      _write(Step(step, StepState.refused, fix: error.message));
      return Exit.refused;
    } on Exception {
      _write(const Step(step, StepState.refused, fix: 'The membership read could not complete.'));
      return Exit.refused;
    }
  }

  Future<int> _down(HostPlan plan, Set<String> purge) async {
    _ownSteps = downSteps;
    _write(Step('plan', StepState.plan, steps: _ownSteps));
    final address = server.address;
    await trust?.call(address, server.hostKey);
    for (final login in purge) {
      final step = 'purge-$login';
      _write(Step(step, StepState.started));
      final output = StringBuffer();
      final result = await remote.run(
        address,
        'root',
        poreloHostCommand('person purge $login'),
        onLine: output.writeln,
      );
      final words = [result.stderr, output.toString()].where((part) => part.isNotEmpty).join('\n');
      if (result.exitCode == 255) return _unreachable(step, words);
      if (result.exitCode != 0) {
        return _refused(step, RemoteResult(result.exitCode, words), 'The purge failed; the machine stays as it is.');
      }
      _write(Step(step, StepState.done));
    }
    final copied = await remote.run(
      address,
      'root',
      'mkdir -p $_workdir && cat > $_workdir/inventory.yml',
      input: _inventory(plan),
    );
    if (copied.exitCode != 0) return _refused('copy', copied, 'the host refused the teardown inventory');
    final played = (await _play(address, plan, 'porelo.host.down')).code;
    if (played != Exit.done) {
      _write(
        const Step(
          'take-off',
          StepState.refused,
          words: 'Porelo is still on the machine, since its down play did not finish',
          fix: "run 'down' again",
        ),
      );
      return played;
    }
    _write(const Step('take-off', StepState.started));
    _write(Step('take-off', StepState.done, address: address));
    return Exit.done;
  }

  /// Pins the server's key and logs in as root once; false with the reason said where that fails.
  ///
  /// It is never asked again: a login refused once would only be refused more often, and could lock the person out.
  Future<bool> _reach() async {
    _write(const Step('given', StepState.started));
    _write(const Step('given', StepState.done));
    _write(const Step('ssh', StepState.started));
    await trust?.call(server.address, server.hostKey);
    final answered = StringBuffer();
    final reached = await remote.run(server.address, 'root', 'true', onLine: answered.writeln);
    if (_keyRefused(reached)) {
      _write(
        Step(
          'ssh',
          StepState.refused,
          fix:
              '$hostKeyNotFiled, so this try changed nothing on it. An install changes the key, so one fetched '
              'before it finished is not the key it holds now. Enter the key again and compare it on the machine.',
          words: [reached.stderr, answered.toString()].where((part) => part.isNotEmpty).join('\n'),
        ),
      );
      return false;
    }
    if (reached.exitCode == 255) {
      _unreachable('ssh', [reached.stderr, answered.toString()].where((part) => part.isNotEmpty).join('\n'));
      return false;
    }
    if (reached.exitCode != 0) {
      // ssh's own failure is 255: anything else means the host was reached, and answered.
      final said = answered.toString().trim();
      final words = [
        reached.stderr.trim(),
        said,
        'The login ended with exit code ${reached.exitCode}.',
      ].where((part) => part.isNotEmpty).join('\n');
      _write(
        Step(
          'ssh',
          StepState.refused,
          fix: said.contains('rather than the user')
              ? '$rootStillClosed Nothing changed on the machine.'
              : 'The machine answered and refused the login. Nothing changed on the machine.',
          words: words,
        ),
      );
      return false;
    }
    _write(const Step('ssh', StepState.done));
    return true;
  }

  /// Runs [playbook] on the host and relays the callback's lines; the stop is said by its line.
  Future<({int code, PreparedHost? host})> _play(String address, HostPlan plan, String playbook) async {
    Step? waiting;
    Step? failed;
    PreparedHost? host;
    StepState? lastState;
    String? hostProblem;
    void refuseHost(String words) {
      hostProblem = words;
      failed = Step('host', StepState.refused, fix: words);
      _write(failed!);
    }

    final ran = await remote.run(
      address,
      'root',
      'env LC_ALL=C.UTF-8 LANG=C.UTF-8 ANSIBLE_COLLECTIONS_PATH=$_collections '
          'ANSIBLE_STDOUT_CALLBACK=porelo.host.lines ansible-playbook -c local -i $_workdir/inventory.yml $playbook',
      onLine: (line) {
        final over = hostProblem != null || failed != null || waiting != null;
        Step? step;
        try {
          step = _relayed(line, address, plan);
        } on FormatException catch (error) {
          if (!over) refuseHost(error.message);
          return;
        }
        if (step == null) return;
        // Told to a person, even after a failure: the machine stays, with what it says stays on it.
        if (over) {
          if (step.state == StepState.note) _write(step);
          return;
        }
        if (step.state == StepState.host) {
          final values = step.host!;
          final problem = playbook != 'porelo.host.up'
              ? 'The host record is allowed only from up.'
              : host != null
              ? 'The host record was repeated.'
              : lastState != StepState.done || failed != null || waiting != null
              ? 'The host record must follow the last successful up task.'
              // A machine reports its own IPv4 address. Reached by name or IPv6 address, it has nothing to compare
              // with here: its pinned host key, checked by the caller and by every ssh, says it is that machine.
              : isIpv4Address(address) && values.values['address'] != address
              ? 'host.json: address differs from the one given.'
              : values.name != plan.hostName
              ? 'The completion names another server.'
              : null;
          if (problem != null) {
            refuseHost(problem);
          } else {
            host = isIpv4Address(address) ? values : values.reachedAt(address);
          }
          return;
        }
        if (host != null) {
          refuseHost('The host record must be the last line of up.');
          return;
        }
        // It ends nothing, and no later line depends on it.
        if (step.state == StepState.note) {
          _write(step);
          return;
        }
        lastState = step.state;
        if (step.state == StepState.waiting) {
          step = Step(
            step.step,
            StepState.refused,
            text: step.text,
            words: step.words,
            fix: step.words ?? 'The host requested a retired setup stop.',
          );
        }
        if (step.state == StepState.waiting) waiting = step;
        if (step.state == StepState.refused) failed = step;
        _write(step);
      },
    );
    // **The stop is the line, never the exit code**: `ansible-playbook` ends with 2 there, as on
    // any failed task, and a failure would otherwise read as somebody being asked for something.
    if (hostProblem != null) return (code: Exit.refused, host: null);
    if (waiting != null) return (code: Exit.waiting, host: null);
    if (failed != null) return (code: Exit.refused, host: null);
    if (ran.exitCode == 0) return (code: Exit.done, host: host);
    if (failed == null) return (code: _refused('play', ran, 'the play ended with ${ran.exitCode}'), host: null);
    return (code: Exit.refused, host: null);
  }

  /// One line of the collection's callback as a step, or null for one that is not its.
  Step? _relayed(String line, String address, HostPlan plan) {
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    final state = decoded['state'];
    if (decoded['v'] != 1 || !validStepFields(decoded)) {
      if (state == 'failed' || state == 'waiting') {
        return const Step('play', StepState.refused, fix: 'The host reported a setup stop with malformed fields.');
      }
      return null;
    }
    if (state == 'host') {
      return Step.fromLine(line, hostName: plan.hostName, localServices: plan.preparationSettings.localServices);
    }
    if (state == 'plan') {
      final steps = PlannedStep.readMany(decoded['steps']);
      if (steps == null || steps.any((step) => _ownSteps.any((own) => own.task == step.task))) return null;
      // The last word on a teardown follows the collection's steps; this command's own setup steps precede them.
      return Step(
        'plan',
        StepState.plan,
        steps: _ownSteps == downSteps ? [...steps, ..._ownSteps] : [..._ownSteps, ...steps],
      );
    }
    final words = decoded['msg'] as String?;
    final text = decoded['text'] as String?;
    final seconds = decoded['seconds'] as int?;
    if (state == 'waiting') {
      final needs = (decoded['needs'] as List<Object?>? ?? const <Object?>[]).whereType<String>().toList();
      return Step(
        'person',
        StepState.waiting,
        needs: needs,
        words: words,
        text: text,
        seconds: seconds,
        address: address,
        admin: 'root',
      );
    }
    final name = decoded['task'] as String? ?? decoded['play'] as String? ?? 'play';
    return switch (state) {
      'note' => words == null || words.isEmpty ? null : Step('note', StepState.note, words: words),
      'started' => Step(name, StepState.started, text: text, seconds: seconds, words: words),
      'ok' || 'changed' || 'skipped' => Step(name, StepState.done, text: text, seconds: seconds, words: words),
      // Where `up` refuses for a secret it then takes on its own call, the call needs the host and its login user.
      'failed' => Step(
        name,
        StepState.refused,
        fix: words,
        words: words,
        text: text,
        seconds: seconds,
        address: address,
        admin: 'root',
      ),
      _ => null,
    };
  }

  static ({String path, String digest}) _uploadFile(String local) {
    if (FileSystemEntity.typeSync(local, followLinks: false) != FileSystemEntityType.file) {
      throw FormatException('$local is not a plain file to upload');
    }
    try {
      return (path: local, digest: sha256.convert(File(local).readAsBytesSync()).toString());
    } on FileSystemException catch (error) {
      throw FormatException('Cannot read $local: ${error.osError?.message ?? error.message}');
    }
  }

  static bool _keyRefused(RemoteResult result) => result.stderr.contains('Host key verification failed');

  int _refused(String step, RemoteResult result, String fix) {
    _write(Step(step, StepState.refused, fix: fix, words: result.stderr.isEmpty ? null : result.stderr));
    return Exit.refused;
  }

  int _unreachable(String step, String words) {
    _write(Step(step, StepState.refused, fix: 'the host could not be reached', words: words));
    return Exit.unreachable;
  }

  /// The first play's part of the inventory. JSON, which YAML reads as it is.
  String _inventory(HostPlan plan) => const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'all': <String, Object>{
      'hosts': <String, Object>{'localhost': <String, Object>{}},
      'vars': _inventoryVariables(plan),
    },
  });

  /// The collection's inventory version 3, which sets up hosts alone.
  Map<String, Object> _inventoryVariables(HostPlan plan) {
    final settings = plan.preparationSettings;
    return {
      'porelo_host_inventory_version': 3,
      'porelo_host_installation': 'host',
      'porelo_host_name': plan.hostName,
      'porelo_host_features': List<String>.of(settings.features),
      if (settings.vmPool case final pool?) 'porelo_host_vm_pool': pool.stored,
      'porelo_host_people': ?settings.people,
      ...settings.roleSettings,
      'porelo_host_distribution': plan.distribution,
    };
  }
}
