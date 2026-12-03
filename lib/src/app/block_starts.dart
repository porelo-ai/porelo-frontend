import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'machines.dart';
import 'operations.dart';
import 'outcome_words.dart';
import 'start_refusals.dart';
import 'start_shown.dart';
import 'window_log.dart';

/// The tasks of the window's machines as a block reads, starts and stops them.
class BlockStarts {
  /// Takes where a start is shown, and how a sign-in it needs is offered; each none while no frame is on screen.
  BlockStarts({
    required this.operations,
    required this.openOperation,
    required this.offerSignIn,
    required this._underWay,
  });

  /// The window's operations.
  final Operations? Function() operations;

  /// Opens an operation.
  final void Function(String id) openOperation;

  /// Offers a sign-in in Needs you; answers whether it stands there now.
  final bool Function(Machine machine, FleetBackend backend, String agent, String label) offerSignIn;

  /// The starts under way, one set for every block of the window.
  final Set<(String machine, String key)> _underWay;

  /// [task] of [machine] as a block is told it.
  static BlockTaskRow row(String machine, Task task) => BlockTaskRow(
    task: BlockTask(machine: machine, project: task.project, name: task.name),
    name: task.task,
    running: task.running,
    run: task.run,
    repository: task.repository,
    callerKey: task.callerKey,
    agentEnd: switch (task.agentEnded) {
      final ended? => BlockAgentEnd(
        at: ended.at,
        finished: ended.finished,
        error: ended.error,
        lastAnswer: ended.lastAnswer,
        unpushed: ended.unpushed,
      ),
      null => null,
    },
    outcome: switch (task.ended) {
      final ended? => BlockOutcome(ended.outcome, why: ended.why, at: ended.at),
      null => null,
    },
    landed: switch (task.landed) {
      final landed? => List.unmodifiable([
        for (final each in landed)
          BlockLanding(
            branch: _text(each['branch']),
            ref: _text(each['ref']),
            remote: _text(each['remote']),
            commit: _text(each['commit']),
          ),
      ]),
      null => null,
    },
    mayPush: task.mayPush,
  );

  static String _text(Object? value) => value is String ? value : '';

  /// [parts] as Start takes them; one that names no rights or services, or anything Start has no such part for, is
  /// refused whole, so nothing is left to the machine's default or left out.
  static StartParts partsOf(Map<String, Object?> parts) {
    Never refuse(String why) =>
        throw BlockRefusal('UnknownOrder', 'The order cannot be started as it stands: $why. Nothing was started.');
    T? part<T>(String name) => switch (parts[name]) {
      null => null,
      final T value => value,
      _ => refuse('its $name is not what Start takes'),
    };
    List<String>? list(String name) {
      final given = part<List<Object?>>(name);
      if (given == null) return null;
      if (given.any((each) => each is! String)) refuse('its $name is not a list of names');
      return List.unmodifiable(given.cast<String>());
    }

    const known = {
      'rights',
      'projectServices',
      'readOnly',
      'allRepositories',
      'noGate',
      'place',
      'readLanded',
      'writeAs',
    };
    final unknown = parts.keys.where((each) => !known.contains(each));
    if (unknown.isNotEmpty) refuse('this window knows no ${unknown.map(shownName).join(', ')}');
    return StartParts(
      rights: list('rights') ?? refuse('it names no rights'),
      projectServices: part<bool>('projectServices') ?? refuse('it does not say whether it gets the services'),
      readOnly: part<bool>('readOnly') ?? false,
      allRepositories: part<bool>('allRepositories') ?? false,
      noGate: part<bool>('noGate') ?? false,
      place: part<Map<String, Object?>>('place'),
      readLanded: list('readLanded') ?? const [],
      writeAs: part<String>('writeAs'),
    );
  }

  /// [error] as a block's refusal, named as the machine named it.
  static BlockRefusal refusal(Object error, String machine, {String? words}) {
    if (error is BlockRefusal) return error;
    final said = words ?? startRefusalWords(error, machine: machine);
    if (poreloStartRefusal(error) case (final name, final parameters)) {
      return BlockRefusal(
        name,
        said,
        parameters: parameters,
        notOffered: error is VarlinkException && error.isMethodNotFound,
        byMachine: true,
      );
    }
    return switch (error) {
      FeatureNotSupported() => BlockRefusal('FeatureNotSupported', said, notOffered: true),
      // Nobody knows what the machine did: never a name that reads as its refusal.
      _ => BlockRefusal('NotAnswered', said),
    };
  }

  static Future<T> _asked<T>(Machine machine, Future<T> Function() ask) async {
    try {
      return await ask();
    } on Exception catch (error) {
      throw refusal(error, machine.name);
    }
  }

  /// The tasks [fleet] lists on [machine], read afresh.
  Future<List<BlockTaskRow>> read(Machine machine, FleetModel fleet) => _asked(
    machine,
    () async => List.unmodifiable([for (final each in await fleet.backend.tasks()) row(machine.name, each)]),
  );

  /// Why [machine] cannot start, or null where it can.
  Future<String?> whyNot(Machine machine, FleetModel fleet, {required bool discussion}) =>
      _asked(machine, () async => discussion ? await fleet.backend.whyNoDiscussion() : null);

  /// Refuses a [task] that [machine] does not list in its project: another project's container is never reached.
  static Future<void> _listed(Machine machine, FleetModel fleet, BlockTask task) async {
    final listed = await fleet.backend.tasks();
    if (!listed.any((each) => each.project == task.project && each.name == task.name)) {
      throw BlockRefusal('NoTask', '${machine.name} lists no task ${task.name} in ${task.project}.');
    }
  }

  /// Stops [task], once [machine] says it lists it.
  Future<void> stop(Machine machine, FleetModel fleet, BlockTask task) => _asked(machine, () async {
    await _listed(machine, fleet, task);
    final stopped = await fleet.backend.stopTask(task.name);
    final words = stopWords(task.name, stopped);
    if (stopped.outcome != Outcome.stopped && stopped.outcome != Outcome.nothingToStop) {
      throw BlockRefusal(stopped.outcome.name, words, parameters: {'detail': stopped.detail});
    }
    windowLog.info(words, machine: machine.name);
    // It is stopped: a list that cannot be read after it makes it no refused stop.
    try {
      await fleet.refresh(quietly: true);
    } on Exception catch (error) {
      windowLog.warn(
        '${task.name} was stopped, and the list could not be read after it: $error',
        machine: machine.name,
      );
    }
  });

  /// The result file of [task].
  Future<BlockResult> result(Machine machine, FleetModel fleet, BlockTask task) => _asked(machine, () async {
    await _listed(machine, fleet, task);
    final result = await fleet.backend.taskResult(task.name);
    return BlockResult(
      name: result.name,
      state: switch (result.state) {
        ResultState.handed => 'handed',
        ResultState.missing => 'missing',
        ResultState.tooLarge => 'too-large',
        ResultState.unreadable => 'unreadable',
        ResultState.unknown => 'unknown',
      },
      bytes: result.bytes,
      content: result.content,
    );
  });

  /// Starts [order] on [machine] alone; [watching] answers the fleet the machine is watched by now.
  Future<BlockStarted> start(
    Machine machine,
    FleetModel? Function() watching,
    BlockStartOrder order, {
    void Function(BlockStartEvent event)? onEvent,
  }) async {
    final fleet = watching();
    if (fleet == null) {
      throw BlockRefusal(
        'NotWatchedYet',
        '${machine.name} is not answering yet: it is being opened. Nothing was started.',
      );
    }
    final parts = partsOf(order.parts);
    final repository = order.repository;
    if (repository == null &&
        (order.task != null || order.result != null || order.work != null || order.given.isNotEmpty)) {
      throw const BlockRefusal(
        'UnknownOrder',
        'An order in no repository takes no task name, result file, issue or given files. Nothing was started.',
      );
    }
    final key = switch (order.callerKey) {
      final key? => (machine.name, key),
      null => null,
    };
    if (key != null && !_underWay.add(key)) {
      throw BlockRefusal(
        'AlreadyStarting',
        'This start is under way on ${machine.name} already; nothing more was started.',
      );
    }
    try {
      return await _start(machine, fleet, watching, order, parts, repository, onEvent);
    } finally {
      _underWay.remove(key);
    }
  }

  Future<BlockStarted> _start(
    Machine machine,
    FleetModel fleet,
    FleetModel? Function() watching,
    BlockStartOrder order,
    StartParts parts,
    String? repository,
    void Function(BlockStartEvent event)? onEvent,
  ) async {
    final backend = fleet.backend;
    if (repository == null) {
      if (await whyNot(machine, fleet, discussion: true) case final why?) {
        throw BlockRefusal('NoDiscussion', why, notOffered: true);
      }
      if (!identical(watching(), fleet)) {
        throw BlockRefusal('NoMachine', '${machine.name} was let go or connected anew meanwhile. Nothing was started.');
      }
    }
    final shown = StartShown(
      operations,
      title: order.title,
      machine: machine.name,
      open: order.pressed ? openOperation : null,
    )..begin();
    var runs = false;
    void said(StartEvent event) {
      shown.add(event);
      if (event case StartStep(step: 'AGENT', state: 'STARTED')) runs = true;
      try {
        onEvent?.call(switch (event) {
          StartLine(:final line) => BlockStartEvent(line),
          StartStep(:final text, :final step, :final state) => BlockStartEvent(text, step: step, state: state),
        });
      } on Object catch (error) {
        // A listener that fails never ends a start that runs.
        windowLog.error('A building block did not take what a start said: $error', machine: machine.name);
      }
    }

    final StartProgress answer;
    try {
      answer = repository == null
          ? await backend.startDiscussion(
              project: order.project,
              agent: order.agent,
              model: order.model,
              mode: Mode(order.mode),
              prompt: order.prompt,
              parts: parts,
              callerKey: order.callerKey,
              onEvent: said,
            )
          : await backend.startOrdered(
              task: order.task,
              project: order.project,
              repository: repository,
              agent: order.agent,
              model: order.model,
              mode: Mode(order.mode),
              prompt: order.prompt,
              parts: parts,
              callerKey: order.callerKey,
              onEvent: said,
              result: order.result,
              given: order.given,
              work: order.work,
            );
    } on Exception catch (error) {
      throw await _refusedStart(machine, backend, order, shown, error, runs: runs);
    } on Object catch (error) {
      shown.refused(error);
      rethrow;
    }
    final container = answer.container ?? '';
    if (container.isEmpty && startStands(answer)) return _unnamed(machine, backend, order, shown);
    if (container.isEmpty || !startStands(answer)) {
      final printed = reasonFirst(answer.output);
      final words = printed.isNotEmpty
          ? printed
          : '${machine.name} answered Start with ${answer.action?.name ?? 'no action'} and exit code '
                '${answer.exitCode ?? 'none'}, starting no task.';
      windowLog.warn('${order.title} on ${machine.name} was refused: $words', machine: machine.name);
      shown.refused(StartSaid(words));
      throw BlockRefusal('StartRefused', words);
    }
    shown.done();
    Task? listed;
    try {
      listed = (await backend.tasks())
          .where((each) => each.project == order.project && each.name == container)
          .firstOrNull;
    } on Exception catch (error) {
      // The task stands: a list that cannot be read does not make it a refused start.
      windowLog.warn('$container was started, and the tasks could not be read after it: $error', machine: machine.name);
    }
    return BlockStarted(
      BlockTask(machine: machine.name, project: order.project, name: container),
      row: listed == null ? null : row(machine.name, listed),
    );
  }

  /// What a failed start throws, its operation ended as failed whatever else fails on the way. Once its agent runs, no
  /// error says nothing was started.
  Future<Exception> _refusedStart(
    Machine machine,
    FleetBackend backend,
    BlockStartOrder order,
    StartShown shown,
    Exception error, {
    required bool runs,
  }) async {
    var refused = startRefusalSaid(error);
    var offered = false;
    try {
      if (refused case final SignInNeeded needed when !runs) {
        final labelled = needed.labelled(await agentLabelOn(backend, needed.agent));
        refused = labelled;
        offered = offerSignIn(machine, backend, labelled.agent, labelled.label);
      }
    } on Object catch (problem) {
      windowLog.error('The sign-in ${order.title} needs could not be offered: $problem', machine: machine.name);
    }
    shown.refused(refused);
    final words = startRefusalWords(refused, machine: machine.name);
    windowLog.warn('${order.title} on ${machine.name} did not start: $words', machine: machine.name);
    final told = offered ? '$words Needs you offers its sign-in.' : words;
    if (runs || !isStartRefusal(error) && error is! FeatureNotSupported) return BlockUnanswered(told);
    final named = refusal(error, machine.name, words: told);
    return switch (refused) {
      SignInNeeded(:final label) when label.isNotEmpty => BlockRefusal(
        named.name,
        told,
        parameters: {...named.parameters, 'label': label},
        byMachine: named.byMachine,
      ),
      _ => named,
    };
  }

  /// A start that went through without naming its container: its task is found by its caller key, or said to be unknown.
  Future<BlockStarted> _unnamed(Machine machine, FleetBackend backend, BlockStartOrder order, StartShown shown) async {
    shown.done();
    final key = order.callerKey;
    var found = const <Task>[];
    try {
      if (key != null && key.isNotEmpty) {
        found = [
          for (final each in await backend.tasks())
            if (each.project == order.project && each.callerKey == key) each,
        ];
      }
    } on Exception catch (error) {
      windowLog.warn('The tasks could not be read after ${order.title}: $error', machine: machine.name);
    }
    if (found.length != 1) {
      throw BlockUnanswered('${machine.name} started ${order.title} and did not say as which task.');
    }
    return BlockStarted(
      BlockTask(machine: machine.name, project: order.project, name: found.single.name),
      row: row(machine.name, found.single),
    );
  }
}
