import 'dart:convert';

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

  /// Answers a connect; null where this window does not offer it.
  Future<BlockConnection> Function(String machine, String project, String service)? connecting;

  /// The connects asked, each by its machine, project and service.
  final connected = <(String, String, String)>[];

  @override
  Future<BlockConnection> connect(String machine, String project, String service) async {
    final connect = _offered(connecting, 'connect');
    connected.add((machine, project, service));
    return connect(machine, project, service);
  }

  /// Answers a certify that passed [BlockCertifyOrder.check]; null where this window does not offer it.
  Stream<BlockCertifyEvent> Function(
    String machine,
    String project,
    String purpose,
    List<String> publicKeys,
    DateTime until,
    BlockCertifyKind kind,
  )?
  certifying;

  /// The certifies asked that passed the order check, each by what it named.
  final certified = <(String, String, String, List<String>, DateTime, BlockCertifyKind)>[];

  @override
  Stream<BlockCertifyEvent> certify(
    String machine,
    String project,
    String purpose,
    List<String> publicKeys,
    DateTime until,
    BlockCertifyKind kind,
  ) {
    if (BlockCertifyOrder.check(publicKeys, kind) case final wrong?) return Stream.error(wrong);
    final Stream<BlockCertifyEvent> Function(String, String, String, List<String>, DateTime, BlockCertifyKind) certify;
    try {
      certify = _offered(certifying, 'certify');
    } on BlockRefusal catch (refusal) {
      return Stream.error(refusal);
    }
    // Recorded when asked, as a connect is, whether or not its stream is listened to.
    final keys = List<String>.unmodifiable(publicKeys);
    certified.add((machine, project, purpose, keys, until, kind));
    return certify(machine, project, purpose, keys, until, kind);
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
