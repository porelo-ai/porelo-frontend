import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/project_forge.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/waiting_changes.dart';

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

const _address = 'git@forge.example.org:acme/checkout.git';
const _vm = Machine(name: 'vm', socketPath: '/t.sock', host: 'me@vm', remoteSocket: '/run/porelo.sock');

typedef _Open = ({
  Machines machines,
  FleetModel fleet,
  FakeBackend here,
  FakeBackend vm,
  FixtureOrganization source,
  Organization organization,
});

/// This computer and the machine `vm`, whose project `checkout` is selected, the organization naming [_address] for it.
Future<_Open> _open() async {
  final here = FakeBackend(World.work)..nodeId = 'here';
  final vm = FakeBackend(World.work)..nodeId = 'vm';
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final machines = Machines(settings, reach: (each) => each.isHere ? here : vm, tunnels: FakeTunnels());
  await machines.add(_vm);
  final fleet = machines.of(_vm);
  await fleet.untilAsked();
  await machines.of(machines.all.firstWhere((each) => each.isHere)).untilAsked();
  await pumpEventQueue();
  fleet.selectProject('checkout');
  final source = FixtureOrganization(organizationFor('pat'))
    ..projects = <String, ProjectView>{
      'checkout': const ProjectView(name: 'checkout', revision: 'p1', address: _address),
    };
  final organization = Organization(source);
  addTearDown(() {
    organization.dispose();
    machines.dispose();
    settings.dispose();
  });
  return (machines: machines, fleet: fleet, here: here, vm: vm, source: source, organization: organization);
}

Future<List<WaitingChanges>> _shownBy(_Open o, {bool Function()? stillThere}) async {
  final shown = <WaitingChanges>[];
  await openWaitingChanges(
    o.machines,
    _vm,
    o.fleet,
    organization: o.organization,
    stillThere: stillThere ?? () => true,
    show: (changes) async {
      shown.add(changes);
      addTearDown(changes.dispose);
    },
  );
  return shown;
}

void main() {
  // Harm: a project is refused for its forge, which only this computer's Porelo has to reach.
  test('only a project without a repository on a forge has no changes to take', () {
    expect(whyNoWaitingChanges(const KnownAddress(problem: 'Porelo is locked')), contains('Porelo is locked'));
    expect(whyNoWaitingChanges(const KnownAddress()), isNotNull);
    expect(whyNoWaitingChanges(const KnownAddress(address: '')), isNotNull);
    expect(whyNoWaitingChanges(const KnownAddress(address: '/srv/checkout')), isNotNull);
    expect(whyNoWaitingChanges(const KnownAddress(address: _address)), isNull);
    expect(whyNoWaitingChanges(const KnownAddress(address: 'https://forge.example.org/a/b/c.git')), isNull);
  });

  // Harm: the machine where the change waits is asked to sign, with a key and a credential it must never need.
  test('the change is asked of the machine shown and prepared by the Porelo of this computer', () async {
    final o = await _open();
    o.vm.theGate = GateState(
      mirror: '',
      mode: 'gatekeeping',
      seededFrom: '',
      pending: <PendingPush>[PendingPush(name: 'plan', commit: 'a' * 40, subject: 'Plan', waiting: '', at: '')],
    );
    final changes = (await _shownBy(o)).single;
    expect(changes.machineName, 'vm');
    expect(changes.reach.login, 'me@vm');

    await changes.load();
    await changes.read(changes.changes!.single);

    expect(changes.step, isA<MergeShown>());
    expect(o.vm.bundlesTaken, ['plan']);
    expect(o.vm.mergesPrepared, isEmpty);
    expect(o.here.mergesPrepared.single.address, 'https://forge.example.org/acme/checkout.git');
  });

  // Harm: signing is offered on this computer although its Porelo has no gate to do it.
  test('a Porelo here without the gate is not asked to sign', () async {
    final o = await _open();
    expect(signsHere(o.machines).backend, same(o.here));
    o.here.offersOnly(const <String>{'TaskControl'});
    await o.machines.of(o.machines.all.firstWhere((each) => each.isHere)).connect();
    expect(signsHere(o.machines).backend, isNull);
    expect(signsHere(o.machines).whyNot, isNotEmpty);
  });

  // Harm: the button does nothing and the person is not told why.
  test('what stands in the way is said on the machine, named for the project', () async {
    final o = await _open();
    o.source.refuseReads = const OrganizationRefused('the organization store is locked');
    expect(await _shownBy(o), isEmpty);
    expect(o.fleet.status, 'checkout: its address could not be read: the organization store is locked.');
  });

  // Harm: a dialog opens over a window the person closed.
  test('nothing is shown once the window went while the address was read', () async {
    expect(await _shownBy(await _open(), stillThere: () => false), isEmpty);
  });
}
