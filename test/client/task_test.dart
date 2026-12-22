import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

/// What a task says about its own work at the gate, held to the contract rather than to a screen.
///
/// **There is no join to make here, and that is the whole point.** `Task.name` is a *container*
/// name and `PendingPush.name` is a *task* name; several containers over time push to one ref, so
/// anything lined up from the two would be right for at most one of them. Porelo offered a field
/// pointing the other way, went to build it, and withdrew it for exactly that reason.
void main() {
  Task taskWith(Map<String, dynamic> fields) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      'name': 'porelo-checkout-migrate',
      'project': 'checkout',
      'securityClass': 'guarded',
      'state': 'Exited (0) 12 minutes ago',
      'running': false,
      'helpers': 0,
      ...fields,
    }),
  );

  // Harm: a malformed reply supplies a branch nobody named.
  test('the forge branch is checked, and one that is not named is empty', () {
    expect(taskWith({'forgeBranch': 'porelo/sluice'}).forgeBranch, 'porelo/sluice');
    for (final value in [null, 7, false, <String>[], <String, dynamic>{}]) {
      expect(() => taskWith({'forgeBranch': value}), throwsA(isA<BrokenAnswer>()), reason: '$value');
    }
    expect(taskWith({}).forgeBranch, isEmpty);
  });

  test('a task whose own ref is waiting says so', () {
    final task = taskWith(<String, dynamic>{'waiting': 1});

    expect(task.hasWorkWaiting, isTrue);
    expect(task.atTheGate, 'its own work is waiting for review');
  });

  test('a gated task with nothing waiting says nothing of its own is', () {
    final task = taskWith(<String, dynamic>{'waiting': 0});

    expect(task.hasWorkWaiting, isFalse);
    expect(task.atTheGate, 'nothing of its own is waiting');
  });

  test('an online task is told apart from a gated one with nothing waiting', () {
    // The contract's own words: zero here is not a smaller number, it is a question the class
    // does not have. Saying "nothing of its own is waiting" would imply something could be.
    final task = taskWith(<String, dynamic>{'securityClass': 'online', 'waiting': 0});

    expect(task.atTheGate, 'nothing is reviewed in an online project');
  });

  test('a task from a backend that never had the field reads as nothing waiting', () {
    // Absence is a normal state, not an error: every task started before the field existed
    // answers nothing at all, and inventing a one would claim work was waiting.
    final task = taskWith(const <String, dynamic>{});

    expect(task.waiting, 0);
    expect(task.hasWorkWaiting, isFalse);
  });
  // Harm: an online task's push passes to the forge unreviewed, yet the window would say it waits for review and
  // count it as needing a person.
  test('an online task that says its work waits derives no gate from it', () {
    final task = taskWith(<String, dynamic>{'securityClass': 'online', 'waiting': 1});

    expect(task.hasWorkWaiting, isFalse);
    expect(task.atTheGate, 'nothing is reviewed in an online project');
  });

  // Harm: a class not read, or not said, taken for online hides work that does wait at the gate.
  test('an empty or other class is never taken for online', () {
    for (final securityClass in ['', 'guarded', 'Online', 'offline']) {
      final task = taskWith(<String, dynamic>{'securityClass': securityClass, 'waiting': 1});
      expect(task.hasWorkWaiting, isTrue, reason: securityClass);
      expect(task.atTheGate, 'its own work is waiting for review', reason: securityClass);
    }
  });

  // Harm: a task that declared BLOCKED reads as done, or an outcome this build does not know is dropped on its way on.
  test('the end a task declared is read as Porelo names it, and absent where the row has none', () {
    final blocked = taskWith({
      'ended': {'outcome': 'BLOCKED', 'why': 'The key is missing.', 'at': '2026-11-12T10:00:00Z'},
    }).ended!;
    expect((blocked.outcome, blocked.why, blocked.at), ('BLOCKED', 'The key is missing.', '2026-11-12T10:00:00Z'));

    final unknown = taskWith({
      'ended': {'outcome': 'PARKED', 'at': '2026-11-12T10:00:00Z'},
    }).ended!;
    expect((unknown.outcome, unknown.why), ('PARKED', ''));

    expect(taskWith({}).ended, isNull);
    expect(taskWith({'ended': null}).ended, isNull);
    expect(() => taskWith({'ended': 'DONE'}), throwsA(isA<BrokenAnswer>()));
  });
}
