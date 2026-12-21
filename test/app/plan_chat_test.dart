import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/element_desktop.dart';
import 'package:porelo_frontend/src/app/homeserver_forwards.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/plan_chat.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart';
import '../support/recorded_element.dart';

class _Forward implements HeldForward {
  @override
  bool live = true;

  _Forward(this.closed);

  final void Function() closed;

  @override
  Future<void> close() async {
    live = false;
    closed();
  }
}

const _vm = Machine(name: 'vm', socketPath: '/tmp/vm.sock', host: 'alice@vm', remoteSocket: '/run/p.sock');
const _box = Machine(name: 'box', socketPath: '/tmp/box.sock', host: 'alice@box', remoteSocket: '/run/p.sock');
const _proxied = Machine(name: 'proxied', socketPath: '/tmp/proxied.sock');

RoomMembers _roomOf(String machine, String plan) => RoomMembers(
  room: '#$plan-${machine.replaceAll(' ', '-')}:localhost',
  members: const [RoomMember(id: '@porelo:localhost', shown: 'porelo', state: 'join', kind: 'other')],
);

void main() {
  late RecordedElement element;
  late Settings settings;
  late Machines machines;
  late PlanChats chats;
  late Map<String, FakeBackend> backends;
  late List<(String, int)> raised;
  late List<String> asked;
  String? given;

  Future<String?> askName(Machine machine) async {
    asked.add(machine.name);
    return given;
  }

  Future<void> open(Machine machine, [String plan = 'plan-1']) => chats.open(machine, 'demo', plan, askName: askName);

  Matcher refused(Object words) => throwsA(isA<ChatRefused>().having((each) => each.words, 'words', words));

  setUp(() async {
    given = 'anna';
    asked = [];
    raised = [];
    backends = {};
    element = RecordedElement();
    final before = elementDesktop;
    elementDesktop = element;
    addTearDown(() => elementDesktop = before);
    settings = Settings(MemorySettingsStore());
    machines = Machines(
      settings,
      reach: (machine) => backends.putIfAbsent(
        machine.name,
        () => FakeBackend(const [])
          ..nodeId = machine.name
          ..matrixPortSaid = MatrixPort(port: 18000 + machine.name.length)
          ..roomsOf.addAll({
            for (final plan in ['plan-1', 'plan-2']) 'demo/$plan': _roomOf(machine.name, plan),
          }),
      ),
      tunnels: FakeTunnels(),
    );
    for (final machine in [_vm, _box, _proxied]) {
      await machines.add(machine);
    }
    for (final machine in machines.all) {
      await machines.of(machine).untilAsked();
    }
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) async {
        raised.add((machine.name, port));
        return _Forward(() {});
      },
      // A machine whose Matrix port changes keeps the local port it was given: that forward is recorded too, never
      // left to the real one.
      raiseFrom: (machine, port, _) async {
        raised.add((machine.name, port));
        return _Forward(() {});
      },
      answers: (_) async => true,
    );
    chats = PlanChats(machines: machines, settings: settings, forwards: forwards);
    addTearDown(() {
      forwards.dispose();
      machines.dispose();
      settings.dispose();
    });
  });

  // Harm: Element opens the busy remote port instead of the local forward chosen for this machine.
  test('Element receives the held local address when the Node port is busy here', () async {
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) async => throw PortInUse(machine, port),
      raiseFrom: (_, port, here) async {
        expect(port, 18002, reason: 'the remote port comes from this machine Node answer');
        expect(here, 18123);
        return _Forward(() {});
      },
      freePort: () async => 18123,
    );
    addTearDown(forwards.dispose);
    chats = PlanChats(machines: machines, settings: settings, forwards: forwards);
    await open(_vm);
    expect(element.opened.single.homeserver, 'http://127.0.0.1:18123');
  });

  // Harm: Element keeps the card's original local port after the tunnel has relocated it.
  for (final ipv6 in [true, false]) {
    test('Element keeps the card scheme and host and uses its held local port, IPv6: $ipv6', () async {
      final before = HostCardSsh.ipv6Loopback;
      addTearDown(() => HostCardSsh.ipv6Loopback = before);
      HostCardSsh.ipv6Loopback = ipv6;
      const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      final card = HostCardSsh(
        name: 'alpha',
        address: 'alpha.example.org',
        sshPort: 22,
        hostKey: key,
        login: 'alice',
        publicKey: key,
        matrixPort: 18082,
      );
      final machine = Machine.fromHostCard(card, socketPath: '/tmp/alpha.sock');
      await machines.add(machine);
      await machines.of(machine).untilAsked();
      backends['alpha']!.matrixPortSaid = const MatrixPort(port: 18082);
      final forwards = _CardForwards(settings);
      addTearDown(forwards.dispose);
      chats = PlanChats(machines: machines, settings: settings, forwards: forwards);
      await open(machine);
      // Written out rather than derived from the card, so a change of scheme, host or path shows here.
      expect(element.opened.single.homeserver, ipv6 ? 'http://alpha.localhost:19123/' : 'http://127.0.0.1:19123/');
    });
  }

  // Harm: a person signs in anew for every plan, or a chat opens at another machine's server.
  test('two plans on one machine ask one name and raise one forward, and a second machine has its own', () async {
    await Future.wait([open(_vm), open(_vm, 'plan-2'), open(_vm)]);
    await open(_box);
    expect(asked, ['vm', 'box']);
    expect(raised, [('vm', 18002), ('box', 18003)]);
    expect(element.opened, [
      (homeserver: 'http://127.0.0.1:18002', machine: 'vm', room: '#plan-1-vm:localhost'),
      (homeserver: 'http://127.0.0.1:18002', machine: 'vm', room: '#plan-2-vm:localhost'),
      (homeserver: 'http://127.0.0.1:18003', machine: 'box', room: '#plan-1-box:localhost'),
    ]);
    expect([for (final join in backends['vm']!.joins) join.conversation], ['plan-1', 'plan-2']);
  });

  // Harm: a person in the room already is joined anew, or asked who they are again.
  test('somebody the machine lists in the room is not joined again', () async {
    await open(_vm);
    await open(_vm);
    expect(asked, ['vm']);
    expect(backends['vm']!.joins, hasLength(1));
    expect(element.opened, hasLength(2));
  });

  // Harm: a machine's answer leads Element to another server, page or room.
  test("only a room's plain address is one to open", () {
    for (final wrong in [
      '',
      'plan:localhost',
      '!id:localhost',
      '#plan',
      '#:localhost',
      '#plan:',
      '#a#b:localhost',
      '#a/b:localhost',
      '#a?b:localhost',
      '#a b:localhost',
      r'#a\b:localhost',
      '#a\nb:localhost',
      '#a:localhost\n',
      '#a:local host',
      '#a:localhost/x',
      '#a:localhost?x',
      '#a:localhost#x',
      '#a:user@localhost',
      '#a${String.fromCharCode(0x202e)}b:localhost',
      '#a${String.fromCharCode(0)}b:localhost',
      '#a${String.fromCharCode(0xd800)}b:localhost',
      '#${'a' * 300}:localhost',
    ]) {
      expect(roomAlias(wrong), isNull, reason: wrong);
    }
    for (final right in ['#plan-1:localhost', '#plan_1:matrix.example.org:8448', '#ä=b:[::1]:80']) {
      expect(roomAlias(right), right);
    }
  });

  // Harm: an address that is none opens Element at its start page, as if the chat were empty.
  test('a room without a usable address opens nothing, and says so', () async {
    backends['vm']!.roomsOf['demo/plan-1'] = const RoomMembers(room: '#a/b:localhost', members: []);
    await expectLater(open(_vm), refused(contains('named no room address')));
    expect(element.opened, isEmpty);
    expect(asked, isEmpty);
  });

  // Harm: Element opens at a chat that is not there, and a person reads an empty room as nothing said.
  test('a room refused, unknown or unreachable opens nothing and says why', () async {
    const interface = 'org.fuin.porelo.Tasks1';
    for (final (refusal, words) in [
      (VarlinkException('$interface.NoRoom', const {'project': 'demo'}), "does not find this plan's chat"),
      (VarlinkException('$interface.NoTransport', const {'transport': 'matrix'}), 'no transport'),
      (VarlinkException('$interface.HomeserverUnreachable', const {'message': 'it is asleep'}), 'it is asleep'),
      (VarlinkException('$interface.ConversationRefused', const {'message': 'not for you'}), 'not for you'),
      (VarlinkException('$interface.RoomMembersReadingGone', const {}), 'RoomMembersReadingGone'),
      (VarlinkDisconnected('gone'), 'gone'),
      (const FormatException('cut off'), 'cut off'),
      (StateError('odd'), 'odd'),
    ]) {
      backends['vm']!.roomRefusal = refusal;
      await expectLater(open(_vm), refused(contains(words)));
    }
    backends['vm']!.roomRefusal = const FeatureNotSupported('RoomMembers');
    await expectLater(open(_vm), refused(contains('cannot open')));
    expect(element.opened, isEmpty);
    expect(raised, isEmpty);
  });

  // Harm: a machine's answer has the window hold a port of the system's, or one that is none.
  test('a machine with no port, one refused, or one out of reach opens nothing and says so', () async {
    for (final (said, words) in [
      (const MatrixPort(), 'names no Matrix port'),
      (const MatrixPort(refused: 'set for somebody else'), 'set for somebody else'),
      (const MatrixPort(port: 18080, refused: 'set for somebody else'), 'set for somebody else'),
      (const MatrixPort(port: 0), 'between 1024 and 65535'),
      (const MatrixPort(port: 1023), 'between 1024 and 65535'),
      (const MatrixPort(port: 65536), 'between 1024 and 65535'),
      (const MatrixPort(port: -1), 'between 1024 and 65535'),
    ]) {
      backends['vm']!.matrixPortSaid = said;
      await expectLater(open(_vm), refused(contains(words)));
    }
    expect(raised, isEmpty);
    expect(element.opened, isEmpty);
    expect(asked, isEmpty);
    for (final port in [1024, 65535]) {
      backends['vm']!.matrixPortSaid = MatrixPort(port: port);
      await open(_vm);
    }
    expect([for (final (_, port) in raised) port], [1024, 65535]);
  });

  // Harm: a forward that did not come up has Element sign in at whatever else answers on that port.
  test('a homeserver that cannot be forwarded opens nothing and says why', () async {
    final forwards = HomeserverForwards(
      settings,
      raise: (_, _) async => throw const ForwardRefused('Port 18002 is in use.'),
      answers: (_) async => true,
    );
    addTearDown(forwards.dispose);
    chats = PlanChats(machines: machines, settings: settings, forwards: forwards);
    await expectLater(open(_vm), refused(contains('Port 18002 is in use.')));
    expect(element.opened, isEmpty);
  });

  // Harm: a machine that took the name but let nobody in leaves the person before a closed room.
  test('a person the room does not list after the join is said, and the name is not kept', () async {
    backends['vm']!.joinLeavesOut = true;
    await expectLater(open(_vm), refused(contains('does not list anna')));
    expect(element.opened, isEmpty);
    expect(settings.chatName('vm'), isNull);
  });

  // Harm: somebody who is in this very chat already cannot open it.
  test('a join refused because the person is a member goes on', () async {
    backends['vm']!
      ..roomsOf['demo/plan-1'] = const RoomMembers(
        room: '#plan:localhost',
        members: [RoomMember(id: '@anna:localhost', shown: 'anna', state: 'join', kind: 'person')],
      )
      ..joinRefusal = VarlinkException('org.fuin.porelo.Tasks1.MemberExists', const {
        'person': 'anna',
        'user': '@anna:localhost',
      });
    await open(_vm);
    expect(element.opened, hasLength(1));
  });

  // Harm: a name the machine refuses is kept, and the chat can never be opened again.
  test('a name the machine refuses is said, and asked for again', () async {
    backends['vm']!.joinRefusal = VarlinkException('org.fuin.porelo.Tasks1.ConversationRefused', const {
      'message': 'no such account',
    });
    await settings.rememberChatName('vm', 'anna');
    await expectLater(open(_vm), refused(contains('no such account')));
    expect(settings.chatName('vm'), isNull);
    backends['vm']!.joinRefusal = null;
    await open(_vm);
    expect(asked, ['vm']);
    expect(settings.chatName('vm'), 'anna');
  });

  // Harm: a dialog left is taken as a name, or the press ends without a word.
  test('no name given opens nothing and keeps nothing', () async {
    given = null;
    await expectLater(open(_vm), refused(contains('No name was given')));
    await expectLater(open(_vm), throwsA(isA<ChatRefused>().having((each) => each.left, 'left', isTrue)));
    expect(backends['vm']!.joins, isEmpty);
    expect(element.opened, isEmpty);
  });

  // Harm: one chat that failed stops every later one of the machine.
  test('a chat that was refused holds up none after it', () async {
    backends['vm']!.roomRefusal = StateError('once');
    final first = open(_vm);
    final second = open(_vm, 'plan-2');
    await expectLater(first, refused(contains('once')));
    await expectLater(second, refused(contains('once')));
    backends['vm']!.roomRefusal = null;
    await open(_vm);
    expect(element.opened, hasLength(1));
  });

  // Harm: the address of this computer's own port is taken for the homeserver of a machine nothing forwards.
  test('a machine reached through a socket somebody else forwards offers none', () async {
    await expectLater(open(_proxied), refused(contains('does not forward')));
    expect(element.opened, isEmpty);
  });

  // Harm: a window already closed lets the person into a room and starts a program nobody waits for.
  test('a chat whose window closed meanwhile joins nobody and opens nothing', () async {
    await settings.rememberChatName('vm', 'anna');
    final held = backends['vm']!.roomsHeld = Completer<void>();
    final opening = expectLater(open(_vm), refused(contains('was closed')));
    await Future<void>.delayed(Duration.zero);
    chats.dispose();
    held.complete();
    await opening;
    expect(backends['vm']!.joins, isEmpty);
    expect(raised, isEmpty);
    expect(element.opened, isEmpty);
  });

  // Harm: a machine the person let go of is joined and reached all the same, under a name that may be another's.
  test('a machine disconnected or taken off the list meanwhile is not reached', () async {
    await settings.rememberChatName('vm', 'anna');
    await settings.rememberChatName('box', 'anna');
    for (final (machine, letGo) in [(_vm, machines.disconnect), (_box, machines.forget)]) {
      final held = backends[machine.name]!.roomsHeld = Completer<void>();
      final opening = expectLater(open(machine), refused(contains('no longer connected')));
      await Future<void>.delayed(Duration.zero);
      await letGo(machine);
      held.complete();
      await opening;
      expect(backends[machine.name]!.joins, isEmpty);
    }
    final disconnected = machines.all.firstWhere((each) => each.name == 'vm');
    await expectLater(open(disconnected), refused(contains('is disconnected')));
    expect(raised, isEmpty);
    expect(element.opened, isEmpty);
    expect(settings.chatName('box'), isNull, reason: 'another machine may be listed as box later');
  });

  // Harm: a press does nothing where Element is missing or does not start.
  test('a missing Element and one that does not start are said', () async {
    element.there = false;
    await expectLater(open(_vm), refused(contains('https://element.io/download')));
    element
      ..there = true
      ..fails = true;
    await expectLater(open(_vm), refused(contains('Element could not be started')));
  });

  // Harm: a fault nobody thought of opens nothing and reaches nobody.
  test('a fault of any kind is said', () async {
    final opening = chats.open(_vm, 'demo', 'plan-1', askName: (_) async => throw StateError('no screen'));
    await expectLater(opening, refused(allOf(contains('could not be opened'), contains('no screen'))));
    expect(element.opened, isEmpty);
  });

  // Harm: this computer's own homeserver is reached through a forward of itself.
  test('on this computer its own port is used, and nothing is forwarded', () async {
    final here = machines.all.first;
    backends[here.name]!.matrixPortSaid = const MatrixPort(port: 18080);
    await open(here);
    expect(element.opened.single.homeserver, 'http://127.0.0.1:18080');
    expect(raised, isEmpty);
  }, tags: 'linux');
}

class _CardForwards extends HomeserverForwards {
  _CardForwards(super.settings);

  @override
  Future<void> hold(Machine machine, int port) async {
    expect(port, machine.hostCard!.matrixPort, reason: 'the Node answer still names the remote port');
  }

  @override
  int? portOf(Machine machine) => 19123;
}
