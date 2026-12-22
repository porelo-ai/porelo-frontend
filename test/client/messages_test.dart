import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/messaging.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

/// What the messaging replies are read as, including what a daemon leaves out.
void main() {
  test("a peer's use of the day is read, and an answer without it is none, never zero", () {
    final counted = TalkPeer.from(
      said(contract.TalkPeer.fromJson, const <String, dynamic>{
        'name': 'reviewer',
        'perDay': 20,
        'mode': 'prompt',
        'held': false,
        'sentToday': 3,
        'receivedToday': 0,
      }),
    );
    expect(counted.sentToday, 3);
    expect(counted.receivedToday, 0);
    for (final missing in <String>['sentToday', 'receivedToday']) {
      expect(
        () => contract.TalkPeer.fromJson(said(contract.TalkPeer.fromJson).toJson()..remove(missing)),
        throwsA(isA<BrokenAnswer>()),
        reason: missing,
      );
    }
  });

  test('which way a held message was going is read, and absent says nothing', () {
    expect(
      HeldMessage.from(said(contract.HeldMessage.fromJson, const <String, dynamic>{'direction': 'in'})).direction,
      'in',
    );
    expect(
      HeldMessageRead.from(said(contract.ReadHeldAnswer.fromJson, const <String, dynamic>{'direction': 'out'}))
          .direction,
      'out',
    );
    expect(HeldMessage.from(said(contract.HeldMessage.fromJson, const <String, dynamic>{})).direction, isEmpty);
  });

  // Harm: the person is looked for in the room under another account than the one the machine invited.
  test('a join answer names the invited login, and its homeserver port where that is the loopback', () {
    final joined = MessagesJoined.from(
      said(contract.JoinMessagesAnswer.fromJson, <String, dynamic>{
        'transport': 'matrix',
        'shown': '',
        'login': <String, dynamic>{
          'homeserver': 'http://127.0.0.1',
          'user': '@anna:example.org',
          'room': '#plan:example.org',
          'port': '8448',
        },
      }),
    );
    expect(joined.user, '@anna:example.org');
    expect(joined.login['port'], '8448');
    expect(
      MessagesJoined.from(
        said(contract.JoinMessagesAnswer.fromJson, const <String, dynamic>{'transport': 'matrix', 'shown': ''}),
      ).user,
      isEmpty,
    );
  });
}
