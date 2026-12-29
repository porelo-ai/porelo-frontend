import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/project_getting.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart';
import '../support/said.dart';

const _one = Machine(name: 'one', socketPath: '/one.sock', host: 'me@one', remoteSocket: '/run/porelo.sock');
const _two = Machine(name: 'two', socketPath: '/two.sock', host: 'me@two', remoteSocket: '/run/porelo.sock');

class _HeldGetting extends FakeBackend {
  _HeldGetting() : super(const []) {
    theProjectsItHas = [
      for (final name in ['demo', 'other'])
        Project.from(
          said(contract.Project.fromJson, {
            'name': name,
            'file': '/srv/$name/project.yml',
            'repositories': [
              {'name': name, 'own': true},
              {'name': 'api'},
            ],
          }),
        ),
    ];
  }

  final answers = <String, Completer<void>>{};

  @override
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun}) async* {
    await answers.putIfAbsent(project, Completer<void>.new).future;
    yield const PrepareProgress(outcome: 'FAILED', detail: 'The forge does not answer.');
  }
}

Future<({Machines machines, _HeldGetting one, _HeldGetting two})> _open() async {
  final one = _HeldGetting()..nodeId = 'one';
  final two = _HeldGetting()..nodeId = 'two';
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final machines = Machines(settings, reach: (machine) => machine == _two ? two : one, tunnels: FakeTunnels());
  await machines.add(_one);
  await machines.add(_two);
  await machines.of(_one).untilAsked();
  await machines.of(_two).untilAsked();
  addTearDown(() {
    machines.dispose();
    settings.dispose();
  });
  return (machines: machines, one: one, two: two);
}

void main() {
  test('another project or machine never gets the requested rows or failure of a getting', () async {
    final o = await _open();
    final getting = ProjectGetting(o.machines);
    addTearDown(getting.dispose);
    final first = getting.get(_one, 'demo', repositories: ['docs'], requested: ['docs']);
    final other = getting.get(_one, 'other', repositories: ['web'], requested: ['web']);
    final second = getting.get(_two, 'demo', repositories: ['shop'], requested: ['shop']);
    await pumpEventQueue();
    expect(getting.busy(_one, 'demo'), isTrue);
    expect(getting.busy(_two, 'other'), isFalse);
    expect(getting.requested(_one, 'demo'), {'docs'});
    expect(getting.requested(_one, 'other'), {'web'});
    expect(getting.requested(_two, 'demo'), {'shop'});
    expect(getting.requested(_two, 'other'), isEmpty);
    o.one.answers['demo']!.complete();
    await first;
    expect(getting.refused(_one, 'demo'), contains('one could not read demo: The forge does not answer.'));
    expect(getting.refused(_one, 'other'), isNull);
    expect(getting.refused(_two, 'demo'), isNull);
    expect(getting.busy(_one, 'other'), isTrue);
    expect(getting.busy(_two, 'demo'), isTrue);
    o.one.answers['other']!.complete();
    o.two.answers['demo']!.complete();
    await Future.wait([other, second]);
    o.one.answers.remove('demo');
    final whole = getting.get(_one, 'demo', repositories: ['docs']);
    await pumpEventQueue();
    expect(getting.requested(_one, 'demo'), isEmpty, reason: 'the next getting clears the clicked rows');
    expect(getting.refused(_one, 'demo'), isNull);
    o.one.answers['demo']!.complete();
    await whole;
    expect(getting.refused(_one, 'demo'), isNotNull, reason: 'a whole project failure still belongs to the project');
  });

  test('a getting that ends after dispose never notifies or starts another getting', () async {
    final o = await _open();
    final getting = ProjectGetting(o.machines);
    var notified = 0;
    getting.addListener(() => notified++);
    final first = getting.get(_one, 'demo', repositories: ['docs'], requested: ['docs']);
    await pumpEventQueue();
    expect(notified, 1);
    getting.dispose();
    o.one.answers['demo']!.complete();
    await first;
    await getting.get(_one, 'other');
    expect(notified, 1);
    expect(o.one.answers.containsKey('other'), isFalse);
  });
}
