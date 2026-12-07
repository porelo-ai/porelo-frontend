import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart' show defaultProject;

import '../wire/limit_factors.dart';
import '../client/porelo_client.dart' show Backend;
import 'block_socket.dart';
import 'block_starts.dart';
import 'desk.dart';
import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'machines.dart';
import 'operations.dart';
import 'porelo_executable.dart';
import 'run_here.dart';
import 'service_forward.dart';
import 'tunnel.dart' show TunnelState;
import 'run_here.dart' as here;
import 'settings.dart';
import 'ssh_console.dart';
import 'shell_model.dart';
import 'window_log.dart';

/// What only the frame on screen can do for a block: it draws, asks the person and opens pages.
abstract interface class BlockFrame {
  /// Opens [machine]'s page.
  void openMachine(Machine machine);

  /// Opens [task]'s page on [machine].
  void openTask(Machine machine, BlockTask task);

  /// Opens [task]'s terminal on [machine].
  void openTerminal(Machine machine, BlockTask task, {required bool startedNow});

  /// The agents [machine] offers a start.
  Future<BlockAgents> agents(Machine machine);

  /// Opens the unlock of this computer's vault; answers whether it stands open now.
  Future<bool> unlockVaultHere();

  /// Puts the person's token for [origin] into this computer's vault; answers whether it stands there now.
  Future<bool> handOnForgeTokenHere(String origin);

  /// Shows a wizard of [block].
  Future<bool> wizard(
    String block,
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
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

  /// Opens a web address.
  Future<void> openLink(Uri address);

  /// Opens Needs you, at [panel] of [block] where one is named.
  void openNeedsYou(String block, String? panel);

  /// The window's operations.
  Operations get operations;

  /// Opens the operation of a start the person pressed, the page staying built beneath.
  void openOperation(String id);

  /// Offers [agent]'s sign-in on [machine] in Needs you; answers whether it stands there now.
  bool offerSignIn(Machine machine, FleetBackend backend, String agent, String label);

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
    Set<(String, String)>? startsUnderWay,
    @visibleForTesting LocalServiceWay? serviceWay,
  }) : _settings = settings,
       _way = serviceWay ?? LocalServiceWay(Backend.runtimeDirectory),
       _startsUnderWay = startsUnderWay ?? {},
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

  final Set<(String, String)> _startsUnderWay;

  late final _starts = BlockStarts(
    underWay: _startsUnderWay,
    operations: () => frame?.operations,
    openOperation: (id) => frame?.openOperation(id),
    offerSignIn: (machine, backend, agent, label) => frame?.offerSignIn(machine, backend, agent, label) ?? false,
  );

  FleetModel _watched(Machine machine) =>
      _machines.watching(machine) ??
      (throw BlockRefusal('NotWatchedYet', '${machine.name} is not answering yet: it is being opened.'));

  @override
  ValueListenable<List<BlockTaskRow>?> tasks(String machine) {
    _machine(machine);
    return _tasks.putIfAbsent(machine, () => _TaskList()..take(machine, _fleetOf(machine)));
  }

  FleetModel? _fleetOf(String name) => switch (_machines.all.where((each) => each.name == name).firstOrNull) {
    final machine? => _machines.watching(machine),
    null => null,
  };

  @override
  Future<List<BlockTaskRow>> readTasks(String machine) async {
    final named = _machine(machine);
    return _starts.read(named, _watched(named));
  }

  @override
  Future<BlockStarted> startTask(
    String machine,
    BlockStartOrder order, {
    void Function(BlockStartEvent event)? onEvent,
  }) async {
    final named = _machine(machine);
    return _starts.start(named, () => _fleetOf(machine), order, onEvent: onEvent);
  }

  @override
  Future<String?> whyNotStart(String machine, {bool discussion = false}) async {
    final named = _machine(machine);
    return _starts.whyNot(named, _watched(named), discussion: discussion);
  }

  @override
  Future<void> stopTask(BlockTask task) async {
    final named = _machine(task.machine);
    return _starts.stop(named, _watched(named), task);
  }

  @override
  Future<BlockResult> taskResult(BlockTask task) async {
    final named = _machine(task.machine);
    return _starts.result(named, _watched(named), task);
  }

  @override
  bool signInNeeded(String machine, String agent, String label) {
    final named = _machine(machine);
    final fleet = _machines.watching(named);
    return fleet != null && (frame?.offerSignIn(named, fleet.backend, agent, label) ?? false);
  }

  @override
  Future<BlockRun> runHere(List<String> argv) async {
    if (argv.isEmpty) throw const BlockRefusal('NoProgram', 'No program was named, so none was run.');
    final ran = await runProgram(argv.first, argv.sublist(1));
    return BlockRun(ran.code, ran.out, ran.err);
  }

  /// Runs a program on this computer; stood in for in tests.
  RunHere runProgram = _runHere;

  /// Runs [argv] on [machine]: here where it is this computer, as [runHere] does, and on a machine this window
  /// reaches over ssh as the person's account there, with `XDG_RUNTIME_DIR` set to `/run/user/<uid>` of the uid that
  /// login has. A machine reached through a socket somebody else forwards has no command line here and is refused; on
  /// Windows the WSL machine is not offered yet, since a program started here would not run in it.
  @override
  Future<BlockRun> run(String machine, List<String> argv) async {
    final named = _machine(machine);
    if (_isThisComputer(named)) return runHere(argv);
    _commandLineOn(named, 'running a command');
    if (argv.isEmpty) throw const BlockRefusal('NoProgram', 'No program was named, so none was run.');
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

  /// Opens a terminal on [machine]: this computer's own where it is this computer, as [terminalHere] does, and on a
  /// machine this window reaches over ssh the window's terminal running the ssh of that machine's console, with
  /// [typedLine] typed and not sent. A machine reached through a socket somebody else forwards has no command line
  /// here and is refused; on Windows the WSL machine is not offered yet.
  @override
  Future<void> terminal(String machine, {String? typedLine, String? title, String? explanation}) async {
    final named = _machine(machine);
    if (_isThisComputer(named)) return terminalHere(typedLine: typedLine, title: title, explanation: explanation);
    final command = _commandLineOn(named, 'opening a terminal');
    return _frame('open a terminal').terminalOn(named, command, typedLine, title: title, explanation: explanation);
  }

  // Whether [machine] is this computer itself, on Linux: on Windows the window's own machine is a WSL distribution.
  bool _isThisComputer(Machine machine) => !desk.isWindows && machine.isThisComputer;

  /// [machine]'s console line, or a refusal saying it has no command line here or why ssh does not reach it; on
  /// Windows the WSL machine, which ssh does not reach either, is not offered for [what].
  List<String> _commandLineOn(Machine machine, String what) {
    if (desk.isWindows && (isHere(machine) || machine.isThisComputer)) _notOffered('$what on ${machine.name}');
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
  }) => here.runHere(program, arguments, inDirectory: inDirectory, environment: environment, input: input);

  @override
  Future<void> terminalHere({String? typedLine, String? title, String? explanation}) async =>
      _frame('open a terminal').terminalHere(typedLine, title: title, explanation: explanation);

  @override
  BlockPorelo whereIsPorelo() {
    final found = findPoreloExecutable();
    return BlockPorelo(path: found.path, refused: found.refused);
  }

  @override
  ValueListenable<String?> get chosenProject => _chosenProject;

  @override
  String? get runtimeDirectory => Backend.runtimeDirectory;

  @override
  List<String> get limitsLine => limitsArgumentsHere();

  @override
  void openMachine(String machine) => _frame('open a machine').openMachine(_machine(machine));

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
  String? whyNotOpen(BlockTask task) {
    final machine = _machines.all.where((each) => each.name == task.machine).firstOrNull;
    if (machine == null) return 'This window no longer lists a machine ${task.machine}.';
    final fleet = _machines.watching(machine);
    if (fleet == null) return '${machine.name} is not answering yet.';
    return fleet.tasks.any((each) => each.project == task.project && each.name == task.name)
        ? null
        : 'This window does not know task ${task.name} on ${machine.name}.';
  }

  @override
  Future<BlockAgents> agents(String machine) async => _frame('list agents').agents(_machine(machine));

  /// Connects to a service of this computer over its socket in the account's runtime directory, which each open proves
  /// the account's own; and to one on a machine of a host card on Linux through one more forward on the card's master,
  /// to the service's socket in the runtime directory of the account this window logs in as there, which ends once the
  /// machine's connection is let go. Not offered elsewhere yet. A service that cannot be is refused as such first.
  @override
  Future<BlockConnection> connect(String machine, BlockService service) async {
    if (BlockService.check(service) case final wrong?) throw wrong;
    final named = _machine(machine);
    if (isHere(named)) {
      final connection = _way.connection(machine, service);
      _connections.add(connection);
      unawaited(connection.done.then((_) => _connections.remove(connection)));
      return connection;
    }
    if (named.hostCard == null || desk.isWindows) _notOffered('connecting to ${service.socket} on ${named.name}');
    if (_machines.tunnels.of(named)?.state != TunnelState.up) {
      throw BlockConnectRefused(
        BlockConnectFailure.unreachable,
        'unreachable',
        '${named.name} is not connected in this window.',
      );
    }
    final dropped = Completer<void>();
    _ways.add((named, dropped));
    _followWays();
    void letGo() => _ways.removeWhere((way) => identical(way.$2, dropped));
    try {
      var uid = _uids[named.name];
      if (uid == null) {
        uid = await uidOn(named);
        // Kept only while this machine's connection stands: one read across a drop may be another login's.
        if (uid != null && !dropped.isCompleted) _uids[named.name] = uid;
      }
      final connection = await forwardService(named, service, uid: uid, dropped: dropped.future);
      unawaited(connection.done.then((_) => letGo()));
      return connection;
    } on Object {
      letGo();
      rethrow;
    }
  }

  /// Reads the uid of the account this window logs in as on a machine; stood in for in tests.
  late Future<int?> Function(Machine machine) uidOn = _machines.tunnels.loginUidOn;

  // The uid read for each machine while its connection stands.
  final _uids = <String, int>{};

  // Each way to a service a block holds, by its machine, until it is closed or that machine's connection is let go.
  final _ways = <(Machine, Completer<void>)>[];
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
      final (machine, dropped) = way;
      final gone = all || !_machines.all.contains(machine) || _machines.tunnels.of(machine)?.state != TunnelState.up;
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

  /// Not offered yet: no machine's stock certifies keys for a block. An order that cannot hold is refused as such
  /// first.
  @override
  Stream<BlockCertifyEvent> certify(String machine, String project, String purpose, int count, DateTime until) async* {
    if (BlockCertifyOrder.check(purpose, count) case final wrong?) throw wrong;
    _notOffered('certifying keys for $purpose');
  }

  /// Whether [machine] is this computer's own daemon: a socket the environment names may lead to another machine, while
  /// what reaches the vault here would reach this computer's.
  @visibleForTesting
  static bool isHere(Machine machine) => desk.isWindows ? machine.isAlwaysListed : machine.isThisComputer;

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
  }) => _frame('show a wizard').wizard(
    id,
    context,
    title: title,
    steps: steps,
    changes: changes,
    startLabel: startLabel,
    start: start,
    canCancel: canCancel,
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
  Future<void> get limitsAsked => _machines.untilLocalLimitsAsked();

  @override
  Future<String?> chooseDirectory({String? initial}) async => _frame('choose a directory').chooseDirectory(initial);

  @override
  Future<void> openLink(Uri address) async => _frame('open a link').openLink(address);

  @override
  BlockPlace? get place =>
      _shell.place.section == Section.block && _shell.place.block == id ? _shell.place.blockPlace : null;

  void _moved() {
    if (place == _place) return;
    _place = place;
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
      windowLog.write(_levels[level]!, '$id: $words', machine: machine);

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
    _level.dispose();
    for (final each in _connections.toList()) {
      each.close();
    }
    super.dispose();
  }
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
    value = tasks == null ? null : List.unmodifiable([for (final each in tasks) BlockStarts.row(machine, each)]);
  }
}
