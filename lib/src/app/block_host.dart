import 'dart:async';
import 'dart:convert';
import 'dart:io' show Process, Socket, systemEncoding;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/client.dart'
    show
        FeatureNotSupported,
        KeyStockAnswer,
        RunningStart,
        StockCertificateRefused,
        StockKey,
        Task,
        StockRelease,
        StockVaultLocked,
        defaultProject;

import '../wire/limit_factors.dart';
import '../wire/daemon_exception.dart';
import '../client/porelo_client.dart' show Backend;
import '../wire/backend.dart' show StartRelay;
import 'block_socket.dart';
import 'block_task_reading.dart';
import 'desk.dart';
import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'host_logins.dart';
import 'host_service.dart';
import 'loopback_carrier.dart' show CarrierBudget;
import 'machines.dart';
import 'run_here.dart';
import 'service_forward.dart';
import 'task_certifying.dart' show CertifyRefused, certifyStanding, certifyStockKey, noCardToCertify, whyNotStock;
import 'tunnel.dart' show TunnelState, Tunnels;
import 'run_here.dart' as here;
import 'settings.dart';
import 'shown_address.dart' show saidShown;
import 'ssh_console.dart';
import 'shell_model.dart';
import 'start_refusals.dart' show namedStartRefusalWords;
import 'task_starts.dart' show blockStartOf;
import 'window_log.dart';
import 'service_relays.dart';
import 'window_blocks.dart';
import 'wsl_service.dart';

/// What only the frame on screen can do for a block: it draws, asks the person and opens pages.
abstract interface class BlockFrame {
  /// Opens [machine]'s page, or its [section].
  void openMachine(Machine machine, {MachineSection? section});

  /// Opens [conversation] of [project] on [machine] in the person's own chat client, or tells the person why not.
  Future<void> openConversation(Machine machine, String project, String conversation);

  /// Opens [task]'s page on [machine].
  void openTask(Machine machine, BlockTask task);

  /// Opens [task]'s terminal on [machine].
  void openTerminal(Machine machine, BlockTask task, {required bool startedNow});

  /// Whether this window has terminal sessions to show a console in.
  bool get canShowConsole;

  /// Shows [task]'s console, its [agent]'s terminal, in the side panel; [machine] is null where this window no longer
  /// lists the task's machine. Where it cannot open, says why where the person sees it, and throws nothing.
  void showConsole(Machine? machine, BlockTask task, String agent);

  /// Closes the side panel while it shows [task]; otherwise does nothing.
  void closeConsole(BlockTask task);

  /// Whether [project] on [machine] is surely in no organization; false wherever that is not known.
  Future<bool> inNoOrganization(Machine machine, String project);

  /// The agents [machine] offers a start.
  Future<BlockAgents> agents(Machine machine);

  /// The sign-in on [machine] for the agent a block's page chooses.
  BlockSignIn signIn(Machine machine);

  /// Opens the sign-in of [agent] on [machine] over the page; answers whether it is signed in once that is closed.
  Future<bool> openSignIn(Machine machine, String agent, String? label);

  /// Opens the unlock of this computer's vault; answers whether it stands open now.
  Future<bool> unlockVaultHere();

  /// Puts the person's token for [origin] into this computer's vault; answers whether it stands there now.
  Future<bool> handOnForgeTokenHere(String origin);

  /// Shows a wizard of [block], with [head] as the line under its title and [lead] above the rows of its last page.
  Future<bool> wizard(
    String block,
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
    String Function()? head,
    WidgetBuilder? lead,
  });

  /// Opens a terminal on this computer with [typedLine] typed and not sent, in [title]'s and [explanation]'s words or
  /// the window's own, until it is closed.
  Future<void> terminalHere(String? typedLine, {String? title, String? explanation});

  /// Opens a terminal running [command], a line of ssh to [machine], with [typedLine] typed and not sent, in [title]'s
  /// and [explanation]'s words or the window's own, until it is closed.
  Future<void> terminalOn(
    Machine machine,
    List<String> command,
    String? typedLine, {
    String? title,
    String? explanation,
  });

  /// Asks for a directory.
  Future<String?> chooseDirectory(String? initial);

  /// Asks for a file to open.
  Future<String?> chooseFile();

  /// Asks where a new file called [suggestedName] goes, and whether to replace one that stands there while [wanted]
  /// still says that somebody waits for the answer.
  Future<String?> chooseSaveLocation(String suggestedName, {required bool Function() wanted});

  /// Opens a web address.
  Future<void> openLink(Uri address);

  /// Opens Needs you, at [panel] of [block] where one is named.
  void openNeedsYou(String block, String? panel);

  /// Says [words] on the status line.
  void say(String words, Machine? machine);
}

/// The window as one building block is given it: every call names its machine, and none is ever made on another.
class WindowBlockHost extends ChangeNotifier implements BlockHost {
  /// The host of the block [id].
  WindowBlockHost(
    this.id, {
    required this._machines,
    required this._shell,
    required Settings settings,
    @visibleForTesting LocalServiceWay? serviceWay,
    @visibleForTesting this._wslWay = _wslWayInto,
    @visibleForTesting this._startSsh = Process.start,
    @visibleForTesting CarrierBudget? budget,
  }) : _budget = budget ?? CarrierBudget.window,
       _settings = settings,
       _way = serviceWay ?? LocalServiceWay(Backend.runtimeDirectory),
       store = _WindowBlockStore(id, settings) {
    _machines.addListener(_read);
    _shell.addListener(_moved);
    _settings.logLevel.addListener(_leveled);
    _read();
  }

  /// The block's id.
  final String id;

  final Machines _machines;
  final ShellModel _shell;
  final Settings _settings;
  final LocalServiceWay _way;
  final _connections = <LocalConnection>{};
  final WslServiceWay Function(String distribution, String user) _wslWay;
  final StartRelay _startSsh;
  final CarrierBudget _budget;
  // The ways over relays, into the distribution and on Windows to a host, until their last relay ended.
  final _relayed = <RelayConnection>{};
  WslServiceWay? _wsl;

  // The way into [machine]'s distribution, kept while it stays the one this computer is.
  WslServiceWay _into(Machine machine) => _wsl?.distribution == machine.distribution && _wsl?.user == machine.account
      ? _wsl!
      : _wsl = _wslWay(machine.distribution, machine.account);

  static WslServiceWay _wslWayInto(String distribution, String user) => WslServiceWay(distribution, user: user);

  /// The frame on screen, or null while there is none.
  BlockFrame? frame;

  final _listed = ValueNotifier<List<BlockMachine>>(const []);
  final _chosenProject = ValueNotifier<String?>(null);
  final _followed = <FleetModel>{};
  BlockPlace? _place;

  @override
  ValueListenable<List<BlockMachine>> get machines => _listed;

  /// By machine and project, when the machine's list that still named the removed project was read.
  final _gone = <(String machine, String project), DateTime?>{};

  /// Leaves [project] out of every machine's list until the machine is read again.
  void projectGone(String project) {
    for (final each in _machines.all) {
      _gone[(each.name, project)] = _machines.watching(each)?.projectsReadAt;
    }
    _read();
  }

  bool _isGone(Machine machine, FleetModel fleet, String project) {
    final key = (machine.name, project);
    if (!_gone.containsKey(key)) return false;
    if (_gone[key] == fleet.projectsReadAt) return true;
    _gone.remove(key);
    return false;
  }

  void _read() {
    final fleets = {for (final each in _machines.all) ?_machines.watching(each)};
    for (final gone in _followed.difference(fleets)) {
      gone.removeListener(_read);
    }
    for (final come in fleets.difference(_followed)) {
      come.addListener(_read);
    }
    _followed
      ..clear()
      ..addAll(fleets);
    for (final MapEntry(:key, :value) in _tasks.entries) {
      value.take(key, _fleetOf(key));
    }
    // After the tasks: a start that is gone from its list has its task in the other already.
    for (final MapEntry(:key, :value) in _starts.entries) {
      value.take(_fleetOf(key));
    }
    final now = [for (final each in _machines.all) _told(each)];
    if (!listEquals([for (final each in now) _signature(each)], [for (final each in _listed.value) _signature(each)])) {
      _listed.value = List.unmodifiable(now);
    }
    _chosenProject.value =
        (_machines.all.isEmpty ? null : _machines.watching(_machines.current))?.selectedProject?.name;
  }

  BlockMachine _told(Machine machine) {
    final fleet = _machines.watching(machine);
    final reach = fleet?.reachability;
    return BlockMachine(
      id: machine.name,
      name: machine.name,
      kind: machine.kind,
      host: machine.hostCard?.name,
      isThisComputer: isHere(machine),
      current: machine == _machines.current,
      watched: fleet != null,
      reached: reach == Reachability.connected,
      reach:
          _machines.tunnels.of(machine)?.problem ??
          switch (reach) {
            null => 'Not watched yet',
            Reachability.connecting => 'Connecting',
            Reachability.connected => 'Connected',
            Reachability.unreachable => 'Not answering',
            Reachability.incompatible => 'Answers in a form this window does not understand',
          },
      // Before the first read the list is empty for want of a read, which is never no project.
      projects: fleet == null || fleet.projectsReadAt == null
          ? null
          : List.unmodifiable([
              for (final project in fleet.listedProjects)
                if (!_isGone(machine, fleet, project.name))
                  BlockProject(
                    project.name,
                    isDefault: project.name == defaultProject,
                    ownRepository: project.ownRepository,
                    upstream: project.repositoryStates
                        .where((each) => each.name == project.ownRepository)
                        .firstOrNull
                        ?.upstream,
                  ),
            ]),
    );
  }

  static String _signature(BlockMachine each) => jsonEncode([
    each.id,
    each.kind,
    each.host,
    each.isThisComputer,
    each.current,
    each.watched,
    each.reached,
    each.reach,
    if (each.projects case final projects?)
      for (final project in projects) [project.name, project.isDefault, project.ownRepository, project.upstream]
    else
      null,
  ]);

  Machine _machine(String id) =>
      _machines.all.where((each) => each.name == id).firstOrNull ??
      (throw BlockRefusal('NoMachine', 'This window no longer lists a machine $id.'));

  BlockFrame _frame(String what) =>
      frame ?? (throw BlockRefusal('NoFrame', 'The window is not on screen, so it cannot $what.'));

  static Never _notOffered(String what) =>
      throw BlockRefusal('NotOffered', 'This window does not offer $what.', notOffered: true);

  final _tasks = <String, _TaskList>{};

  FleetModel _watched(Machine machine) =>
      _machines.watching(machine) ??
      (throw BlockRefusal('NotWatchedYet', '${machine.name} is not answering yet: it is being opened.'));

  @override
  ValueListenable<List<BlockTaskRow>?> tasks(String machine) {
    _machine(machine);
    return _tasks.putIfAbsent(machine, () => _TaskList()..take(machine, _fleetOf(machine)));
  }

  final _starts = <String, _StartList>{};

  @override
  ValueListenable<List<BlockStart>?> starts(String machine) {
    _machine(machine);
    return _starts.putIfAbsent(machine, () => _StartList()..take(_fleetOf(machine)));
  }

  @override
  Future<void> stopStart(String machine, String id) async {
    if (_watched(_machine(machine)).backend case final ReadsStarts reads) {
      try {
        final said = await reads.stopStart(id);
        if (said.stopped || said.over) return;
        throw BlockRefusal(
          'NotStopped',
          said.detail.isEmpty ? '$machine did not stop the start.' : saidShown(said.detail),
          byMachine: true,
        );
      } on FeatureNotSupported {
        _notOffered('stopping a start on $machine');
      }
    }
    _notOffered('stopping a start on $machine');
  }

  final _held = <String, List<BlockHeldStart>>{};

  /// Counts what the block gave to [holdStarts], for who shows it.
  final heldChanged = ValueNotifier<int>(0);

  /// The starts the block holds back on [machine], as it gave them last.
  List<BlockHeldStart> heldStarts(String machine) => _held[machine] ?? const [];

  @override
  void holdStarts(String machine, List<BlockHeldStart> starts) {
    _machine(machine);
    _held[machine] = List.unmodifiable(starts);
    WindowBlocks.afterBuild(() {
      if (!_ended) heldChanged.value++;
    });
  }

  FleetModel? _fleetOf(String name) => switch (_machines.all.where((each) => each.name == name).firstOrNull) {
    final machine? => _machines.watching(machine),
    null => null,
  };

  @override
  Future<List<BlockTaskRow>> readTasks(String machine) async {
    final named = _machine(machine);
    return BlockTaskReading.read(named, _watched(named));
  }

  @override
  Future<String?> whyNotStart(String machine, {bool discussion = false}) async {
    // Refused where the machine is not known or not watched; every Porelo this window speaks to takes both.
    _watched(_machine(machine));
    return null;
  }

  Future<BlockRun> _runHereOf(List<String> argv) async {
    if (argv.isEmpty) throw const BlockRefusal('NoProgram', 'No program was named, so none was run.');
    final ran = await runProgram(argv.first, argv.sublist(1));
    return BlockRun(ran.code, ran.out, ran.err);
  }

  /// Runs a program on this computer; stood in for in tests.
  RunHere runProgram = _runHere;

  /// Runs [argv] on [machine]: here where it is this computer, and on a machine this window
  /// reaches over ssh as the person's account there, with `XDG_RUNTIME_DIR` set to `/run/user/<uid>` of the uid that
  /// login has; on Windows in the WSL distribution that is this computer, with that set too, and only while it runs. A
  /// machine reached through a socket somebody else forwards has no command line here and is refused.
  @override
  Future<BlockRun> run(String machine, List<String> argv) async {
    final named = _machine(machine);
    if (_isThisComputer(named)) return _runHereOf(argv);
    if (argv.isEmpty) throw const BlockRefusal('NoProgram', 'No program was named, so none was run.');
    if (_isTheDistribution(named)) {
      final line = await _into(named).commandFor(argv);
      // Its own words come as UTF-16 unless asked otherwise.
      final ran = await runProgram(line.first, line.sublist(1), environment: const {'WSL_UTF8': '1'});
      return BlockRun(ran.code, ran.out, ran.err);
    }
    _commandLineOn(named);
    if (desk.isWindows) return _runOverLogins(named, argv);
    final uid = await _machines.tunnels.loginUidOn(named);
    if (uid == null) {
      throw BlockRefusal(
        'NoLogin',
        _machines.tunnels.lastLoginRefusal ??
            'This window could not learn which account ${named.name} logs in as, so nothing was run there.',
      );
    }
    final line = sshRunCommand(named, uid, argv.first, argv.sublist(1));
    final ran = await runProgram(line.first, line.sublist(1));
    return BlockRun(ran.code, ran.out, ran.err);
  }

  /// Opens a terminal on [machine]: this computer's own where it is this computer, and on a
  /// machine this window reaches over ssh the window's terminal running the ssh of that machine's console, with
  /// [typedLine] typed and not sent. A machine reached through a socket somebody else forwards has no command line
  /// here and is refused; on Windows this computer's is one in its WSL distribution, and only while that runs.
  @override
  Future<void> terminal(String machine, {String? typedLine, String? title, String? explanation}) async {
    final named = _machine(machine);
    if (_isThisComputer(named)) {
      return _frame('open a terminal').terminalHere(typedLine, title: title, explanation: explanation);
    }
    final command = _isTheDistribution(named)
        // The account's own login shell, as a console over ssh starts it.
        ? await _into(named).commandFor(const ['sh', '-c', r'cd; exec ${SHELL:-sh} -l'])
        : _commandLineOn(named);
    return _frame('open a terminal').terminalOn(named, command, typedLine, title: title, explanation: explanation);
  }

  // Whether [machine] is this computer itself, on Linux: on Windows the window's own machine is a WSL distribution.
  bool _isThisComputer(Machine machine) => !desk.isWindows && machine.isThisComputer;

  // Whether [machine] is the WSL distribution that is this computer, on Windows.
  bool _isTheDistribution(Machine machine) => desk.isWindows && isHere(machine);

  /// [machine]'s console line, or a refusal saying it has no command line here or why ssh does not reach it.
  List<String> _commandLineOn(Machine machine) {
    if (!sshConsoleOffered(machine)) {
      throw BlockRefusal(
        'NoCommandLine',
        '${machine.name} has no command line from this window: it is reached through a socket this window does not '
            'forward, not over ssh.',
      );
    }
    try {
      return sshConsoleCommand(machine);
    } on StateError catch (refused) {
      throw BlockRefusal('NoCommandLine', '${machine.name} has no command line from this window: ${refused.message}');
    }
  }

  static Future<Ran> _runHere(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const <String, String>{},
    String? input,
  }) => here.runHere(
    program,
    arguments,
    inDirectory: inDirectory,
    environment: environment,
    input: input,
    // What runs in the distribution speaks UTF-8, whatever Windows does.
    encoding: program == 'wsl.exe' ? const Utf8Codec(allowMalformed: true) : systemEncoding,
  );

  @override
  ValueListenable<String?> get chosenProject => _chosenProject;

  @override
  String? get runtimeDirectory => Backend.runtimeDirectory;

  @override
  void openMachine(String machine, {String? section}) {
    // A block opens only the sections it is told of: the Installation entry, which its screen names the step to.
    final opened = switch (section) {
      null => null,
      'installation' => MachineSection.installation,
      _ => throw BlockRefusal('NoSection', 'This window opens no section "$section" of a machine.'),
    };
    _frame('open a machine').openMachine(_machine(machine), section: opened);
  }

  @override
  void openTask(BlockTask task) {
    final why = whyNotOpen(task);
    if (why != null) throw BlockRefusal('NoTask', why);
    _frame('open a task').openTask(_machine(task.machine), task);
  }

  @override
  void openTerminal(BlockTask task, {bool startedNow = false}) {
    final why = startedNow ? null : whyNotOpen(task);
    if (why != null) throw BlockRefusal('NoTask', why);
    _frame('open a terminal').openTerminal(_machine(task.machine), task, startedNow: startedNow);
  }

  @override
  bool get canShowConsole => frame?.canShowConsole ?? false;

  @override
  void showConsole(BlockTask task, String agent) {
    final shown = frame;
    if (shown == null) {
      return log(BlockLogLevel.warn, 'The console of ${task.name} was not shown: no window is on screen.');
    }
    shown.showConsole(_machines.all.where((each) => each.name == task.machine).firstOrNull, task, agent);
  }

  @override
  void closeConsole(BlockTask task) => frame?.closeConsole(task);

  @override
  String? whyNotOpen(BlockTask task) {
    final machine = _machines.all.where((each) => each.name == task.machine).firstOrNull;
    if (machine == null) return 'This window no longer lists a machine ${task.machine}.';
    final fleet = _machines.watching(machine);
    if (fleet == null) return '${machine.name} is not answering yet.';
    return fleet.tasks.any((each) => each.project == task.project && each.name == task.name)
        ? null
        : 'This window does not know task ${fleet.shownOf(task.name)} on ${machine.name}.';
  }

  @override
  Future<void> openConversation(String machine, String project, String conversation) async {
    if (BlockConversation.check(project, conversation) case final wrong?) throw wrong;
    await _frame('open a chat').openConversation(_machine(machine), project, conversation);
  }

  @override
  Future<BlockAgents> agents(String machine) async => _frame('list agents').agents(_machine(machine));

  @override
  BlockSignIn signIn(String machine) => _frame('sign an agent in').signIn(_machine(machine));

  @override
  Future<bool> openSignIn(String machine, String agent, {String? label}) =>
      _frame('sign an agent in').openSignIn(_machine(machine), agent, label);

  @override
  String refusedStartWords(
    String machine,
    String name, {
    Map<String, Object?> parameters = const {},
    String? detail,
    String? agentLabel,
  }) => namedStartRefusalWords(
    name,
    machine: machine,
    parameters: parameters,
    detail: detail,
    agentLabel: agentLabel,
    called: switch (_machines.all.where((each) => each.name == machine).firstOrNull) {
      final listed? => _machines.watching(listed)?.calledIn('${parameters['project'] ?? ''}'),
      null => null,
    },
  );

  /// Connects to a service of this computer over its socket in the account's runtime directory, proven the account's
  /// own, on Windows over a relay into the WSL distribution that is this computer; and to one in a Lima VM or on a
  /// machine of a host card, in the runtime directory of the account this window logs in as there, through one more
  /// forward on its kept connection, on Windows over relays with a login of their own. That way ends once the machine's
  /// connection is let go, and a way on this computer once the machine left the list. Not offered on any other machine. A
  /// service that cannot be is refused as such first, one of this computer that is not there as absent, and one where
  /// this account has no runtime directory as unreachable; any other fault of its way is told by the open it meets.
  @override
  Future<BlockConnection> connect(String machine, BlockService service) async {
    if (BlockService.check(service) case final wrong?) throw wrong;
    final named = _machine(machine);
    if (_isTheDistribution(named)) {
      final connection = _into(named).connection(machine, service);
      _keep(connection);
      _endWithItsMachine(named, connection.done, connection.end);
      await connection.refuseAbsent();
      return _SaidConnection(connection);
    }
    if (isHere(named) && !named.isLima) {
      final connection = _way.connection(machine, service);
      _connections.add(connection);
      unawaited(connection.done.then((_) => _connections.remove(connection)));
      _endWithItsMachine(named, connection.done, connection.close);
      await connection.refuseAbsent();
      return _SaidConnection(connection);
    }
    if (!named.keepsOneConnection) _notOffered('connecting to ${service.socket} on ${named.name}');
    if (_machines.tunnels.of(named)?.state != TunnelState.up) {
      throw BlockConnectRefused(
        BlockConnectFailure.unreachable,
        'unreachable',
        '${named.name} is not connected in this window.',
      );
    }
    final dropped = Completer<void>();
    _ways.add((named, dropped, connected: true));
    _followWays();
    void letGo() => _ways.removeWhere((way) => identical(way.$2, dropped));
    if (desk.isWindows) return _connectOverRelays(named, machine, service, dropped.future, letGo);
    try {
      var uid = _uids[named.name];
      if (uid == null) {
        uid = await uidOn(named);
        // Kept only while this machine's connection stands: one read across a drop may be another login's.
        if (uid != null && !dropped.isCompleted) _uids[named.name] = uid;
      }
      final connection = await forwardService(named, service, uid: uid, dropped: dropped.future);
      unawaited(connection.done.then((_) => letGo()));
      return _SaidConnection(connection);
    } on Object {
      letGo();
      rethrow;
    }
  }

  // Ends a way on this computer by [end] once [machine] left the list, unless it is [done] before.
  void _endWithItsMachine(Machine machine, Future<void> done, void Function() end) {
    final dropped = Completer<void>();
    _ways.add((machine, dropped, connected: false));
    _followWays();
    unawaited(dropped.future.then((_) => end()));
    unawaited(done.then((_) => _ways.removeWhere((way) => identical(way.$2, dropped))));
  }

  /// Keeps [connection] past its end: closing the way leaves the relays in use, which end with their sockets, with the
  /// machine or with the window.
  void _keep(RelayConnection connection) => _relayed
    ..removeWhere((each) => each.isOver)
    ..add(connection);

  Future<BlockConnection> _connectOverRelays(
    Machine named,
    String machine,
    BlockService service,
    Future<void> dropped,
    void Function() letGo,
  ) async {
    final way = HostServiceWay(
      named,
      _loginsTo(named),
      isUp: () => _machines.tunnels.of(named)?.state == TunnelState.up,
    );
    final connection = way.connection(machine, service);
    _keep(connection);
    unawaited(dropped.then((_) => connection.end()));
    unawaited(
      connection.done.then((_) {
        // One still in use ends with the machine too.
        if (connection.isOver) letGo();
      }),
    );
    try {
      await connection.refuseUnproven();
    } on Object {
      letGo();
      rethrow;
    }
    return _SaidConnection(connection);
  }

  HostLogins _loginsTo(Machine machine) =>
      HostLogins(machine.name, machine.host, _budget, card: machine.hostCard, start: _startSsh);

  /// Runs [argv] on [machine] over logins of its own, each counted with the others to that host. It is given up with the
  /// machine, its connection and this host, and what still waits then never runs.
  Future<BlockRun> _runOverLogins(Machine machine, List<String> argv) async {
    final logins = _loginsTo(machine);
    final dropped = Completer<void>();
    if (_ended) dropped.complete();
    _ways.add((machine, dropped, connected: _machines.tunnels.of(machine)?.state == TunnelState.up));
    _followWays();
    try {
      final asked = await logins.ask(
        Tunnels.loginUidCommandAt(machine.host, options: machine.loginSshOptions),
        abandoned: dropped.future,
        within: machineWait(_budget.login, machine: machine.name),
        most: 64 * 1024,
      );
      final uid = asked.code == 0 ? int.tryParse(asked.out.trim()) : null;
      if (uid == null) {
        throw BlockRefusal(
          'NoLogin',
          'This window could not learn which account ${machine.name} logs in as, so nothing was run there'
              '${asked.err.trim().isEmpty ? '.' : ': ${asked.err.trim()}'}',
        );
      }
      final ran = await logins.ask(
        sshRunCommand(machine, uid, argv.first, argv.sublist(1)),
        abandoned: dropped.future,
        within: machineWait(here.runHereLimit, machine: machine.name),
      );
      return BlockRun(ran.code, ran.out, ran.err);
    } on Disconnected catch (failed) {
      throw unreachableService(failed.message);
    } finally {
      _ways.removeWhere((way) => identical(way.$2, dropped));
    }
  }

  /// Reads the uid of the account this window logs in as on a machine; stood in for in tests.
  late Future<int?> Function(Machine machine) uidOn = _machines.tunnels.loginUidOn;

  // The uid read for each machine while its connection stands.
  final _uids = <String, int>{};

  // Each way to a service a block holds, by its machine, until it is closed or that machine's connection is let go.
  // A command under way on Windows is one too, on a machine this window needs not be connected to.
  final _ways = <(Machine, Completer<void>, {bool connected})>[];
  bool _followingWays = false;

  void _followWays() {
    if (_followingWays) return;
    _followingWays = true;
    _machines.tunnels.addListener(_endWays);
    _machines.addListener(_endWays);
  }

  // Ends the ways whose machine is no longer listed or no longer connected, or every way where [all].
  void _endWays({bool all = false}) {
    _ways.removeWhere((way) {
      final (machine, dropped, :connected) = way;
      final gone =
          all ||
          !_machines.all.contains(machine) ||
          (connected && _machines.tunnels.of(machine)?.state != TunnelState.up);
      if (!gone) return false;
      if (!dropped.isCompleted) dropped.complete();
      return true;
    });
    _uids.removeWhere((name, _) {
      if (all) return true;
      final machine = _machines.all.where((each) => each.name == name).firstOrNull;
      return machine == null || _machines.tunnels.of(machine)?.state != TunnelState.up;
    });
  }

  /// Has [machine]'s stock for [purpose] in [project] hold [count] unused keys that fit [release], certified by the
  /// person's agent here until [until], each carrying the release's value made here from [release] alone: the machine
  /// makes the keys it lacks, the window checks each it was asked for and has the agent certify it, and hands the
  /// certificates back. One filling per machine at a time; the same count again asks nobody. Where the machine's vault
  /// is locked, the filling waits until it reads open and then goes on for this order alone, with no new press. Not
  /// offered on a machine whose daemon has no stock; refused as not connected where the machine is not reached. An
  /// order that cannot hold is refused as such first, and an end later than [latestReleaseEnd] as too long, never
  /// shortened; only a key kept from an earlier order ends when that one said. Cancelling the stream, or this host's
  /// end, ends the order wherever it waits.
  @override
  Stream<BlockCertifyEvent> certify(
    String machine,
    String project,
    String purpose,
    int count,
    DateTime until, {
    required BlockRelease release,
  }) {
    final order = _CertifyOrder();
    final controller = StreamController<BlockCertifyEvent>();
    controller.onListen = () =>
        unawaited(_certify(controller, order, machine, project, purpose, count, until, release));
    controller.onCancel = () => order.cancel(byListener: true);
    return controller.stream;
  }

  Future<void> _certify(
    StreamController<BlockCertifyEvent> into,
    _CertifyOrder order,
    String machine,
    String project,
    String purpose,
    int count,
    DateTime until,
    BlockRelease release,
  ) async {
    _orders.add(order);
    var said = false;
    try {
      if (_ended) {
        order.cancel();
        return;
      }
      if (BlockCertifyOrder.check(purpose, count, until, release) case final wrong?) throw wrong;
      final named = _machine(machine);
      _stockOf(named, purpose);
      _endOf(until);
      // Made once, here, from what the person was shown, before anything is awaited, so a list the block changes later
      // changes neither; nothing the machine answers goes into it.
      final value = release.value;
      final asked = StockRelease(
        work: release.work,
        repositories: List.unmodifiable(release.repositories),
        wholeProject: release.wholeProject,
      );
      // One filling per machine at a time: the next waits for the one before to end, however it ended.
      final before = _filling[named.name] ?? Future<void>.value();
      final mine = Completer<void>();
      _filling[named.name] = mine.future;
      try {
        await order.until(before);
        if (order.cancelled) return;
        // Read again after the wait: the machine may have gone meanwhile, and the time moved on.
        final stock = _stockOf(named, purpose);
        final filling = _fill(order, named, stock, project, purpose, count, asked, value, _endOf(until));
        await for (final event in filling) {
          if (order.cancelled) return;
          into.add(event);
        }
      } finally {
        // An order cancelled while queued keeps its place until the one before it ends, so the order behind it never
        // fills beside that one.
        await before;
        mine.complete();
        if (identical(_filling[named.name], mine.future)) _filling.remove(named.name);
      }
    } on Object catch (error, stack) {
      if (!order.byListener) {
        into.addError(order.cancelled ? _windowEnded : error, stack);
        said = true;
      }
    } finally {
      _orders.remove(order);
      if (!order.byListener) {
        if (order.cancelled && !said) into.addError(_windowEnded);
        await into.close();
      }
    }
  }

  /// [machine]'s stock: refused as not connected where the machine is not reached now, not offered where its daemon
  /// has none.
  CertifiesStock _stockOf(Machine machine, String purpose) => switch (_machines.watching(machine)?.backend) {
    null => throw BlockRefusal(
      'NotConnected',
      '${machine.name} is not connected, so no keys were certified for $purpose.',
    ),
    final CertifiesStock stock => stock,
    _ => _notOffered('certifying keys for $purpose on ${machine.name}'),
  };

  // One at a time, so the person is never asked for two signatures at once, and a second call for one task finds it
  // certified by the first.
  Future<void> _certifying = Future.value();

  @override
  Future<void> certifyTask(BlockTask task, DateTime until) {
    final done = _certifying.then((_) => _certifyTask(task, until));
    _certifying = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  Future<void> _certifyTask(BlockTask task, DateTime until) async {
    if (_ended) throw _windowEndedTask;
    final named = _machine(task.machine);
    final fleet = _machines.watching(named);
    Task? listed() => fleet?.tasks.where((each) => each.project == task.project && each.name == task.name).firstOrNull;
    // A task just started stands before the list is pushed.
    if (fleet != null && listed() == null) await _readQuietly(fleet);
    if (_ended) throw _windowEndedTask;
    final standing = listed();
    if (standing == null) {
      throw BlockRefusal('NoTask', whyNotOpen(task) ?? 'This window does not know that task on ${named.name}.');
    }
    // One whose end the machine does not say may have ended, and a push would be the first to tell.
    final ends = standing.certifiedUntil;
    if (!standing.certified || ends != null && ends.isAfter(DateTime.now())) return;
    _here(task.machine, 'Certifying ${standing.shown}');
    final days = machineSettings.of(null)?.certificateDays;
    final now = DateTime.now().toUtc();
    if (days == null) {
      throw BlockRefusal(
        'NotCertified',
        "This computer's Porelo did not give the person's account settings, so how long a certificate may live is not "
            'known and ${standing.shown} was not certified.',
      );
    }
    if (until.isAfter(now.add(Duration(days: days)))) {
      throw BlockRefusal(
        'TooLong',
        'The end asked for is later than the $days days a certificate of this account may live, so ${standing.shown} '
            'was not certified.',
      );
    }
    if (!until.isAfter(now)) {
      throw BlockRefusal('NotCertified', 'The end asked for has passed, so ${standing.shown} was not certified.');
    }
    try {
      await certifyStanding(standing, until);
    } on CertifyRefused catch (refused) {
      throw BlockRefusal('NotCertified', refused.words);
    } finally {
      // So its row, and the next call, know its new end.
      if (!_ended && fleet != null) await _readQuietly(fleet);
    }
  }

  /// Reads [fleet] again and says nothing where it cannot be read: its next reading says what it says then.
  static Future<void> _readQuietly(FleetModel fleet) async {
    try {
      await fleet.refresh(quietly: true);
    } on Exception catch (_) {
      return;
    }
  }

  @override
  DateTime? latestReleaseEnd() {
    final days = machineSettings.of(null)?.certificateDays;
    return days == null ? null : DateTime.now().toUtc().add(Duration(days: days));
  }

  /// The end of keys ordered until [until], as it was asked: refused as too long where it is later than
  /// [latestReleaseEnd], never shortened, since the person was shown that end; refused where the account's settings are
  /// not known, since how long a certificate may live is then not known, and where it is past.
  DateTime _endOf(DateTime until) {
    final days = machineSettings.of(null)?.certificateDays;
    if (days == null) {
      throw const BlockCertifyRefused(
        BlockCertifyFailure.declined,
        'declined',
        "This computer's Porelo did not give the person's account settings, so how long a certificate may live is not "
            'known and no keys were certified.',
      );
    }
    final now = DateTime.now().toUtc();
    final ends = until.toUtc();
    if (ends.isAfter(now.add(Duration(days: days)))) {
      throw BlockCertifyRefused(
        BlockCertifyFailure.tooLong,
        'tooLong',
        'The keys asked for would end later than the $days days a certificate of this account may live, so none was '
            'certified.',
      );
    }
    if (!ends.isAfter(now)) {
      throw const BlockCertifyRefused(
        BlockCertifyFailure.wrongUse,
        'wrongUse',
        'The keys asked for would end before now.',
      );
    }
    return ends;
  }

  // The filling under way on each machine, by its name, every order not ended yet, and whether this host has ended.
  final _filling = <String, Future<void>>{};
  final _orders = <_CertifyOrder>{};
  var _ended = false;

  static const _windowEndedTask = BlockRefusal('NotConnected', 'The window was closed, so no task was certified.');
  static const _windowEnded = BlockRefusal('NotConnected', 'The window was closed, so no keys were certified.');

  /// Has this computer's agent certify one key of a stock, carrying the release's value; stood in for in tests.
  @visibleForTesting
  Future<String> Function(
    StockKey key, {
    required String project,
    required List<String> certifiers,
    required DateTime until,
    required String release,
  })
  certifyKey = certifyStockKey;

  /// How long a filling waits between two looks at a locked vault.
  @visibleForTesting
  Duration vaultLook = const Duration(seconds: 5);

  Stream<BlockCertifyEvent> _fill(
    _CertifyOrder order,
    Machine machine,
    CertifiesStock stock,
    String project,
    String purpose,
    int count,
    StockRelease asked,
    String value,
    DateTime until,
  ) async* {
    KeyStockAnswer? answer;
    while (answer == null) {
      if (order.cancelled) return;
      try {
        answer = await stock.keyStock(project, purpose, count, until, release: asked);
      } on StockVaultLocked {
        // The person opens it where they choose; this order goes on then, for this purpose alone.
        await _vaultOpens(order, machine, stock);
      } on DaemonRefusal catch (refused) {
        throw _refusedBy(machine, refused, purpose, 'did not make the keys');
      } on UnreadableAnswer {
        throw BlockCertifyRefused(
          BlockCertifyFailure.declined,
          'declined',
          '${machine.name} answered for its stock in a form this window does not read, so no key was certified.',
        );
      }
    }
    if (whyNotStock(answer, project: project, count: count) case final why?) {
      throw BlockCertifyRefused(BlockCertifyFailure.declined, 'declined', why);
    }
    if (answer.wanted.isEmpty) {
      yield BlockCertified(made: 0, count: answer.left, validBefore: until);
      return;
    }
    // Nobody can certify: where the project is the person's own, the key of their card would.
    if (answer.certifiers.isEmpty && project != defaultProject) {
      var own = false;
      await order.until(Future.sync(() async => own = await frame?.inNoOrganization(machine, project) ?? false));
      if (order.cancelled) return;
      if (own) throw BlockCertifyRefused(BlockCertifyFailure.declined, 'declined', noCardToCertify(project));
    }
    yield const BlockCertifyAsking();
    final certificates = <String>[];
    var validBefore = until;
    for (final key in answer.wanted) {
      // One kept from an earlier press keeps the end it was made with, past which the machine takes no certificate.
      final ends = switch (key.until) {
        final kept? when kept.isBefore(until) => kept,
        _ => until,
      };
      if (ends.isBefore(validBefore)) validBefore = ends;
      if (order.cancelled) return;
      try {
        certificates.add(
          await certifyKey(key, project: project, certifiers: answer.certifiers, until: ends, release: value),
        );
      } on CertifyRefused catch (refused) {
        throw BlockCertifyRefused(BlockCertifyFailure.declined, 'declined', refused.words);
      }
      yield BlockCertifyProgress(done: certificates.length, count: answer.wanted.length);
    }
    if (order.cancelled) return;
    final int left;
    try {
      left = await stock.certifyStock(project, purpose, certificates);
    } on StockCertificateRefused catch (refused) {
      throw BlockCertifyRefused(
        BlockCertifyFailure.declined,
        'declined',
        '${machine.name} refused the certificate of ${refused.name}: ${refused.reason}',
      );
    } on StockVaultLocked {
      throw const BlockCertifyRefused(
        BlockCertifyFailure.declined,
        'declined',
        'The vault was locked before the certificates were handed back; certify again once it is open.',
      );
    } on DaemonRefusal catch (refused) {
      throw _refusedBy(machine, refused, purpose, 'did not take the certificates');
    } on Object {
      // The certificates went out and no answer came: whether the stock took them, nobody knows.
      throw BlockUnanswered(
        '${machine.name} did not answer after the certificates were handed over, so whether its stock took them is '
        'not known; certify again to see.',
      );
    }
    yield BlockCertified(made: certificates.length, count: left, validBefore: validBefore);
  }

  /// What [machine]'s refusal [refused] of [purpose]'s stock is: not offered where its daemon has no such call, else
  /// the refusal by its name, in words saying what [did].
  Exception _refusedBy(Machine machine, DaemonRefusal refused, String purpose, String did) {
    if (refused.isMethodNotFound) {
      return BlockRefusal(
        'NotOffered',
        'This window does not offer certifying keys for $purpose on ${machine.name}.',
        notOffered: true,
      );
    }
    final said = refused.parameters['message'];
    return BlockCertifyRefused.fromMachine(
      refused.name,
      '${machine.name} $did: ${said is String && said.isNotEmpty ? said : refused.name}.',
    );
  }

  /// Waits until [machine]'s vault reads open; refused where the machine is no longer watched meanwhile, and ended,
  /// with nothing more asked, where [order] is cancelled.
  Future<void> _vaultOpens(_CertifyOrder order, Machine machine, CertifiesStock stock) async {
    while (!order.cancelled) {
      await order.until(Future<void>.delayed(pollEvery(vaultLook, machine: machine.name)));
      if (order.cancelled) return;
      if (!identical(_machines.watching(machine)?.backend, stock)) {
        throw BlockRefusal('NotConnected', '${machine.name} is no longer connected, so its keys were not certified.');
      }
      try {
        if (await Trace.apart('vault', stock.vaultReadable)) return;
      } on Object {
        // A look that failed is no answer; the next one asks again.
      }
    }
  }

  /// Whether [machine] is this computer's own daemon: a socket the environment names may lead to another machine, while
  /// what reaches the vault here would reach this computer's.
  @visibleForTesting
  static bool isHere(Machine machine) => machine.isHere;

  Machine _here(String machine, String what) {
    final named = _machine(machine);
    if (!isHere(named)) _notOffered('$what on ${named.name}');
    return named;
  }

  Future<bool>? _unlocking;

  @override
  Future<bool> unlockVault(String machine) async {
    _here(machine, 'unlockVault');
    // One at a time: a second ask while the first waits on the person opens nothing more.
    return _unlocking ??= _frame('unlock a vault').unlockVaultHere().whenComplete(() => _unlocking = null);
  }

  (String, Future<bool>)? _handingOn;

  @override
  Future<bool> handOnForgeToken(String machine, String origin) async {
    _here(machine, 'handOnForgeToken');
    if (_handingOn case (final of, final running)) return of == origin ? running : false;
    final handing = _frame('hand on a token').handOnForgeTokenHere(origin);
    _handingOn = (origin, handing);
    return handing.whenComplete(() => _handingOn = null);
  }

  @override
  Future<bool> wizard(
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
    String Function()? head,
    WidgetBuilder? lead,
  }) => _frame('show a wizard').wizard(
    id,
    context,
    title: title,
    steps: steps,
    changes: changes,
    startLabel: startLabel,
    start: start,
    canCancel: canCancel,
    head: head,
    lead: lead,
  );

  @override
  BlockLimits limits(String machine) {
    final factors = machineLimits.of(_machine(machine).name);
    return BlockLimits(
      services: factors.services,
      machines: factors.machines,
      polling: factors.polling,
      retries: factors.retries,
    );
  }

  @override
  Future<void> get limitsAsked => _machines.untilLocalLimitsAskedOrStopped();

  @override
  Future<String?> chooseDirectory({String? initial}) async => _frame('choose a directory').chooseDirectory(initial);

  @override
  Future<String?> chooseFile() async {
    final frame = _frame('choose a file');
    return _onPage((_) => frame.chooseFile());
  }

  @override
  Future<String?> chooseSaveLocation(String suggestedName) async {
    if (whyNotFileName(suggestedName) case final why?) throw BlockRefusal('FileName', why);
    final frame = _frame('choose where a file goes');
    return _onPage((wanted) => frame.chooseSaveLocation(suggestedName, wanted: wanted));
  }

  var _choosing = false;
  var _left = 0;

  /// The answer of [ask] while this block's page stays on screen, one ask at a time. A page left and opened again is
  /// another visit: what was chosen for the first is dropped.
  Future<String?> _onPage(Future<String?> Function(bool Function() wanted) ask) async {
    if (place == null) throw const BlockRefusal('NotShown', 'The page that asks for a file is not on screen.');
    if (_choosing) throw const BlockRefusal('DialogOpen', 'Another file dialog is open.');
    _choosing = true;
    final visit = _left;
    bool wanted() => !_ended && place != null && _left == visit;
    try {
      final chosen = await ask(wanted);
      return wanted() ? chosen : null;
    } finally {
      _choosing = false;
    }
  }

  @override
  Future<void> openLink(Uri address) async => _frame('open a link').openLink(address);

  @override
  BlockPlace? get place =>
      _shell.place.section == Section.block && _shell.place.block == id ? _shell.place.blockPlace : null;

  void _moved() {
    if (place == _place) return;
    _place = place;
    if (_place == null) _left++;
    notifyListeners();
  }

  @override
  void go(BlockPlace place) {
    if (place.machine case final machine?) _machine(machine);
    _shell.choosePlace(ShellPlace(Section.block, block: id, blockPlace: place));
  }

  @override
  void openNeedsYou([String? panel]) => _frame('open Needs you').openNeedsYou(id, panel);

  @override
  final BlockStore store;

  @override
  void say(String words, {String? machine}) =>
      _frame('say anything').say(words, machine == null ? null : _machine(machine));

  @override
  void log(BlockLogLevel level, String words, {String? machine}) =>
      windowLog.write(_levels[level]!, '$id: $words', machine: machine, sent: 'A building block wrote an entry.');

  static const _levels = {
    BlockLogLevel.debug: LogLevel.debug,
    BlockLogLevel.info: LogLevel.info,
    BlockLogLevel.warn: LogLevel.warn,
    BlockLogLevel.error: LogLevel.error,
  };

  /// The block's word for the window's level.
  static BlockLogLevel levelOf(LogLevel level) => _levels.entries.firstWhere((each) => each.value == level).key;

  late final _level = ValueNotifier(levelOf(_settings.logLevel.value));

  void _leveled() => _level.value = levelOf(_settings.logLevel.value);

  @override
  ValueListenable<BlockLogLevel> get logLevel => _level;

  @override
  void dispose() {
    _ended = true;
    for (final each in [..._orders]) {
      each.cancel();
    }
    if (_followingWays) {
      _machines.tunnels.removeListener(_endWays);
      _machines.removeListener(_endWays);
    }
    _endWays(all: true);
    _machines.removeListener(_read);
    _shell.removeListener(_moved);
    _settings.logLevel.removeListener(_leveled);
    for (final each in _followed) {
      each.removeListener(_read);
    }
    _followed.clear();
    _listed.dispose();
    _chosenProject.dispose();
    for (final each in _tasks.values) {
      each.dispose();
    }
    for (final each in _starts.values) {
      each.dispose();
    }
    heldChanged.dispose();
    _level.dispose();
    for (final each in _connections.toList()) {
      each.close();
    }
    for (final each in _relayed) {
      each.end();
    }
    super.dispose();
  }
}

/// A way to a service that tells the trace of the block's request which machine it goes to.
class _SaidConnection implements BlockConnection {
  _SaidConnection(this._to);

  final BlockConnection _to;

  @override
  String get machine => _to.machine;

  @override
  BlockService get service => _to.service;

  @override
  Future<Socket> open() {
    Trace.reaches(machine);
    return _to.open();
  }

  @override
  Future<void> get done => _to.done;

  @override
  void close() => _to.close();
}

class _WindowBlockStore implements BlockStore {
  _WindowBlockStore(this._block, this._settings);

  final String _block;
  final Settings _settings;

  @override
  String? read(String key) => _settings.blockValue(_block, key);

  @override
  Future<void> write(String key, String? value) async {
    if (value != null && utf8.encode(value).length > BlockStore.most) {
      throw BlockRefusal('TooLong', 'The value of $key is longer than ${BlockStore.most} bytes, so it was not kept.');
    }
    await _settings.keepBlockValue(_block, key, value);
  }
}

/// One machine's tasks, null while its list has not been read.
class _TaskList extends ValueNotifier<List<BlockTaskRow>?> {
  _TaskList() : super(null);

  List<Object>? _of;

  void take(String machine, FleetModel? fleet) {
    final tasks = fleet == null || !fleet.listRead ? null : fleet.tasks;
    if (identical(tasks, _of)) return;
    _of = tasks;
    value = tasks == null ? null : List.unmodifiable([for (final each in tasks) BlockTaskReading.row(machine, each)]);
  }
}

/// The starts of one machine as a block is told them, null while its machine has not said.
class _StartList extends ValueNotifier<List<BlockStart>?> {
  _StartList() : super(null);

  List<RunningStart>? _of;

  void take(FleetModel? fleet) {
    final starts = fleet == null || !fleet.listRead ? null : fleet.starts;
    if (identical(starts, _of)) return;
    _of = starts;
    value = starts == null ? null : List.unmodifiable([for (final each in starts) blockStartOf(each)]);
  }
}

/// One certify order: cancelled when its stream is, or when its host ends, which ends whatever it waits for.
class _CertifyOrder {
  final _cancelled = Completer<void>();

  /// Whether it was cancelled.
  bool get cancelled => _cancelled.isCompleted;

  /// Whether its listener cancelled it, so nobody hears how it ended; else the host's end did, which is said.
  bool byListener = false;

  /// Cancels it, by its listener where [byListener].
  void cancel({bool byListener = false}) {
    if (_cancelled.isCompleted) return;
    this.byListener = byListener;
    _cancelled.complete();
  }

  /// Waits for [work], or until this order is cancelled, whichever comes first.
  Future<void> until(Future<void> work) => Future.any([work, _cancelled.future]);
}
