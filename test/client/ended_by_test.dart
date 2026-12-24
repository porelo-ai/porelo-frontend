import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

void main() {
  // Harm: the machine names the bound and the window drops it, so an end by memory reads as the agent's fault or not
  // at all.
  test('what ended a run is read from the machine\'s answer, and an answer without it names nothing', () {
    Task read(Map<String, dynamic> more) => Task.from(
      said(contract.Task.fromJson, {
        'name': 'porelo-shop-1',
        'project': 'shop',
        'securityClass': 'online',
        'state': 'Up 2 minutes',
        'running': true,
        'helpers': 2,
        'activity': 'ENDED',
        ...more,
      }),
    );

    final ended = read(const {'endedBy': 'person_memory_limit'});
    expect(ended.endedForMemory, isTrue);
    expect(ended.endWords, contains('Your memory limit on this machine'));
    expect(read(const {}).endedForMemory, isFalse);
  });
}
