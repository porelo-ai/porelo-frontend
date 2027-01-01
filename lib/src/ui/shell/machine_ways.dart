import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show Task;

import '../../app/commands/hosts.dart' show hostNameOf;
import '../../app/desk.dart';
import '../../app/drive_setup.dart';
import '../../app/fleet_model.dart';
import '../../app/further_user.dart';
import '../../app/host_runs.dart';
import '../../app/machine_setup.dart' show MachineSetupFailed;
import '../../app/machine_ways.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart' show OrganizationView;
import '../../app/protections.dart';
import '../../app/root_way.dart';
import '../../app/settings.dart';
import '../../app/take_off.dart';
import '../further_user_dialog.dart';
import '../protection_mark.dart';
import '../shell_services.dart';
import '../take_off_dialog.dart';

/// What a machine's page adds to it and takes off it, each in a dialog of its own.
class MachineWays {
  /// Constructor taking the shell's context and services, and the organization as it was read last.
  const MachineWays({
    required this.context,
    required this.services,
    required this.hostRuns,
    required this.view,
    required this.removeFromOrganization,
  });

  /// The shell's context.
  final BuildContext Function() context;

  /// The services the shell was given.
  final ShellServices Function() services;

  /// What setting servers up kept.
  final HostRuns Function() hostRuns;

  /// The organization, or null where none is read.
  final OrganizationView? Function() view;

  /// Takes a server off the organization's list; null where no organization is read.
  final Future<String?> Function(String host)? Function() removeFromOrganization;

  Settings get _settings => services().settings;

  /// How [machine] is reached as another [login] that becomes root there; null for one that takes none.
  RootWay? _wayAs(Machine machine, String login) =>
      rootWayOf(machine.withRootLogin(_loginTo(machine, login)), _settings, view()).way;

  static String _loginTo(Machine machine, String login) => '$login@${machine.host.split('@').last}';

  /// Takes Porelo off [machine], which this window has a row of.
  Future<void> takeOff(Machine machine) async {
    final way = rootWayOf(machine, _settings, view()).way;
    if (way == null) return;
    final server = machine.kind == 'host';
    await _takeOff(
      way: way,
      machine: machine,
      project: server ? machine.hostProject : '',
      hostName: server ? hostNameOf(machine, _settings) : '',
      address: server ? _settings.hostUp(machine.hostProject)?.givenAddress ?? machine.host : '',
    );
  }

  /// Takes Porelo off the server whose setup is kept as [project], or, from [fromTheCard], off one only its card names.
  Future<void> takeOffServer({required String project, HostUpRecord? fromTheCard}) async {
    final record = _settings.hostUp(project) ?? fromTheCard;
    if (record == null) return;
    await _takeOff(
      way: RootWay.ofServer(record),
      project: project,
      hostName: record.hostName.isNotEmpty ? record.hostName : project,
      address: record.givenAddress,
    );
  }

  Future<void> _takeOff({
    required RootWay way,
    required String project,
    required String hostName,
    required String address,
    Machine? machine,
  }) async {
    final machines = services().machines;
    final organization = view();
    // Read again by the removal itself; an organization not read may still name it.
    final listed = organization == null || organization.hosts.any((host) => host.name == hostName);
    final entry = listed && removeFromOrganization() != null ? hostName : '';
    final lists = TakenOffLists(
      machines: machines,
      hostRuns: hostRuns(),
      removeFromOrganization: removeFromOrganization(),
    );
    // Porelo goes for every account there, so no row of one is left that nothing answers.
    List<Machine> others() => machine == null
        ? const []
        : [
            for (final each in rowsOfComputer(machines, machine))
              if (each != machine && !each.isAlwaysListed) each,
          ];
    final run = TakeOff(
      way: way,
      wayAs: machine == null ? null : (login) => _wayAs(machine, login),
      start: services().startAsRoot,
      rowsOf: (account) async =>
          machine == null ? const [] : rowsOfAccount(machines, machine, account, start: services().startAsRoot),
      forget: (rows) => rows != null
          ? lists.account(rows)
          : lists.whole(machine: machine, project: project, hostName: entry, others: others()),
      whileItRuns: (rows, run) => machines.whileTakenOff(
        rows ?? lists.rowsOfWhole(machine: machine, project: project, hostName: hostName, others: others()),
        run,
      ),
      keepsIdentity: machine == null || machine.kind == 'host' ? () => hostRuns().keepsIdentityOf(hostName) : null,
      forgetOnly: project.isEmpty ? null : () => lists.only(machine: machine, project: project, hostName: entry),
    );
    await openTakeOffDialog(
      context(),
      run: run,
      subject: TakeOffSubject(
        name: machine?.name ?? hostName,
        line: machine != null
            ? whichMachine(machine, address: address, organization: entry.isEmpty ? null : organization?.name)
            : [
                hostName,
                address,
                if (entry.isNotEmpty && organization != null) 'a server for the people of ${organization.name}',
              ].join(', '),
        inOrganization: entry.isNotEmpty,
        hasRow: machine != null && !machine.isAlwaysListed,
        otherRows: () => [
          for (final each in others())
            // An address without a login says no account: the ssh settings choose it.
            each.host.contains('@') ? each.host.split('@').first : each.name,
        ],
        isVm: machine?.isLima ?? false,
        called: (task, {account, project}) => machine == null
            ? null
            : _calledThere(machines, [machine, ...others()], task, account: account, project: project),
        markOf: (task, {account, project}) => _markThere(
          machines,
          machine == null ? const [] : [machine, ...others()],
          task,
          account: account,
          project: project,
        ),
      ),
    );
    if (run.loginFound case final login? when machine != null) {
      await machines.keepRootLogin(machine, _loginTo(machine, login));
    }
  }

  /// What a person calls [task] of [account], the first of [rows]' own where none is named; null where no row is known
  /// to be watched as that account, or several of its tasks have the name.
  static String? _calledThere(Machines machines, List<Machine> rows, String task, {String? account, String? project}) {
    final row = account == null
        ? rows.first
        : rows.where((each) => each.host.contains('@') && each.host.split('@').first == account).firstOrNull;
    return row == null ? null : _taskOn(machines.watching(row), task, project: project)?.shownInItsProject;
  }

  /// The one task of [fleet] that goes by [task], in [project] where one is named; null for none or several.
  static Task? _taskOn(FleetModel? fleet, String task, {String? project}) {
    final found = [
      for (final each in fleet?.tasks ?? const <Task>[])
        if (project == null ? each.name == task || each.task == task : each.project == project && each.task == task)
          each,
    ];
    return found.length == 1 ? found.single : null;
  }

  /// The sign of [task] of [account], as the one of [rows] watched as that account lists it; one no such row lists
  /// counts as not known.
  static Widget _markThere(Machines machines, List<Machine> rows, String task, {String? account, String? project}) {
    String? watchedAs(Machine row) => row.account.isNotEmpty
        ? row.account
        : row.host.contains('@')
        ? row.host.split('@').first
        : row.isThisComputer
        ? desk.environment['USER']
        : null;
    final row = account == null ? rows.firstOrNull : rows.where((each) => watchedAs(each) == account).firstOrNull;
    final fleet = row == null ? null : machines.watching(row);
    return ListenableBuilder(
      listenable: Listenable.merge([fleet]),
      builder: (context, _) => ProtectionMark.sign(
        fleet: fleet,
        machine: row?.name ?? '',
        own: OwnProtection.ofListed(_taskOn(fleet, task, project: project)),
      ),
    );
  }

  /// Adds a further user to [machine], and answers the machine it is watched as.
  Future<Machine?> addAUser(Machine machine) async {
    final way = rootWayOf(machine, _settings, view()).way;
    if (way == null || whyNoFurtherUser(machine, _settings, view()) != null) return null;
    final machines = services().machines;
    final record = machine.kind == 'host' ? _settings.hostUp(machine.hostProject) : null;
    final run = FurtherUser(
      machineName: machine.name,
      address: record == null ? machine.host : 'root@${record.givenAddress}',
      way: way,
      wayAs: (login) => _wayAs(machine, login),
      setup: machines.setup,
      taken: machines.all.map((each) => each.name),
      setAside: machines.namesSetAside,
      hostKeys: machines.hostKeys,
      pin: record == null ? machines.setup.pinWrittenFor(machine.host.split('@').last) : RootWay.pinOf(record),
      card: services().identity?.core.show,
      trying: machines.tryMachine,
      countKeyslots: machines.keyslotsOn,
      people: record?.preparationSettings.people,
      start: services().startAsRoot,
    );
    final added = await openFurtherUserDialog(context(), openTerminal: services().sessions.openTerminal, run: run);
    final found = run.loginFound;
    if (found != null) await machines.keepRootLogin(machine, _loginTo(machine, found));
    return added?.withRootLogin(found == null ? machine.rootLogin : _loginTo(machine, found));
  }

  /// Sets the person's encrypted drive up in their account on [machine].
  Future<void> setUpTheDrive(Machine machine) => openDriveDialog(
    context(),
    machine: machine.name,
    openTerminal: services().sessions.openTerminal,
    find: () async {
      final account = await accountOn(machine, start: services().startAsRoot);
      if (account == null) {
        throw MachineSetupFailed('${machine.name} did not say which account this window uses there.');
      }
      return DriveSetup(machine: machine, alias: machine.host, workUser: account, setup: services().machines.setup);
    },
  );
}
