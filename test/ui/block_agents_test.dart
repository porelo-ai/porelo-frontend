import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/window_log.dart';
import 'package:porelo_frontend/src/ui/block_shell.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

const _machine = Machine(name: 'there', socketPath: '/unused');

void main() {
  // Harm: Start work preselects an agent that cannot work on the machine, or offers models and efforts it refuses.
  test('each agent says whether it is ready there, and the models and efforts the machine lists', () async {
    Agent agent(String name, String found, {String provider = '', List<String>? efforts}) => Agent.from(
      answers.said(contract.Agent.fromJson, {
        'name': name,
        'label': name,
        'binary': '/usr/bin/$name',
        'version': '1',
        'from': '',
        'allowedDomains': const <String>[],
        'found': found,
        'foundProvider': provider,
        'efforts': ?efforts,
      }),
    );
    final backend = FakeBackend(const [])
      ..theAgentsItHas = [
        agent('signed', 'SIGNED_IN', provider: 'anthropic', efforts: const ['low', 'high']),
        agent('out', 'NOT_SIGNED_IN', efforts: const []),
        agent('unsure', 'CANNOT_SAY'),
      ]
      ..theModelsItOffers = const {
        'anthropic': [OfferedModel(id: 'model-one', label: 'Model One')],
      };

    final offered = await blockAgentsOn(backend, _machine);
    final byName = {for (final each in offered.agents) each.name: each};

    expect(byName['signed']!.unready, isNull);
    expect(byName['signed']!.models.map((each) => (each.id, each.label)), [('model-one', 'Model One')]);
    expect(byName['signed']!.efforts, ['low', 'high']);
    expect(byName['out']!.unready, contains('not signed in'));
    expect(byName['out']!.efforts, isEmpty, reason: 'an agent that takes no effort lists none');
    expect(byName['out']!.models, isEmpty, reason: 'no provider was found to ask');
    expect(byName['unsure']!.unready, isNull, reason: 'cannot say is never read as signed out');
    expect(byName['unsure']!.efforts, isNull, reason: 'an older machine does not say its efforts');
  });

  // Harm: one slow or refusing model list holds every agent of Start work back, or hides why no model is listed.
  test(
    'a model list that fails or does not answer offers the agent with its model typed, and the log says why',
    () async {
      final backend = FakeBackend(const [])
        ..theAgentsItHas = [
          Agent.from(
            answers.said(contract.Agent.fromJson, {
              'name': 'signed',
              'label': 'signed',
              'binary': '/usr/bin/signed',
              'version': '1',
              'from': '',
              'allowedDomains': const <String>[],
              'found': 'SIGNED_IN',
              'foundProvider': 'anthropic',
            }),
          ),
        ];
      final logs = Directory('${Directory.systemTemp.path}/porelo-agents-logs-${DateTime.now().microsecondsSinceEpoch}')
        ..createSync();
      final before = windowLog;
      windowLog = WindowLog(
        logs.path,
        level: ValueNotifier(LogLevel.debug),
        keepPrivate: (_, {directory = false}) async {},
      );
      await windowLog.ready();
      addTearDown(() {
        windowLog = before;
        logs.deleteSync(recursive: true);
      });
      List<String> logged() {
        final log = File('${logs.path}/${WindowLog.fileName}');
        return log.existsSync() ? log.readAsLinesSync() : const [];
      }

      backend.offeredModelsFail = DaemonRefusal('CredentialRefused', const <String, dynamic>{});
      final refused = await blockAgentsOn(backend, _machine);
      expect(refused.agents.single.models, isEmpty);
      expect(refused.agents.single.unready, isNull, reason: 'the agent is still offered');

      backend
        ..offeredModelsFail = null
        ..offeredModelsHeld = Completer<void>();
      final slow = await blockAgentsOn(
        backend,
        _machine,
        modelsWait: const Duration(milliseconds: 50),
      ).timeout(const Duration(seconds: 5));
      expect(slow.agents.single.models, isEmpty, reason: 'the agents are not held back by the model list');
      backend.offeredModelsHeld!.complete();

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final said = logged().where((line) => line.contains('models of signed could not be listed')).toList();
      expect(said, hasLength(2));
      expect(said.first, contains('CredentialRefused'));
      expect(said.last, contains('did not answer within'));
    },
  );
}
