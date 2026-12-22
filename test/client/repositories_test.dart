// Linux only: it stands the mock daemon on a unix socket, and on GitHub's Windows runner a test
// through it hung where no timeout could end it.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/egress.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// A project names its repositories, and a start names the one it is in — sent only
/// when named, so a daemon older than repositories per project never meets a parameter it does not know.
void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });

  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  Future<Map<String, dynamic>> started({String? repository}) async {
    Map<String, dynamic>? asked;
    daemon.stream('Start', (parameters) {
      asked = parameters;
      return Stream.fromIterable(<Map<String, dynamic>>[
        <String, dynamic>{'container': 'porelo-demo-shell-1', 'exitCode': 0},
      ]);
    });
    await (await connect()).start(project: 'project.yml', repository: repository).toList();
    return asked!;
  }

  test('a start in a repository names it', () async {
    expect((await started(repository: 'payments-api'))['repository'], 'payments-api');
  });

  test('a start with no repository sends none at all', () async {
    expect((await started()).containsKey('repository'), isFalse);
  });

  test("a project's repositories are read in the order given, its own first", () async {
    daemon.method(
      'Projects',
      (_) => said(contract.ProjectsAnswer.fromJson, <String, dynamic>{
        'projects': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'checkout',
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'checkout', 'own': true},
              <String, dynamic>{'name': 'payments-api'},
            ],
          },
          <String, dynamic>{'name': 'bare'},
        ],
      }).toJson(),
    );

    final projects = await (await connect()).projects();

    expect(projects.first.repositories, <String>['checkout', 'payments-api']);
    expect(projects.last.repositories, isEmpty, reason: 'a project with no repository says none');
  });

  test('repositories answered as objects are read, the own one first', () async {
    daemon.method(
      'Projects',
      (_) => said(contract.ProjectsAnswer.fromJson, <String, dynamic>{
        'projects': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'checkout',
            'pending': 3,
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'payments-api',
                'own': false,
                'upstream': 'git@example.org:payments-api.git',
                'mirror': '/srv/checkout/.porelo/repositories/payments-api',
                'pending': 2,
                'behind': 4,
                'behindMeasured': '2026-09-18T22:00:00Z',
                'behindReason': 'MEASURED',
              },
              <String, dynamic>{'name': 'checkout', 'own': true, 'pending': 1},
            ],
          },
        ],
      }).toJson(),
    );

    final project = (await (await connect()).projects()).single;

    expect(project.repositories, <String>['checkout', 'payments-api']);
    final other = project.repositoryStates.last;
    expect(other.own, isFalse);
    expect(other.pending, 2);
    expect(other.behind, 4);
    expect(other.behindReason, 'MEASURED');
    expect(other.upstream, 'git@example.org:payments-api.git');
  });

  // An agent started for the wrong repository, or a one-click start offered from a daemon that never said.
  test("a repository's agent is read as named, as none, and as not said by an older daemon", () async {
    daemon.method(
      'Projects',
      (_) => said(contract.ProjectsAnswer.fromJson, <String, dynamic>{
        'projects': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'checkout',
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'checkout', 'own': true},
              <String, dynamic>{
                'name': 'payments-api',
                'agent': 'pi',
                'nickname': 'Payments',
                'goesBy': 'Agent Payments',
              },
              <String, dynamic>{'name': 'docs', 'agent': '', 'goesBy': 'Agent docs'},
            ],
          },
          <String, dynamic>{
            'name': 'older',
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'older', 'own': true},
              <String, dynamic>{'name': 'api'},
            ],
          },
        ],
      }).toJson(),
    );

    final projects = await (await connect()).projects();

    final named = projects.first.repositoryStates.firstWhere((each) => each.name == 'payments-api');
    expect(named.agent, 'pi', reason: 'the agent its project file names');
    expect(named.nickname, 'Payments');
    expect(named.goesBy, 'Agent Payments', reason: 'the name the machine composes, shown verbatim');
    expect(projects.first.repositoryStates.firstWhere((each) => each.name == 'docs').agent, '', reason: 'none named');
  });

  // An older daemon, or one that has no answer yet, read as nothing ahead, nothing running, or carried.
  test("a repository's carry, central state and work are read as said, and as not said by an older daemon", () async {
    daemon.method(
      'Projects',
      (_) => said(contract.ProjectsAnswer.fromJson, <String, dynamic>{
        'projects': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'checkout',
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'checkout', 'own': true},
              <String, dynamic>{
                'name': 'payments-api',
                'carriedHere': true,
                'tasks': 2,
                'running': 1,
                'ahead': 3,
                'aheadMeasured': '2026-11-09T08:00:00Z',
                'central': 'ahead',
              },
              <String, dynamic>{
                'name': 'docs',
                'carriedHere': false,
                'tasks': 0,
                'running': 0,
                'central': 'cannot-say',
                'centralWhy': 'no-read-key',
              },
              <String, dynamic>{'name': 'odd', 'tasks': -1, 'running': -1, 'ahead': -1},
            ],
          },
          <String, dynamic>{
            'name': 'older',
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'older', 'own': true},
              <String, dynamic>{'name': 'api'},
            ],
          },
        ],
      }).toJson(),
    );

    final projects = await (await connect()).projects();
    Repository of(String name) => projects.first.repositoryStates.firstWhere((each) => each.name == name);

    final payments = of('payments-api');
    expect(payments.carriedHere, isTrue);
    expect((payments.tasks, payments.running), (2, 1));
    expect((payments.ahead, payments.aheadMeasured, payments.central), (3, '2026-11-09T08:00:00Z', 'ahead'));
    final docs = of('docs');
    expect(docs.carriedHere, isFalse, reason: 'not carried, which is not "not said"');
    expect((docs.tasks, docs.running), (0, 0), reason: 'none, as said');
    expect((docs.central, docs.centralWhy, docs.ahead), ('cannot-say', 'no-read-key', null));
    final odd = of('odd');
    expect(
      [odd.tasks, odd.running, odd.ahead],
      everyElement(isNull),
      reason: 'a count below none is not said, never 0',
    );
    for (final older in projects.last.repositoryStates) {
      expect(
        [older.carriedHere, older.ahead, older.aheadMeasured, older.central],
        everyElement(isNull),
        reason: 'a daemon older than the fields says nothing, which is not none, 0 or up to date',
      );
    }
    for (final wrong in <Map<String, dynamic>>[
      {'tasks': '2'},
      {'ahead': 'many'},
      {'carriedHere': 'yes'},
    ]) {
      expect(() => said(contract.Repository.fromJson, wrong), throwsA(isA<BrokenAnswer>()), reason: '$wrong');
    }
  });

  group('each repository has a gate of its own', () {
    Future<Map<String, String?>> asked({String? repository}) async {
      final names = <String, String?>{};
      Map<String, dynamic> answer(String method, Map<String, dynamic> parameters) {
        names[method] = parameters['repository'] as String?;
        if (!parameters.containsKey('repository')) names[method] = 'none sent';
        return switch (method) {
          'Pending' => said(contract.PendingAnswer.fromJson).toJson(),
          'Review' => said(contract.ReviewAnswer.fromJson).toJson(),
          'Approve' => said(contract.ApproveAnswer.fromJson).toJson(),
          _ => said(contract.RejectAnswer.fromJson).toJson(),
        };
      }

      for (final method in <String>['Pending', 'Review', 'Approve', 'Reject']) {
        daemon.method(method, (parameters) => answer(method, parameters));
      }
      final client = await connect();
      await client.gate('project.yml', repository: repository);
      await client.review('project.yml', 'migrate', repository: repository);
      await client.approve('project.yml', 'migrate', 'fix', repository: repository);
      await client.reject('project.yml', 'migrate', reviewed: 'c0ffee', repository: repository);
      return names;
    }

    test('asking about one names it, in every gate call', () async {
      expect((await asked(repository: 'payments-api')).values, everyElement('payments-api'));
    });

    test('asking about none sends none, which an older Porelo can take', () async {
      expect((await asked()).values, everyElement('none sent'));
    });
  });

  group("a repository's egress is asked and written with its name", () {
    Future<Map<String, String?>> asked({String? repository}) async {
      final names = <String, String?>{};
      for (final method in <String>['Egress', 'SetEgress']) {
        daemon.method(method, (parameters) {
          names[method] = parameters.containsKey('repository') ? parameters['repository'] as String? : 'none sent';
          return method == 'Egress'
              ? said(contract.EgressAnswer.fromJson).toJson()
              : said(contract.SetEgressAnswer.fromJson).toJson();
        });
      }
      final client = await connect();
      await client.egress('checkout', repository: repository);
      await client.setEgress('checkout', addSets: <String>['containers'], dryRun: true, repository: repository);
      return names;
    }

    test('named where one is chosen', () async {
      expect((await asked(repository: 'payments-api')).values, everyElement('payments-api'));
    });

    test('none sent for the project itself, which an older Porelo can take', () async {
      expect((await asked()).values, everyElement('none sent'));
    });
  });

  test("a repository's limits are read with where each key came from", () async {
    daemon.method(
      'Projects',
      (_) => said(contract.ProjectsAnswer.fromJson, <String, dynamic>{
        'projects': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'checkout',
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'payments-api',
                'limits': <String, dynamic>{
                  'memory': '4g',
                  'cpus': '',
                  'pids': 512,
                  'memoryFrom': 'repository',
                  'cpusFrom': 'project',
                  'pidsFrom': 'project',
                },
              },
            ],
          },
        ],
      }).toJson(),
    );

    final repositories = (await (await connect()).projects()).single.repositoryStates;

    final limits = repositories.first.limits!;
    expect(limits.words, 'memory 4g (its own) · cpus no limit · processes 512');
  });

  test('only a project with a file here is acted on', () async {
    daemon.method(
      'Projects',
      (_) => said(contract.ProjectsAnswer.fromJson, <String, dynamic>{
        'projects': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'left-behind', 'file': ''},
          <String, dynamic>{'name': 'here', 'file': '/srv/here/project.yml'},
        ],
      }).toJson(),
    );

    final projects = await (await connect()).projects();

    expect(projects.first.canBeActedOn, isFalse, reason: 'known only from what was left behind');
    expect(projects.last.canBeActedOn, isTrue);
  });
}
