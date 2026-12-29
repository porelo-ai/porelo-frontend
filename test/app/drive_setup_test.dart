import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/drive_setup.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/tresorit_fixture.dart';

/// A machine that records every command and what was sent to it, and answers as told.
class _Recording extends MachineSetup {
  _Recording(String home, {this.checkPasses = true}) : super(home: home);

  final bool checkPasses;
  final asUserCommands = <String>[];
  final sent = <String, List<int>>{};
  final rootScripts = <String>[];

  /// Every call in order, with the `Host` entry it went through.
  final log = <String>[];
  final aliases = <String>{};

  @override
  Future<ProcessResult> asUser(String alias, String command) async {
    asUserCommands.add(command);
    aliases.add(alias);
    log.add('run $command');
    if (command.contains('mktemp -d')) return ProcessResult(0, 0, '/home/agent/.cache/porelo-tresorit.Ab12Cd\n', '');
    if (command.contains('/bin/bash -c') && !checkPasses) {
      return ProcessResult(0, 1, '', 'signing.pem: verification failed');
    }
    if (command.contains('-p status')) return ProcessResult(0, 0, 'Logged in as:\tme@example.org\n', '');
    return ProcessResult(0, 0, '', '');
  }

  @override
  Future<ProcessResult> asUserLive(String alias, String command, void Function(String) onLine) async {
    final result = await asUser(alias, command);
    if (result.exitCode == 0) onLine('PORELO_TRESORIT_INSTALLING');
    return result;
  }

  @override
  Future<ProcessResult> sendToUser(String alias, String path, List<int> bytes, {void Function(int)? onProgress}) async {
    sent[path] = bytes;
    aliases.add(alias);
    log.add('send $path');
    onProgress?.call(bytes.length);
    return ProcessResult(0, 0, '', '');
  }
}

void main() {
  late Directory home;

  setUp(() => home = Directory.systemTemp.createTempSync('drive-setup-'));
  tearDown(() => home.deleteSync(recursive: true));

  group('the drive', () {
    late TresoritFixture fixture;
    late Uint8List installer;
    late String pin;
    setUp(() async {
      fixture = TresoritFixture(home);
      final made = await fixture.certificates('tresorit');
      installer = await fixture.installer('tresorit', [made.signing, made.ca]);
      pin = fixture.fingerprint(made.ca);
    });

    DriveSetup runOn(_Recording machine, {String? pinned}) => DriveSetup(
      machine: const Machine(name: 'x', socketPath: '/unused'),
      alias: 'porelo-x',
      workUser: 'agent',
      setup: machine,
      download: (_) async => installer,
      installerPin: pinned ?? pin,
    );

    // Harm: Tresorit's client installed as root or Porelo's account, or an installer run before it was checked.
    test('a chosen drive is installed as that user alone, from an installer checked there first', () async {
      final machine = _Recording(home.path);
      final run = runOn(machine);
      await run.install();
      expect(run.saidIsBad, isFalse, reason: run.said);
      expect(run.installed, isTrue);
      expect(machine.rootScripts, isEmpty, reason: 'nothing of it as root');
      expect(machine.aliases, {run.alias}, reason: 'everything through the work user\'s own entry');
      int at(String prefix) => machine.log.indexWhere((each) => each.startsWith(prefix));
      final checking = machine.log.indexWhere((each) => each.contains('/bin/bash -c'));
      expect(checking, greaterThan(-1));
      for (final name in ['installer.run', 'signature.bin', 'signing.pem', 'ca.pem']) {
        final sent = machine.log.indexWhere((each) => each.endsWith('/$name'));
        expect(
          sent,
          allOf(greaterThan(at('run umask 077 && /usr/bin/mkdir')), lessThan(checking)),
          reason: '$name between',
        );
      }
      expect(at('send .config/systemd/user/tresorit-daemon.service'), greaterThan(checking));
      expect(machine.log.indexWhere((each) => each.contains('enable --now')), greaterThan(at('send .config/systemd')));
      const folder = '/home/agent/.cache/porelo-tresorit.Ab12Cd';
      expect(
        machine.sent.keys,
        containsAll(['$folder/installer.run', '$folder/signature.bin', '$folder/signing.pem', '$folder/ca.pem']),
      );
      expect(machine.sent['$folder/installer.run'], installer, reason: 'the installer as fetched, which is what runs');
      final check = machine.asUserCommands.indexWhere((each) => each.startsWith('/bin/bash -c'));
      expect(check, greaterThan(-1));
      expect(machine.asUserCommands[check], contains('/usr/bin/openssl verify'));
      expect(
        machine.asUserCommands.indexWhere((each) => each.contains('enable --now tresorit-daemon.service')),
        greaterThan(check),
        reason: 'the daemon only after the installer passed and ran',
      );

      await run.checkLogin();
      expect(run.signedInAs, 'me@example.org');
      run.tresor = 'my files';
      await run.sync();
      expect(machine.asUserCommands.last, contains("sync --start 'my files' --path"));
      expect(run.synced, 'my files');
    }, skip: TresoritFixture.skip);

    test('an installer the machine refuses, or one under another CA, never runs and starts nothing', () async {
      final refusing = _Recording(home.path, checkPasses: false);
      final run = runOn(refusing);
      await run.install();
      expect(run.saidIsBad, isTrue);
      expect(run.said, contains('did not pass its check'));
      expect(run.installed, isFalse);
      expect(refusing.asUserCommands.where((each) => each.contains('tresorit-daemon')), isEmpty);
      expect(
        refusing.asUserCommands.last,
        '/usr/bin/rm -rf -- /home/agent/.cache/porelo-tresorit.Ab12Cd',
        reason: 'the folder goes even where the check never ran',
      );

      final foreign = _Recording(home.path);
      final other = runOn(foreign, pinned: 'ab' * 32);
      await other.install();
      expect(other.said, contains('pinned fingerprint'));
      expect(foreign.sent, isEmpty, reason: 'nothing is sent before the pinned CA is found');
      expect(foreign.asUserCommands, isEmpty);
    }, skip: TresoritFixture.skip);

    test('a tresor name or an e-mail that would reach the shell as more than a word is refused or quoted', () async {
      final machine = _Recording(home.path);
      final run = runOn(machine);
      for (final bad in ["a'b", r'a$(id)', 'a;b', '', '-x']) {
        run.tresor = bad;
        await run.sync();
        expect(run.saidIsBad, isTrue, reason: bad);
      }
      expect(machine.asUserCommands, isEmpty);
      for (final bad in ["me'@example.org", r'me$(id)@example.org', 'me @example.org', '-me', '']) {
        expect(() => run.loginCommand(bad), throwsFormatException, reason: bad);
      }
      expect(
        run.loginCommand('me+drive@example.org').last,
        contains('--email me+drive@example.org --password-on-stdin'),
      );
    }, skip: TresoritFixture.skip);
  });
}
