import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'connections.dart' show onTheMachine;
import 'granting.dart';
import 'host_progress.dart' show HostProgress;
import 'machines.dart';
import 'missing_credentials.dart';
import 'organization_source.dart';
import 'start_work.dart';

/// Runs [command] on [machine] in a terminal the person sees, titled [title] and explained by [explanation]; with
/// [forwardsALoginReply], a login's reply to `localhost` is forwarded while it is open. [stillWorking] and [cancel]
/// replace the terminal's own words where given, and [whatCameOfIt] is asked once it ended. Answers whether it
/// started and its exit code.
typedef StartTerminal = Future<({bool started, int? code})> Function({
  required String title,
  required String explanation,
  required Machine machine,
  required List<String> command,
  bool forwardsALoginReply,
  String? stillWorking,
  String? cancel,
  Future<String?> Function()? whatCameOfIt,
});

/// What the start form and the agents' wizard do in terminals on the machine they were opened on: a sign-in, a fix of
/// the upstream's access, an API key found there, what its vault lacks; after each, the machine is asked again whether
/// work can start, since what changed there is the machine's to say. And which repositories an organization's host
/// has taken, so only those are offered.
class StartTerminals {
  /// Constructor taking the machines watched, the start form, and the window's ways to run a terminal, to grant, to
  /// open a machine's vault, to say a machine is not watched yet, and whether the window is still open; and how the
  /// organization and its hosts' connections are read, each null where this computer reads none.
  StartTerminals({
    required this.machines,
    required this.starting,
    required this.terminal,
    required this.grant,
    required this.openTheVault,
    required this.notWatchedYet,
    required this.open,
    required this.hostConnections,
    required this.organization,
  });

  /// The machines watched.
  final Machines machines;

  /// The start form.
  final StartWork starting;

  /// How a terminal is run.
  final StartTerminal terminal;

  /// How a grant is asked for, in a browser.
  final Future<void> Function(Granting granting) grant;

  /// Opens [Machine]'s vault with this device, for as long as the person chooses.
  final Future<void> Function(Machine machine) openTheVault;

  /// Says [Machine] is not watched yet, so nothing is done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Whether the window is still open.
  final bool Function() open;

  /// This person's connections to the organization's hosts, absent where none is read.
  final HostConnections? Function() hostConnections;

  /// The organization as this person sees it, absent where none is read.
  final OrganizationView? Function() organization;

  /// A login shell on the machine, for a person to run what the machine named.
  static const List<String> aShell = <String>['bash', '-l'];

  /// The machine the start form was opened on, found by the backend it asks: never the one chosen since. Null where
  /// it is no longer watched.
  Machine? get startMachine {
    final on = starting.openedOn;
    if (on == null) return null;
    // The one acted on first: it is the one a form opened just now was opened on.
    final current = machines.current;
    if (identical(machines.watching(current)?.backend, on)) return current;
    return machines.all.where((each) => identical(machines.watching(each)?.backend, on)).firstOrNull;
  }

  /// Whether the start form is still open on [machine] after a wait: the window there, the machine still watched,
  /// and the form neither closed nor opened on another machine since.
  bool formStillOn(Machine machine) =>
      open() &&
      machines.all.contains(machine) &&
      starting.project != null &&
      identical(starting.openedOn, machines.watching(machine)?.backend);

  /// Puts [signIn] on [machine]: its name for the sentences, whether the person reaches it from another one, and
  /// a terminal attached to its login **on that machine**, never here for a machine reached from elsewhere.
  SigningIn signInOn(SigningIn signIn, Machine machine) => signIn
    ..machine = machine.name
    ..remote = machine.needsATunnel || (!machine.isThisComputer && machine.relay?.kind != 'wsl')
    ..cannotAttach = onTheMachine(machine, const <String>['porelo'], terminal: true) == null
        ? '${machine.name} is reached through a socket this window does not raise, so no terminal opens there '
              'from here; sign in at the machine with porelo vault login'
        : null
    ..attachHere = (attach) => _attachToTheSignIn(attach, machine, signIn);

  /// Runs [attach], as the machine named it, on [machine] in a terminal, while [signIn] says its login runs there:
  /// the person follows the link and pastes the code there, never into this program. **Closing it
  /// ends no wait here**: the machine ends a login nobody is attached to any more, and its answer ends the wait.
  Future<void> _attachToTheSignIn(List<String> attach, Machine machine, SigningIn signIn) async {
    if (!open() || !machines.all.contains(machine) || !signIn.running) return;
    final command = onTheMachine(machine, attach, terminal: true);
    if (command == null) return;
    await terminal(
      title: 'Sign in to ${signIn.who} on ${machine.name}',
      explanation:
          'Follow the link the terminal shows, sign in in your browser, and paste the code it gives you here, in the '
          'terminal. It goes straight to the machine and never through this program.',
      machine: machine,
      command: command,
      stillWorking:
          'The sign-in runs on ${machine.name}. The first one builds its image, which takes a few minutes and may '
          'print nothing for a while.',
      cancel: 'Close the terminal',
    );
  }

  /// Opens a shell on the machine whose upstream refused its key, where the person runs the command
  /// the machine named, then asks the machine again whether work can start: the fix is its to see.
  Future<void> fixTheUpstreamToStart(Machine machine) async {
    final command = onTheMachine(machine, aShell, terminal: true);
    if (command == null) return;
    await terminal(
      title: 'Fix the repository’s access on ${machine.name}',
      explanation:
          'Run the command the start named. Whatever it asks for goes straight to the machine and '
          'never through this program. Close the terminal when it is done.',
      machine: machine,
      command: command,
    );
    if (!formStillOn(machine)) return;
    await starting.askAgain();
  }

  /// Grants what starting said needs a grant, in a browser, then asks the machine again whether work
  /// can start: the grant is the machine's to confirm.
  Future<void> grantToStart(String entry, Machine machine) async {
    if (!machines.all.contains(machine)) return;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    await grant(Granting(fleet.backend, machine, entry));
    if (!formStillOn(machine)) return;
    await starting.askAgain();
  }

  /// Opens the locked vault starting was refused on, with this device and for as long as the person
  /// chooses — then asks the machine again whether work can start.
  Future<void> openWithThisDeviceToStart(Machine machine) async {
    if (!machines.all.contains(machine)) return;
    await openTheVault(machine);
    if (!formStillOn(machine)) return;
    await starting.askAgain();
  }

  /// Copies the API key the machine found into its vault, by the machine's own command, in a terminal there
  /// (the same sign-in terminal, since a shut vault asks there), then asks again whether work can start.
  Future<void> importTheSignInToStart(Machine machine) async {
    final readiness = starting.readiness;
    final command = readiness == null ? null : onTheMachine(machine, readiness.importCommand, terminal: true);
    if (command == null) return;
    await terminal(
      title: 'Use the API key found on the machine',
      explanation:
          'The machine copies the API key the agent already holds into its vault. It stays on the machine and never '
          'goes through this program.',
      machine: machine,
      command: command,
    );
    if (!formStillOn(machine)) return;
    await starting.askAgain();
  }

  /// Stores what the machine's vault lacks beside the agent by the machine's own command, in a terminal there, then
  /// asks the machine again whether work can start: whether it is there now is the machine's to say.
  Future<void> storeTheMissingToStart(Machine machine, MissingCredential missing) async {
    await storeOnTheHost(machine, missing);
    if (!formStillOn(machine)) return;
    await starting.askAgain();
  }

  /// Runs on [machine] the command it named for [missing], in a terminal there, and **only there, over its own
  /// ssh**: never on this computer, whose vault is another. Answers whether it ended with exit code 0.
  Future<bool> storeOnTheHost(Machine machine, MissingCredential missing) async {
    final command = storedOnTheHost(machine, missing);
    if (command == null || !open() || !machines.all.contains(machine)) return false;
    final end = await terminal(
      title: 'Store ${missing.toStore} on ${machine.name}',
      explanation:
          '${machine.name} makes it with its own command and keeps it in your vault there. It never goes '
          'through this program, and nothing here keeps it.',
      machine: machine,
      command: command,
    );
    return end.code == 0;
  }

  /// Runs [agent]'s own login on the machine, through Porelo, in a terminal there: its page is offered
  /// as a link to open here, and its reply to `localhost` is forwarded while the terminal is open.
  /// Then asks the machine again whether work can start.
  Future<void> logInWithTheAgent(Agent agent, Machine machine) => logIn(
    agent,
    machine: machine,
    askAgain: starting.askAgain,
    stillMissing: () => starting.needsASignIn,
    stillOpen: () => formStillOn(machine),
    from: 'the start form',
  );

  /// Runs [agent]'s own login on [machine], then asks again through [askAgain] whether work can start; [stillMissing]
  /// says whether it still has nothing to sign in with, [stillOpen] whether what asked is still open, and [from]
  /// where to try again.
  Future<void> logIn(
    Agent agent, {
    required Machine machine,
    required Future<void> Function() askAgain,
    required bool Function() stillMissing,
    required bool Function() stillOpen,
    required String from,
  }) async {
    // The machine's own command; spelled here only for a Porelo that declared a login before it named one.
    final command = onTheMachine(
      machine,
      agent.loginCommand.isNotEmpty ? agent.loginCommand : <String>['porelo', 'vault', 'login', agent.name],
      terminal: true,
    );
    if (command == null) return;
    await terminal(
      title: 'Log in with ${agent.label.isEmpty ? agent.name : agent.label}',
      explanation: signInExplanation(agent, machine.name),
      machine: machine,
      command: command,
      forwardsALoginReply: true,
      stillWorking:
          'Still working on ${machine.name}. The first sign-in builds '
          '${agent.label.isEmpty ? agent.name : agent.label}’s image, which takes a few minutes and may '
          'print nothing for a while. Then its own sign-in starts here.',
      cancel: 'Cancel the sign-in',
      whatCameOfIt: () async {
        // Asked only of the form or wizard still open on this machine.
        if (stillOpen()) await askAgain();
        final label = agent.label.isEmpty ? agent.name : agent.label;
        return stillMissing()
            ? 'Nothing was stored for $label on ${machine.name}. What the terminal printed says why; '
                  'sign in again from $from.'
            : 'Signed in to $label: the credential is stored on ${machine.name}. You can close this.';
      },
    );
    if (!stillOpen()) return;
    await askAgain();
  }

  /// On an organization's machine, offers only the repositories of [project] it has taken, and says why not the
  /// others; where it cannot be asked, says so, and every one stays offered. One the machine's own Porelo says it
  /// does not carry is never offered.
  Future<void> offerWhatTheHostHas(String project) async {
    // What the machine's own daemon says it does not carry is never offered, whatever the host says after: a start
    // there is refused.
    final notCarried = <String>{
      for (final each in starting.project?.repositoryStates ?? const <Repository>[])
        if (each.carriedHere == false && starting.project?.name == project) each.name,
    };
    final notCarriedWords = switch (notCarried.length) {
      0 => null,
      1 => 'The machine does not carry ${notCarried.single}, and would refuse a start there.',
      final n => 'The machine does not carry $n of the repositories, and would refuse a start there.',
    };
    void offerOnly(Set<String> names, String? words) => starting.offerOnly(
      names.difference(notCarried),
      [?words, ?notCarriedWords].isEmpty ? null : [?words, ?notCarriedWords].join(' '),
    );
    if (notCarried.isNotEmpty) offerOnly(starting.project!.workRepositories.toSet(), null);
    // Of the machine the form was opened on, whichever is looked at meanwhile.
    final host = (starting.openedOn == null ? machines.current : startMachine)?.hostCard?.name;
    final connections = hostConnections();
    if (host == null || connections == null || project == defaultProject) return;
    // The form's own machine, which the question is about, whichever is chosen meanwhile.
    final on = starting.openedOn;
    final view = organization();
    final card = view?.hosts.where((each) => each.name == host).firstOrNull;
    // Asking logs in as root: only its Machine Admin asks, and a refused login counts against anyone else.
    final mayAsk = view != null && card != null && view.holdsRoles && card.admins.contains(view.me);
    if (!connections.connected(host) || !mayAsk) {
      starting.notOfferedWords = '$host was not asked which repositories it has taken, so every one is offered.';
      return offerOnly(starting.project?.workRepositories.toSet() ?? const <String>{}, starting.notOfferedWords);
    }
    final HostProgress progress;
    // Still the same start on the same machine, after the wait: another opened meanwhile is not this one.
    bool same() => open() && starting.project?.name == project && on != null && identical(starting.openedOn, on);
    try {
      // What it said already, wherever it was asked, is taken rather than asked again as root.
      progress = connections.heard(host) ?? await connections.ask(host);
    } on OrganizationRefused catch (refused) {
      if (!same()) return;
      return offerOnly(
        starting.project!.workRepositories.toSet(),
        '$host could not be asked which repositories it has taken, so every one is offered: ${refused.words}',
      );
    }
    final rows = progress.of(project)?.repositories ?? const [];
    if (!same() || rows.isEmpty) return;
    final work = starting.project!.workRepositories.toSet();
    final byState = <String, int>{};
    for (final row in rows) {
      if (row.state != 'taken' && work.contains(row.repository)) byState[row.state] = (byState[row.state] ?? 0) + 1;
    }
    String count(int n) => n == 1 ? '1 repository' : '$n repositories';
    offerOnly(
      {
        for (final row in rows)
          if (row.state == 'taken') row.repository,
      },
      byState.isEmpty
          ? null
          : [
              for (final MapEntry(key: state, value: n) in byState.entries)
                switch (state) {
                  'no-central' =>
                    '${count(n)} ${n == 1 ? 'names' : 'name'} no central address, so $host has not taken '
                        '${n == 1 ? 'it' : 'them'}.',
                  'waiting' => '${count(n)} ${n == 1 ? 'is' : 'are'} still to be taken by $host.',
                  _ => '${count(n)}: $state on $host.',
                },
            ].join(' '),
    );
  }
}

/// What is said above [agent]'s sign-in on [machine], from the flow its definition names.
///
/// A missing or unknown flow promises no way of its own: it says what every sign-in has in common and
/// where the agent documents its own.
String signInExplanation(Agent agent, String machine) {
  const stored = 'What the sign-in gives goes into the vault there, and never through this program.';
  final opening =
      'This runs the agent’s own sign-in on $machine. It shows a link: open it in your browser and sign in.';
  return switch (agent.loginFlow) {
    LoginFlow.pasteCode => '$opening Paste the code shown in your browser into the terminal below. $stored',
    LoginFlow.deviceCode => '$opening Confirm on the device page the code the terminal below shows. $stored',
    LoginFlow.loopback => '$opening The page then hands the answer back by itself. $stored',
    null =>
      '$opening Then follow what the terminal below says.'
          '${agent.loginDocumentation.isEmpty ? '' : ' The agent describes its sign-in at ${agent.loginDocumentation}.'} $stored',
  };
}
