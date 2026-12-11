import 'dart:async';

import 'package:porelo_host/porelo_host.dart'
    show
        CentralToken,
        HostCardSsh,
        HostFilesRefused,
        SecretsFile,
        TypedCentralToken,
        organizationRefreshFeedCommand,
        sudoRefusal;

import 'declared_hand_on.dart';
import 'desk.dart';
import 'forge.dart';
import 'host_progress.dart' show HostProgress;
import 'host_token.dart';
import 'host_token_sources.dart';
import 'machines.dart';
import 'organization_source.dart';
import 'run_here.dart';
import 'settings/host_up_record.dart' show rootLoginsFirstOn;
import 'this_computer.dart' show processRefusal;
import 'token_giving.dart';
import 'window_log.dart' show windowLog;

/// What a terminal that feeds a token to a machine did: whether it started, its exit code, and the last line it
/// printed, empty where it printed none.
typedef TokenFeedEnd = ({bool started, int? code, String lastLine});

/// Runs [command] on [machine] in a terminal a person types into, and answers what came of it.
typedef TokenFeedTerminal = Future<TokenFeedEnd> Function({
  required String title,
  required String explanation,
  required Machine machine,
  required List<String> command,
  required String completed,
});

/// Hands a forge token to the servers of an organization this person administers: the declared token on by itself
/// where a server waits for it, and any token a person gave from one of its sources.
class OrganizationHostTokens {
  /// Constructor taking the machines watched, the organization this computer reads and its connections to its hosts,
  /// the one-at-a-time giving and the declared hand-on that report on its rows, and the token's step for a host.
  OrganizationHostTokens({
    required this.machines,
    required this.organization,
    required this.hostConnections,
    required this.tokens,
    required this.declaredHandOn,
    required this.stepFor,
    this.firstTokenTaken,
  });

  /// The machines watched.
  final Machines machines;

  /// The organization this computer reads, or null where it reads none.
  final Organization? organization;

  /// The connections to the organization's hosts, or null where this window reads none.
  final HostConnections? hostConnections;

  /// Gives a machine the token once at a time, wherever asked from.
  final TokenGiving tokens;

  /// What was handed on by itself, once per wait.
  final DeclaredHandOn declaredHandOn;

  /// Every source of a token asked for a host, and the one the person chooses given.
  final HostTokenStep Function(String host) stepFor;

  /// Runs once a host this window set up took its first token by root's login, so its setup goes on.
  final Future<void> Function(String host)? firstTokenTaken;

  /// Hands [host] the declared token without the token's page, as one of [tokens]: where none is declared, nothing
  /// opens and the rows ask as before.
  Future<HandOn> handOnDeclaredNow(String host) async {
    final done = await tokens.run(host, () async {
      final step = stepFor(host);
      final given = await step.handOnDeclared(onStep: (each) => declaredHandOn.report(host, each));
      final why = step.problem;
      switch (given) {
        case DeclaredGiving.given:
          return const HandOn(HandOnOutcome.handedOn);
        case DeclaredGiving.notDeclared:
          return const HandOn(HandOnOutcome.notDeclared);
        case DeclaredGiving.refused when why == noTokenWaitedWords(host):
          return const HandOn(HandOnOutcome.nothingWaits);
        case DeclaredGiving.refused:
          windowLog.warn('The token declared on this computer was not handed on to $host: $why');
          return HandOn(HandOnOutcome.refused, words: why);
        case DeclaredGiving.notRun:
          if (why != null) {
            windowLog.info('The token declared on this computer could not be handed on to $host yet: $why');
          }
          return HandOn(HandOnOutcome.notRun, words: why);
      }
    });
    // A press gives to the same host now: that is no answer, the wait is handed on once it ended.
    return done ?? HandOn(HandOnOutcome.notRun, words: tokens.busy(host));
  }

  /// Hands the declared token on by itself to each host this person administers that is heard waiting for it for a
  /// project, once per wait; a wait answered before is left to its rows until the host reports the project taken.
  /// [heardFrom] says what a machine said last; nothing is done once [stillHere] says the window is gone.
  void handOnDeclaredTokens({
    required bool Function() stillHere,
    required HostProgress? Function(Machine machine) heardFrom,
  }) {
    final view = organization?.view;
    final connections = hostConnections;
    if (!stillHere() || view == null || !view.holdsRoles || connections == null) return;
    for (final machine in machines.all) {
      final card = machine.hostCard;
      if (card == null) continue;
      final host = view.hosts.where((each) => each.name == card.name).firstOrNull;
      if (host == null || !host.admins.contains(view.me)) continue;
      final heard = heardFrom(machine);
      if (heard == null) continue;
      final waiting = {
        for (final project in heard.projects)
          if (connections.asksForToken(card.name, project)) project.project,
      };
      // A project the host took is a new wait once it waits again; one passing through another state is not.
      declaredHandOn.taken(card.name, {
        for (final project in heard.projects)
          if (project.state == 'carried') project.project,
      });
      if (waiting.isEmpty) continue;
      unawaited(declaredHandOn.forWaits(card.name, waiting));
    }
  }

  /// Gives [host] the token [answer] found: the declared one handed on by Porelo, the kept one fed over ssh, or the
  /// secrets file's in a terminal run by [feed]. [forge] names the organization's forge. Answers null once the host
  /// took it, or why not.
  Future<String?> giveTokenFrom(
    String host,
    TokenSourceAnswer answer, {
    required String forge,
    required bool Function() stillHere,
    required TokenFeedTerminal feed,
  }) async {
    final where = forge == 'central forge' ? 'the central forge' : forge;
    final machine = machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
    final card = machine?.hostCard;
    if (machine == null || card == null) return 'Connect to $host first.';
    // Decided before the token goes and never by a refusal: root's login only for a first setup's first token.
    final first = rootLoginsFirstOn(machines.settings.hostUps, host);
    final why = await _give(host, answer, forge, where, machine, card, first, stillHere, feed);
    if (why == null && first) await firstTokenTaken?.call(host);
    return why;
  }

  Future<String?> _give(
    String host,
    TokenSourceAnswer answer,
    String forge,
    String where,
    Machine machine,
    HostCardSsh card,
    bool first,
    bool Function() stillHere,
    TokenFeedTerminal feed,
  ) async {
    try {
      switch (answer) {
        case TokenSourceAnswer(source: TokenSource.declared, :final declared?):
          try {
            return handedOverWords(
              host,
              declared,
              handedOver: await organization!.source.handTokenTo(host, first: first),
            );
          } on OrganizationRefused catch (refused) {
            // The host takes a token only while a project of it waits for one.
            if (refused.exitCode == noTokenWaitedExit) return noTokenWaitedWords(host);
            return '$host was given no token: ${refused.words}';
          }
        case TokenSourceAnswer(source: TokenSource.typed):
          return await _feedSecrets(
            host,
            forge,
            where,
            machine,
            card,
            TypedCentralToken(forge),
            first,
            stillHere,
            feed,
          );
        case TokenSourceAnswer(source: TokenSource.secretsFile, :final secrets?):
          return await _feedSecrets(host, forge, where, machine, card, secrets, first, stillHere, feed);
        default:
          return noTokenWords(host, forge);
      }
    } on HostFilesRefused catch (refused) {
      return refused.message;
    } on FormatException catch (refused) {
      return refused.message;
    } on WorkspaceRefused catch (refused) {
      return refused.words;
    } on ForgeRefused catch (refused) {
      return refused.words;
    } on Object catch (failed) {
      final why = processRefusal(failed);
      if (why == null) rethrow;
      return 'This computer could not run ssh, so $host was given no token: $why';
    }
  }

  Future<String?> _feedSecrets(
    String host,
    String forge,
    String where,
    Machine machine,
    HostCardSsh card,
    CentralToken secrets,
    bool first,
    bool Function() stillHere,
    TokenFeedTerminal feed,
  ) async {
    final command = organizationRefreshFeedCommand(
      first: first,
      card: card,
      config: machine.sshConfig,
      token: secrets,
      environment: machines.tunnels.configEnvironment ?? desk.environment,
      windows: desk.isWindows,
    );
    if (!stillHere()) return null;
    final end = await feed(
      title: 'Give $host your $forge token, once',
      explanation:
          '$host has no account at $where. For setup it uses your $forge token once to add read-only keys '
          "to the Porelo organization's repository and any waiting projects' central repositories, and to copy those "
          'projects to its own forge. From then on it reads with those keys. It does not keep the token. '
          'The token must be allowed to administer those repositories (Administration: write) and read their contents. '
          '${_centralTokenWords(secrets, host)}',
      machine: machine,
      command: command,
      completed: '$host took the token.',
    );
    if (end.started && end.code == 0) return null;
    if (!end.started) return '$host was given no token: its terminal could not be opened.';
    final last = end.lastLine.trim();
    if (!first) {
      if (sudoRefusal(host, card.login, end.code ?? 0, last) case final refused?) return refused;
    }
    return '$host did not take the token: ${last.isEmpty ? 'its terminal ended with code ${end.code}' : last}';
  }

  /// What a terminal feeding the central token to [target] will ask of the person.
  static String _centralTokenWords(CentralToken token, String target) => token is SecretsFile
      ? 'Type the master password of your secrets file into the terminal. The terminal reads the central forge token '
            'from that file and sends it to $target on its standard input; this window does not see or keep it.'
      : token is TypedCentralToken
      ? "Type the organization owner's admin token for ${token.forge} into the terminal. It is not echoed and goes to "
            '$target on its standard input; this window does not see or keep it.'
      : 'The terminal sends the central forge token this instance was started with to $target on its standard input, '
            'and asks nothing.';
}
