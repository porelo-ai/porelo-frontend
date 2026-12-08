import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'machines.dart';
import 'start_refusals.dart';

/// The tasks of the window's machines as a block reads them; a block starts and stops none of them.
abstract final class BlockTaskReading {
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
  static Future<List<BlockTaskRow>> read(Machine machine, FleetModel fleet) => _asked(
    machine,
    () async => List.unmodifiable([for (final each in await fleet.backend.tasks()) row(machine.name, each)]),
  );

  /// Why [machine] cannot start a discussion, or null where it can.
  static Future<String?> whyNot(Machine machine, FleetModel fleet, {required bool discussion}) =>
      _asked(machine, () async => discussion ? await fleet.backend.whyNoDiscussion() : null);
}
