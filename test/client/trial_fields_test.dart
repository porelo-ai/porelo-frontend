import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

/// The fields a waiting push's trial reads: a push's source level and risk class, and whether a task runs no agent.
void main() {
  // The harm: a no-agent task offered the agent's attach, or every older task taken for one without an agent.
  test('a task says whether it runs no agent, and an absent field is an agent', () {
    expect(Task.from(<String, dynamic>{'name': 'checkout-2', 'noAgent': true, 'agent': ''}).noAgent, isTrue);
    expect(Task.from(<String, dynamic>{'name': 'checkout-2', 'noAgent': false}).noAgent, isFalse);
    expect(Task.from(<String, dynamic>{'name': 'checkout-2'}).noAgent, isFalse);
    expect(Task.from(<String, dynamic>{'name': 'checkout-2', 'noAgent': 'true'}).noAgent, isFalse);
  });

  // The harm: a task on a push taken for one on the commit reviewed, where the machine did not say which it holds.
  test('a gate push place names its commit, and none where the machine does not', () {
    RunPlace? place(Map<String, dynamic> push) => RunPlace.from(<String, dynamic>{'gatePush': push});
    const commit = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d';
    expect(place(<String, dynamic>{'name': 'migrate', 'commit': commit})?.gatePushCommit, commit);
    expect(place(<String, dynamic>{'name': 'migrate'})?.gatePushCommit, isNull);
    expect(place(<String, dynamic>{'name': 'migrate', 'commit': 7})?.gatePushCommit, isNull);
    expect(place(<String, dynamic>{'name': 'migrate', 'commit': ''})?.gatePushCommit, isNull);
    expect(place(<String, dynamic>{'name': 'migrate', 'commit': commit})?.toWire(), <String, dynamic>{
      'gatePush': <String, dynamic>{'name': 'migrate', 'commit': commit},
    });
  });

  // The harm: a level or class the machine did not say shown as said.
  test('a push names its source level and risk class, and neither where the machine does not', () {
    final said = PendingPush.from(<String, dynamic>{'name': 'x', 'sourceLevel': 'E1', 'riskClass': 'C2'});
    expect((said.sourceLevel, said.riskClass), ('E1', 'C2'));
    expect((said.inRepository('api').sourceLevel, said.inRepository('api').riskClass), ('E1', 'C2'));
    final unsaid = PendingPush.from(<String, dynamic>{'name': 'x'});
    expect((unsaid.sourceLevel, unsaid.riskClass), (null, null));
    final odd = PendingPush.from(<String, dynamic>{'name': 'x', 'sourceLevel': 1, 'riskClass': null});
    expect((odd.sourceLevel, odd.riskClass), (null, null));
  });
}
