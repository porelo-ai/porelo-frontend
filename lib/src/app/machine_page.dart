import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show StepState;

import '../wire/limit_factors.dart';
import 'commands.dart';
import 'fleet_model.dart';
import 'host_readiness.dart';
import 'host_runs.dart';
import 'host_session.dart';
import 'lima.dart' show PoreloElsewhere;
import 'machine_functions.dart';
import 'machines.dart';
import 'protections.dart';
import 'shell_model.dart';
import 'vault.dart';
import 'wsl.dart';

/// How a machine stands, the worst first: a page says the first of these that is so, with what to do about it.
enum MachineStanding {
  /// Its setup runs from this window.
  preparing,

  /// Its setup stopped before it was done.
  preparationStopped,

  /// An organization lists it and nobody set it up yet.
  notSetUp,

  /// The person stays away from it, or has no connection to it yet.
  notConnected,

  /// This window cannot reach it from this computer at all.
  notReachableHere,

  /// A server with no project on it, which has nothing to answer by design.
  noProject,

  /// This computer, without a Porelo of its own.
  noPorelo,

  /// Nothing answers there.
  notAnswering,

  /// It answers in a way this window does not know.
  incompatible,

  /// It is being asked, and has said nothing yet.
  notRead,

  /// It answers, and whether it can run work is being asked.
  beingChecked,

  /// It answers, and did not say whether it can run work, or how its vault stands.
  notChecked,

  /// It lacks something it needs to run work.
  cannotRun,

  /// It has no vault.
  noVault,

  /// Its vault is shut.
  vaultShut,

  /// This person is connected to it, and this window does not watch it.
  connected,

  /// It can run work, and some of it is held back.
  held,

  /// It can run work, and something on it is not fine.
  readyWithCaveats,

  /// It can run work.
  ready;

  /// Whether work can be started there.
  bool get canStart => this == held || this == readyWithCaveats || this == ready || this == connected;
}

/// How a standing reads at a glance, for its mark and color.
enum MachineTone {
  /// Nothing is wanted.
  good,

  /// Something waits, or goes on.
  waits,

  /// It does not work.
  bad,

  /// Nobody can say.
  unknown,
}

/// What a machine is in one line: how it stands, why, and the one thing to do about it.
class MachineSignal {
  /// Constructor taking the standing, its words and its action.
  const MachineSignal(
    this.standing, {
    required this.title,
    required this.words,
    this.action,
    this.filled = false,
    this.more = const [],
    this.notes = const [],
  });

  /// How it stands.
  final MachineStanding standing;

  /// The standing in a few words.
  final String title;

  /// What it means for the person.
  final String words;

  /// The one thing to do about it.
  final Command? action;

  /// Whether the action is what the person has to do before anything goes on.
  final bool filled;

  /// What else can be done about it, beside the action.
  final List<Command> more;

  /// What else has to be said of it, a line each.
  final List<({String id, String words})> notes;

  /// How it reads at a glance.
  MachineTone get tone => switch (standing) {
    MachineStanding.ready => MachineTone.good,
    MachineStanding.preparing ||
    MachineStanding.held ||
    MachineStanding.readyWithCaveats ||
    MachineStanding.vaultShut ||
    MachineStanding.noVault ||
    MachineStanding.noProject ||
    MachineStanding.noPorelo ||
    MachineStanding.notSetUp => MachineTone.waits,
    MachineStanding.notAnswering ||
    MachineStanding.notReachableHere ||
    MachineStanding.incompatible ||
    MachineStanding.cannotRun ||
    MachineStanding.preparationStopped => MachineTone.bad,
    MachineStanding.notRead ||
    MachineStanding.beingChecked ||
    MachineStanding.notChecked ||
    MachineStanding.connected ||
    MachineStanding.notConnected => MachineTone.unknown,
  };
}

/// One figure of a machine, leading to the section it is of.
typedef MachineFigure = ({String label, String value, String detail, MachineSection section});

/// One step of a machine's setup; `done` null while it is still to come.
typedef MachineStep = ({String words, bool? done, String state});

/// An action that takes something away, with what it does beside its button.
typedef MachineDanger = ({Command command, String title, String words, String button});

/// Something that can be added to a machine, with what it is beside its button.
typedef MachineAddition = ({Command command, String title, String words, String button});

/// One line behind the information button; `at` is a time to be said as how long ago it was.
typedef MachineDetail = ({String label, String value, DateTime? at, bool code});

/// Something a person has to see or to act on, apart from the one signal.
typedef MachineNotice = ({String id, String title, String words, Command? action});

/// A machine's page without its widgets: what waits, the one signal, the figures, the menu, what takes something away,
/// and what stands behind the information button.
@immutable
class MachinePageModel {
  /// Constructor taking every part, put together for one state.
  const MachinePageModel({
    required this.name,
    required this.kind,
    required this.signal,
    this.figures = const [],
    this.figuresAreOld = false,
    this.steps = const [],
    this.menu = const [],
    this.adds = const [],
    this.dangers = const [],
    this.details = const [],
    this.notices = const [],
    this.heldTasks = const [],
  });

  /// The machine's name.
  final String name;

  /// What kind of machine it is, under its name.
  final String kind;

  /// How it stands.
  final MachineSignal signal;

  /// What it holds; empty where nothing of it was read.
  final List<MachineFigure> figures;

  /// Whether the figures are of a machine that does not answer now.
  final bool figuresAreOld;

  /// The steps of its setup, while it is set up.
  final List<MachineStep> steps;

  /// What can be done with it now and again; only what can be done now.
  final List<Command> menu;

  /// What can be added to it; what cannot be now says why.
  final List<MachineAddition> adds;

  /// What takes something away: what can be done now, and taking Porelo off, which says why where it cannot be.
  final List<MachineDanger> dangers;

  /// What stands behind the information button.
  final List<MachineDetail> details;

  /// What a person has to see beside the signal.
  final List<MachineNotice> notices;

  /// The tasks a restart stopped, which go on once the person says so.
  final List<Task> heldTasks;

  /// The same page as its organization knows it: what the person's connection to it says takes the place of the signal
  /// or stands in the menu, and the rest stays.
  MachinePageModel withOrganization({
    MachineSignal? signal,
    List<Command> first = const [],
    Command? connection,
    List<Command> last = const [],
    List<MachineDetail> details = const [],
  }) {
    final said = signal ?? this.signal;
    final offered = [
      ..._available(first),
      // The organization's own pair of connecting and disconnecting stands for both connections.
      ...menu.where((command) => command.id != 'machine.connect' && command.id != 'machine.disconnect'),
      ?connection,
      ..._available(last),
    ];
    return MachinePageModel(
      name: name,
      kind: kind,
      signal: said,
      figures: figures,
      figuresAreOld: figuresAreOld,
      steps: steps,
      // What the signal offers stands there, once.
      menu: [
        for (final command in offered)
          if (command.id != said.action?.id) command,
      ],
      adds: adds,
      dangers: dangers,
      details: [...this.details, ...details],
      notices: notices,
      heldTasks: heldTasks,
    );
  }
}

List<Command> _available(List<Command> commands) => [
  for (final command in commands)
    if (command.visible && command.available) command,
];

/// [count] as a person writes it in a sentence: in words up to twelve.
String countInWords(int count) => switch (count) {
  1 => 'one',
  2 => 'two',
  3 => 'three',
  4 => 'four',
  5 => 'five',
  6 => 'six',
  7 => 'seven',
  8 => 'eight',
  9 => 'nine',
  10 => 'ten',
  11 => 'eleven',
  12 => 'twelve',
  _ => '$count',
};

/// [words] as the start of a sentence.
String sentence(String words) => words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);

/// What kind of machine [machine] is; [organization] names the one whose card lists it.
String machineKindWords(Machine machine, {String? organization}) {
  if (machine.hostCard != null) return organization == null ? 'A host over ssh' : 'Host of $organization';
  if (machine.isLima) return machine.isHere ? 'This computer, in a Lima VM' : 'A Lima VM on this Mac';
  if (machine.isAlwaysListed || machine.isThisComputer) return 'This computer';
  if (machine.kind == 'wsl') return 'A WSL distribution on this computer';
  if (machine.kind == 'host') return 'Your host, over ssh';
  return machine.needsATunnel ? 'Your machine, over ssh' : 'Your machine, over a socket on this computer';
}

/// What the actions a page offers do that no command of the machine does by itself.
class MachinePageActs {
  /// Constructor taking each.
  const MachinePageActs({
    required this.checkAgain,
    required this.open,
    required this.openProjects,
    required this.openMachines,
    this.lookAtItsKey,
    this.setUpInLima,
    this.useAnotherAccount,
    this.setUpAnew,
  });

  /// Sets a new Porelo up in the WSL distribution the machine is; null where nothing here can.
  final VoidCallback? setUpAnew;

  /// Asks in which other account of the Lima VM or the WSL distribution the machine is a person set Porelo up; null where
  /// nothing here can.
  final VoidCallback? useAnotherAccount;

  /// Sets Porelo up in the Lima VM the machine is; null where nothing here can.
  final VoidCallback? setUpInLima;

  /// Shows the other host key the machine answers with beside the one kept for it; null where nothing here can.
  final VoidCallback? lookAtItsKey;

  /// Reads the machine's health, work and vault again, connecting to it first where it is not.
  final VoidCallback checkAgain;

  /// Opens one of the machine's sections.
  final void Function(MachineSection section) open;

  /// Opens the projects a person can put on a machine.
  final VoidCallback openProjects;

  /// Opens the list of machines.
  final VoidCallback openMachines;
}

Command _setUpInLima(VoidCallback run) => _signalCommand('lima', 'Set it up in a Lima VM…', run);

Command _useAnotherAccount(VoidCallback run) => _signalCommand('account', 'Use another account…', run);

Command _signalCommand(String id, String label, VoidCallback run) =>
    Command(id: 'signal.$id', label: label, group: 'Machine', run: run);

/// The page of [machine], as [fleet] watches it, or does not yet where it is null.
///
/// [commands] are every command of the machine, of which each is taken where it belongs; [projects] counts the projects
/// on it. [readiness] and [vault] say nothing of it until it was asked. Nothing is asked of a machine not [listed].
MachinePageModel machinePage({
  required Machine machine,
  required FleetModel? fleet,
  required HostReadiness? readiness,
  required Vault? vault,
  required List<Command> commands,
  required MachinePageActs acts,
  required int projects,
  bool listed = true,
  bool stoppedVm = false,
  bool takingOff = false,
  String? organization,
  String? reached,
  ({String? problem, bool admitting})? tunnel,
  DateTime? healthReadAt,
}) {
  final ownVault = vault?.about == machine.name ? vault : null;
  Command? byId(String id) => commands
      .where((command) => command.id == id && command.visible && (command.available || id == 'machine.startVm'))
      .firstOrNull;
  // One that stands on the page with its reason where it cannot be done.
  Command? standing(String id) => commands.where((command) => command.id == id && command.visible).firstOrNull;
  final signal = listed
      ? _signal(
          machine: machine,
          fleet: fleet,
          readiness: readiness,
          vault: ownVault,
          byId: byId,
          acts: acts,
          stoppedVm: stoppedVm,
          takingOff: takingOff,
        )
      : MachineSignal(
          MachineStanding.notConnected,
          title: 'Not connected yet',
          words: 'This window does not watch it, so nothing of it is known here.',
          action: _signalCommand('machines', 'Open your machines', acts.openMachines),
        );
  final answering = fleet?.reachability == Reachability.connected;
  return MachinePageModel(
    name: machine.name,
    kind: machineKindWords(machine, organization: organization),
    signal: signal,
    figures: _figures(fleet, ownVault, projects),
    figuresAreOld: !answering,
    menu: [
      for (final command in [
        if (!answering) ?byId('machine.start'),
        ?byId('machine.connect'),
        ?byId('machine.disconnect'),
        ?byId('host.again'),
        ?byId('host.code'),
        ?byId('host.protocol'),
      ])
        // What the signal offers stands there, once.
        if (command.id != signal.action?.id) command,
    ],
    adds: [
      if (standing('machine.addUser') case final command?)
        (
          command: command,
          title: 'A further user',
          words: 'Runs work there too, with tasks and a vault of its own. Needs root on the machine.',
          button: 'Add a user…',
        ),
      if (standing('machine.addDrive') case final command?)
        (
          command: command,
          title: 'Your encrypted drive',
          words: 'Tresorit, in your account there and nobody else’s. You sign in yourself.',
          button: 'Set it up…',
        ),
    ],
    dangers: [
      for (final id in const ['machine.stopVm', 'machine.panic', 'machine.clear', 'host.giveUp', 'machine.forget'])
        if (byId(id) case final command?) machineDanger(command, machine.name),
      if (standing('machine.takeDown') case final command?) machineDanger(command, machine.name),
    ],
    details: [
      (label: 'Reached by', value: reached ?? 'its socket on this computer', at: null, code: false),
      if (machine.host.isNotEmpty && !machine.isLima) (label: 'Address', value: machine.host, at: null, code: true),
      if (machine.socketPath.isNotEmpty) (label: 'Socket', value: machine.socketPath, at: null, code: true),
      (label: 'Porelo', value: fleet?.info?.version ?? 'not read yet', at: null, code: false),
      (label: 'Last read', value: 'not read yet', at: fleet?.lastAnswered, code: false),
      if (hasPart(fleet, MachinePart.healthChecked))
        (label: 'Health checked', value: 'not checked yet', at: healthReadAt, code: false),
      if (hasPart(fleet, MachinePart.timeLimits))
        (label: 'Time limits', value: _limits(machine.name, fleet), at: null, code: false),
    ],
    notices: _notices(machine, fleet, tunnel),
    heldTasks: [
      if (fleet?.holds?.restart != null)
        for (final task in fleet!.tasks)
          if (task.afterRestart == AfterRestart.held) task,
    ],
  );
}

String _limits(String machine, FleetModel? fleet) {
  if (fleet?.limitsProblem != null) return 'not read; the last known ones apply';
  if (!machineLimits.gave(machine)) return 'not read yet';
  final factors = machineLimits.of(machine);
  if (factors.isStandard) return 'the usual ones';
  return 'services ${factors.services}, machines ${factors.machines}, polling ${factors.polling}, '
      'retries ${factors.retries} times the usual';
}

List<MachineNotice> _notices(Machine machine, FleetModel? fleet, ({String? problem, bool admitting})? tunnel) {
  final answering = fleet?.reachability == Reachability.connected;
  return [
    // What the machine's own signal says of it is not said twice.
    if (!machine.disconnected && fleet?.notNow == null)
      if (tunnel?.problem case final problem?)
        (
          id: 'tunnel',
          title: tunnel!.admitting ? '${machine.name} makes your account' : 'The way to ${machine.name} does not stand',
          words: sentence(problem),
          action: null,
        ),
    if (answering)
      if (fleet?.limitsProblem case final problem?)
        (
          id: 'limits',
          title: '${machine.name} did not give its time limits',
          words: 'This window waits for it as it last knew: $problem',
          action: null,
        ),
    if (answering)
      if (fleet?.settingsProblem case final problem?)
        (
          id: 'settings',
          title: "Your account's settings on ${machine.name} could not be read",
          words: "A host's certificate is not signed here until they are: $problem",
          action: null,
        ),
  ];
}

/// What [vault] says of itself now: an answer from before a read that failed says nothing of how it stands.
VaultState? _stateNow(Vault? vault) => vault?.problem == null ? vault?.state : null;

List<MachineFigure> _figures(FleetModel? fleet, Vault? vault, int projects) {
  // Nothing was ever read, so there is nothing to say, not even a count of none.
  if (fleet == null || fleet.lastAnswered == null) return const [];
  // A task whose agent said its work is done is up, but runs no work.
  final done = fleet.tasks.where((task) => task.running && task.activity == Activity.done).length;
  final running = fleet.tasks.where((task) => task.running).length - done;
  final held = fleet.holds?.restart == null
      ? 0
      : fleet.tasks.where((task) => task.afterRestart == AfterRestart.held).length;
  final stopped = fleet.tasks.where((task) => !task.running).length;
  final state = _stateNow(vault);
  return [
    (
      label: 'Tasks',
      value: running == 0 ? 'None running' : '$running running',
      detail: held > 0
          ? '$held held'
          : stopped > 0
          ? '$stopped stopped'
          : done > 0
          ? '$done done'
          : 'none stopped',
      section: MachineSection.tasks,
    ),
    (label: 'Projects', value: '$projects', detail: 'on this machine', section: MachineSection.projects),
    if (hasPart(fleet, MachinePart.vaultFigure))
      (
        label: 'Vault',
        value: state == null
            ? 'Not read'
            : !state.exists
            ? 'None'
            : state.readable
            ? 'Open'
            : 'Shut',
        detail: state == null
            ? 'it has not answered'
            : !state.exists
            ? 'none made yet'
            : !state.readable
            ? 'entries not read'
            : vaultEntriesWords(state),
        section: MachineSection.credentials,
      ),
  ];
}

/// How taking something away by [command] stands on the page of the machine called [name].
MachineDanger machineDanger(Command command, String name) => switch (command.id) {
  'machine.stopVm' => (
    command: command,
    title: command.label.replaceAll('…', ''),
    words: 'Ends every task in it. Its files and settings stay.',
    button: command.label,
  ),
  'machine.panic' => (
    command: command,
    title: 'Stop everything on this machine',
    words: 'Every task stops at once. Nothing is removed.',
    button: 'Stop everything…',
  ),
  'machine.clear' => (
    command: command,
    title: 'Clear this machine',
    words: 'Removes tasks, images and settings Porelo put there. The vault stays.',
    button: 'Clear…',
  ),
  'machine.forget' => (
    command: command,
    title: 'Take $name off your list',
    words: 'This window forgets it. Nothing changes on the machine.',
    button: 'Take it off…',
  ),
  'host.giveUp' => (
    command: command,
    title: 'Give this host up for good',
    words: "Removes its keys from the central forge, and its identity from this computer's vault.",
    button: 'Give it up…',
  ),
  // Taking Porelo off, from a setup that ended or one that did not.
  _ => (
    command: command,
    title: 'Take Porelo off this machine',
    words: 'Says what is lost, what goes and what stays, before anything is removed.',
    button: 'Take Porelo off…',
  ),
};

MachineSignal _signal({
  required Machine machine,
  required FleetModel? fleet,
  required HostReadiness? readiness,
  required Vault? vault,
  required Command? Function(String id) byId,
  required MachinePageActs acts,
  required bool stoppedVm,
  required bool takingOff,
}) {
  Command again(String label) => _signalCommand('check', label, acts.checkAgain);
  Command open(MachineSection section, String label) =>
      _signalCommand('open.${section.name}', label, () => acts.open(section));
  if (takingOff) {
    return const MachineSignal(
      MachineStanding.notConnected,
      title: 'Porelo is being taken off',
      words: 'If this fails, the window connects to it again.',
    );
  }
  if (stoppedVm) {
    final noun = machine.kind == 'wsl' ? 'distribution' : 'VM';
    final start = byId('machine.startVm');
    return MachineSignal(
      MachineStanding.notConnected,
      title: 'The $noun is stopped',
      words: start != null
          ? 'Its files and settings stay. '
                '${start.unavailable == null ? 'Start it when you want to run work here.' : sentence(start.unavailable!)}'
          : fleet?.notNow?.message ?? 'Its files and settings stay. Start it on the computer it belongs to.',
      action: start,
      filled: true,
    );
  }
  if (machine.disconnected) {
    return MachineSignal(
      MachineStanding.notConnected,
      title: 'Not connected',
      words: 'This window does not watch it. Its work goes on.',
      action: byId('machine.connect') ?? again('Connect'),
      filled: true,
    );
  }
  if (machine.serverOnly || (fleet?.noProject ?? false)) {
    return MachineSignal(
      MachineStanding.noProject,
      title: noProjectYet,
      words: 'It is set up, and nothing runs there until a project is put on it.',
      action: _signalCommand('projects', 'Open your projects', acts.openProjects),
      filled: true,
    );
  }
  if (machine.whyNotReachableHere case final why?) {
    return MachineSignal(
      MachineStanding.notReachableHere,
      title: 'Not reachable from here',
      words: why,
      action: again('Try again'),
    );
  }
  if (fleet == null) return _notRead(again('Ask again'));
  switch (fleet.reachability) {
    case Reachability.unreachable:
      return _notAnswering(again('Try again'), fleet.notNow, acts);
    case Reachability.connecting:
      // Asked again after it went away: it stays away until it answers, rather than changing its words at each try.
      return fleet.lastAnswered == null && fleet.notNow == null
          ? _notRead(again('Ask again'))
          : _notAnswering(again('Try again'), fleet.notNow, acts);
    case Reachability.incompatible:
      return MachineSignal(
        MachineStanding.incompatible,
        title: 'Speaks nothing this window knows',
        words: 'Its Porelo and this window are too far apart. Bring the older of the two up to date.',
        action: open(MachineSection.installation, 'Open its installation'),
        filled: true,
      );
    case Reachability.connected:
      break;
  }
  if (!fleet.listRead) {
    if (fleet.busy || fleet.opening) return _notRead(again('Ask again'));
    return MachineSignal(
      MachineStanding.notChecked,
      title: 'Its work could not be read',
      words: sentence(fleet.status),
      action: again('Ask again'),
      filled: true,
    );
  }
  // A machine that offers no check of itself, or no vault, is not asked for one: nothing about it is open then, and
  // nothing is said of it.
  final checksItself = fleet.offers(PoreloFunction.machine);
  final hasAVault = fleet.offers(PoreloFunction.vault);
  final health = checksItself ? readiness?.health : null;
  final state = hasAVault ? _stateNow(vault) : null;
  // What was not said is said as not known, and never taken as fine.
  String? unread(String? problem, String what) => problem == null ? null : '$what could not be read. $problem';
  if (health != null && !health.ready) {
    final missing = [
      for (final probe in health.probes)
        if (probe.stopsIt) probe.name,
    ];
    return MachineSignal(
      MachineStanding.cannotRun,
      title: 'Cannot run work',
      words: missing.isEmpty ? 'It says it cannot, and not what is missing.' : 'Missing: ${missing.join(', ')}.',
      action: open(MachineSection.health, 'See what is missing'),
      filled: true,
    );
  }
  if (state != null && !state.exists) {
    return MachineSignal(
      MachineStanding.noVault,
      title: 'No vault yet',
      words: 'It keeps what work needs to log in. Make it before you start work here.',
      action:
          byId('vault.make')?.saying(label: 'Make the vault…') ?? open(MachineSection.credentials, 'Open Credentials'),
      filled: true,
    );
  }
  if (state != null && !state.readable) {
    return MachineSignal(
      MachineStanding.vaultShut,
      title: 'The vault is shut',
      words: 'No work can start here until you open it. What runs goes on.',
      action:
          (byId('vault.open') ?? byId('vault.passphrase'))?.saying(label: 'Open the vault') ??
          open(MachineSection.credentials, 'Open Credentials'),
      filled: true,
    );
  }
  if ((checksItself && health == null) || (hasAVault && state == null)) {
    final why = [
      ?unread(checksItself && health == null ? readiness?.problem : null, 'Whether it can run work'),
      ?unread(hasAVault && state == null ? vault?.problem : null, 'Its vault'),
    ];
    return why.isEmpty
        ? MachineSignal(
            MachineStanding.beingChecked,
            title: 'Being checked',
            words: 'Connected. This window is asking whether it can run work.',
            action: again('Check again'),
          )
        : MachineSignal(
            MachineStanding.notChecked,
            title: 'Not known whether it can run work',
            words: 'Connected. ${why.join(' ')}',
            action: again('Check again'),
            filled: true,
          );
  }
  final caveat = _caveat(health);
  if (fleet.startsHeld?.isNotEmpty ?? false) {
    return MachineSignal(
      MachineStanding.held,
      title: 'Work is held',
      words: fleet.holds?.restart != null
          ? 'Connected and able to run work. What the restart stopped waits for you.'
          : fleet.startsHeld!.any((each) => each.isEmergency)
          ? 'Connected and able to run work. Unattended work waits until you press Lift the stop.'
          : 'Connected and able to run work. What starts by itself waits.',
      action: again('Check again'),
      notes: [if (caveat != null) (id: 'machine-caveat', words: caveat)],
    );
  }
  return MachineSignal(
    caveat == null ? MachineStanding.ready : MachineStanding.readyWithCaveats,
    title: 'Ready to work',
    words: switch ((
      hasAVault,
      checksItself && missingProtections(fleet.capabilities).isEmpty && (health?.worthReading.isEmpty ?? false),
    )) {
      _ when caveat != null => hasAVault ? 'Connected, and the vault is open. $caveat' : 'Connected. $caveat',
      (true, true) => 'Connected, the vault is open and nothing is missing.',
      (true, false) => 'Connected and the vault is open.',
      (false, true) => 'Connected, and nothing is missing.',
      (false, false) => 'Connected.',
    },
    action: again('Check again'),
  );
}

/// What is not as it should be on a machine that runs work, in words with what to do; null where nothing is.
///
/// Without a way to carry messages to other machines, as on every new one, all work runs, so only *Health* says it.
String? _caveat(Health? health) {
  final found = [
    for (final probe in health?.worthReading ?? const <Probe>[])
      if (probe.name != 'transports') probe,
  ];
  if (found.isEmpty) return null;
  if (found.length > 1) return '${sentence(countInWords(found.length))} things could be better: see Health.';
  final only = found.single;
  return [
    '${sentence(only.name)}: ${only.detail.isEmpty ? only.label : only.detail}.',
    if (only.action.isNotEmpty) '${sentence(only.action)}.',
  ].map((each) => each.replaceAll(RegExp(r'\.\.$'), '.')).join(' ');
}

MachineSignal _notRead(Command ask) => MachineSignal(
  MachineStanding.notRead,
  title: 'Not read yet',
  words: 'This window is asking it now. What it holds shows here once it answers.',
  action: ask,
);

MachineSignal _notAnswering(Command again, NotNow? notNow, MachinePageActs acts) => MachineSignal(
  notNow?.stopped == true ? MachineStanding.notConnected : MachineStanding.notAnswering,
  title: switch (notNow) {
    NotNow(stopped: true) => 'Stopped',
    NotNow(anotherKey: true) => 'Another host key',
    NotNow(neverSetUp: true, otherAccount: true) => _notSetUpTitle,
    NotNow(otherAccount: true) => 'Another account is needed',
    _ => 'Not answering',
  },
  words: notNow?.message ?? 'This window cannot reach it. Whether its work goes on is not known.',
  action: switch ((notNow, acts.lookAtItsKey, acts.setUpInLima)) {
    (NotNow(otherAccount: true), _, _) when acts.useAnotherAccount != null => _useAnotherAccount(
      acts.useAnotherAccount!,
    ),
    (NotNow(anotherKey: true), final look?, _) => _signalCommand('key', 'Look at the new key…', look),
    (NotNow(neverSetUp: true), _, final setUp?) => _setUpInLima(setUp),
    _ => again,
  },
  // Trying again is no way on while the key is another one.
  filled: notNow?.anotherKey != true || acts.lookAtItsKey != null,
  more: [
    if ((notNow, acts.setUpAnew) case (NotNow(neverSetUp: true, otherAccount: true), final setUp?))
      _setUpANewOne('wsl', setUp),
  ],
);

const _notSetUpTitle = 'Porelo is not set up in this account';

Command _setUpANewOne(String id, VoidCallback run) => _signalCommand(id, 'Set up a new one…', run);

/// The page of a machine whose setup [run] goes on or stopped, offering the run's own [commands].
///
/// One that runs is watched through its protocol; one that stopped is moved on first, and only then can it be taken off
/// or returned.
MachinePageModel preparationPage(
  HostPreparation run, {
  required List<Command> commands,
  String? organization,
  String? address,
}) {
  final session = run.session;
  final usable = _available(commands);
  Command? byId(String id) => usable.where((command) => command.id == id).firstOrNull;
  final goesOn = run.running && !run.needsYou;
  final protocol = byId('host.protocol')?.saying(label: 'Open the protocol');
  final onward = byId('host.preparation') ?? byId('host.goOn') ?? byId('host.retry');
  final action = (goesOn ? protocol ?? onward : onward ?? protocol) ?? commands.first;
  final problem = run.problem ?? session.fix;
  final at = session.plan.indexWhere((step) => step.task == session.currentStep?.step);
  final left = session.timeLeftText;
  final words = [
    if (goesOn && at >= 0)
      'Step ${at + 1} of ${session.plan.length}${left == null ? '' : ', $left'}.'
    else if (goesOn && left != null)
      '${sentence(left)}.',
    if (goesOn) 'It goes on if you leave this page.',
    if (!goesOn && problem == null) 'Its setup stopped before it was done.',
    ?problem,
  ].join(' ');
  return MachinePageModel(
    name: run.name,
    kind: organization == null ? 'Will be your host' : 'Will be a host of $organization',
    signal: MachineSignal(
      goesOn ? MachineStanding.preparing : MachineStanding.preparationStopped,
      title: goesOn
          ? 'Being prepared'
          : run.needsYou
          ? 'Its setup needs you'
          : run.interrupted
          ? 'Its setup was interrupted'
          : 'Its setup stopped',
      words: words,
      action: action,
      filled: !goesOn,
      more: [
        for (final command in [?protocol, ?byId('host.goOn'), ?byId('host.retry')])
          if (command.id != action.id) command,
      ],
    ),
    steps: preparationSteps(session),
    menu: const [],
    dangers: [
      if (!goesOn)
        if (byId('host.takeDown') case final down?) machineDanger(down, run.name),
    ],
    details: [
      (
        label: 'Reached by',
        value: address == null || address.isEmpty ? 'not known until it has an address' : 'ssh',
        at: null,
        code: false,
      ),
      if (address != null && address.isNotEmpty) (label: 'Address', value: address, at: null, code: true),
      (label: 'Porelo', value: 'being put on it', at: null, code: false),
      (label: 'Setup began', value: 'not recorded', at: run.record.startedAt, code: false),
    ],
  );
}

/// The steps of a setup, as its plan names them: what was done, what runs and for how long, and what is to come.
List<MachineStep> preparationSteps(HostSession session) {
  final records = {for (final record in session.history) record.step.step: record};
  MachineStep said(String words, HostStepRecord? record) {
    if (record == null) return (words: words, done: null, state: 'to come');
    if (record.endedAt != null) {
      return record.step.state == StepState.refused
          ? (words: words, done: false, state: 'refused')
          : (words: words, done: true, state: 'done');
    }
    final seconds = record.step.step == session.currentStep?.step ? session.stepSecondsRunning : null;
    final minutes = seconds == null ? null : seconds ~/ 60;
    return (
      words: words,
      done: false,
      state: switch (minutes) {
        null => 'stopped',
        0 => 'running for less than a minute',
        1 => 'running for 1 minute',
        final many => 'running for $many minutes',
      },
    );
  }

  return [
    for (final planned in session.plan) said(planned.text, records.remove(planned.task)),
    // A step the plan did not name was still taken.
    for (final record in records.values) said(record.text, record),
  ];
}

/// The page of this computer where it has no Porelo of its own: what it is, and with [setUpInWsl] on Windows or
/// [setUpInLima] on a Mac the way to one. With [elsewhere] a Lima VM or a WSL distribution has a Porelo that is not set
/// up in the account Lima signs in with or WSL starts with: [useAnotherAccount] leads to the account it is set up in.
MachinePageModel pageWithoutPorelo(
  String name, {
  void Function()? setUpInWsl,
  void Function()? setUpInLima,
  PoreloElsewhere? elsewhere,
  void Function()? useAnotherAccount,
}) => elsewhere != null && useAnotherAccount != null && (setUpInLima ?? setUpInWsl) != null
    ? MachinePageModel(
        name: name,
        kind: 'This computer',
        signal: MachineSignal(
          MachineStanding.noPorelo,
          title: _notSetUpTitle,
          words: setUpInWsl != null
              ? Wsl.notSetUpWords(elsewhere)
              : 'Porelo is installed in the Lima VM ${elsewhere.vm}, but not set up in the account ${elsewhere.account}, '
                    'which Lima signs in with.\n'
                    'Did you set it up there in another account? Then use that one. Or set up a new one in '
                    '${elsewhere.account}: it starts empty, and the other one stays as it is.',
          action: _useAnotherAccount(useAnotherAccount),
          filled: true,
          more: [setUpInWsl != null ? _setUpANewOne('wsl', setUpInWsl) : _setUpANewOne('lima', setUpInLima!)],
        ),
      )
    : MachinePageModel(
        name: name,
        kind: 'This computer',
        signal: MachineSignal(
          MachineStanding.noPorelo,
          title: 'This computer has no Porelo',
          words:
              'Work runs on the machines you add.'
              '${setUpInWsl != null
                  ? '\nPorelo can run here in WSL.'
                  : setUpInLima != null
                  ? '\nPorelo can run here in a Lima VM.'
                  : ''}',
          action: setUpInWsl != null
              ? Command(id: 'signal.wsl', label: 'Set it up in WSL…', group: 'Machine', run: setUpInWsl)
              : setUpInLima != null
              ? _setUpInLima(setUpInLima)
              : null,
        ),
      );
