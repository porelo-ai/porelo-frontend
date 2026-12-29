import 'dart:async';

import 'host_command.dart';

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import 'collection.dart';
import 'brought_identity.dart';
import 'carried_identity.dart';
import 'identity_on_server.dart';
import 'host_check.dart';
import 'given_server.dart';
import 'remote.dart';
import 'steps.dart';
import 'state.dart';
import 'host_record.dart';
import 'server_contract.dart';

/// The first person of a server without an organization, whose account is there already.
class LocalPerson {
  /// Constructor taking their login and its number on the server.
  const LocalPerson({required this.login, required this.uid});

  /// Their login.
  final String login;

  /// Its number there.
  final int uid;

  /// Checks what reaches the server's inventory.
  void check() {
    if (RegExp(r'^[a-z_][a-z0-9_-]{0,31}$').stringMatch(login) != login || uid < 1000) {
      throw const FormatException('The first person needs a login with uid 1000 or more.');
    }
  }
}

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
    this.person,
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

  /// The first person of a server without an organization; null for an organization's server.
  final LocalPerson? person;

  /// The name of the lock that keeps two commands off the server called [hostName].
  static String lockNameFor(String hostName) => 'host-$hostName';

  /// Checks the name and the channel before anything is reached.
  void check() {
    checkHostName(hostName);
    if (!const ['snapshots', 'releases'].contains(distribution)) {
      throw const FormatException('Unknown host distribution.');
    }
    person?.check();
    if (person != null && machineFile != null) {
      throw const FormatException("A server without an organization takes no organization's file.");
    }
  }
}

/// Where everything goes on the host.
const _workdir = '/var/tmp/porelo-host';

/// Makes [_workdir] where it is missing and refuses it, or a file in it, that is not root's own: another account of the
/// machine could have put a link there first. Every write into it as root comes after this.
const _checkWorkdir =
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
done''';

/// The host's own check of the copied collection, before anything on the host reads it: [expected] is 64 hex digits,
/// validated before it reaches this line.
String _collectionCheck(String expected) =>
    'found=\$(sha256sum < $_workdir/collection.tar.gz | cut -d " " -f 1)\n'
    'if [ "\$found" != $expected ]; then\n'
    '  printf "The collection on the host has SHA-256 %s, expected %s; it was not installed.\\n" "\$found" $expected >&2\n'
    '  exit ${Exit.refused}\n'
    'fi\n';

/// Installs Ansible, with a line in Porelo's record first for each package this adds, so that taking Porelo off takes
/// it away again. The collection's own program writes the record and needs no Ansible; where it cannot, nothing is
/// installed.
const _installAnsible =
    'export LC_ALL=C DEBIAN_FRONTEND=noninteractive\n'
    'tar --no-same-owner -xzf $_workdir/collection.tar.gz -C $_workdir $_recorder\n'
    'apt-get update -q >/dev/null\n'
    'said=\$(apt-get --simulate --quiet --no-install-recommends install ansible-core)\n'
    // A package that would only be raised has its old version in brackets here: it was there before.
    'new=\$(printf "%s\\n" "\$said" | sed -n "s/^Inst \\([^ ]*\\) (.*/\\1/p")\n'
    '[ -z "\$new" ] || python3 -I $_workdir/$_recorder add package \$new >/dev/null\n'
    'apt-get install -y -q --no-install-recommends ansible-core >/dev/null\n';

const _recorder = 'roles/base/files/porelo-host-added';

// Below the folder of the preparation, so that they go with it.
const _collections = '$_workdir/collections';
const _ansibleHome = 'ANSIBLE_HOME=$_workdir/ansible';

/// Where the package `porelo-host-collection`, which the preparation installs, keeps the collection on the server.
const _packagedCollections = '/usr/share/porelo-host/collection';

/// Takes the folder of the preparation away, unless another run on the server still plays from it. The brackets keep
/// this line itself from being found.
const _removeWorkdir =
    "pgrep -f '[a]nsible-playbook -c local -i $_workdir/' >/dev/null || rm -rf --one-file-system -- $_workdir";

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
  ///
  /// [brought] is an identity that `bring-identity` put on the server instead: it is checked there, and none of the
  /// server's error words are said from then on, since a failing server could have put a key into them.
  Future<int> up(HostPlan plan, {CarriedIdentity? identity, BroughtIdentity? brought}) {
    if (identity != null && brought != null) throw ArgumentError('A setup takes one identity.');
    return _withLock(plan, () => _up(plan, identity, brought));
  }

  /// Takes the identity [brought] off the server for an `up` of [plan] that is refused before it runs, or says as a note
  /// that it may still lie there.
  ///
  /// Nothing happens where another run holds the server's lock: the identity may be the one it is setting up with.
  Future<void> takeAway(HostPlan plan, BroughtIdentity brought) async {
    try {
      await _withLock(plan, () async {
        await _removeBrought(server.address, brought);
        return Exit.done;
      }, quiet: true);
    } on Exception {
      _write(const Step('note', StepState.note, words: identityMayBeLeft));
    }
  }

  /// Whether the server's own error words are left out.
  bool _withheld = false;

  /// The host key the server answered with.
  String? _answering;

  /// Runs [run] while no other command works on the server; [quiet] says nothing of one that does.
  Future<int> _withLock(HostPlan plan, Future<int> Function() run, {bool quiet = false}) async {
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
      final permissions = await Process.run('chmod', ['--', '700', file.parent.path]);
      if (permissions.exitCode != 0 || ((await file.parent.stat()).mode & 0x1ff) != 0x1c0) {
        throw FileSystemException('Cannot keep the host state directory private (0700)', file.parent.path);
      }
    }
    final handle = await file.open(mode: FileMode.append);
    try {
      try {
        await handle.lock(FileLock.exclusive);
      } on FileSystemException {
        if (quiet) return Exit.waiting;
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

  Future<int> _up(HostPlan plan, CarriedIdentity? identity, BroughtIdentity? brought) async {
    _withheld = brought != null;
    var broughtLeft = brought != null;
    Directory? checkedCollection;
    // Where the identity may lie on the host until the play took it, or this run removed it.
    String? identityAt;
    String? preparedAt;
    _ownSteps = upSteps;
    _write(Step('plan', StepState.plan, steps: _ownSteps));
    try {
      plan.preparationSettings.check();
      // Validate the endpoint before it reaches SSH, not only after setup has changed it.
      if (plan.person == null) {
        PreparedHost.read({
          'name': plan.hostName,
          'address': server.address,
          'ssh_port': 22,
          'ssh_host_key': server.hostKey,
          'services': plan.preparationSettings.localServices,
        });
      }
      final source = plan.collection ?? carriedCollection(collectionRelease.fileName, executable: resolvedExecutable);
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
      if (!await _reach(first: brought?.sshHostKey)) return Exit.unreachable;
      final address = server.address;
      if (brought != null) {
        if (await _refusedBrought(address, brought) case final code?) return code;
      }
      // The check, where the collection holds one: before this run's first change, and so on any way in.
      if (readHostCheckFiles(bytes) case final check?) {
        final answer = await askHostCheck(
          check,
          choices: hostCheckChoices(plan.preparationSettings, personUid: plan.person?.uid),
          send: hostCheckSender(remote, address),
        );
        if (!answer.passed) {
          _write(
            Step(
              'copy',
              StepState.refused,
              fix: _withheld && !answer.answered
                  ? 'The check gave no answer, so nothing was installed.'
                  : answer.refusalWords,
            ),
          );
          return Exit.refused;
        }
      }
      _write(const Step('copy', StepState.started));
      var result = await remote.run(address, 'root', _checkWorkdir);
      if (result.exitCode != 0) return _refused('copy', result, 'The host refused the preparation folder.');
      preparedAt = address;
      result = await remote.copy(address, 'root', checkedSource.path, '$_workdir/collection.tar.gz');
      if (result.exitCode != 0) return _refused('copy', result, 'The collection could not be copied.');
      result = await remote.run(address, 'root', 'cat > $_workdir/inventory.yml', input: _inventory(plan));
      if (result.exitCode != 0) return _refused('copy', result, 'The inventory could not be copied.');
      if (identity != null) {
        // Checked before the machine file's step makes the folder: nothing may go through a link placed there.
        result = await remote.run(address, 'root', identityFolder);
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
        result = await remote.run(address, 'root', identityInstall(identity.digest), input: identity.text);
        if (result.exitCode != 0) return _refused('copy', result, 'The host identity did not arrive as it was sent.');
      }
      _write(const Step('copy', StepState.done));
      _write(const Step('ansible', StepState.started));
      result = await remote.run(
        address,
        'root',
        "set -e; if command -v cloud-init >/dev/null; then cloud-init status --wait >/dev/null || [ \$? -le 2 ]; fi\n"
            '${_collectionCheck(expected.toLowerCase())}'
            '$_installAnsible'
            'env LC_ALL=C.UTF-8 LANG=C.UTF-8 $_ansibleHome ansible-galaxy collection install --force -p $_collections $_workdir/collection.tar.gz >/dev/null',
      );
      if (result.exitCode != 0) return _refused('ansible', result, 'Ansible or the collection did not install.');
      _write(const Step('ansible', StepState.done));
      final played = await _play(address, plan, 'porelo.host.up');
      if (played.code != Exit.done) return played.code;
      if (plan.person != null) {
        // Such a server has no host record: that it is the one meant, the host key pinned by every ssh says.
        _write(Step('up', StepState.done, address: address, admin: 'root'));
        return Exit.done;
      }
      final completed = played.host;
      // Set up with an identity, the host answers with the identity's host key now, and only with that one.
      final own = identity?.ed25519 ?? brought?.sshHostKey;
      final pinned = own ?? server.hostKey;
      if (completed == null || completed.sshHostKey != pinned) {
        throw FormatException(
          own == null
              ? 'The host did not confirm completion with its pinned SSH key.'
              : "The host did not confirm completion with its identity's SSH host key; nothing was pinned anew.",
        );
      }
      if (own != null) {
        // The play took the identity and removed it itself.
        identityAt = null;
        broughtLeft = false;
        await trust?.call(address, own);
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
      if (broughtLeft) await _removeBrought(server.address, brought!);
      if (preparedAt case final address?) await _removePreparation(address);
    }
  }

  /// Takes away what the preparation needed only while it ran; where that fails, says so as a note.
  Future<void> _removePreparation(String address) async {
    try {
      final removed = await remote.run(address, 'root', _removeWorkdir);
      if (removed.exitCode == 0) return;
    } on Exception {
      // Said below, as a removal that did not happen.
    }
    _write(const Step('note', StepState.note, words: 'The folder $_workdir may be left on the server.'));
  }

  /// Removes the identity a run that did not finish left on the host, once; where that fails, says so as a note.
  Future<void> _removeIdentity(String address) async {
    try {
      final removed = await remote.run(address, 'root', identityRemoval);
      if (removed.exitCode == 0) return;
    } on Exception {
      // Said below, as a removal that did not happen.
    }
    _write(const Step('note', StepState.note, words: identityMayBeLeft));
  }

  /// Removes the identity [brought] that no play took, and no other one; where that fails, says so as a note.
  ///
  /// The play may have changed the server's host key already, so either is taken.
  Future<void> _removeBrought(String address, BroughtIdentity brought) async {
    try {
      for (final key in [brought.sshHostKey, server.hostKey]) {
        await trust?.call(address, key);
        final removed = await remote.run(address, 'root', identityRemovalOf(brought.sha256));
        if (removed.exitCode == 0) return;
        if (!_keyRefused(removed)) break;
      }
    } on Exception {
      // Said below, as a removal that did not happen.
    }
    _write(const Step('note', StepState.note, words: identityMayBeLeft));
  }

  /// Why the identity [brought] is not what the play would find, or null where it is.
  ///
  /// A server that already answers with its key has imported it, so none has to lie there any more.
  Future<int?> _refusedBrought(String address, BroughtIdentity brought) async {
    final checked = await remote.run(address, 'root', identityCheck(brought.sha256));
    final imported = _answering == brought.sshHostKey;
    if (checked.exitCode == 0 || imported && checked.exitCode == identityMissing) return null;
    if (checked.exitCode == 255) return _unreachable('copy', sshReachedNothing(checked));
    return _refused('copy', checked, switch (checked.exitCode) {
      identityMissing || identityAnother when !imported =>
        '$identityNotThere. Bring it again, then go on. Nothing changed on the machine.',
      identityAnother => 'Another identity lies in $identityPlace on the server: remove it there as root.',
      identityFolderForeign => "The host's setup folder is not root's alone, so its identity is not used.",
      _ => 'The server did not say whether its identity lies there.',
    });
  }

  /// Takes Porelo off [plan]'s server by the collection's down play. The server itself stays the person's.
  ///
  /// **Nothing is said to be off before that play finished**: a copy that failed may have left the only copy of its
  /// data there. The play's own line says what failed. [purge] removes only the named accounts, before the play.
  ///
  /// [identityKey] is the host key of an identity its setup may have imported: the server is then taken by that one or
  /// by the one given.
  Future<int> down(HostPlan plan, {List<String> purge = const [], String? identityKey}) async {
    try {
      for (final login in purge) {
        checkPurgeLogin(login);
      }
    } on FormatException catch (error) {
      _write(Step('purge', StepState.refused, fix: error.message));
      return Exit.usage;
    }
    return _withLock(plan, () => _down(plan, purge.toSet(), identityKey));
  }

  /// Reads memberships as root over the pinned host key, or over [identityKey] as [down] takes it, without running a play
  /// or changing the host.
  Future<int> memberships(HostPlan plan, {String? identityKey}) async {
    const step = 'org-status';
    try {
      plan.check();
      _write(const Step(step, StepState.started));
      final address = server.address;
      await _login(identityKey);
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

  Future<int> _down(HostPlan plan, Set<String> purge, String? identityKey) async {
    _ownSteps = downSteps;
    _write(Step('plan', StepState.plan, steps: _ownSteps));
    final address = server.address;
    await _login(identityKey);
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
      '$_checkWorkdir\ncat > $_workdir/inventory.yml',
      input: _inventory(plan),
    );
    if (copied.exitCode != 0) return _refused('copy', copied, 'the host refused the teardown inventory');
    final int played;
    try {
      played = (await _play(address, plan, 'porelo.host.down')).code;
    } finally {
      await _removePreparation(address);
    }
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

  /// Pins the host key the server answers with, [first] before the one given and no third one; without [first] nothing
  /// is asked of it.
  Future<void> _login(String? first) async {
    if (first == null) {
      await trust?.call(server.address, server.hostKey);
    } else {
      await _tryKeys(first, (_) {});
    }
  }

  /// Logs in as root with [first] pinned and, only where the server holds another key, with the one given.
  Future<RemoteResult> _tryKeys(String? first, void Function(String line) onLine) async {
    var reached = const RemoteResult(255, '');
    for (final key in {?first, server.hostKey}) {
      await trust?.call(server.address, key);
      reached = await remote.run(server.address, 'root', 'true', onLine: onLine);
      if (_keyRefused(reached)) continue;
      _answering = key;
      break;
    }
    return reached;
  }

  /// Pins the server's key and logs in as root once; false with the reason said where that fails.
  ///
  /// It is never asked again: a login refused once would only be refused more often, and could lock the person out.
  /// [first] is the key of an identity the server may have imported, tried before the one given.
  Future<bool> _reach({String? first}) async {
    _write(const Step('given', StepState.started));
    _write(const Step('given', StepState.done));
    _write(const Step('ssh', StepState.started));
    final answered = StringBuffer();
    final reached = await _tryKeys(first, answered.writeln);
    if (_keyRefused(reached)) {
      _write(
        Step(
          'ssh',
          StepState.refused,
          fix:
              '$hostKeyNotFiled, so this try changed nothing on it. An install changes the key, so one fetched '
              'before it finished is not the key it holds now. Enter the key again and compare it on the machine.',
          words: _shown([reached.stderr, answered.toString()].where((part) => part.isNotEmpty).join('\n')),
        ),
      );
      return false;
    }
    if (reached.exitCode == 255) {
      _unreachable(
        'ssh',
        _withheld
            ? sshReachedNothing(reached)
            : [reached.stderr, answered.toString()].where((part) => part.isNotEmpty).join('\n'),
      );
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
          words: _shown(words),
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
      'env LC_ALL=C.UTF-8 LANG=C.UTF-8 $_ansibleHome ANSIBLE_COLLECTIONS_PATH=$_collections:$_packagedCollections '
          'ANSIBLE_STDOUT_CALLBACK=porelo.host.lines ansible-playbook -c local -i $_workdir/inventory.yml $playbook',
      onLine: (line) {
        final over = hostProblem != null || failed != null || waiting != null;
        Step? step;
        try {
          step = _relayed(line, address, plan);
        } on FormatException catch (error) {
          if (!over) refuseHost(_shown(error.message) ?? 'The host record of the server cannot be read.');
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
    final said = decoded['msg'] as String?;
    final words = said == null || state == 'note' ? said : _shown(said);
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
      'ok' ||
      'changed' ||
      'skipped' => Step(name, StepState.done, text: text, seconds: seconds, words: words, skipped: state == 'skipped'),
      // Where `up` refuses for a secret it then takes on its own call, the call needs the host and its login user.
      'failed' => Step(
        name,
        StepState.refused,
        fix: _withheld ? 'The step failed on the server. Its words are not shown, as they could hold a key.' : words,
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

  /// The server's own [words], or null where they are left out.
  String? _shown(String words) => _withheld ? null : words;

  static bool _keyRefused(RemoteResult result) => result.stderr.contains('Host key verification failed');

  int _refused(String step, RemoteResult result, String fix) {
    _write(Step(step, StepState.refused, fix: fix, words: result.stderr.isEmpty ? null : _shown(result.stderr)));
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

  /// The collection's inventory version 3: a server without an organization is its kind `local`, which names its first
  /// person and reads its own name itself.
  Map<String, Object> _inventoryVariables(HostPlan plan) {
    final settings = plan.preparationSettings;
    return {
      'porelo_host_inventory_version': 3,
      if (plan.person case final person?) ...{
        'porelo_host_installation': 'local',
        'porelo_host_person': person.login,
      } else ...{
        'porelo_host_installation': 'host',
        'porelo_host_name': plan.hostName,
      },
      'porelo_host_features': List<String>.of(settings.features),
      if (settings.vmPool case final pool?) 'porelo_host_vm_pool': pool.stored,
      'porelo_host_people': ?settings.people,
      ...settings.roleSettings,
      'porelo_host_distribution': plan.distribution,
    };
  }
}
