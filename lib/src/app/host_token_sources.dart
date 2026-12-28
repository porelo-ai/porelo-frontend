import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart' show CredentialChecked, CredentialNeed, CredentialRecord;

import 'package:porelo_host/porelo_host.dart' show CentralToken;

import 'declared_hand_on.dart' show HandOverStep;
import 'organization_source.dart' show OrganizationRefused, hostFilesInTheWay;
import 'quiet_after_dispose.dart';

/// Where a host's forge token can come from, in the order they are asked.
enum TokenSource {
  /// The entry this computer's Porelo-Vault declares for the organization's forge; handed on by Porelo, never read.
  declared,

  /// The secrets file or the variable this window was started with, fed in a terminal.
  secretsFile,

  /// The organization owner's admin token, typed at a terminal here and fed on; the window never sees it.
  typed,
}

/// What asking one source came to.
enum TokenSourceState {
  /// It holds a token that can be given.
  found,

  /// It answered, and holds none.
  none,

  /// It could not be asked; never counted as none.
  failed,
}

/// What a hand-over of the declared entry, nobody pressing, came to.
enum DeclaredGiving {
  /// The host took the token.
  given,

  /// The hand-over ran, and Porelo or the host refused it; the step's problem says why.
  refused,

  /// The Porelo-Vault declares no token for the forge.
  notDeclared,

  /// It could not run: the host not reached, the Porelo-Vault not asked, or the step busy.
  notRun,
}

/// One source's answer, with the words that say it.
class TokenSourceAnswer {
  /// Keeps what [source] answered.
  const TokenSourceAnswer(this.source, this.state, this.words, {this.declared, this.secrets});

  /// Which source was asked.
  final TokenSource source;

  /// What it came to.
  final TokenSourceState state;

  /// What it answered, in the person's words.
  final String words;

  /// The person's token the vault holds, where [source] is [TokenSource.declared] and it was found.
  final CredentialRecord? declared;

  /// The secrets source, where [source] is [TokenSource.secretsFile] and it was found.
  final CentralToken? secrets;

  /// The source's name as the person reads it.
  String get name => switch (source) {
    TokenSource.declared => "This computer's Porelo-Vault",
    TokenSource.secretsFile => 'The secrets file',
    TokenSource.typed => "The organization owner's admin token, typed here",
  };
}

/// The title of what gives [host] a token of [forge]: the person's, or [theOwners] where only the organization owner's
/// will do.
String giveTokenTitle(String host, String forge, {required bool theOwners}) =>
    "Give $host ${theOwners ? "the organization owner's" : 'your'} $forge token, once";

/// Why this computer's Porelo-Vault could not be asked, in words; thrown, never read as an empty vault.
class DeclarationsUnread implements Exception {
  /// Keeps why.
  const DeclarationsUnread(this.words);

  /// Why, in the person's words.
  final String words;

  @override
  String toString() => words;
}

/// Asks every source of a forge token for a host, in order, and says what each answered.
class HostTokenSources {
  /// Asks [check] which of this computer's credentials answers [repository]'s git (throwing [DeclarationsUnread] where
  /// it cannot say), and [secrets] for the secrets file or variable.
  HostTokenSources({
    required this.forge,
    required this.repository,
    required this.check,
    required this.secrets,
    this.poreloHere = _always,
  });

  static bool _always() => true;

  /// The organization's forge, as the person names it.
  final String forge;

  /// The organization's repository address, which a declared entry matches; null where the organization names none.
  final String? repository;

  /// What this computer's Porelo answers for a need: which credential would serve it, as Porelo alone chooses.
  final Future<CredentialChecked> Function(CredentialNeed need) check;

  /// Whether this computer has a Porelo, whose vault may declare a token.
  final bool Function() poreloHere;

  /// The secrets file or variable, or null where none was chosen.
  final CentralToken? Function() secrets;

  /// Asks each source in order, stopping between reads where [stillHere] says the caller left.
  Future<List<TokenSourceAnswer>> ask({bool Function()? stillHere}) async {
    final declared = await _declared();
    if (stillHere != null && !stillHere()) return [declared];
    // The typed token comes last: it is always there to be typed, so it is offered only where nothing else is found.
    return [declared, _secrets(), _typed()];
  }

  /// Asks only this computer's Porelo-Vault for the entry it declares, the one source handed on without a choice.
  Future<TokenSourceAnswer> askDeclared() => _declared();

  Future<TokenSourceAnswer> _declared() async {
    if (!poreloHere()) {
      return const TokenSourceAnswer(
        TokenSource.declared,
        TokenSourceState.none,
        'This computer has no Porelo, so no vault here declares one.',
      );
    }
    final organization = repository;
    if (organization == null) {
      return const TokenSourceAnswer(
        TokenSource.declared,
        TokenSourceState.none,
        'The organization names no repository address, so no entry can match it.',
      );
    }
    try {
      // A host's setup adds its read keys to the repositories: the organization owner's admin token, never a sign-in's.
      final checked = await check(
        CredentialNeed(address: organization, service: 'git', function: 'admin', kind: 'token'),
      );
      final record = checked.record;
      final said = checked.detail.isEmpty ? '' : ' ${checked.detail}';
      return switch (checked.outcome) {
        'READY' when record != null => TokenSourceAnswer(
          TokenSource.declared,
          TokenSourceState.found,
          'It holds your token ${record.id} for ${record.instance.where}. Porelo hands it on itself; this window '
          'never reads it.',
          declared: record,
        ),
        'COLLIDES' => TokenSourceAnswer(
          TokenSource.declared,
          TokenSourceState.none,
          'It holds tokens that answer for $organization equally: ${checked.collidesWith.join(' and ')}. Porelo '
          'refuses to choose; forget one of them.',
        ),
        'NO_CREDENTIAL' => TokenSourceAnswer(
          TokenSource.declared,
          TokenSourceState.none,
          'It holds no admin token of yours for $organization: the organization owner declares one with '
          '`porelo credentials declare --service git:admin --kind token`.',
        ),
        'MISSING_VALUE' || 'EXPIRED' || 'FIELDS_CHANGED' when record != null => TokenSourceAnswer(
          TokenSource.declared,
          TokenSourceState.none,
          'It holds no token of yours for $organization that works now: ${record.id} is recorded, and Porelo says '
          '${checked.outcome}.$said',
        ),
        'CREDENTIAL_ENDED' => TokenSourceAnswer(
          TokenSource.declared,
          TokenSourceState.none,
          'The token ${record?.id ?? 'a sign-in'} granted for $organization has ended: sign in again.$said',
        ),
        'CREDENTIAL_UNAVAILABLE' => TokenSourceAnswer(
          TokenSource.declared,
          TokenSourceState.failed,
          'Porelo could not renew the token${record == null ? '' : ' ${record.id}'} for $organization now: try again in a '
          'moment.$said',
        ),
        // Anything else is no answer about the token: a shut vault, an address no adapter covers, a new outcome.
        _ => TokenSourceAnswer(
          TokenSource.declared,
          TokenSourceState.failed,
          "This computer's Porelo cannot say which token answers for $organization (${checked.outcome}).$said",
        ),
      };
    } on DeclarationsUnread catch (unread) {
      return TokenSourceAnswer(TokenSource.declared, TokenSourceState.failed, unread.words);
    } on Exception catch (error) {
      return TokenSourceAnswer(TokenSource.declared, TokenSourceState.failed, 'It could not be asked: $error');
    }
  }

  // A sign-in's token cannot add a machine's read key, which needs Administration: the owner's admin token does.
  TokenSourceAnswer _typed() => TokenSourceAnswer(
    TokenSource.typed,
    TokenSourceState.found,
    "The organization owner types an admin token for $forge (Administration: write) at a terminal on this computer. "
    'It goes to the machine on its standard input; this window does not see or keep it.',
  );

  TokenSourceAnswer _secrets() {
    try {
      return switch (secrets()) {
        final found? => TokenSourceAnswer(
          TokenSource.secretsFile,
          TokenSourceState.found,
          'A secrets file or variable was chosen; a terminal reads the token from it.',
          secrets: found,
        ),
        null => const TokenSourceAnswer(
          TokenSource.secretsFile,
          TokenSourceState.none,
          'No secrets file was chosen for this window, and no variable holds a token.',
        ),
      };
    } on Exception catch (error) {
      return TokenSourceAnswer(TokenSource.secretsFile, TokenSourceState.failed, 'It could not be read: $error');
    }
  }
}

/// Giving one host its forge token as a step of its own: connect, ask every source, give the one the person chooses.
class HostTokenStep extends ChangeNotifier with QuietAfterDispose {
  /// Gives [host] its token from [sources]; [connect] reaches the host first, [give] hands one source's token over and
  /// answers null once the host took it, or why not.
  HostTokenStep({required this.host, required this.sources, required this.connect, required this.give, this.heard});

  /// The host.
  final String host;

  /// Where a token can come from.
  final HostTokenSources sources;

  /// Connects to the host, throwing with why where it cannot.
  final Future<void> Function() connect;

  /// Hands the answer's token over; null once the host took it.
  final Future<String?> Function(TokenSourceAnswer answer) give;

  /// Asks the host what it now says, once it took a token, so that what shows it waiting follows its word.
  final Future<void> Function()? heard;

  List<TokenSourceAnswer>? _answers;
  bool _asking = false;
  bool _giving = false;
  bool _hearing = false;
  bool _given = false;
  Future<void>? _handing;
  String? _problem;

  /// Whether the last hand-over got an answer from [give], the token taken or refused, rather than failing to run.
  bool _answered = false;

  /// Every source's answer, once asked.
  List<TokenSourceAnswer>? get answers => _answers;

  /// Whether the host is being reached or the sources asked.
  bool get asking => _asking;

  /// Whether a token is being handed over.
  bool get giving => _giving;

  /// Whether the host, having taken the token, is being asked what it says now.
  bool get hearing => _hearing;

  /// Whether the host took a token.
  bool get given => _given;

  /// Why the last step did not go through, or null.
  String? get problem => _problem;

  /// The first source that holds a token, which is offered.
  TokenSourceAnswer? get offered => _answers?.where((each) => each.state == TokenSourceState.found).firstOrNull;

  /// Whether only the organization owner's own token is left to give, typed by them.
  bool get onlyTyped => offered?.source == TokenSource.typed;

  /// Why no source was asked: files of an earlier setup in the way are said as that, since the machine itself may answer
  /// and what stops it lies on this computer; anything else as the machine not reached.
  String _notAsked(Exception error) => error is OrganizationRefused && error.reason == hostFilesInTheWay
      ? 'The SSH files of an earlier setup of $host are in the way: ${error.words}'
      : '$host could not be reached, so no source was asked: $error';

  /// Connects to the host and asks every source again, while [stillHere] says the caller remains.
  Future<void> ask({bool Function()? stillHere}) async {
    if (_asking || _giving) return;
    _asking = true;
    _problem = null;
    notifyListeners();
    try {
      await connect();
      if (stillHere != null && !stillHere()) return;
      _answers = await sources.ask(stillHere: stillHere);
    } on Exception catch (error) {
      _problem = _notAsked(error);
    } finally {
      _asking = false;
      notifyListeners();
    }
  }

  /// Asks every source while [stillHere] allows it, and gives the entry this computer's Porelo-Vault declares:
  /// answers true then, the step given or its problem said; false where it is not found, for the token's page.
  ///
  /// Only the declared entry: Porelo hands it on and nothing here reads it; the other sources are chosen on the page,
  /// where each is named.
  Future<bool> giveAtOnce({bool Function()? stillHere}) async {
    await ask(stillHere: stillHere);
    if (stillHere != null && !stillHere()) return false;
    final declared = _answers
        ?.where((each) => each.source == TokenSource.declared && each.state == TokenSourceState.found)
        .firstOrNull;
    if (declared == null) return false;
    await giveFrom(declared);
    return true;
  }

  /// Hands the host the entry this computer's Porelo-Vault declares, asking that source alone and opening nothing: for
  /// a hand-over nobody pressed, which never touches a source the person chooses on the token's page. Answers what it
  /// came to; [problem] says why where it was refused or could not run. [onStep] hears each step as it begins.
  Future<DeclaredGiving> handOnDeclared({void Function(HandOverStep step)? onStep}) async {
    if (_asking || _giving || _hearing || _given) return DeclaredGiving.notRun;
    _asking = true;
    _problem = null;
    notifyListeners();
    final TokenSourceAnswer declared;
    try {
      onStep?.call(HandOverStep.connecting);
      await connect();
      onStep?.call(HandOverStep.readingDeclared);
      declared = await sources.askDeclared();
    } on Exception catch (error) {
      _problem = _notAsked(error);
      return DeclaredGiving.notRun;
    } finally {
      _asking = false;
      notifyListeners();
    }
    switch (declared.state) {
      case TokenSourceState.none:
        return DeclaredGiving.notDeclared;
      case TokenSourceState.failed:
        _problem = declared.words;
        return DeclaredGiving.notRun;
      case TokenSourceState.found:
        _answered = false;
        _onStep = onStep;
        try {
          await giveFrom(declared);
        } finally {
          _onStep = null;
        }
        if (_given) return DeclaredGiving.given;
        return _answered ? DeclaredGiving.refused : DeclaredGiving.notRun;
    }
  }

  /// Hands [answer]'s token to the host.
  Future<void> giveFrom(TokenSourceAnswer answer) {
    if (_giving || _hearing || _asking || _given || answer.state != TokenSourceState.found) return Future.value();
    return _handing = _handOver(answer);
  }

  /// Completes once the hand-over begun last has ended, the host's word after it included; at once where none was.
  Future<void> handOverEnded() => _handing ?? Future.value();

  /// Hears the steps of the declared hand-over running now, and only of that one.
  void Function(HandOverStep step)? _onStep;

  Future<void> _handOver(TokenSourceAnswer answer) async {
    final hear = heard;
    final onStep = _onStep;
    onStep?.call(HandOverStep.handingOn);
    _giving = true;
    _problem = null;
    notifyListeners();
    try {
      final why = await give(answer);
      _answered = true;
      _given = why == null;
      _problem = why;
    } on Exception catch (error) {
      _problem = '$host was given no token: $error';
    } finally {
      _giving = false;
      _hearing = _given && hear != null;
      notifyListeners();
    }
    // What it says next is the host's own word; a host not asked now is asked by the next Refresh, as before.
    if (_hearing) {
      onStep?.call(HandOverStep.waitingForAnswer);
      try {
        await hear?.call();
      } on Exception catch (_) {
      } finally {
        _hearing = false;
        notifyListeners();
      }
    }
  }
}
