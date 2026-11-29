import 'dart:async';

import 'identity.dart';
import 'key_recovery.dart';
import 'pty.dart' show TerminalStillRunning;
import 'run_porelo.dart';

/// What the terminal of one backup-key attempt answered: whether its program started, the exit code it ended with,
/// and the last line it printed.
typedef BackupKeyTerminalEnd = ({bool started, int? code, String lastLine});

/// One attempt at making or using a backup key: the file asked for, Porelo run in a terminal, the request ended,
/// and the words to say. **From the start on the request is kept**: a terminal that never opened restores it.
class BackupKeyAttempt {
  /// Constructor taking the environment the card file is found in, and how Porelo's command is run here.
  BackupKeyAttempt({required this.environment, Future<List<String>> Function(List<String> command)? commandHere})
    : _commandHere = commandHere ?? poreloCommandHere;

  /// The environment the identity card is found in.
  final Map<String, String> environment;

  final Future<List<String>> Function(List<String> command) _commandHere;

  /// What an attempt for [request] is called, above its terminal and its answer.
  static String title(BackupKeyRequest request) =>
      request.use == BackupKeyUse.make ? 'Make a backup key' : 'Use the backup key';

  /// Runs one attempt for [request]: a new file chosen by [chooseNewFile] to make a key, an existing one picked by
  /// [pickAFile] to use one, and Porelo's command run by [inATerminal], which calls its `opened` once the terminal is
  /// open. Answers the words to say, or null when the person put it away or [stillHere] says the window went.
  Future<String?> attempt(
    BackupKeyRequest request, {
    required Future<String?> Function(String title) chooseNewFile,
    required Future<String?> Function(String title) pickAFile,
    required bool Function() stillHere,
    required Future<BackupKeyTerminalEnd> Function(
      List<String> command, {
      required String explanation,
      required void Function() opened,
    })
    inATerminal,
  }) async {
    final make = request.use == BackupKeyUse.make;
    final file = make
        ? await chooseNewFile(request.pending ? 'Choose the same file again' : 'Make the backup key here')
        : await pickAFile('Use this backup key');
    if (file == null || !stillHere()) return null;
    try {
      final command = await _commandHere(await request.start(file, card: Identity.cardFile(environment)));
      // From here the request is kept: a terminal that never opened restores it as it was.
      var opened = false;
      BackupKeyTerminalEnd? end;
      try {
        if (!stillHere()) return null;
        end = await inATerminal(
          command,
          explanation: make
              ? 'Porelo asks for the backup key’s passphrase twice in this terminal. It never passes through this '
                    'program. Keep the file offline, on a stick in a drawer, not on this computer.'
              : 'Porelo reads the backup file once and asks its passphrase in this terminal. Neither passes through '
                    'this program, and nothing here keeps the file’s place.',
          opened: () => opened = true,
        );
        final done = await request.ended(code: end.code, lastLine: end.lastLine, file: file, started: end.started);
        return _doneWords(request, done, file);
      } finally {
        if (end == null && !opened) await _neverStarted(request, file);
      }
    } on FormatException catch (error) {
      return error.message;
    } on PoreloNotStarted catch (refused) {
      return refused.words;
    } on TerminalStillRunning catch (still) {
      // Core may still write the key: the attempt runs until its program has ended.
      try {
        await still.ended;
      } on Object {
        // Its end could not be read: the request stays kept all the same.
      }
      return 'The terminal was put away while Porelo still ran in it, and its answer was not read. Porelo may have '
          'made it, so its request is kept: ask again, and it answers what it made under that request.';
    }
  }

  static String _doneWords(BackupKeyRequest request, BackupKeyDone done, String file) {
    if (request.use == BackupKeyUse.replace) return 'The backup key put your new card in place of the lost key.';
    final key = done.fingerprint == null ? 'The backup key' : 'The backup key ${done.fingerprint}';
    final kept = done.file != null && done.file != file ? ' Its file is ${done.file}, not $file.' : '';
    return '$key is filed for ${request.scope.words}.$kept';
  }

  static Future<void> _neverStarted(BackupKeyRequest request, String file) async {
    try {
      await request.ended(code: null, lastLine: '', file: file, started: false);
    } on BackupKeyRefused {
      // Its words say nothing ran, and nobody waits for them.
    }
  }
}
