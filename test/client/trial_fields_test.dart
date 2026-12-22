import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

/// The fields a waiting push's trial reads: whether a task runs no agent, and the commit it holds.
void main() {
  // The harm: a no-agent task offered the agent's attach, or every older task taken for one without an agent.
  test('a task says whether it runs no agent, and an absent field is an agent', () {
    expect(
      Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': 'checkout-2', 'noAgent': true, 'agent': ''}))
          .noAgent,
      isTrue,
    );
    expect(
      Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': 'checkout-2', 'noAgent': false})).noAgent,
      isFalse,
    );
    expect(Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': 'checkout-2'})).noAgent, isFalse);
    expect(
      () => said(contract.Task.fromJson, <String, dynamic>{'name': 'checkout-2', 'noAgent': 'true'}),
      throwsA(isA<BrokenAnswer>()),
    );
  });

  // The harm: a task on a push taken for one on the commit reviewed, where the machine did not say which it holds.
  test('a gate push place names its commit, and none where the machine does not', () {
    RunPlace? place(Map<String, dynamic> push) =>
        RunPlace.from(contract.Place.fromJson(<String, dynamic>{'gatePush': push}));
    const commit = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d';
    expect(place(<String, dynamic>{'name': 'migrate', 'commit': commit})?.gatePushCommit, commit);
    expect(place(<String, dynamic>{'name': 'migrate'})?.gatePushCommit, isNull);
    expect(() => place(<String, dynamic>{'name': 'migrate', 'commit': 7}), throwsA(isA<BrokenAnswer>()));
    expect(place(<String, dynamic>{'name': 'migrate', 'commit': ''})?.gatePushCommit, isNull);
    expect(place(<String, dynamic>{'name': 'migrate', 'commit': commit})?.toWire().toJson(), <String, dynamic>{
      'gatePush': <String, dynamic>{'name': 'migrate', 'commit': commit},
    });
  });
}
