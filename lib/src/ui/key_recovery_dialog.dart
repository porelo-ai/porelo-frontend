import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/backup_key_attempt.dart';
import '../app/identity.dart';
import '../app/key_recovery.dart';
import '../app/machines.dart';
import '../app/session.dart';
import 'identity_view.dart';
import 'pick_a_file.dart';
import 'unlock_terminal.dart';

/// What the organization's and a host's pages run for a person's keys: every passphrase stays in a terminal.
class KeyCommands {
  /// Constructor taking where requests are kept and the stand-ins tests replace.
  KeyCommands({
    required this.receipts,
    this.open,
    this.pickAFile = pickWithTheDesktop,
    this.chooseNewFile = chooseWithTheDesktop,
    this.writeCard = writeCardFile,
    this.model,
    this.secretsFile,
  });

  /// Where a request is kept for a retry.
  final RecoveryReceipts receipts;

  /// Opens the terminal; a stand-in in tests.
  final OpenTerminal? open;

  /// Asks for a backup key's file.
  final PickAFile pickAFile;

  /// Asks where a new backup key's file, or a lost key's new card, goes.
  final ChooseNewFile chooseNewFile;

  /// Writes a lost key's new card.
  final WriteCard writeCard;

  /// The identity the lost-key dialog runs on and the new card's file is asked of, a fake-backed one in tests.
  final IdentityModel? model;

  /// The person's KeePassXC file a forge's token is taken from, read when asked; null where none is declared.
  final String? Function()? secretsFile;

  /// Makes a backup key for [scope] against [base], the revision the page read.
  Future<void> makeBackup(BuildContext context, {required BackupScope scope, required String base}) =>
      _asking(context, scope, BackupKeyUse.make, base);

  /// Puts the new card made here in place of the lost key, signed by the backup key of [scope], against [base].
  Future<void> useBackup(BuildContext context, {required BackupScope scope, required String base}) =>
      _asking(context, scope, BackupKeyUse.replace, base);

  /// Opens the replacement of the person's own lost key; [places] are the ones they hold, which a backup key may serve,
  /// and [base] is the revision the page read.
  Future<void> replaceLostKey(BuildContext context, {required List<BackupScope> places, required String base}) =>
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialog) => ReplaceLostKeyDialog(
          model: model ?? IdentityModel(Identity()),
          open: open,
          places: places,
          chooseNewFile: chooseNewFile,
          writeCard: writeCard,
          useBackup: (scope) => useBackup(dialog, scope: scope, base: base),
        ),
      );

  Future<void> _asking(BuildContext context, BackupScope scope, BackupKeyUse use, String base) async {
    final request = BackupKeyRequest(
      scope: scope,
      use: use,
      base: base,
      receipts: receipts,
      secrets: secretsFile?.call(),
    );
    // Whether the person saw the terminal end: its refusal stood below it then.
    var read = false;
    final String? words;
    try {
      words = await request.attempt(() => _attempt(context, request, onRead: () => read = true));
    } on BackupKeyRefused catch (refused) {
      final unsaid = read ? refused.besides ?? refused.words : refused.words;
      if (unsaid.isNotEmpty && context.mounted) await _say(context, _title(request), unsaid);
      return;
    }
    if (words != null && context.mounted) await _say(context, _title(request), words);
  }

  static String _title(BackupKeyRequest request) => BackupKeyAttempt.title(request);

  /// One attempt: the file asked for, the terminal, and the words to say; none when the person put it away.
  Future<String?> _attempt(BuildContext context, BackupKeyRequest request, {required VoidCallback onRead}) {
    final core = model?.core ?? Identity();
    return BackupKeyAttempt(cardFile: core.cardFile, checkClient: core.checkClient).attempt(
      request,
      chooseNewFile: (title) => chooseNewFile(title: title),
      pickAFile: (title) => pickAFile(title: title),
      stillHere: () => context.mounted,
      inATerminal: (command, {required explanation, required opened}) async {
        var last = '';
        final end = await runInATerminal(
          context,
          title: _title(request),
          explanation: explanation,
          machine: Machine.local(),
          command: command,
          open: _toldWhenOpened(opened),
          // The forge's token may be typed here, so nothing typed is drawn.
          echo: false,
          lastLine: (line) => last = line,
          // Called only while the terminal stands, never for an end that came as it closed.
          finish: (_) async {
            onRead();
            return false;
          },
          waitsOnItsProgram: true,
          answersForTheWindow: true,
          stillWorking: 'Waiting for the passphrase.',
        );
        return (started: end.started, code: end.code, lastLine: last);
      },
    );
  }

  OpenTerminal _toldWhenOpened(void Function() opened) =>
      (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
        opened();
        return (open ?? openHere)(executable, arguments, columns: columns, rows: rows, echo: echo);
      };
}

Future<void> _say(BuildContext context, String title, String words) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('backup-key-said'),
    title: Text(title),
    content: Text(words),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
  ),
);
