import 'central_release.dart';
import 'machines.dart';
import 'organization_source.dart';

/// The use cases a person runs on an organization's server from the window: bringing a project's finished main to
/// central, and connecting to a server just prepared. Each runs its steps, in their order and under their rules, and
/// asks the window only through what it is given.
class HostActions {
  /// Constructor taking the machines watched, the bringing to central, and the organization and its connections
  /// where this computer reads one.
  HostActions({required this.machines, required this.releases, this.connections, this.organization});

  /// The machines watched; a machine must still be among them after every wait.
  final Machines machines;

  /// The bringing to central, one at most per machine and project at a time.
  final CentralReleases releases;

  /// The connections to the organization's servers, which say what a server says of itself; null without one.
  final HostConnections? connections;

  /// The organization this computer reads; null without one.
  final Organization? organization;

  /// Asks the person by [agree], given the host's name, then brings [project]'s finished main on [machine] to central
  /// through its daemon for the repositories [ahead] names, and reads the machine, and what the host says of it where
  /// connected, again once it answered. Nothing for nothing ahead or a machine no longer listed; [notWatchedYet] tells
  /// where it is not watched; nothing more once [stillThere] says the window went or the machine is gone.
  Future<void> bringToCentral(
    Machine machine,
    String project,
    List<AheadOfCentral> ahead, {
    required Future<bool> Function(String host) agree,
    required void Function(Machine machine) notWatchedYet,
    required bool Function() stillThere,
  }) async {
    if (ahead.isEmpty || !machines.all.contains(machine)) return;
    final host = machine.hostCard?.name ?? machine.name;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    await releases.bring(
      fleet.backend,
      machine: machine.name,
      project: project,
      repositories: [for (final each in ahead) each.repository],
      host: host,
      agree: () async => stillThere() && await agree(host) && stillThere() && machines.all.contains(machine),
    );
    if (!stillThere() || !machines.all.contains(machine)) return;
    // The rows say again how each stands at central, as the machine and the host now say it.
    await fleet.refresh(quietly: true);
    final connections = this.connections;
    final card = machine.hostCard?.name;
    if (stillThere() && card != null && connections != null && connections.connected(card)) {
      try {
        await connections.progress(card);
      } on Exception {
        // Not heard now: the page says what the host said last, and this window's own answer.
      }
    }
  }

  /// Connects by [connect] to [host], a server just prepared, after reading the organization again and keeping that
  /// it waits for its first token, and says by [say] that it is ready and waits for the token, or why this window could
  /// not connect to it yet. The token is a step of its own, never a dialog that opens by itself.
  Future<void> hostReady(
    String host, {
    required Future<void> Function(String host) connect,
    required void Function(String words) say,
  }) async {
    try {
      // A machine just prepared makes no account before it has its first token: that is the setup's last word of it,
      // kept for its page until the machine itself says otherwise, connected or not. It is heard of the card just
      // written, so the organization is read first.
      await organization?.refresh();
      connections?.hearTokenWait(host, waits: true);
      await connect(host);
    } on OrganizationRefused catch (refused) {
      say('$host is ready, but this window could not connect to it yet: ${refused.words}');
      return;
    }
    say('$host is ready. It waits for your token: Give it your token… on its row or its page.');
  }
}
