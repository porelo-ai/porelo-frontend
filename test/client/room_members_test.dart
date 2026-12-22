@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

void main() {
  late MockDaemon daemon;
  late PoreloClient client;

  List<Map<String, dynamic>> people(int count) => [
    for (var each = 0; each < count; each++)
      {'id': '@p$each:localhost', 'shown': 'p$each', 'state': 'join', 'kind': 'person'},
  ];

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
    daemon.rooms['demo/plan-1'] = MockRoom('#plan-1:localhost', people(5));
    client = await PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));
  });

  // Harm: the first page reads as the whole room, so a person in it is taken for one who is not.
  test('every page of a room is read', () async {
    daemon.membersInOneReply = 2;
    final room = await client.roomMembers('demo', 'plan-1');
    expect(room.room, '#plan-1:localhost');
    expect([for (final member in room.members) member.id], [for (var each = 0; each < 5; each++) '@p$each:localhost']);
  });

  // Harm: a machine that never ends its pages holds the window for good, or a cut answer passes for a whole one.
  test('pages that do not fit together are refused, and end', () async {
    daemon.membersInOneReply = 2;
    for (final (page, refused) in <(Map<String, dynamic>, Matcher)>[
      ({'members': people(2), 'next': 2}, throwsFormatException),
      ({'members': <Object>[], 'next': 3}, throwsFormatException),
      ({'members': people(1)}, throwsFormatException),
      ({'members': people(2), 'next': 'x'}, throwsA(isA<UnreadableAnswer>())),
    ]) {
      daemon.method('RoomMembersPage', (_) => page);
      await expectLater(client.roomMembers('demo', 'plan-1'), refused, reason: '$page');
    }
    for (final reply in <Map<String, dynamic>>[
      {'room': '#a:b', 'members': people(1), 'paged': 'yes'},
      {'room': '#a:b', 'members': 'nobody'},
      {
        'room': '#a:b',
        'members': [...people(1), 'p1'],
      },
    ]) {
      daemon.method('RoomMembers', (_) => reply);
      await expectLater(client.roomMembers('demo', 'plan-1'), throwsA(isA<UnreadableAnswer>()), reason: '$reply');
    }
    daemon.method('MessageMembers', (_) => {'members': 'nobody'});
    await expectLater(client.messageMembers('demo', 'plan-1'), throwsA(isA<UnreadableAnswer>()));
  });

  // Harm: a machine that names more people than any room has fills the window's memory.
  test('a room that says it holds more than any does is not read on', () async {
    var pages = 0;
    daemon.method('RoomMembersPage', (parameters) {
      pages++;
      return {'members': people(1)};
    });
    for (final (counted, read) in [(100001, 0), (100000, 1)]) {
      daemon.method(
        'RoomMembers',
        (_) => {
          'room': '#a:b',
          'members': people(1),
          'paged': {'reading': 'r', 'members': counted, 'next': 1},
        },
      );
      await expectLater(client.roomMembers('demo', 'plan-1'), throwsFormatException);
      expect(pages, read);
    }
  });

  // Harm: a reading that ended between two pages leaves half a room taken for all of it.
  test('a reading that went between two pages is an error', () async {
    daemon.membersInOneReply = 2;
    daemon.method('RoomMembersPage', (_) => throw const MockRefusal('RoomMembersReadingGone'));
    await expectLater(
      client.roomMembers('demo', 'plan-1'),
      throwsA(isA<DaemonRefusal>().having((each) => each.name, 'name', 'RoomMembersReadingGone')),
    );
  });

  // Harm: joining names the project alone, and lands the person in another conversation's room.
  test('a join names its conversation, and the room and the members then list the person', () async {
    final joined = await client.joinMessages('demo', 'plan-1', 'anna');
    expect(joined.user, '@anna:localhost');
    expect((await client.messageMembers('demo', 'plan-1')).single.person, 'anna');
    expect((await client.roomMembers('demo', 'plan-1')).members.last.state, 'invite');
  });

  // Harm: a port that is no number reads as none, and the machine is said to name no port.
  test("a machine's Matrix port is its number, its refusal, or none", () async {
    daemon.method('Node', (_) => {'id': 'n', 'matrixPort': 18080});
    expect((await client.matrixPort()).port, 18080);
    daemon.method('Node', (_) => {'id': 'n', 'matrixPortRefused': 'not yours'});
    expect((await client.matrixPort()).refused, 'not yours');
    for (final wrong in <Map<String, dynamic>>[
      {'matrixPort': '18080'},
      {
        'matrixPort': 18080,
        'matrixPortRefused': {'reason': 'not yours'},
      },
    ]) {
      daemon.method('Node', (_) => {'id': 'n', ...wrong});
      await expectLater(client.matrixPort(), throwsA(isA<UnreadableAnswer>()), reason: '$wrong');
    }
  });
}
