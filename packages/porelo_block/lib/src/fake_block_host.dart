import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'block_host.dart';
import 'block_starts.dart';
import 'block_types.dart';
import 'file_names.dart';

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

  final _starts = <String, ValueNotifier<List<BlockStart>?>>{};

  /// The starts of [machine], changed by the test; null until it does.
  @override
  ValueNotifier<List<BlockStart>?> starts(String machine) => _starts.putIfAbsent(machine, () => ValueNotifier(null));

  /// The starts stopped, each by its machine and id.
  final stoppedStarts = <(String machine, String id)>[];

  /// Refuses a stop, where given, by throwing; else the start leaves its machine's list.
  Future<void> Function(String machine, String id)? stopping;

  @override
  Future<void> stopStart(String machine, String id) async {
    stoppedStarts.add((machine, id));
    if (stopping case final asked?) return asked(machine, id);
    starts(machine).value = starts(machine).value?.where((each) => each.id != id).toList();
  }

  /// The starts the block holds back, by machine, as it gave them last.
  final heldStarts = <String, List<BlockHeldStart>>{};

  @override
  void holdStarts(String machine, List<BlockHeldStart> starts) => heldStarts[machine] = List.unmodifiable(starts);

  /// Why a machine cannot start.
  Future<String?> Function(String machine, bool discussion) whyNot = (machine, discussion) async => null;

  @override
  Future<String?> whyNotStart(String machine, {bool discussion = false}) => whyNot(machine, discussion);

  @override
  String? runtimeDirectory;

  @override
  final ValueNotifier<String?> chosenProject = ValueNotifier(null);

  @override
  Future<void> limitsAsked = Future<void>.value();

  /// The machines opened.
  final openedMachines = <String>[];

  @override
  void openMachine(String machine, {String? section}) {
    openedMachines.add(machine);
    openedSections.add(section);
  }

  /// The section each opening of [openedMachines] asked for, null for the machine's page, in the same order.
  final openedSections = <String?>[];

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

  @override
  bool canShowConsole = true;

  /// The consoles shown, each by its task and agent.
  final shownConsoles = <(BlockTask task, String agent)>[];

  @override
  void showConsole(BlockTask task, String agent) => shownConsoles.add((task, agent));

  /// The tasks whose console was asked to close.
  final closedConsoles = <BlockTask>[];

  @override
  void closeConsole(BlockTask task) => closedConsoles.add(task);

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

  /// Opens a conversation whose names passed [BlockConversation.check]; null where this window does not offer it.
  Future<void> Function(String machine, String project, String conversation)? conversing;

  /// The conversations asked for whose names passed the check, each by its machine and project.
  final conversations = <(String machine, String project, String conversation)>[];

  @override
  Future<void> openConversation(String machine, String project, String conversation) async {
    if (BlockConversation.check(project, conversation) case final wrong?) throw wrong;
    final open = _offered(conversing, 'openConversation');
    conversations.add((machine, project, conversation));
    return open(machine, project, conversation);
  }

  /// Answers a certify that passed [BlockCertifyOrder.check], with its release; null where this window does not offer
  /// it. [FakeKeyStock.certify] answers as a machine's stock does.
  Stream<BlockCertifyEvent> Function(
    String machine,
    String project,
    String purpose,
    int count,
    DateTime until,
    BlockRelease release,
  )?
  certifying;

  /// The certifies asked that passed the order check, each by what it named.
  final certified = <(String machine, String project, String purpose, int count, DateTime until)>[];

  /// The release handed with each certify of [certified], in the same order.
  final releases = <BlockRelease>[];

  @override
  Stream<BlockCertifyEvent> certify(
    String machine,
    String project,
    String purpose,
    int count,
    DateTime until, {
    required BlockRelease release,
  }) {
    if (BlockCertifyOrder.check(purpose, count, until, release) case final wrong?) return Stream.error(wrong);
    // As the window does: an end later than the latest a release may have is refused, never shortened.
    if (latestEnd case final latest? when until.isAfter(latest)) {
      return Stream.error(
        const BlockCertifyRefused(
          BlockCertifyFailure.tooLong,
          'tooLong',
          'The keys asked for would end later than a certificate of this account may live, so none was certified.',
        ),
      );
    }
    final Stream<BlockCertifyEvent> Function(String, String, String, int, DateTime, BlockRelease) certify;
    try {
      certify = _offered(certifying, 'certify');
    } on BlockRefusal catch (refusal) {
      return Stream.error(refusal);
    }
    // Recorded when asked, as a connect is, whether or not its stream is listened to.
    certified.add((machine, project, purpose, count, until));
    releases.add(release);
    return certify(machine, project, purpose, count, until, release);
  }

  /// Answers a certify of a standing task, throwing where the window refuses it; null where this window does not offer
  /// it.
  Future<void> Function(BlockTask task, DateTime until)? certifyingTask;

  /// The standing tasks asked to be certified, each with the end asked for.
  final certifiedTasks = <(BlockTask task, DateTime until)>[];

  @override
  Future<void> certifyTask(BlockTask task, DateTime until) async {
    final certify = _offered(certifyingTask, 'certifyTask');
    certifiedTasks.add((task, until));
    return certify(task, until);
  }

  /// What [latestReleaseEnd] answers, set by the test; null by default, as for settings not known.
  DateTime? latestEnd;

  @override
  DateTime? latestReleaseEnd() => latestEnd;

  /// The sign-in handed out last for each machine, answering as its test sets it; a new one once a page disposed it,
  /// with the same agents not signed in.
  final signIns = <String, FakeBlockSignIn>{};

  @override
  FakeBlockSignIn signIn(String machine) {
    final last = signIns[machine];
    if (last != null && !last.disposed) return last;
    return signIns[machine] = FakeBlockSignIn()..notSignedIn.addAll(last?.notSignedIn ?? const {});
  }

  /// The sign-ins opened over the page.
  final openedSignIns = <(String machine, String agent, String? label)>[];

  /// Answers an opened sign-in; without it the agent is signed in then.
  Future<bool> Function(String machine, String agent)? signingIn;

  @override
  Future<bool> openSignIn(String machine, String agent, {String? label}) async {
    openedSignIns.add((machine, agent, label));
    return await signingIn?.call(machine, agent) ?? true;
  }

  /// The words of a refused start.
  String Function(String machine, String name, Map<String, Object?> parameters, String? detail, String? agentLabel)
  refusedStart = (machine, name, parameters, detail, agentLabel) => 'The window\'s words for $name on $machine.';

  @override
  String refusedStartWords(
    String machine,
    String name, {
    Map<String, Object?> parameters = const {},
    String? detail,
    String? agentLabel,
  }) => refusedStart(machine, name, parameters, detail, agentLabel);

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

  /// The head and lead handed with each wizard of [wizards], null for each not handed, in the same order; neither is
  /// called here.
  final wizardParts = <(String Function()? head, WidgetBuilder? lead)>[];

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
  }) async {
    wizards.add(title);
    wizardParts.add((head, lead));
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
  Future<String?> chooseDirectory({String? initial}) async {
    final choose = _offered(choosing, 'chooseDirectory');
    if (_choosing) throw const BlockRefusal('DialogOpen', 'Another file dialog is open.');
    return choose(initial);
  }

  /// Chooses the files to open.
  Future<String?> Function()? choosingFile;

  /// Chooses where a new file goes, by the name suggested for it.
  Future<String?> Function(String suggestedName)? choosingSaveLocation;

  var _choosing = false;

  @override
  Future<String?> chooseFile() async => _onPage(_offered(choosingFile, 'chooseFile'));

  @override
  Future<String?> chooseSaveLocation(String suggestedName) async {
    if (whyNotFileName(suggestedName) case final why?) throw BlockRefusal('FileName', why);
    final choose = _offered(choosingSaveLocation, 'chooseSaveLocation');
    return _onPage(() => choose(suggestedName));
  }

  /// Refuses as the window does: without a page on screen, and while an earlier ask stands.
  Future<String?> _onPage(Future<String?> Function() ask) async {
    if (place == null) throw const BlockRefusal('NotShown', 'The page that asks for a file is not on screen.');
    if (_choosing) throw const BlockRefusal('DialogOpen', 'Another file dialog is open.');
    _choosing = true;
    var left = false;
    void look() => left = left || place == null;
    addListener(look);
    try {
      final chosen = await ask();
      look();
      return left ? null : chosen;
    } finally {
      removeListener(look);
      _choosing = false;
    }
  }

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

  /// Answers as a machine's stock does, for [FakeBlockHost.certifying]; [release] is taken and not read, as every key
  /// of one purpose here fits it.
  /// Each key is added to what the stock holds at that moment, and none once it holds [count], so a key used or
  /// certified meanwhile is kept and two certifies at once never fill it past the count.
  Stream<BlockCertifyEvent> certify(
    String machine,
    String project,
    String purpose,
    int count,
    DateTime until,
    BlockRelease release,
  ) async* {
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

/// A sign-in that holds the agents its test names as not signed in.
class FakeBlockSignIn extends ChangeNotifier implements BlockSignIn {
  /// The agents not signed in; [signedIn] takes one out.
  final notSignedIn = <String>{};

  /// The agent followed, and its label.
  (String, String?)? followed;

  /// Whether the page let go of it.
  bool disposed = false;

  /// Has the machine say [agent] is signed in now.
  void signedIn(String agent) {
    notSignedIn.remove(agent);
    notifyListeners();
  }

  @override
  void follow(String? agent, {String? label}) {
    final next = agent == null ? null : (agent, label);
    if (next == followed) return;
    followed = next;
    notifyListeners();
  }

  @override
  String? get holds => switch (followed) {
    (final agent, final label) when notSignedIn.contains(agent) => 'Sign in to ${label ?? agent} first.',
    _ => null,
  };

  @override
  Widget panel() => ListenableBuilder(
    listenable: this,
    builder: (context, _) => holds == null ? const SizedBox.shrink() : Text('The window\'s sign-in: $holds'),
  );

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}
