import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'block_host.dart';
import 'block_types.dart';

/// A window that keeps what a block asked of it and answers through the functions its test gave; a function not given
/// is refused as not offered.
class FakeBlockHost extends ChangeNotifier implements BlockHost {
  @override
  final ValueNotifier<List<BlockMachine>> machines = ValueNotifier(const []);

  final _tasks = <String, ValueNotifier<List<BlockTaskRow>?>>{};

  /// The tasks of [machine], changed by the test; null until it does.
  @override
  ValueNotifier<List<BlockTaskRow>?> tasks(String machine) => _tasks.putIfAbsent(machine, () => ValueNotifier(null));

  @override
  Future<List<BlockTaskRow>> readTasks(String machine) async =>
      tasks(machine).value ?? (throw BlockRefusal('NotRead', 'The tasks of $machine could not be read.'));

  /// What was asked to start, and where.
  final started = <(String machine, BlockStartOrder order)>[];

  /// Starts the tasks.
  Future<BlockStarted> Function(String machine, BlockStartOrder order, void Function(BlockStartEvent event)? onEvent)?
  starting;

  @override
  Future<BlockStarted> startTask(
    String machine,
    BlockStartOrder order, {
    void Function(BlockStartEvent event)? onEvent,
  }) async {
    final starting = _offered(this.starting, 'startTask');
    started.add((machine, order));
    return starting(machine, order, onEvent);
  }

  /// Why a machine cannot start.
  Future<String?> Function(String machine, bool discussion) whyNot = (machine, discussion) async => null;

  @override
  Future<String?> whyNotStart(String machine, {bool discussion = false}) => whyNot(machine, discussion);

  /// The tasks stopped.
  final stopped = <BlockTask>[];

  @override
  Future<void> stopTask(BlockTask task) async => stopped.add(task);

  /// The result files.
  final results = <BlockTask, BlockResult>{};

  @override
  Future<BlockResult> taskResult(BlockTask task) async =>
      results[task] ?? (throw BlockRefusal('NoResult', '${task.name} handed no result back.'));

  /// The sign-ins asked for, and whether Needs you offers them.
  final signIns = <(String machine, String agent, String label)>[];

  /// What [signInNeeded] answers.
  bool signInOffered = true;

  @override
  bool signInNeeded(String machine, String agent, String label) {
    signIns.add((machine, agent, label));
    return signInOffered;
  }

  /// Runs the commands.
  Future<BlockRun> Function(List<String> argv)? running;

  @override
  Future<BlockRun> runHere(List<String> argv) async => _offered(running, 'runHere')(argv);

  /// The titles and explanations of the terminals opened.
  final terminalWords = <(String? title, String? explanation)>[];

  /// The lines typed into the terminals opened.
  final terminals = <String?>[];

  @override
  Future<void> terminalHere({String? typedLine, String? title, String? explanation}) async {
    terminals.add(typedLine);
    terminalWords.add((title, explanation));
  }

  /// What [whereIsPorelo] answers.
  BlockPorelo porelo = const BlockPorelo();

  @override
  BlockPorelo whereIsPorelo() => porelo;

  @override
  String? runtimeDirectory;

  @override
  final ValueNotifier<String?> chosenProject = ValueNotifier(null);

  @override
  List<String> limitsLine = const [];

  @override
  Future<void> limitsAsked = Future<void>.value();

  /// The machines opened.
  final openedMachines = <String>[];

  @override
  void openMachine(String machine) => openedMachines.add(machine);

  /// The tasks opened.
  final openedTasks = <BlockTask>[];

  @override
  void openTask(BlockTask task) => openedTasks.add(task);

  /// The tasks whose terminal was opened.
  final openedTerminals = <(BlockTask task, bool startedNow)>[];

  @override
  void openTerminal(BlockTask task, {bool startedNow = false}) => openedTerminals.add((task, startedNow));

  /// Why a task cannot be opened.
  final notOpen = <BlockTask, String>{};

  @override
  String? whyNotOpen(BlockTask task) => notOpen[task];

  /// Lists the agents.
  Future<BlockAgents> Function(String machine)? listing;

  @override
  Future<BlockAgents> agents(String machine) async => _offered(listing, 'agents')(machine);

  /// Runs the commands on a machine.
  Future<BlockRun> Function(String machine, List<String> argv)? runningOn;

  /// The commands run on a machine, each by its machine.
  final ran = <(String machine, List<String> argv)>[];

  @override
  Future<BlockRun> run(String machine, List<String> argv) async {
    final run = _offered(runningOn, 'run');
    ran.add((machine, List.unmodifiable(argv)));
    return run(machine, argv);
  }

  /// Opens a terminal on a machine; null where this window does not offer it.
  Future<void> Function(String machine)? opening;

  /// The terminals opened on a machine, each by its machine, typed line, title and explanation.
  final terminalsOn = <(String machine, String? typedLine, String? title, String? explanation)>[];

  @override
  Future<void> terminal(String machine, {String? typedLine, String? title, String? explanation}) async {
    final open = _offered(opening, 'terminal');
    terminalsOn.add((machine, typedLine, title, explanation));
    return open(machine);
  }

  /// Answers a connect whose service passed [BlockService.check]; null where this window does not offer it.
  /// [FakeBlockConnection.loopback] makes an answer whose sockets the test reads at the other end.
  Future<BlockConnection> Function(String machine, BlockService service)? connecting;

  /// The connects asked whose service passed the check, each by its machine and service.
  final connected = <(String machine, BlockService service)>[];

  @override
  Future<BlockConnection> connect(String machine, BlockService service) async {
    if (BlockService.check(service) case final wrong?) throw wrong;
    final connect = _offered(connecting, 'connect');
    connected.add((machine, service));
    return connect(machine, service);
  }

  /// Answers a certify that passed [BlockCertifyOrder.check]; null where this window does not offer it.
  /// [FakeKeyStock.certify] answers as a machine's stock does.
  Stream<BlockCertifyEvent> Function(String machine, String project, String purpose, int count, DateTime until)?
  certifying;

  /// The certifies asked that passed the order check, each by what it named.
  final certified = <(String machine, String project, String purpose, int count, DateTime until)>[];

  @override
  Stream<BlockCertifyEvent> certify(String machine, String project, String purpose, int count, DateTime until) {
    if (BlockCertifyOrder.check(purpose, count) case final wrong?) return Stream.error(wrong);
    final Stream<BlockCertifyEvent> Function(String, String, String, int, DateTime) certify;
    try {
      certify = _offered(certifying, 'certify');
    } on BlockRefusal catch (refusal) {
      return Stream.error(refusal);
    }
    // Recorded when asked, as a connect is, whether or not its stream is listened to.
    certified.add((machine, project, purpose, count, until));
    return certify(machine, project, purpose, count, until);
  }

  /// Unlocks the vaults.
  Future<bool> Function(String machine)? unlocking;

  @override
  Future<bool> unlockVault(String machine) async => _offered(unlocking, 'unlockVault')(machine);

  /// Hands the tokens on.
  Future<bool> Function(String machine, String origin)? handingOn;

  @override
  Future<bool> handOnForgeToken(String machine, String origin) async =>
      _offered(handingOn, 'handOnForgeToken')(machine, origin);

  /// The wizards shown, by title; each is started at once where its steps and [BlockHost.wizard]'s start allow it.
  final wizards = <String>[];

  @override
  Future<bool> wizard(
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
  }) async {
    wizards.add(title);
    if (steps.any((step) => step.shown() && step.check() != null)) return false;
    return start();
  }

  /// The factors of each machine.
  final limitsOf = <String, BlockLimits>{};

  @override
  BlockLimits limits(String machine) => limitsOf[machine] ?? const BlockLimits();

  /// Chooses the directories.
  Future<String?> Function(String? initial)? choosing;

  @override
  Future<String?> chooseDirectory({String? initial}) async => _offered(choosing, 'chooseDirectory')(initial);

  /// The addresses opened.
  final links = <Uri>[];

  @override
  Future<void> openLink(Uri address) async => links.add(address);

  BlockPlace? _place;

  @override
  BlockPlace? get place => _place;

  @override
  void go(BlockPlace place) {
    _place = place;
    notifyListeners();
  }

  /// The panels Needs you was opened at, null for none.
  final needsYou = <String?>[];

  @override
  void openNeedsYou([String? panel]) => needsYou.add(panel);

  @override
  final FakeBlockStore store = FakeBlockStore();

  /// What was said on the status line.
  final said = <(String words, String? machine)>[];

  @override
  void say(String words, {String? machine}) => said.add((words, machine));

  /// What was logged.
  final logged = <(BlockLogLevel level, String words, String? machine)>[];

  @override
  void log(BlockLogLevel level, String words, {String? machine}) => logged.add((level, words, machine));

  @override
  final ValueNotifier<BlockLogLevel> logLevel = ValueNotifier(BlockLogLevel.info);

  @override
  void dispose() {
    machines.dispose();
    for (final each in _tasks.values) {
      each.dispose();
    }
    logLevel.dispose();
    super.dispose();
  }

  static T _offered<T>(T? function, String name) =>
      function ?? (throw BlockRefusal('NotOffered', 'This window does not offer $name.', notOffered: true));
}

/// A connection to a service that is a listening socket of this test: each [open] reaches it, and [accepted] gives the
/// other end. [drop] stands for the window letting the way go, as a machine dropped or a service left.
class FakeBlockConnection implements BlockConnection {
  FakeBlockConnection._(this.machine, this.service, this._server) {
    _server.listen(_accepted.add, onDone: _accepted.close);
  }

  /// Listens on this computer's loopback for the sockets [open] makes.
  static Future<FakeBlockConnection> loopback(String machine, BlockService service) async =>
      FakeBlockConnection._(machine, service, await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  @override
  final String machine;

  @override
  final BlockService service;

  final ServerSocket _server;
  final _accepted = StreamController<Socket>();
  final _done = Completer<void>();
  Future<void>? _closed;

  /// The service's end of each socket opened, in the order the service accepted them.
  Stream<Socket> get accepted => _accepted.stream;

  /// How many sockets were opened.
  int opened = 0;

  BlockConnectRefused get _letGo => BlockConnectRefused(
    BlockConnectFailure.unreachable,
    'unreachable',
    'The way to ${service.socket} on $machine was let go.',
  );

  @override
  Future<Socket> open() async {
    if (_done.isCompleted) throw _letGo;
    final Socket socket;
    try {
      socket = await Socket.connect(_server.address, _server.port);
    } on SocketException {
      throw _letGo;
    }
    // Let go while it was being opened: the service will not take it.
    if (_done.isCompleted) {
      socket.destroy();
      throw _letGo;
    }
    opened++;
    return socket;
  }

  @override
  Future<void> get done => _done.future;

  /// Lets the way go as the window does when [machine] is dropped or the service left; ends once the service no
  /// longer listens, however often it is asked.
  Future<void> drop() {
    if (!_done.isCompleted) {
      _closed = _server.close();
      _done.complete();
    }
    return _closed!;
  }

  @override
  void close() => drop().ignore();
}

/// The stock of keys a machine keeps for each plan, by machine, project and purpose: a certify tops it up to the count
/// asked for and never past it, and [use] takes one key as a start does.
class FakeKeyStock {
  final _held = <(String, String, String), int>{};

  /// The person declines where set, with this failure.
  BlockCertifyFailure? refusing;

  /// The unused keys held for [purpose] in [project] of [machine].
  int held(String machine, String project, String purpose) => _held[(machine, project, purpose)] ?? 0;

  /// Takes one key, as a start does; false where none was left.
  bool use(String machine, String project, String purpose) {
    final left = held(machine, project, purpose);
    if (left == 0) return false;
    _held[(machine, project, purpose)] = left - 1;
    return true;
  }

  /// Answers as a machine's stock does, for [FakeBlockHost.certifying].
  /// Each key is added to what the stock holds at that moment, and none once it holds [count], so a key used or
  /// certified meanwhile is kept and two certifies at once never fill it past the count.
  Stream<BlockCertifyEvent> certify(String machine, String project, String purpose, int count, DateTime until) async* {
    final key = (machine, project, purpose);
    final had = held(machine, project, purpose);
    final lacking = count > had ? count - had : 0;
    var made = 0;
    if (lacking > 0) {
      yield const BlockCertifyAsking();
      if (refusing case final failure?) {
        throw BlockCertifyRefused.fromMachine(failure.name, 'The person did not certify the keys.');
      }
      while (made < lacking && held(machine, project, purpose) < count) {
        _held[key] = held(machine, project, purpose) + 1;
        made++;
        yield BlockCertifyProgress(done: made, count: lacking);
      }
    }
    yield BlockCertified(made: made, count: held(machine, project, purpose), validBefore: until);
  }
}

/// A store in memory.
class FakeBlockStore implements BlockStore {
  /// The values kept.
  final values = <String, String>{};

  @override
  String? read(String key) => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value != null && utf8.encode(value).length > BlockStore.most) {
      throw BlockRefusal('TooLong', 'The value of $key is longer than ${BlockStore.most} bytes.');
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
