import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/host_runs.dart';
import '../../app/organization_source.dart';
import '../key_recovery_dialog.dart';
import '../organization_host_pages.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../shell_services.dart';
import '../placing_project_dialog.dart';

/// An organization's page of the machine its card names as [host]: its head, its Machine Admins, and [work] and
/// [machineProjects] where the machine's own page goes in it.
class MachineOnePage extends StatelessWidget {
  /// The page of [host], of [organization], with the flows it starts handed in.
  const MachineOnePage({
    required this.host,
    required this.services,
    required this.hostRuns,
    required this.organization,
    required this.hostConnections,
    required this.keys,
    required this.refresh,
    required this.defaultPath,
    required this.prepareThisMachine,
    required this.preparing,
    required this.onProtocol,
    required this.onGiveToken,
    required this.onStartWork,
    required this.onBack,
    this.work,
    this.machineProjects,
    this.onlyAdmins = false,
    this.path,
    this.explanationId,
    this.explanation,
    super.key,
  });

  /// The machine's name on its card.
  final String host;

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The preparations of hosts running here.
  final HostRuns hostRuns;

  /// The organization the card belongs to.
  final Organization organization;

  /// This person's connections to the hosts, where there are any.
  final HostConnections? hostConnections;

  /// What recovers a key.
  final KeyCommands keys;

  /// Counts how often the organization's pages are read again.
  final int refresh;

  /// The way back, where [path] names none.
  final List<LeafPathStep> Function() defaultPath;

  /// What prepares the machine named, absent where this computer offers no preparing; asked at each read, since
  /// whether it is offered changes as preparations run.
  final void Function(String host)? Function() prepareThisMachine;

  /// The preparation running here for a host, if any.
  final HostPreparation? Function(String host) preparing;

  /// Opens the protocol of a preparation.
  final void Function(HostPreparation run) onProtocol;

  /// Gives the token a host asks for.
  final GiveHostToken onGiveToken;

  /// Starts work on a host, in a project or not; says why not where it cannot.
  final Future<String?> Function(String host, String? project) onStartWork;

  /// Goes back to where the page was opened from.
  final VoidCallback onBack;

  /// The machine's own page, shown in this one.
  final Widget? work;

  /// The rows of the projects on the machine, shown in this page.
  final List<({String name, Widget row})>? machineProjects;

  /// Whether only the Machine Admins' list is drawn.
  final bool onlyAdmins;

  /// The way back, where it is not the default.
  final List<LeafPathStep>? path;

  /// The explanation the head carries, if any.
  final String? explanationId;

  /// The explanation's words, where they are not the page's own.
  final List<({String title, String words})>? explanation;

  @override
  Widget build(BuildContext context) {
    final machine = services.machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
    return ListenableBuilder(
      // Read again as a preparation starts and ends, so the page offers its protocol, not a second start; and as the
      // machine answers, for its head.
      listenable: Listenable.merge([hostRuns, if (machine != null) ?services.machines.watching(machine)]),
      builder: (context, _) => OrganizationHostPage(
        onlyAdmins: onlyAdmins,
        settings: explanationId == null ? null : services.settings,
        explanationId: explanationId,
        explanation: explanationId == null ? const [] : explanation ?? pageWords[explanationId]!,
        version: machine == null ? null : services.machines.watching(machine)?.info?.version,
        lastAnswered: machine == null ? null : services.machines.watching(machine)?.lastAnswered,
        path: path ?? defaultPath(),
        onPrepare: prepareThisMachine(),
        preparing: preparing,
        onProtocol: onProtocol,
        key: ValueKey(host),
        organization: organization,
        connections: hostConnections,
        onGiveToken: onGiveToken,
        onStartWork: onStartWork,
        keys: keys,
        refresh: refresh,
        host: host,
        work: work,
        machineProjects: machineProjects,
        onBack: onBack,
      ),
    );
  }
}
