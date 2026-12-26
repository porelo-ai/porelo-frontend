import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/backup_key_attempt.dart';
import 'package:porelo_frontend/src/app/key_recovery.dart';
import 'package:porelo_frontend/src/app/pty.dart' show TerminalStillRunning, closeBound;
import 'package:porelo_frontend/src/app/run_porelo.dart';
import 'package:porelo_frontend/src/app/settings.dart';

const _base = '56420b3';
const _file = '/media/usb/backup';
const _card = '/home/person/.config/porelo/identity/card';

String _idIn(List<String> command) => command[command.indexOf('--id') + 1];

/// The terminal of one attempt, recording what it was handed in [log] and ending as the test set it.
class _Terminal {
  _Terminal(this.log, {this.opens = true, this.end, this.fails});

  final List<String> log;

  /// Whether the terminal opens before it ends.
  final bool opens;

  /// What it ends with, given the command it ran; a JSON answer naming the request by default.
  final BackupKeyTerminalEnd Function(List<String> command)? end;

  /// What it throws in place of an end.
  final Object? fails;

  Future<BackupKeyTerminalEnd> call(
    List<String> command, {
    required String explanation,
    required void Function() opened,
  }) async {
    log.add('terminal ${command.join(' ')}');
    if (opens) opened();
    if (fails case final failure?) throw failure;
    return end?.call(command) ??
        (started: true, code: 0, lastLine: jsonEncode(<String, Object?>{'id': _idIn(command), 'file': _file}));
  }
}

void main() {
  late RecoveryReceipts receipts;

  setUp(() => receipts = SettingsReceipts(Settings(MemorySettingsStore())));

  BackupKeyRequest request({BackupKeyUse use = BackupKeyUse.make, String base = _base}) => BackupKeyRequest(
    scope: const BackupScope.organization(),
    use: use,
    base: base,
    receipts: receipts,
    random: Random(1),
  );

  /// Runs one attempt for [asked]: [file] chosen or picked, [terminal] as the terminal, [stillHere] as the window.
  Future<String?> attempt(
    BackupKeyRequest asked,
    List<String> log, {
    String? file = _file,
    _Terminal? terminal,
    bool Function()? stillHere,
    String? card = _card,
  }) =>
      BackupKeyAttempt(
        cardFile: () async => card,
        checkClient: () async {},
        commandHere: (command) {
          log.add('here');
          return command;
        },
      ).attempt(
        asked,
        chooseNewFile: (title) async {
          log.add('choose a new file: $title');
          return file;
        },
        pickAFile: (title) async {
          log.add('pick a file: $title');
          return file;
        },
        stillHere: stillHere ?? () => true,
        inATerminal: (terminal ?? _Terminal(log)).call,
      );

  test('a file not chosen does nothing and keeps no request', () async {
    final log = <String>[];
    final asked = request();

    final words = await attempt(asked, log, file: null);

    expect(words, isNull);
    expect(log, <String>['choose a new file: Make the backup key here']);
    expect(asked.pending, isFalse);
  });

  // Harm: a request kept, and a terminal opened, for a window the person closed.
  test('a window gone after the file was chosen starts no request', () async {
    final log = <String>[];
    final asked = request();

    final words = await attempt(asked, log, stillHere: () => false);

    expect(words, isNull);
    expect(log, <String>['choose a new file: Make the backup key here']);
    expect(asked.pending, isFalse);
  });

  test('a window gone once the request is kept opens no terminal and restores the request', () async {
    final log = <String>[];
    final asked = request();

    // The window goes while Porelo's command is made, after the request was kept.
    final words = await attempt(asked, log, stillHere: () => !log.contains('here'));

    expect(words, isNull);
    expect(log, <String>['choose a new file: Make the backup key here', 'here']);
    expect(asked.pending, isFalse, reason: 'a terminal that never opened leaves the request as it was');
  });

  test('a terminal that never opened restores the request, and its refusal is answered', () async {
    final log = <String>[];
    final asked = request();

    final words = await attempt(
      asked,
      log,
      terminal: _Terminal(log, opens: false, fails: const PoreloNotStarted('No terminal could be opened here.')),
    );

    expect(words, 'No terminal could be opened here.');
    expect(log, hasLength(3));
    expect(asked.pending, isFalse);
  });

  test('a terminal that never opened leaves an earlier request kept, under its id', () async {
    final log = <String>[];
    final earlier = await request().start(_file);
    final asked = request();

    await attempt(
      asked,
      log,
      terminal: _Terminal(log, opens: false, fails: const PoreloNotStarted('No terminal could be opened here.')),
    );

    expect(log.first, 'choose a new file: Choose the same file again');
    expect(asked.pending, isTrue);
    expect(asked.requestId, _idIn(earlier));
  });

  test('a terminal that did not start Porelo is refused as nothing changed, and the request dropped', () async {
    final log = <String>[];
    final asked = request();

    await expectLater(
      attempt(asked, log, terminal: _Terminal(log, end: (_) => (started: false, code: null, lastLine: ''))),
      throwsA(isA<BackupKeyRefused>().having((refused) => refused.words, 'words', contains('did not start Porelo'))),
    );
    expect(asked.pending, isFalse);
  });

  test('a key made is said with its fingerprint, and its request is done', () async {
    final log = <String>[];
    final asked = request();

    final words = await attempt(
      asked,
      log,
      terminal: _Terminal(
        log,
        end: (command) => (
          started: true,
          code: 0,
          lastLine: jsonEncode(<String, Object?>{'id': _idIn(command), 'fingerprint': 'SHA256:abc', 'file': _file}),
        ),
      ),
    );

    expect(log, hasLength(3));
    expect(log[1], 'here');
    expect(
      log[2],
      startsWith('terminal porelo-client identity backup-key --organization --out $_file --base $_base --id '),
    );
    expect(words, 'The backup key SHA256:abc is filed for ${const BackupScope.organization().words}.');
    expect(asked.pending, isFalse);
  });

  test('a key an earlier request made into another file names that file', () async {
    final log = <String>[];
    await request().start('/media/usb/backup.key');
    final asked = request();

    final words = await attempt(
      asked,
      log,
      terminal: _Terminal(
        log,
        end: (command) => (
          started: true,
          code: 0,
          lastLine: jsonEncode(<String, Object?>{'id': _idIn(command), 'file': '/media/usb/backup.key'}),
        ),
      ),
    );

    expect(log.first, 'choose a new file: Choose the same file again');
    expect(
      words,
      'The backup key is filed for ${const BackupScope.organization().words}. '
      'Its file is /media/usb/backup.key, not $_file.',
    );
    expect(asked.pending, isFalse);
  });

  test('a key used puts the new card of this computer in place, and says so', () async {
    final log = <String>[];
    final asked = request(use: BackupKeyUse.replace);

    final words = await attempt(asked, log);

    expect(log.first, 'pick a file: Use this backup key');
    expect(log.last, contains('--use $_file --card $_card'));
    expect(words, 'The backup key put your new card in place of the lost key.');
    expect(asked.pending, isFalse);
  });

  // Harm: a card's place guessed for this system, so another file or none is named to the command.
  test('with no card file in the answer nothing is run, and no request is kept', () async {
    final log = <String>[];
    final asked = request(use: BackupKeyUse.replace);

    final words = await attempt(asked, log, card: null);

    expect(words, 'No new card is kept on this computer.');
    expect(log, <String>['pick a file: Use this backup key']);
    expect(asked.pending, isFalse);
  });

  test('a request that cannot be made answers why, and opens no terminal', () async {
    final log = <String>[];
    final asked = request(base: '');

    final words = await attempt(asked, log);

    expect(words, 'The organization has no revision read yet. Read it again.');
    expect(log, <String>['choose a new file: Make the backup key here']);
    expect(asked.pending, isFalse);
  });

  // Harm: a recovery request left open, or dropped while Porelo may still write the key under it.
  test('a terminal put away while Porelo runs is waited for, and its request kept', () async {
    final log = <String>[];
    final asked = request();
    final ended = Completer<int>();
    var answered = false;

    final words = attempt(asked, log, terminal: _Terminal(log, fails: TerminalStillRunning(ended.future, closeBound)))
        .then((words) {
          answered = true;
          return words;
        });
    await pumpEventQueue();
    expect(answered, isFalse, reason: 'the attempt runs until its program ended');
    ended.complete(0);

    expect(
      await words,
      'The terminal was put away while Porelo still ran in it, and its answer was not read. Porelo may have '
      'made it, so its request is kept: ask again, and it answers what it made under that request.',
    );
    expect(asked.pending, isTrue);
  });

  test('a program whose end cannot be read keeps its request all the same', () async {
    final log = <String>[];
    final asked = request();
    final ended = Completer<int>();

    final words = attempt(asked, log, terminal: _Terminal(log, fails: TerminalStillRunning(ended.future, closeBound)));
    await pumpEventQueue();
    ended.completeError(StateError('its end was lost'));

    expect(await words, startsWith('The terminal was put away while Porelo still ran in it'));
    expect(asked.pending, isTrue);
  });

  test('an attempt is called by what it does', () {
    expect(BackupKeyAttempt.title(request()), 'Make a backup key');
    expect(BackupKeyAttempt.title(request(use: BackupKeyUse.replace)), 'Use the backup key');
  });
}
