import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/window_read_all.dart';

import '../features/support/world.dart';

/// A machine that records in [log] each read of it, which starts with its projects, and runs [whileRead] inside; and
/// each time it is reached anew.
class _Logged extends FakeBackend {
  _Logged(this.name, this.log) : super(World.work);

  final String name;
  final List<String> log;
  Future<void> Function()? whileRead;

  @override
  Future<ServiceInfo> open() {
    log.add('reach $name');
    return super.open();
  }

  @override
  Future<List<Project>> projects() async {
    log.add('read $name');
    await whileRead?.call();
    return super.projects();
  }
}

const _other = Machine(name: 'other', socketPath: '/tmp/other.sock');
const _down = Machine(name: 'down', socketPath: '/tmp/down.sock');

typedef _Open = ({Machines machines, _Logged here, _Logged there, _Logged down, List<String> log});

/// This computer and `other`, both answering, and `down`, which does not.
Future<_Open> _open() async {
  final log = <String>[];
  final here = _Logged('here', log)..nodeId = 'here';
  final there = _Logged('other', log)..nodeId = 'there';
  final down = _Logged('down', log)
    ..nodeId = 'down'
    ..absent = const VarlinkDisconnected('nothing listens there');
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final machines = Machines(
    settings,
    reach: (machine) => switch (machine.name) {
      'other' => there,
      'down' => down,
      _ => here,
    },
    tunnels: FakeTunnels(),
  );
  addTearDown(() {
    machines.dispose();
    settings.dispose();
  });
  await machines.of(machines.current).untilAsked();
  await machines.add(_other);
  await machines.of(_other).untilAsked();
  await machines.add(_down);
  await machines.of(_down).untilAsked();
  await pumpEventQueue();
  expect(machines.watching(_down)!.reachability, isNot(Reachability.connected));
  log.clear();
  return (machines: machines, here: here, there: there, down: down, log: log);
}

/// Reads [o]'s window again, each step recorded in its log; [gone] names the step during which the window goes,
/// [actedOn] the machine the tools act on, and the identity and the planning are left out where [withoutThem].
Future<void> _readAll(_Open o, {required bool quietly, String? gone, Machine? actedOn, bool withoutThem = false}) {
  var there = true;
  void step(String name) {
    o.log.add(name);
    if (name == gone) there = false;
  }

  for (final backend in <_Logged>[o.here, o.there]) {
    backend.whileRead = () async {
      if ('read ${backend.name}' == gone) there = false;
    };
  }
  return WindowReadAll(o.machines).readAll(
    quietly: quietly,
    loadIdentity: withoutThem ? null : () async => step('identity'),
    refreshOrganization: () async => step('organization'),
    organizationRead: () => step('organization read'),
    askForgeRecordsAgain: () => step('forge records'),
    reachPlanning: withoutThem ? null : () => step('planning'),
    readIdentitiesHere: () => step('identities here'),
    readHostAccessAgain: () async => step('host access'),
    actedOn: () => actedOn == null ? null : o.machines.watching(actedOn),
    readTheToolsVault: () async => step('tools vault'),
    stillThere: () => there,
  );
}

bool _saidRefreshed(_Open o, Machine machine) => o.machines.watching(machine)!.status.startsWith('Refreshed ');

void main() {
  test('read by hand, every step is taken in its order, and only the machine acted on is read loudly', () async {
    final o = await _open();

    await _readAll(o, quietly: false, actedOn: _other);

    expect(o.log, <String>[
      'identity',
      'organization',
      'organization read',
      'forge records',
      'planning',
      'identities here',
      'host access',
      'read here',
      'read other',
      'tools vault',
    ]);
    expect(_saidRefreshed(o, _other), isTrue);
    expect(_saidRefreshed(o, o.machines.current), isFalse);
  });

  test("read by the timer, the organization, the forges' records, the planning and the identities here are left "
      'alone, and every machine is read quietly', () async {
    final o = await _open();

    await _readAll(o, quietly: true, actedOn: _other);

    expect(o.log, <String>['identity', 'host access', 'read here', 'read other', 'tools vault']);
    expect(_saidRefreshed(o, _other), isFalse);
    expect(_saidRefreshed(o, o.machines.current), isFalse);
  });

  test('a step the window does not give is not taken', () async {
    final o = await _open();

    await _readAll(o, quietly: false, withoutThem: true);

    expect(o.log, <String>[
      'organization',
      'organization read',
      'forge records',
      'identities here',
      'host access',
      'read here',
      'read other',
      'tools vault',
    ]);
  });

  test('a machine removed from the list while another was read is not read', () async {
    final o = await _open();
    o.here.whileRead = () => o.machines.forget(_other);

    await WindowReadAll(o.machines).readAll(
      quietly: true,
      loadIdentity: null,
      refreshOrganization: () async {},
      organizationRead: () {},
      askForgeRecordsAgain: () {},
      reachPlanning: null,
      readIdentitiesHere: () {},
      readHostAccessAgain: () async {},
      actedOn: () => null,
      readTheToolsVault: () async => o.log.add('tools vault'),
      stillThere: () => true,
    );

    expect(o.log, <String>['read here', 'tools vault']);
  });

  // Harm: a step run on a window the person closed.
  group('nothing more is read once the window went', () {
    for (final gone in <String>['identity', 'organization', 'host access', 'read here', 'read other']) {
      test('while it read: $gone', () async {
        final o = await _open();

        await _readAll(o, quietly: false, gone: gone);

        final order = <String>[
          'identity',
          'organization',
          'organization read',
          'forge records',
          'planning',
          'identities here',
          'host access',
          'read here',
          'read other',
          'tools vault',
        ];
        expect(o.log, order.sublist(0, order.indexOf(gone) + 1));
      });
    }
  });
}
