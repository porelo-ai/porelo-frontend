import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_host/porelo_host.dart' show BroughtIdentity, poreloHostSshConfig;

import '../../app/host_runs.dart';
import '../../app/host_session.dart' show poreloHostCommandLine;
import '../../app/machines.dart';
import '../../app/pty.dart' show TerminalStillRunning;
import '../../app/session.dart' show OpenTerminal;
import '../../app/settings.dart';
import '../machine_page.dart' show WaitingCard;
import '../pick_a_file.dart';
import '../tokens.dart';
import '../unlock_terminal.dart';

/// Keeps a server's identity in the person's KeePassXC, shows it as a code to write down, and brings it back onto a new
/// server: each in a terminal of this computer, where `porelo-host` asks and shows, and which is overwritten at its end.
/// No private key and no code passes through this program but as what a terminal draws.
class ServerIdentity {
  /// Opens its terminals under [context], by [open].
  const ServerIdentity({
    required this.context,
    required this.machines,
    required this.runs,
    required this.settings,
    required this.pick,
    this.open,
  });

  /// The window; unmounted once it is gone.
  final BuildContext Function() context;

  /// Where a server's published ssh configuration is found.
  final Machines machines;

  /// What is kept of each server.
  final HostRuns Function() runs;

  /// Names the person's KeePassXC file, where they set one.
  final Settings settings;

  /// Has the person name a file.
  final PickAFile pick;

  /// How a terminal is opened.
  final OpenTerminal? open;

  /// Why the identity of [host] cannot be read now, or null.
  String? whyNot(String host) {
    final access = runs().hostAccess;
    if (access == null) return 'the Porelo organization has not been read';
    if (access.unavailable(host) case final why?) return why;
    return access.cardKey(host) == null ? 'its card names no SSH host key to check the server by' : null;
  }

  /// The person's KeePassXC file: the one their settings name, or the one they choose now; null for none.
  Future<String?> chooseKeePassXc() async =>
      settings.secretsFile ?? await pick(title: 'Your KeePassXC file', initialDirectory: null);

  List<String> _reading(String verb, String host) {
    final machine = machines.all.where((each) => each.hostCard?.name == host).firstOrNull;
    return [
      verb,
      ...['--host-name', host],
      ...['--ssh-config', machine?.sshConfig ?? poreloHostSshConfig(host)],
      ...['--card-key', runs().hostAccess!.cardKey(host)!],
    ];
  }

  /// Keeps the identity of [host] in KeePassXC, in the file it is kept in already or the person's own; answers how it
  /// went, or null where the window went before it was started.
  Future<IdentityKeeping?> keep(String host) async {
    if (whyNot(host) case final why?) return IdentityKeeping(host, IdentityKeepingState.refused, why: why);
    final before = runs().identityFile(host);
    final file = before.isNotEmpty ? before : await chooseKeePassXc();
    // A window that went is no answer of the person's.
    if (!context().mounted) return null;
    if (file == null) return IdentityKeeping(host, IdentityKeepingState.noFile);
    var said = '';
    final code = await _run(
      title: 'Keep the identity of $host',
      explanation:
          'Porelo asks for the password of $file in the terminal, gives it to KeePassXC and keeps it nowhere. The '
          'identity goes from the server straight into that file, as the entry porelo-host/$host, and '
          'never through this program.',
      command: [..._reading('keep-identity', host), '--keepassxc', file],
      stillWorking: 'Waiting for the password.',
      completed: 'The identity of $host is kept in $file.',
      lastLine: (line) => said = line,
    );
    if (code != 0) {
      return IdentityKeeping(
        host,
        IdentityKeepingState.refused,
        why: const {64, 65, 69}.contains(code) && said.isNotEmpty ? said : 'It was not kept.',
      );
    }
    await runs().identityAnswered(host, file: file);
    return IdentityKeeping(host, IdentityKeepingState.kept);
  }

  /// Shows the recovery code of [host], to be written down.
  Future<void> showCode(String host) async {
    if (whyNot(host) != null) return;
    final code = await _run(
      title: 'The recovery code of $host',
      explanation:
          'Write it down by hand and keep it like a spare key of your house. With it a new server can be set up as '
          '$host. Whoever finds it can pretend to be $host and catch what is sent to it, such as your forge token. By '
          'itself it opens neither the server nor a repository.\n\n'
          'If the paper is lost: set the server up anew as a new server, or give it a new host key by hand as root and '
          'file that key in its card. The old code is then worth nothing.',
      command: _reading('show-code', host),
      stillWorking: 'The code goes when this is closed.',
      cancel: 'Close',
      asks: false,
      completed: 'The code is gone from this window.',
    );
    if (code == 0) await runs().identityAnswered(host);
  }

  /// Brings an identity back onto a new server, as [BringIdentity] says.
  Future<SetupIdentity?> bring({
    required String hostName,
    required String address,
    required String hostKey,
    required String cardKey,
    required String publicKey,
    required String file,
  }) async {
    if (!context().mounted) return null;
    final byCode = file.isEmpty;
    var said = '';
    final code = await _run(
      title: 'Bring back $hostName',
      explanation: byCode
          ? 'Type the recovery code group by group, with Enter after each. What you type is shown. Capital or small '
                'letters make no difference.'
          : 'Porelo asks for the password of $file in the terminal, gives it to KeePassXC and keeps it nowhere. The '
                'identity goes from that file straight to the server, and never through this program.',
      command: [
        'bring-identity',
        ...['--host-name', hostName],
        ...['--address', address],
        ...['--host-key', hostKey],
        ...['--card-key', cardKey],
        ...['--public-key', publicKey],
        if (byCode) '--code' else ...['--keepassxc', file],
      ],
      stillWorking: byCode ? 'Waiting for the next group.' : 'Waiting for the password.',
      completed: 'The identity of $hostName lies on the server.',
      // Closed by itself: until the setup keeps what was brought, only this window knows that it lies there.
      closesWhenDone: true,
      lastLine: (line) => said = line,
    );
    if (code != 0) return null;
    try {
      final brought = BroughtIdentity.read(said);
      // The command compared it already; this window starts nothing on another key than the card's either.
      return brought.sshHostKey == cardKey ? SetupIdentity(file: file, brought: brought) : null;
    } on FormatException {
      return null;
    }
  }

  Future<int?> _run({
    required String title,
    required String explanation,
    required List<String> command,
    required String completed,
    String stillWorking = stillRunningWords,
    String cancel = cancelItWords,
    bool asks = true,
    bool closesWhenDone = false,
    ValueChanged<String>? lastLine,
  }) async {
    try {
      final end = await runInATerminal(
        context(),
        title: title,
        explanation: explanation,
        machine: Machine.local(),
        command: poreloHostCommandLine(command),
        open: open,
        showCommand: false,
        completed: completed,
        stillWorking: stillWorking,
        cancel: cancel,
        cancelAsks: asks,
        pasteHint: asks,
        clears: true,
        finish: closesWhenDone ? (code) async => code == 0 : null,
        lastLine: lastLine,
        waitsOnItsProgram: true,
      );
      return end.code;
    } on TerminalStillRunning catch (still) {
      await still.end?.call();
      return await still.ended;
    }
  }

  /// The offer to keep the identity of [host], on its page until the person answers; none otherwise.
  List<Widget> offer(String host) => [
    if (runs().offersIdentity(host) && whyNot(host) == null)
      WaitingCard(
        key: ValueKey('identity-offer $host'),
        title: 'Keep the identity of $host',
        words: 'If the server is lost, a new one can then be set up as the same server.',
        more: [
          const SizedBox(height: Space.normal),
          Wrap(
            spacing: Space.small,
            runSpacing: Space.small,
            children: [
              FilledButton(
                key: const Key('identity-offer-keepassxc'),
                onPressed: () => unawaited(keep(host)),
                child: const Text('Keep it in KeePassXC…'),
              ),
              OutlinedButton(
                key: const Key('identity-offer-code'),
                onPressed: () => unawaited(showCode(host)),
                child: const Text('Show the recovery code…'),
              ),
              TextButton(
                key: const Key('identity-offer-not-now'),
                onPressed: () => unawaited(runs().identityAnswered(host)),
                child: const Text('Not now'),
              ),
            ],
          ),
        ],
      ),
  ];
}
