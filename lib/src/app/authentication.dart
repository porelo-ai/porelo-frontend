import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'held_credentials.dart';
import 'lost_contact.dart';
import 'quiet_after_dispose.dart';

/// Which providers this machine has, which of them work could start against, and where a
/// credential for each belongs.
///
/// **No secret passes through here, and that is settled rather than pending.** What this screen
/// shows for an unauthenticated provider is the command to run at the machine — and the person
/// reading it already holds an ssh connection there, because that is why this window can see the
/// socket at all. Importing an API key is different and is offered: the daemon reads the agent's own
/// config file on its own disk, and only a name crosses. A subscription sign-in is never imported.
class Authentication extends ChangeNotifier with QuietAfterDispose {
  /// What the machine said, or null before it has been asked.
  Providers? answer;

  /// What the last import did, or null.
  Imported? imported;

  /// Whether it is being asked right now.
  bool busy = false;

  /// Why it could not be read, in words.
  String? problem;

  /// Which question is outstanding, so a stale answer never lands on a newer one.
  int _asked = 0;

  /// Whether what the vault says can be believed.
  ///
  /// **`authenticated` is meaningless without this**, the same trap `Credentials` had: a locked
  /// store and an empty one answered alike until it was fixed.
  bool get readable => answer?.readable ?? false;

  /// The providers this machine has.
  List<Provider> get providers => answer?.providers ?? const <Provider>[];

  /// The API keys the machine lists its agents holding; null while it has not said, also where it refused or its
  /// answer cannot be read, **which is never the same as holding none**.
  List<ImportableCredential>? held;

  /// Counts the reads of [held], so a late answer never lands on a newer one.
  int _heldAsked = 0;

  /// The agents, each with its provider, the machine said to sign in for instead of taking over what they hold.
  final Set<(String, String)> _signInInstead = <(String, String)>{};

  /// The agents that hold an API key for [provider], by name; none while the machine has not said.
  List<String> keyHoldersFor(String provider) => <String>{
    for (final each in held ?? const <ImportableCredential>[])
      if (each.isApiKey && each.provider == provider && !_signInInstead.contains((each.agent, provider))) each.agent,
  }.toList();

  /// The agents of [agents] signed in to [provider] with a subscription that can sign in for Porelo themselves; none
  /// while the machine has not said which hold an API key.
  List<Agent> subscribersTo(String provider, List<Agent> agents) => <Agent>[
    if (held case final held?)
      for (final agent in agents)
        if (agent.canLogIn &&
            (_signInInstead.contains((agent.name, provider)) || holdsASubscription(agent, provider, held)))
          agent,
  ];

  /// Reads what the machine has; one that offers no sign-ins is not asked, and nothing is said of them.
  ///
  /// The API keys its agents hold are asked for beside it, once, and arrive when they do: the machine takes long over
  /// them, and the providers do not wait for them.
  Future<void> look(FleetBackend backend) async {
    final mine = ++_asked;
    _heldAsked++;
    held = null;
    _signInInstead.clear();
    if (!offeredBy(backend, PoreloFunction.agents)) {
      answer = null;
      problem = null;
      busy = false;
      return notifyListeners();
    }
    busy = true;
    problem = null;
    // A fresh read is a fresh page: an earlier import's answer is not this one's.
    imported = null;
    importProblem = null;
    importedFor = null;
    notifyListeners();
    if (offeredBy(backend, PoreloFunction.vault)) unawaited(_lookAtWhatIsHeld(backend));
    try {
      final said = await backend.providers();
      if (mine != _asked) return;
      answer = said;
    } on DaemonRefusal catch (refusal) {
      if (mine != _asked) return;
      problem = 'Refused: ${refusal.name}.';
    } on Disconnected catch (ex) {
      if (mine != _asked) return;
      problem = lostContact(ex);
    } on FeatureNotSupported catch (ex) {
      if (mine != _asked) return;
      problem = '$ex';
    } finally {
      if (mine == _asked) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> _lookAtWhatIsHeld(FleetBackend backend) async {
    final mine = _heldAsked;
    try {
      final said = await backend.importableCredentials();
      if (mine != _heldAsked) return;
      held = said;
      notifyListeners();
    } on Object {
      // Not said is not none: [held] stays null, so nothing is offered and nothing claimed.
    }
  }

  /// Imports the API key [agent] already holds on that machine for [provider], stored under that provider.
  Future<void> importFor(FleetBackend backend, {required String agent, required String provider}) async {
    if (importing) return;
    importing = true;
    imported = null;
    importProblem = null;
    importedFor = provider;
    notifyListeners();
    try {
      imported = await backend.importCredential(agent: agent, provider: provider);
      if (imported?.signInInstead ?? false) _signInInstead.add((agent, provider));
      // What is on screen has to be what is true: a credential that arrived changes which
      // providers are authenticated. A read begun before the import is no longer this one.
      if (imported?.stored ?? false) {
        final mine = ++_asked;
        try {
          final said = await backend.providers();
          if (mine == _asked) answer = said;
        } on Object catch (ex) {
          // The import stands; only the list did not read again.
          if (mine == _asked) problem = 'Imported, but the providers could not be read again: $ex';
        }
      }
      // A failed import is said where it was pressed; the providers it did not touch stay read.
    } on DaemonRefusal catch (refusal) {
      importProblem = 'The import was refused: ${refusal.name}.';
    } on Disconnected catch (ex) {
      importProblem = ex is UnreadableAnswer
          ? '${lostContact(ex)}. Whether it was imported is not known.'
          : 'Lost contact with the machine during the import: ${ex.message}';
    } on FeatureNotSupported catch (ex) {
      importProblem = '$ex';
    } finally {
      importing = false;
      notifyListeners();
    }
  }

  /// Whether an import runs, apart from a read of the providers.
  bool importing = false;

  /// The provider the last import was pressed for; null before one.
  String? importedFor;

  /// Why the last import failed, said beside its button; null when it answered.
  String? importProblem;

  /// What the last import said, in one line: its answer or why it failed, empty before one.
  String get importSaid => importProblem ?? importWords;

  /// What the last import did, in one line.
  ///
  /// Three of these are not failures and must not read as one. **Nothing to import is the ordinary
  /// case** — the agent is installed and nobody has logged in with it there yet — and a shut store
  /// is not a missing credential.
  String get importWords {
    final said = imported;
    if (said == null) return '';
    return switch (said.outcome) {
      'IMPORTED' => 'Stored as ${said.name}: ${said.length} characters, from ${said.source}.',
      'SIGN_IN_INSTEAD' => '$subscriptionNotTaken Sign in for Porelo instead. ${said.detail}'.trim(),
      'NOTHING_TO_IMPORT' =>
        'That agent is installed and nobody has logged in with it on that machine yet, so there '
            'is nothing to import. Logging in there is the next step.',
      'VAULT_LOCKED' =>
        'The vault is shut, so nothing here can say whether it holds one. It is opened at the '
            'machine.',
      'NO_SUCH_AGENT' => 'No agent of that name is installed on that machine.',
      'NO_CONFIG_DIRECTORY' => 'That agent keeps its credentials somewhere this machine could not find.',
      'FAILED' => 'It could not be imported. ${said.detail}'.trim(),
      _ => '${said.outcome}. ${said.detail}'.trim(),
    };
  }

  /// Puts the result of an import away.
  void letItBe() {
    imported = null;
    importProblem = null;
    notifyListeners();
  }
}
