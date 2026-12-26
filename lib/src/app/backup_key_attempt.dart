import 'dart:async';
import 'dart:io' show ProcessException;

import 'identity.dart';
import 'key_recovery.dart';
import 'pty.dart' show TerminalStillRunning;
import 'run_here.dart' show WorkspaceRefused;
import 'run_porelo.dart';

/// What the terminal of one backup-key attempt answered: whether its program started, the exit code it ended with,
/// and the last line it printed.
typedef BackupKeyTerminalEnd = ({bool started, int? code, String lastLine});

/// One attempt at making or using a backup key: the file asked for, Porelo run in a terminal, the request ended,
/// and the words to say. **From the start on the request is kept**: a terminal that never opened restores it.
class BackupKeyAttempt {
  /// Constructor taking how the new card's file is asked for, how Porelo's command is seen to run here, and how the
  /// command is named here; the real ones by default.
  BackupKeyAttempt({
    Future<String?> Function()? cardFile,
    Future<void> Function()? checkClient,
    this._commandHere = poreloClientCommandHere,
  }) : _cardFile = cardFile ?? Identity().cardFile,
       _checkClient = checkClient ?? Identity().checkClient;

  final Future<String?> Function() _cardFile;

  final Future<void> Function() _checkClient;

  final List<String> Function(List<String> command) _commandHere;

  /// What an attempt for [request] is called, above its terminal and its answer.
  static String title(BackupKeyRequest request) =>
      request.use == BackupKeyUse.make ? 'Make a backup key' : 'Use the backup key';

  /// Runs one attempt for [request], once Porelo's command is seen to run: a new file chosen by [chooseNewFile] to make a key, an existing one picked by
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
    // First, so nobody chooses a file for a command that cannot run.
    if (await _whyNoClient() case final why?) return why;
    final file = make
        ? await chooseNewFile(request.pending ? 'Choose the same file again' : 'Make the backup key here')
        : await pickAFile('Use this backup key');
    if (file == null || !stillHere()) return null;
    try {
      // Only a replacement names the new card; with no file for it the request refuses before anything is kept.
      final card = make ? null : await _cardFile();
      if (!stillHere()) return null;
      final command = _commandHere(await request.start(file, card: card));
      // From here the request is kept: a terminal that never opened restores it as it was.
      var opened = false;
      BackupKeyTerminalEnd? end;
      try {
        if (!stillHere()) return null;
        end = await inATerminal(
          command,
          explanation:
              (make
                  ? 'Porelo asks for the backup key’s passphrase twice in this terminal. It never passes through this '
                        'program. Keep the file offline, on a stick in a drawer, not on this computer.'
                  : 'Porelo reads the backup file once and asks its passphrase in this terminal. Neither passes through '
                        'this program, and nothing here keeps the file’s place.') +
              forgeTokenWords(command),
          opened: () => opened = true,
        );
        final done = await request.ended(code: end.code, lastLine: end.lastLine, file: file, started: end.started);
        return _doneWords(request, done, file);
      } finally {
        if (end == null && !opened) await _neverStarted(request, file);
      }
    } on FormatException catch (error) {
      return error.message;
    } on WorkspaceRefused catch (refused) {
      return refused.words;
    } on ProcessException {
      return _notStarted;
    } on NoIdentity catch (none) {
      return none.words;
    } on IdentityRefused catch (refused) {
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

  static const _notStarted = 'The command $poreloClient could not be started here. Nothing changed.';

  /// Why Porelo's command does not run here, or null where it does.
  Future<String?> _whyNoClient() async {
    try {
      await _checkClient();
      return null;
    } on WorkspaceRefused catch (refused) {
      return refused.words;
    } on ProcessException {
      return _notStarted;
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
