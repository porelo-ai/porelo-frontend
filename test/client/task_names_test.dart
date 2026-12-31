import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

/// What a task is called for a person, listed or still starting.
void main() {
  String called({String name = 'porelo-shop_pi', String label = '', String display = ''}) =>
      Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': name, 'label': label, 'display': display}))
          .shown;

  // Harm: the name of a key stands where a person looks for their work.
  test('the own name of a key certified ahead is no name', () {
    expect(called(display: 'ahead-49cf2746'), 'Task without a name');
    for (final container in ['porelo_ahead-49cf2746', 'porelo-shop_ahead-49cf2746', 'porelo-shop-ahead-49cf2746']) {
      expect(called(name: container), 'Task without a name');
    }
    expect(const RunningStart(id: 's', task: 'ahead-49cf2746').shown, 'Task without a name');
    expect(called(name: 'porelo-shop_ahead-49cf2746', display: 'Assistant'), 'Assistant');
    expect(called(display: 'look-ahead-49cf2746'), 'look-ahead-49cf2746');
  });

  // Harm: a caption of spaces leaves a row with nothing on it.
  test('a blank caption gives way to the name the machine says', () {
    expect(called(label: '  ', display: 'Assistant'), 'Assistant');
    expect(called(label: ' ', display: ' '), 'porelo-shop_pi');
  });

  // Harm: a name turns the text after it around, or fills the window.
  test('a name is written out and bounded', () {
    final turned = String.fromCharCode(0x202e);
    expect(called(label: 'pay${turned}roll'), r'pay\u{202e}roll');
    expect(RunningStart(id: 's', display: 'pay${turned}roll').shown, r'pay\u{202e}roll');
    expect(called(display: 'a' * 500).length, lessThan(220));
  });
}
