import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/messaging.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/held_message_words.dart';

import '../support/said.dart';

void main() {
  HeldMessage held(String role) => HeldMessage.from(
    said(contract.HeldMessage.fromJson, <String, dynamic>{
      'task': 'porelo-test-project-foo',
      'standing': 'held',
      'message': 'm.json',
      'role': role,
      'peer': 'alice',
      'kind': 'question',
      'direction': 'out',
    }),
  );

  // Harm: treating a person's message as an agent's hides whose words are being sent.
  test('personal authorship is retained in both the row and the dialog', () {
    for (final dialog in [false, true]) {
      final own = heldMessageWho(held('ROLE_USER'), dialog: dialog);
      final agent = heldMessageWho(held('ROLE_AGENT'), dialog: dialog);
      expect(own, contains('you wrote'), reason: 'the message role must retain personal authorship');
      expect(own, isNot(contains('The agent')), reason: 'personal words must not become the agents words');
      expect(agent, isNot(contains('you wrote')), reason: 'agent words must not become the persons words');
      expect(own, contains('porelo-test-project-foo'), reason: 'the decision must still name its task');
    }
  });
}
