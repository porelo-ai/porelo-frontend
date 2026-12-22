import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

/// Which provider a task's agent was brokered to: read from the task's own answer, and
/// empty, never guessed, where a Porelo that did not record it answers nothing.
void main() {
  Map<String, dynamic> task([Map<String, dynamic> more = const <String, dynamic>{}]) => <String, dynamic>{
    'name': 'porelo-api-shell',
    'project': 'api',
    'securityClass': 'guarded',
    'state': 'running',
    'running': true,
    'helpers': 2,
    'agent': 'omp',
    ...more,
  };

  test('the provider is read beside the agent', () {
    expect(
      Task.from(said(contract.Task.fromJson, task(<String, dynamic>{'provider': 'github-copilot'}))).provider,
      'github-copilot',
    );
  });

  test('a task a Porelo started that did not record it has none', () {
    expect(Task.from(said(contract.Task.fromJson, task())).provider, '');
  });
}
