import 'dart:async';

import 'package:flutter/material.dart';

import '../app/this_computer.dart';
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
    Map<String, String>? environment,
  }) : environment = environment ?? localEnvironment;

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

  /// The identity the lost-key dialog runs on, a fake-backed one in tests.
  final IdentityModel? model;

  /// Where `XDG_CONFIG_HOME` and `HOME` are read, for the new card's file.
  final Map<String, String> environment;

  /// Makes a backup key for [scope] against [base], the revision the page read.
  Future<void> makeBackup(BuildContext context, {required BackupScope scope, required String base}) =>
      _asking(context, BackupKeyRequest(scope: scope, use: BackupKeyUse.make, base: base, receipts: receipts));

  /// Puts the new card made here in place of the lost key, signed by the backup key of [scope], against [base].
  Future<void> useBackup(BuildContext context, {required BackupScope scope, required String base}) =>
      _asking(context, BackupKeyRequest(scope: scope, use: BackupKeyUse.replace, base: base, receipts: receipts));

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

  Future<void> _asking(BuildContext context, BackupKeyRequest request) async {
    final String? words;
    try {
      words = await request.attempt(() => _attempt(context, request));
    } on BackupKeyRefused catch (refused) {
      if (context.mounted) await _say(context, _title(request), refused.words);
      return;
    }
    if (words != null && context.mounted) await _say(context, _title(request), words);
  }

  static String _title(BackupKeyRequest request) => BackupKeyAttempt.title(request);

  /// One attempt: the file asked for, the terminal, and the words to say; none when the person put it away.
  Future<String?> _attempt(BuildContext context, BackupKeyRequest request) =>
      BackupKeyAttempt(environment: environment).attempt(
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
            lastLine: (line) => last = line,
            waitsOnItsProgram: true,
            answersForTheWindow: true,
          );
          return (started: end.started, code: end.code, lastLine: last);
        },
      );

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
