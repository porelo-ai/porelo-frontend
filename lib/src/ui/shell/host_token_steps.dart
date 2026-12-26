import 'dart:async';

import 'package:porelo_frontend/client.dart';

import '../../app/commands.dart';
import '../../app/desk.dart';
import '../../app/environment_tokens.dart';
import '../../app/forge_tokens.dart';
import '../../app/host_progress.dart' show HostProgress, HostProjectProgress;
import '../../app/host_runs.dart';
import '../../app/host_token_sources.dart';
import '../../app/machine_functions.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/token_hand_on.dart';
import '../organization_access_dialogs.dart';
import '../organization_token_words.dart';
import '../shell_services.dart';

/// What the window says and does about the forge token of an organization's servers: the steps that give one, what a
/// server waits for, and the row that offers to give it. The organization, its connections and the giving that is
/// already going come from the window, which holds them.
class HostTokenSteps {
  /// Constructor taking the window's services and the runs it holds, and its ways to tell whether it reads an organization, to
  /// read its view and its connections, to tell whether a machine's page is its organization's, to connect to a host, to find the
  /// organization's token handing, to say whether a host is handed the declared token now and whether it is being
  /// given one, to give one, to show the token's page and the terminal it feeds a token in, and whether the window is
  /// still open.
  HostTokenSteps({
    required this.services,
    required this.hostRuns,
    required this.readsOrganization,
    required this.organizationView,
    required this.hostConnections,
    required this.onOrganizationsPage,
    required this.connect,
    required this.hostTokens,
    required this.declaredRunning,
    required this.busy,
    required this.give,
    required this.showPage,
    required this.feedInATerminal,
    required this.open,
  });

  /// The window's services.
  final ShellServices services;

  /// The runs of the preparations and what follows them.
  final HostRuns hostRuns;

  /// Whether this computer reads an organization at all.
  final bool Function() readsOrganization;

  /// The view of the organization this computer reads, or null where it reads none.
  final OrganizationView? Function() organizationView;

  /// The connections to the organization's hosts, or null where this window reads none.
  final HostConnections? Function() hostConnections;

  /// Whether [Machine]'s page is its organization's page of it, as a machine an organization's card names is.
  final bool Function(Machine machine) onOrganizationsPage;

  /// Connects to the host named, from its card.
  final Future<void> Function(String host) connect;

  /// What is handed to the organization's servers as a token.
  final OrganizationHostTokens Function() hostTokens;

  /// Whether the declared token is being handed on by itself to the host named.
  final bool Function(String host) declaredRunning;

  /// Why the host named cannot be given a token at once, or null where it can.
  final String? Function(String host) busy;

  /// Gives the host named the token, never twice at once.
  final Future<String?> Function(String host) give;

  /// Shows the token's own page of [HostTokenStep] for the host named, whose forge is the one given.
  final Future<void> Function(HostTokenStep step, {required String host, required String forge}) showPage;

  /// The terminal a token is fed in.
  final TokenFeedTerminal Function() feedInATerminal;

  /// Whether the window is still open.
  final bool Function() open;

  /// Every source of a forge token asked for [host], and the one the person chooses given.
  HostTokenStep step(String host) {
    final view = organizationView();
    return HostTokenStep(
      host: host,
      sources: HostTokenSources(
        forge: organizationForgeName(view),
        repository: view?.address,
        check: (need) => checkThisComputersNeed(need, localBackend: services.thisComputer()),
        poreloHere: () => services.machines.poreloIsInstalledHere,
        secrets: () => centralToken(services.settings.secretsFile, desk.environment),
      ),
      connect: () => connect(host),
      give: (answer) async {
        final refused = await _giveTokenFrom(host, answer);
        // A token taken brings the project's read keys onto the host: the vault keeps its identity as it stands now.
        if (refused == null) {
          unawaited(hostRuns.keepIdentity(host));
          unawaited(hostRuns.identityGrew(host));
        }
        return refused;
      },
      heard: () async => hostConnections()?.tokenTaken(host),
    );
  }

  /// The row's *Give it your token…*: the token's own page, every source with what it answered. [atOnce] gives the
  /// entry this computer's Porelo-Vault declares without the page, where it declares one.
  Future<String?> giveHostTokenNow(String host, {bool atOnce = false}) {
    final forge = organizationForgeName(organizationView());
    return TokenHandOns().giveHostToken(
      step(host),
      atOnce: atOnce,
      stillHere: open,
      show: (step) => showPage(step, host: host, forge: forge),
    );
  }

  /// Gives [host] the token [answer] found: the declared one handed on by Porelo, the kept one fed over ssh, or the
  /// secrets file's in a terminal. Answers null once the host took it, or why not.
  Future<String?> _giveTokenFrom(String host, TokenSourceAnswer answer) => hostTokens().giveTokenFrom(
    host,
    answer,
    forge: organizationForgeName(organizationView()),
    stillHere: open,
    feed: feedInATerminal(),
  );

  /// What [machine] said last, where an organization's card names it; null for one no card names.
  HostProgress? heardFrom(Machine machine) => switch (machine.hostCard) {
    // The open machine's own list counts for its own page, whatever login its card names the host under.
    final card? when readsOrganization() => asListedNow(machine, hostConnections()?.heard(card.name)),
    _ => null,
  };

  /// [said], what [machine] said as root when it was asked, with what its own Porelo lists now in place of a word on a
  /// project that Porelo, read since, says otherwise: the root answer is kept until the connection comes back or a
  /// refresh, and a wait for the token in it would outlive the token taken since.
  HostProgress? asListedNow(Machine machine, HostProgress? said) {
    final fleet = services.machines.all.contains(machine) ? services.machines.watching(machine) : null;
    final listedAt = fleet?.projectsReadAt;
    return fleet == null || listedAt == null ? said : said?.asListedBy(fleet.listedProjects, listedAt: listedAt);
  }

  /// What the Porelo of the machine [host] names, as this person's card has it, lists of its projects and when; null
  /// where that machine is not watched or not read yet.
  ///
  /// The machine is the one whose card is the organization's machine as the connection knows it, by address, port and
  /// host key; where several cards are, or none, nothing is read into what the machine said.
  ({List<Project> projects, DateTime at})? listedOn(String host) {
    final me = organizationView()?.me;
    final connections = hostConnections();
    final machine = cardMachineOf(
      services.machines.all,
      host,
      login: me,
      isTheMachine: (card) =>
          connections?.isTheMachine(host, address: card.address, port: card.sshPort, hostKey: card.hostKey) ?? true,
    );
    final fleet = machine == null ? null : services.machines.watching(machine);
    final at = fleet?.projectsReadAt;
    return fleet == null || at == null ? null : (projects: fleet.listedProjects, at: at);
  }

  /// What [machine], an organization's card names, waits for before it takes [project], as it said last; null where
  /// it waits for nothing of this person's, or was not asked.
  HostProjectProgress? waitOn(Machine machine, String project) {
    if (!onOrganizationsPage(machine)) return null;
    final said = heardFrom(machine)?.of(project);
    return said != null && (said.waitsForToken || said.hasNoAddress) ? said : null;
  }

  /// [waitOn] in words beside the project, or null; while the declared token is handed on by itself, that.
  String? waitWords(Machine machine, String project) {
    final wait = waitOn(machine, project);
    final forge = organizationForgeName(organizationView());
    if (wait != null && wait.waitsForToken && declaredRunning(machine.hostCard!.name)) {
      return "handing your $forge token on from this computer's Porelo-Vault";
    }
    if (wait == null) return null;
    return heardWaitingWords(hostConnections(), machine.hostCard!.name, wait, forge);
  }

  /// *Give it my … token…* for [project] on [machine], where it waits for the token; offered to its Machine Admin.
  Command? giveTokenFor(Machine machine, String project) {
    final fleet = services.machines.all.contains(machine) ? services.machines.watching(machine) : null;
    if (!servesCommand(fleet, 'giveToken')) return null;
    final said = waitOn(machine, project);
    final host = machine.hostCard?.name;
    if (said == null || host == null || !(hostConnections()?.asksForToken(host, said) ?? said.waitsForToken)) {
      return null;
    }
    final view = organizationView();
    final card = view?.hosts.where((each) => each.name == host).firstOrNull;
    return giveTokenCommand(
      host: host,
      project: project,
      forge: organizationForgeName(view),
      give: (host) => unawaited(give(host)),
      busy: () => busy(host),
      hidden: view == null || card == null || !view.holdsRoles || !card.admins.contains(view.me),
    );
  }
}
