import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/target_words.dart';

import '../features/support/world.dart';
import '../support/said.dart';

const _checkout = WorkTarget(kind: WorkTarget.checkout, address: '/home/me/shop', branch: 'porelo/shop');
const _forge = WorkTarget(kind: WorkTarget.forge, address: 'https://forge.example.org/acme/shop.git');

/// Where the work of a start goes, as the machine says it before the start.
void main() {
  // Harm: the person agreed to work that comes back into the checkout, and it goes to a forge instead.
  test('a target that changed before the start is shown first, and a second press starts', () async {
    final machine = FakeBackend(const <Task>[])..theTargets['shop'] = _checkout;
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'shop',
        'file': '/srv/shop/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'shop', 'own': true},
        ],
      }),
    );
    machine.theProjectsItHas = <Project>[project];
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, project, repository: 'shop');
    await pumpEventQueue();
    expect(starting.readiness?.target, _checkout);
    machine.theTargets['shop'] = _forge;
    await expectLater(starting.confirm(), throwsA(isA<StartHeld>()));
    expect(starting.readiness?.target, _forge);
    await starting.confirm();
  });

  // Harm: work is said to go to a place nobody named, or to be pushed where it only came into a checkout.
  test('each target is said in its own words, and none is guessed', () {
    String line(WorkTarget? target) => TargetWords.line(target, machine: 'saturn');
    expect(line(null), 'The machine did not say where it goes.');
    expect(line(_checkout), 'Into the checkout /home/me/shop on saturn as porelo/shop. You push it from there.');
    expect(line(_forge), 'To forge.example.org/acme/shop.');
    expect(line(const WorkTarget(kind: WorkTarget.sources, address: '')), 'To each repository’s own address.');
    expect(line(const WorkTarget(kind: 'NEW', address: 'https://x.example/y')), 'To x.example/y.');
  });

  test('an address with a password is never shown', () {
    const target = WorkTarget(kind: WorkTarget.forge, address: 'https://me:hunter2@forge.example.org/acme/shop.git');
    expect(TargetWords.line(target, machine: 'saturn'), isNot(contains('hunter2')));
  });
}
