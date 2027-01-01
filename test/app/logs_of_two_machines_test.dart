import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/logs.dart';

import '../features/support/world.dart';

void main() {
  // Harm: a person reads one machine's log as the work of another machine, whose task has the same name.
  test('a log opened on a second machine is that machine\'s, where both have a task of one name', () async {
    final first = FakeBackend(<Task>[]);
    final second = FakeBackend(<Task>[]);
    final logs = Logs();
    addTearDown(logs.dispose);

    final ofFirst = logs.open(first, 'work', 'agent.log', machine: 'one');
    final ofSecond = logs.open(second, 'work', 'agent.log', machine: 'two');
    first.tailing.add(<String>['written on the first']);
    second.tailing.add(<String>['written on the second']);
    await pumpEventQueue();

    expect(ofFirst.lines, contains('written on the first'));
    expect(ofSecond.lines, contains('written on the second'));
    expect(ofSecond.lines, isNot(contains('written on the first')));
  });
}
