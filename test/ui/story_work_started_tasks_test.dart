import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/work_page.dart';

import '../support/said.dart';

void main() {
  // Harm: a malformed or stopped task returned by Start becomes an empty or dead terminal tab.
  test('only named running returned tasks are retained before the watch catches up', () {
    final view = WorkView();
    final running = Task.from(said(contract.Task.fromJson, {'name': 'running', 'running': true}));
    view.rememberStarted('machine', [
      running,
      Task.from(said(contract.Task.fromJson, {'name': '', 'running': true})),
      Task.from(said(contract.Task.fromJson, {'name': 'stopped', 'running': false})),
    ]);
    expect(view.startedTasks.keys.toSet(), {('machine', 'running')});
    expect(view.startedTasks.values.single.name, 'running');
    expect(view.startedTasks.values.single.running, isTrue);
    view.rememberStarted('machine', [
      Task.from(said(contract.Task.fromJson, {'name': 'running', 'running': false})),
    ]);
    expect(view.startedTasks, isEmpty);
    view.dispose();
  });
}
