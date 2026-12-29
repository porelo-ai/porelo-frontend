import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../features/support/world.dart' show FakeBackend, FakeTunnels, World;
import '../support/capabilities.dart';

/// Trying a machine over ssh, as the check at the end of an installation does.
void main() {
  const machine = Machine(
    name: 'build',
    socketPath: '/tmp/build.sock',
    host: 'rowan@build.example.test',
    remoteSocket: '/run/user/1001/porelo/porelod.sock',
  );
  late FakeBackend backend;

  setUp(() {
    backend = FakeBackend(const <Task>[]);
    World.forwardsAsked.clear();
    World.trialForwards.clear();
    World.forwardsFailWith = null;
    World.loginUid = null;
  });
  tearDown(() async {
    World.forwardsFailWith = null;
    World.loginUid = null;
    await backend.stop();
  });

  Future<Trial> tried([Machine which = machine]) => tryAMachine(which, reach: (_) => backend, tunnels: FakeTunnels());

  // Harm: a machine passes for one Porelo runs on though this window cannot reach it or speak with it, or the
  // connection of the check stays behind.
  test('a machine that answers is reached, over a forward that is taken down again', () async {
    expect((await tried()).reached, isTrue);
    expect(World.forwardsAsked, hasLength(1));
    expect(World.trialForwards, isEmpty);
  });

  test('a forward ssh refuses is told in its words, and taken down', () async {
    World.forwardsFailWith = 'Host key verification failed.';
    final trial = await tried();
    expect(trial.reached, isFalse);
    expect(trial.words, contains('Host key verification failed.'));
    expect(World.trialForwards, isEmpty);
  });

  test('a forward nobody serves behind is not reached, and names the socket there', () async {
    backend.absent = const Disconnected('Connection reset by peer');
    final trial = await tried();
    expect((trial.reached, trial.nothingServing), (false, true));
    expect(trial.words, contains(machine.remoteSocket));
    expect(World.trialForwards, isEmpty);
  });

  test("a socket in another user's folder is named as that, and no start is offered for it", () async {
    backend.absent = const Disconnected('Connection reset by peer');
    World.loginUid = 1000;
    final trial = await tried();
    expect((trial.reached, trial.nothingServing), (false, false));
    expect(trial.words, contains('/run/user/1000/porelo/porelod.sock'));
  });

  test('a service that is no Porelo is not reached', () async {
    backend.whatItIs = ServiceInfo(
      product: 'Porelo',
      version: '9.0.0',
      vendor: 'fuin.org',
      contracts: const <String>['MessageSluice'],
      capabilities: offersEverything,
    );
    expect((await tried()).reached, isFalse);
  });

  test('a socket another program connects raises no forward', () async {
    expect((await tried(const Machine(name: 'remote', socketPath: '/tmp/porelod-remote.sock'))).reached, isTrue);
    expect(World.forwardsAsked, isEmpty);
  });
}
