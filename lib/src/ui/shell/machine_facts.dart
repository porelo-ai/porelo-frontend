import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_runs.dart';
import '../../app/machine_page.dart';
import '../../app/machine_tools.dart';
import '../../app/desk.dart';
import '../../app/machines.dart';
import '../../app/shell_model.dart';
import '../machine_page.dart';
import '../reach_icon.dart';
import '../organization_host_pages.dart' show WatchedMachine;
import '../page_explanation.dart';
import '../refusal.dart';
import '../shell_services.dart';
import '../status_line.dart';

/// The page of one machine as this window reads it, or of its preparation while one runs, within the page its
/// organization has of it where a card names it.
///
/// It reads the machine's health and vault once each time it is opened and each time the machine answers again, so what
/// the page says of them was asked and never guessed.
class MachineFacts extends StatefulWidget {
  /// The page of [machine].
  const MachineFacts({
    required this.machine,
    required this.services,
    required this.hostRuns,
    required this.openedOver,
    required this.preparationCommands,
    required this.toolsFor,
    required this.readSection,
    required this.checkAgain,
    required this.readAt,
    required this.organizationName,
    required this.onOrganizationsPage,
    required this.identityOffer,
    required this.commandsOf,
    required this.onePage,
    required this.onMyMachines,
    required this.onSetUpInWsl,
    required this.onLookAtItsKey,
    required this.onSetUpInLima,
    required this.onUseAnotherAccount,
    required this.onOpen,
    required this.onOpenTask,
    required this.onStartWork,
    required this.onProjects,
    super.key,
  });

  /// The machine the page is about.
  final Machine machine;

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The preparations of hosts running here.
  final HostRuns hostRuns;

  /// Shows the other host key a Lima VM answers with beside the one kept for it.
  final void Function(Machine machine) onLookAtItsKey;

  /// What is open over the frame on a machine, or null where nothing is.
  final Widget? Function({Machine? on}) openedOver;

  /// The offer to keep a server's identity, or none.
  final List<Widget> Function(String host) identityOffer;

  /// The commands of a preparation.
  final List<Command> Function(HostPreparation preparation) preparationCommands;

  /// The tools of a machine.
  final MachineTools Function(Machine machine) toolsFor;

  /// Reads one section of a machine.
  final Future<void> Function(Machine machine, MachineSection section) readSection;

  /// Reads everything the page says of a machine again, connecting to it first where it is not.
  final void Function(Machine machine) checkAgain;

  /// When each place was read last, by its key.
  final Map<String, DateTime> readAt;

  /// The name of the organization this computer reads, where it was read.
  final String? Function() organizationName;

  /// Whether the machine's page is its organization's page of it.
  final bool Function(Machine machine) onOrganizationsPage;

  /// Every command of a machine.
  final List<Command> Function(Machine machine) commandsOf;

  /// An organization's page of a host, with what this window watches of it.
  final Widget Function(String host, {WatchedMachine? watched}) onePage;

  /// Goes to *My machines*.
  final VoidCallback onMyMachines;

  /// Sets Porelo up in a WSL distribution of this computer.
  final VoidCallback onSetUpInWsl;

  /// Sets Porelo up in a Lima VM of this Mac.
  final void Function(Machine? kept) onSetUpInLima;

  /// Asks in which other account of a VM a person set Porelo up: of the machine on the list, or for null of the VMs found
  /// while none is this computer.
  final void Function(Machine? kept) onUseAnotherAccount;

  /// Opens one of the machine's sections.
  final void Function(Machine machine, MachineSection section) onOpen;

  /// Opens a task of the machine.
  final void Function(Machine machine, Task task) onOpenTask;

  /// Starts work on the machine.
  final void Function(Machine machine) onStartWork;

  /// Opens the projects a person can put on a machine.
  final void Function(Machine machine) onProjects;

  @override
  State<MachineFacts> createState() => _MachineFactsState();
}

class _MachineFactsState extends State<MachineFacts> {
  /// The connection whose health and vault were asked for; null until it answers, and again once it went away.
  FleetModel? _asked;
  FleetModel? _checked;

  @override
  void didUpdateWidget(MachineFacts old) {
    super.didUpdateWidget(old);
    if (old.machine != widget.machine) _asked = null;
  }

  void _readWhatItSays(Machine machine, FleetModel? fleet) {
    if (fleet == null || fleet.reachability != Reachability.connected) {
      _asked = null;
      _checked = null;
      return;
    }
    if (identical(_asked, fleet)) return;
    _asked = fleet;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await Future.wait([
          fleet.readCapabilities(),
          widget.readSection(machine, MachineSection.credentials),
          widget.readSection(machine, MachineSection.health),
        ]);
        if (!mounted) return;
      } on Object catch (error) {
        if (!mounted || !identical(_asked, fleet)) return;
        final tools = widget.toolsFor(machine);
        final why = 'The checks did not finish: $error. Press Check again.';
        tools.readiness
          ..health = null
          ..problem = why;
        tools.vault.take(machine.name, null, why);
      }
      if (!mounted) return;
      if (!identical(_asked, fleet)) return;
      setState(() => _checked = fleet);
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    final machine = widget.machine;
    final path = <LeafPathStep>[(label: 'My machines', go: widget.onMyMachines)];
    final watched = services.machines.all.contains(machine);
    final onOrg = widget.onOrganizationsPage(machine);
    final preparation = widget.hostRuns.preparing.where((run) => run.name == machine.name).firstOrNull;
    if (preparation != null) {
      if (widget.openedOver(on: machine) case final over?) return over;
      if (onOrg) return widget.onePage(machine.hostCard!.name);
      return ListenableBuilder(
        listenable: widget.hostRuns,
        builder: (context, _) => MachinePage(
          page: preparationPage(
            preparation,
            commands: widget.preparationCommands(preparation),
            organization: preparation.record.hostName.isEmpty ? null : widget.organizationName(),
            address: preparation.record.givenAddress,
          ),
          path: path,
          settings: services.settings,
          onOpen: (_) {},
          highlight: services.shell.highlight,
          onShown: services.shell.shown,
        ),
      );
    }
    final fleet = watched ? services.machines.watching(machine) : null;
    final tools = watched ? widget.toolsFor(machine) : null;
    return ListenableBuilder(
      listenable: Listenable.merge([?fleet, ?tools?.vault, ?tools?.vault.devices, ?tools?.readiness]),
      builder: (context, _) {
        _readWhatItSays(machine, fleet);
        final over = switch (fleet?.refusal) {
          final refusal? => RefusalView(refusal: refusal, fleet: fleet!),
          null => watched ? widget.openedOver(on: machine) : null,
        };
        if (!watched) return _page(machine, null, null, path, onOrg);
        return Column(
          children: [
            Expanded(child: over ?? _page(machine, fleet, tools, path, onOrg)),
            if (!services.machines.lacksPorelo(machine))
              StatusLine(
                fleet: fleet,
                operations: services.operations,
                machine: machine.name,
                takingOff: services.machines.takingOff(machine),
                cannotNotify: services.notifications.problem,
                highlighted: services.shell.highlight == 'operations.show',
                onShowOperations: services.shell.openOperations,
              ),
          ],
        );
      },
    );
  }

  Widget _page(Machine machine, FleetModel? fleet, MachineTools? tools, List<LeafPathStep> path, bool onOrg) {
    final services = widget.services;
    if (services.machines.lacksPorelo(machine)) {
      return MachinePage(
        page: pageWithoutPorelo(
          machine.name,
          setUpInWsl: desk.isWindows ? widget.onSetUpInWsl : null,
          setUpInLima: desk.isMac ? () => widget.onSetUpInLima(null) : null,
          elsewhere: services.machines.porelosElsewhere.firstOrNull,
          useAnotherAccount: () => widget.onUseAnotherAccount(null),
        ),
        path: path,
        settings: services.settings,
        onOpen: (_) {},
      );
    }
    final tunnel = services.machines.tunnels.of(machine);
    final inWsl = desk.isWindows && machine.kind == 'wsl';
    final projects = projectsOnMachine(services.machines, machine).map((project) => project.name).toSet();
    final page = machinePage(
      machine: machine,
      fleet: fleet,
      readiness: identical(_checked, fleet) ? tools?.readiness : null,
      vault: identical(_checked, fleet) ? tools?.vault : null,
      commands: fleet == null && tools == null ? const [] : widget.commandsOf(machine),
      acts: MachinePageActs(
        checkAgain: () {
          _asked = null;
          _checked = null;
          widget.checkAgain(machine);
        },
        open: (section) => widget.onOpen(machine, section),
        openProjects: () => widget.onProjects(machine),
        openMachines: widget.onMyMachines,
        lookAtItsKey: machine.isLima ? () => widget.onLookAtItsKey(machine) : null,
        setUpInLima: machine.isLima ? () => widget.onSetUpInLima(machine) : null,
        useAnotherAccount: machine.isLima || inWsl ? () => widget.onUseAnotherAccount(machine) : null,
        setUpAnew: inWsl ? () => widget.onSetUpInLima(machine) : null,
      ),
      listed: services.machines.all.contains(machine),
      stoppedVm: services.machines.stoppedVm(machine),
      takingOff: services.machines.takingOff(machine),
      projects: projects.length,
      organization: machine.hostCard == null ? null : widget.organizationName(),
      reached:
          '${machine.isLima
              ? "this window's own ssh connection into the Lima VM ${machine.vm}"
                    '${machine.account.isEmpty ? '' : ', as ${machine.account}'}'
              : machine.needsATunnel
              ? 'ssh'
              : machine.kind == 'wsl'
              ? 'WSL on this computer${machine.account.isEmpty ? '' : ', as ${machine.account}'}'
              : 'its socket on this computer'}'
          '${machineKind(services.machines, machine)}',
      tunnel: tunnel == null || services.machines.takingOff(machine)
          ? null
          : (problem: tunnel.problem, admitting: tunnel.admitting),
      healthReadAt:
          widget.readAt[ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.health).key],
    );
    final busy = (fleet?.busy ?? false) || (tools?.vault.busy ?? false);
    if (onOrg) {
      return widget.onePage(
        machine.hostCard!.name,
        watched: WatchedMachine(
          page: page,
          fleet: fleet,
          projects: projects,
          busy: busy,
          onOpen: (section) => widget.onOpen(machine, section),
          onOpenTask: (task) => widget.onOpenTask(machine, task),
          highlight: services.shell.highlight,
          onShown: services.shell.shown,
          waiting: widget.identityOffer(machine.hostCard!.name),
        ),
      );
    }
    return MachinePage(
      page: page,
      path: path,
      settings: services.settings,
      fleet: fleet,
      busy: busy,
      onOpen: (section) => widget.onOpen(machine, section),
      onOpenTask: (task) => widget.onOpenTask(machine, task),
      waiting: machine.kind == 'host' ? widget.identityOffer(hostNameOf(machine, services.settings)) : const [],
      startWork: ({required filled}) => StartWorkButton(filled: filled, onPressed: () => widget.onStartWork(machine)),
      highlight: services.shell.highlight,
      onShown: services.shell.shown,
    );
  }
}
