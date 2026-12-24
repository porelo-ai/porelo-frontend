import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

Task _read(List<(String, String)>? ended, {bool running = true}) => Task.from(
  said(contract.Task.fromJson, {
    'name': 'porelo-shop-1',
    'project': 'shop',
    'securityClass': 'guarded',
    'state': 'Up 2 minutes',
    'running': running,
    'helpers': 2,
    if (ended != null)
      'helpersEnded': [
        for (final (name, by) in ended) {'name': name, 'endedBy': by},
      ],
  }),
);

void main() {
  // Harm: a person reads that all is well while the gate that takes the pushes is gone.
  test('an answer that names no ended helper says nothing of them', () {
    expect(_read(null).helpersEndedWords, isNull);
    expect(_read(null).helpersEndedInShort, isNull);
  });

  // Harm: work goes on whose pushes, provider or questions silently fail, with nothing saying which.
  test('each helper Porelo names is told with what does not work without it', () {
    const lost = {
      contract.HelperName.gate: ('Its gate', 'nothing can be pushed'),
      contract.HelperName.broker: ("lends its provider's credentials", 'cannot reach its provider'),
      contract.HelperName.repository: ("lends its package repositories' credentials", 'packages that need those'),
      contract.HelperName.clearance: ('watches its blocked connections', 'nobody is asked about a connection'),
      contract.HelperName.egress: ('answers its names and carries its web connections', 'the task reaches no name'),
      contract.HelperName.mcp: ('serves its MCP tools', 'cannot use those tools'),
    };
    expect(lost.keys, unorderedEquals(contract.HelperName.values), reason: 'a helper of the contract is left out');
    for (final MapEntry(key: name, value: (which, without)) in lost.entries) {
      final words = _read([(name, contract.HelperEndedBy.memory)]).helpersEndedWords;
      expect(words, allOf(contains(which), contains(without)), reason: name);
    }
  });

  // Harm: a person raises or frees the wrong memory, since the sentence names a bound nobody knows was reached.
  test('the bound is named where Porelo knows it, and none where it does not', () {
    String words(String by) => _read([('gate', by)]).helpersEndedWords!;
    expect(words('helper_memory_limit'), contains('the memory limit Porelo sets for it'));
    expect(words('person_memory_limit'), contains('your memory limit on this machine'));
    expect(words('person_memory_limit'), contains('Stop another task first'));
    expect(words('machine_memory'), contains('the machine had no memory left'));
    expect(words('machine_memory'), contains('Stop other work on the machine first'));
    expect(words('memory'), isNot(contains('limit')));
    expect(words('memory'), isNot(contains('first')));
  });

  // Harm: a newer Porelo names a helper or a memory this window does not know, and the end is dropped.
  test('a helper and a memory not known here are shown by their own words', () {
    final task = _read([('later', 'other_memory')]);
    expect(task.helpersEndedWords, allOf(contains('"later"'), contains('other_memory')));
    expect(task.helpersEndedInShort, contains('"later"'));
  });

  // Harm: the person waits for a helper that comes back only with a start.
  test('what brings it back is a stop and a start, or the start alone of a task that is stopped', () {
    expect(_read([('gate', 'memory')]).helpersEndedWords, contains('Stopping this task and starting it again'));
    expect(_read([('gate', 'memory')], running: false).helpersEndedWords, contains('Starting this task again'));
    expect(_read([('gate', 'memory'), ('mcp', 'memory')]).helpersEndedWords, contains('brings them back'));
  });
}
