import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:yaml/yaml.dart';

import 'identity.dart';
import 'quiet_after_dispose.dart';
import 'run_here.dart';
import 'run_porelo.dart' show PoreloNotStarted;

/// The card a person has in the WSL distribution that is this computer, and its use on Windows: the same login and the
/// same key, after one press.
///
/// Only what is public passes through it: the login, the key's fingerprint and the organization's address. Nothing is
/// written in the distribution, and a stopped one is not started.
class CardInWsl extends ChangeNotifier with QuietAfterDispose {
  /// Takes [distribution] and how `porelo` is run in it, the identity here, and the organization here: its address as
  /// read now, null where none is chosen, and choosing one, answered by why it was refused or null.
  CardInWsl({
    required this.distribution,
    required RunHere there,
    required this.here,
    required this.organizationHere,
    required this.choose,
  }) : _porelo = there,
       _there = Identity(
         // The distribution's own Porelo answers for its card; `porelo-client` need not be there.
         run: (program, arguments, {inDirectory, environment = const {}, input}) =>
             there('porelo', arguments, input: input),
       );

  /// The distribution's name.
  final String distribution;

  final RunHere _porelo;
  final Identity _there;

  /// The identity of this Windows account.
  final Identity here;

  /// The address of the organization chosen here, read afresh; null where none is.
  final Future<String?> Function() organizationHere;

  /// Chooses the organization at an address here, with the adapter of its forge where that is known; answers why it was
  /// refused and whether that is for several adapters that fit, or null.
  final Future<({String words, bool severalAdapters})?> Function(String address, {String? forgeAdapter}) choose;

  /// The card the distribution answered; null before [look] and where it answers none.
  IdentityCard? card;

  /// Whether the distribution was asked.
  bool looked = false;

  /// Whether the distribution kept a card and keeps none any more, as a press found.
  bool gone = false;

  /// Whether a look or a press is running.
  bool busy = false;

  /// Why the last press did not end with the card in use here, in words.
  String? problem;

  ({String login, String fingerprint})? _taken;

  /// Whether a press here ended with [mine], the card as Windows answers it now, in use: the distribution's login and
  /// key, and a card that signs. Asked of every later answer too, which may be another card's or name a lost key.
  bool worksWith(IdentityCard mine) =>
      _taken == (login: mine.login, fingerprint: mine.fingerprint) && _whyNotInUse(mine) == null;

  /// Asks the distribution for its card. One that is stopped, has no Porelo or keeps no card leaves [card] null; one
  /// that failed to answer is said in [problem], since it may well keep one.
  Future<void> look() async {
    if (busy) return;
    await _busily(() async {
      card = null;
      gone = false;
      problem = null;
      try {
        card = _checked(await _there.show());
      } on NoIdentity {
        // It keeps none.
      } on PoreloNotStarted {
        // Stopped, or no longer there.
      } on IdentityRefused catch (refused) {
        // The shell's own answer to a program it does not find.
        if (refused.code != 127) problem = 'Whether $distribution keeps your card is not known: $refused';
      } on FormatException catch (error) {
        problem = 'Whether $distribution keeps your card is not known: ${error.message}';
      } on Exception {
        problem = 'Whether $distribution keeps your card is not known: it could not be asked.';
      }
      looked = true;
    });
  }

  /// Uses the distribution's card here, asking everything anew. Says what stopped it in [problem].
  Future<void> use() async {
    if (busy || card == null) return;
    await _busily(() async {
      problem = null;
      try {
        problem = await _use();
      } on IdentityRefused catch (refused) {
        problem = '$refused';
      } on WorkspaceRefused catch (refused) {
        problem = refused.words;
      } on FormatException catch (error) {
        problem = '${error.message} Nothing is assumed from this answer.';
      } on Exception {
        problem = 'Porelo could not be asked. Press Try again.';
      }
    });
  }

  Future<String?> _use() async {
    final IdentityCard theirs;
    try {
      theirs = card = _checked(await _there.show());
    } on NoIdentity {
      card = null;
      gone = true;
      return '$distribution keeps no card any more, so there is none to use here.';
    }
    final organization = await _organizationThere();
    if (organization == null) {
      return '$distribution reads no Porelo organization, and your card is taken over from there. Choose the '
          'organization in $distribution first, then press Try again.';
    }
    final (:address, :forgeAdapter) = organization;
    if (await _whyNotServed(theirs.fingerprint) case final why?) return why;
    final chosen = await organizationHere();
    if (chosen != null && !sameOrganizationAddress(chosen, address)) {
      return 'Windows reads the Porelo organization at $chosen, and $distribution the one at $address. Nothing was '
          'changed; which one Windows reads is chosen under Organizations.';
    }
    // The page was left: nothing more is written for it.
    if (isDisposed) return null;
    // An organization chosen here keeps its own adapter.
    final refused = chosen == null
        ? await choose(address, forgeAdapter: forgeAdapter)
        : await choose(_withItsUser(chosen));
    if (refused != null) {
      return refused.severalAdapters
          ? 'Several forge adapters here fit the forge of your Porelo organization, and it is not known which one serves '
                'it. Choose the organization at $address and its adapter under Organizations, then come back and use '
                'your card here.'
          : chosen == null
          ? _whereToNameIt(refused.words)
          : refused.words;
    }
    IdentityCard mine;
    try {
      mine = await here.show();
    } on NoIdentity {
      if (isDisposed) return null;
      // With several cards served by one agent the set-up keeps none; this names the one.
      await here.createWithKey(login: theirs.login, fingerprint: theirs.fingerprint);
      mine = await here.show();
    }
    if (mine.login != theirs.login || mine.fingerprint != theirs.fingerprint) {
      final difference = mine.login == theirs.login
          ? 'The cards of ${mine.login} in Windows and in $distribution hold different keys.'
          : "These are two people's cards: ${mine.login} in Windows, ${theirs.login} in $distribution.";
      return '$difference\nKey in Windows: ${mine.fingerprint}\nKey in $distribution: ${theirs.fingerprint}';
    }
    if (_whyNotInUse(mine) case final why?) return why;
    _taken = (login: mine.login, fingerprint: mine.fingerprint);
    return null;
  }

  /// [refused] with where to do what it asks: the address is taken over from the distribution, so it is named there.
  String _whereToNameIt(String refused) => refused.replaceFirstMapped(
    RegExp(r' Name it as (\S+)\.$'),
    (named) => ' Choose the organization in $distribution by its address ${named[1]}, then press Try again.',
  );

  /// Why [mine] is not in use here, or null where it is.
  static String? _whyNotInUse(IdentityCard mine) {
    if (mine.whyCardCannotSign case final why?) return why;
    final left = mine.daysLeft;
    if (left == null) return 'Windows does not say whether your card is still valid.';
    // That it ended, and when, is said with the renewal of the card.
    if (left < 0) return 'Once your card is renewed, it works here too.';
    return mine.agent == AgentState.holds ? null : _whyNot(mine.agent, mine.fingerprint);
  }

  /// [theirs], once its login and fingerprint are what an argument on Windows may hold.
  static IdentityCard _checked(IdentityCard theirs) {
    if (!RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}$').hasMatch(theirs.login)) {
      throw const FormatException('Its card names no login.');
    }
    if (!RegExp(r'^SHA256:[A-Za-z0-9+/]{43}$').hasMatch(theirs.fingerprint)) {
      throw const FormatException('Its card names no key.');
    }
    return theirs;
  }

  /// The address the distribution reads its organization at, and the adapter of its forge where it names one; null where
  /// it reads none.
  Future<({String address, String? forgeAdapter})?> _organizationThere() async {
    final ran = await _porelo('porelo', const ['org', '--json']);
    final Object? answer;
    try {
      answer = jsonDecode(ran.out);
    } on FormatException {
      throw FormatException('$distribution did not say which Porelo organization it reads.');
    }
    if (answer is! Map<String, dynamic>) {
      throw FormatException('$distribution did not say which Porelo organization it reads.');
    }
    if (ran.code != 0) {
      if (answer['reason'] == 'no-organization') return null;
      final words = answer['words'];
      throw WorkspaceRefused(words is String ? words : '$distribution refused to name its Porelo organization.');
    }
    final stated = _statedIn(answer['settings']);
    // The address beside the settings lacks its user.
    return switch (stated?.address ?? answer['address']) {
      null || '' => null,
      final String named when _isAnAddress(_withItsUser(named)) => (
        address: _withItsUser(named),
        forgeAdapter: stated?.forgeAdapter,
      ),
      // Never quoted: it may hold a password.
      _ => throw WorkspaceRefused(
        '$distribution names its Porelo organization by an address that is not taken over: only a plain https or ssh '
        'address is, without a password or a token in it. Choose the organization in $distribution by such an '
        'address, then press Try again.',
      ),
    };
  }

  /// What the distribution's organization settings name, or null where they do not say it in the form Porelo writes.
  static ({String address, String? forgeAdapter})? _statedIn(Object? settings) {
    if (settings is! String) return null;
    try {
      if (loadYaml(settings) case {
        'adapter': 'git',
        'settings': {'repository': final String address} && final Map<Object?, Object?> own,
      }) {
        final adapter = own['forge_adapter'];
        final named = adapter is String && RegExp(r'^[a-z][a-z0-9-]{0,62}$').hasMatch(adapter);
        return (address: address, forgeAdapter: named ? adapter : null);
      }
    } on FormatException {
      // Its message quotes the file; the address beside it is taken then.
    }
    return null;
  }

  /// [address] with the one user a forge is reached as over ssh, where it names none.
  static String _withItsUser(String address) {
    if (address.contains('@')) return address;
    if (address.startsWith('ssh://')) return address.replaceFirst('ssh://', 'ssh://git@');
    return RegExp(r'^[A-Za-z0-9.-]+:(?!//)').hasMatch(address) ? 'git@$address' : address;
  }

  /// Whether [address] is a repository's and nothing else: no option, no password, no query.
  static bool _isAnAddress(String address) {
    if (address.length > 2048 || !RegExp(r'^[A-Za-z0-9][\x21-\x7e]*$').hasMatch(address)) return false;
    if (RegExp(r'[?#]').hasMatch(address)) return false;
    if (!address.contains('://')) return RegExp(r'^[A-Za-z0-9_.-]+@[A-Za-z0-9.-]+:[^:@]+$').hasMatch(address);
    final uri = Uri.tryParse(address);
    if (uri == null || uri.host.isEmpty) return false;
    // A login name belongs to ssh; over https what stands there is a token.
    return uri.isScheme('ssh') ? !uri.userInfo.contains(':') : uri.isScheme('https') && uri.userInfo.isEmpty;
  }

  Future<String?> _whyNotServed(String fingerprint) async {
    final List<AgentKey> keys;
    try {
      keys = await here.keys();
    } on IdentityRefused catch (refused) {
      if (refused.reason != 'agent-absent') rethrow;
      return _whyNot(AgentState.absent, fingerprint);
    }
    return keys.any((key) => key.fingerprint == fingerprint) ? null : _whyNot(AgentState.notHeld, fingerprint);
  }

  static String _whyNot(AgentState agent, String fingerprint) => switch (agent) {
    AgentState.absent =>
      "Windows' ssh agent is not running. Start the service OpenSSH Authentication Agent, then press Try again.",
    // KeePassXC comes with its agent integration off and Pageant chosen, and reads both only as it opens a database.
    _ =>
      'Open the KeePassXC database that holds your key $fingerprint in KeePassXC on Windows, then press Try again. '
          'If it stays like this, turn on "Enable SSH Agent integration" with "Use OpenSSH" in KeePassXC\'s settings '
          'under SSH Agent, and open the database again.',
  };

  Future<void> _busily(Future<void> Function() work) async {
    busy = true;
    notifyListeners();
    try {
      await work();
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

/// Whether [one] and [other] name the same repository, also where one is its https and the other its ssh form.
bool sameOrganizationAddress(String one, String other) {
  final (a, b) = (_repository(one), _repository(other));
  if (a == null || b == null) return one == other;
  // The two forms are served on ports of their own; within one form another port is another forge.
  return a.host == b.host && a.path == b.path && (a.web != b.web || a.port == b.port);
}

({String host, String path, bool web, int port})? _repository(String address) {
  String plain(String path) => path.replaceFirst(RegExp(r'^/+'), '').replaceFirst(RegExp(r'(\.git)?/*$'), '');
  final scp = RegExp(r'^(?:[^@/:]+@)?([^:/]+):(?!//)(.+)$').firstMatch(address);
  if (scp != null) return (host: scp[1]!.toLowerCase(), path: plain(scp[2]!), web: false, port: 22);
  final uri = Uri.tryParse(address);
  if (uri == null || uri.host.isEmpty) return null;
  final web = uri.isScheme('https') || uri.isScheme('http');
  return (host: uri.host, path: plain(uri.path), web: web, port: uri.hasPort ? uri.port : (web ? 443 : 22));
}
