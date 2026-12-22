import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/builds.dart';

import '../support/said.dart';

/// Holds what a task's builds say to the answer the machine gives, field by field.
void main() {
  Map<String, dynamic> aTask(Map<String, dynamic> builds) => <String, dynamic>{
    'name': 'porelo-shop-1',
    'project': 'shop',
    'securityClass': 'online',
    'state': 'Up 2 minutes',
    'running': true,
    'helpers': 2,
    ...builds,
  };

  test('a task whose builds nothing follows has none, and no line on the tile', () {
    final task = Task.from(said(contract.Task.fromJson, aTask(const {})));

    expect(task.builds, isEmpty);
    expect(task.buildReader, isEmpty);
    expect(task.buildProblem, isEmpty);
    expect(BuildsSaid.onTheTile(task), isNull);
  });

  test('a failed build reads every job, with the log only where one was delivered', () {
    final task = Task.from(
      said(
        contract.Task.fromJson,
        aTask(<String, dynamic>{
          'buildReader': 'github',
          'buildProblem': '',
          'builds': <Map<String, dynamic>>[
            <String, dynamic>{
              'commit': '7e066aa5635c0011223344556677889900aabbcc',
              'verdict': 'failure',
              'since': '2026-10-06T12:58:00Z',
              'detail': '',
              'jobs': <Map<String, dynamic>>[
                <String, dynamic>{'name': 'Build / unit tests', 'result': 'failure', 'log': 'build-7e066aa5635c-1.log'},
                <String, dynamic>{'name': 'Build / lint', 'result': 'success', 'log': ''},
              ],
            },
          ],
        }),
      ),
    );

    expect(task.builds!.single.jobs.map((job) => job.result), ['failure', 'success']);
    final line = BuildsSaid.onTheTile(task, now: DateTime.utc(2026, 10, 6, 13, 0))!;
    expect(line.look, BuildLook.failed);
    expect(line.headline, 'Build failed');
    expect(line.detail, '7e066aa5635c · 2 jobs, 1 failed · 2 min ago');
    expect(BuildsSaid.inTheDetail(task), <String>[
      '7e066aa5635c: failure, 2 jobs, 1 failed, since 2026-10-06T12:58:00Z',
      '  Build / unit tests: failure, log in /porelo/files/build-7e066aa5635c-1.log',
      '  Build / lint: success, no log here',
    ]);
  });

  Task built(Build build) => Task(
    name: 'porelo-shop-1',
    project: 'shop',
    securityClass: 'online',
    state: 'Up 2 minutes',
    running: true,
    helpers: 2,
    buildReader: 'github',
    buildProblem: '',
    builds: <Build>[build],
  );

  Task withBuild(String verdict, {String detail = '', String since = ''}) => built(
    Build(commit: '0123456789abcdef', verdict: verdict, since: since, detail: detail, runs: const <BuildRun>[]),
  );

  test('the tile says passed, failed or running in a word, and anything else as it comes, grey', () {
    BuildLine said(Task task) => BuildsSaid.onTheTile(task)!;

    expect((said(withBuild('queued')).look, said(withBuild('queued')).headline), (BuildLook.running, 'Build queued'));
    expect(
      (said(withBuild('running')).look, said(withBuild('running')).headline),
      (BuildLook.running, 'Build running'),
    );
    expect(
      (said(withBuild('cancelled')).look, said(withBuild('cancelled')).headline),
      (BuildLook.none, 'Build cancelled'),
    );
    expect(said(withBuild('unknown', detail: 'the vault is shut')).detail, '0123456789ab · the vault is shut');
    expect(said(withBuild('')).headline, 'Build: no verdict given');
  });

  // Harm: a push the forge will never build reads as a verdict still to come, and the person waits for a build.
  test('a push that will not be built reads so, grey, never as running, passed or failed', () {
    final none = BuildsSaid.onTheTile(withBuild('none'))!;
    expect((none.look, none.headline), (BuildLook.none, 'No build for this push'));
  });

  test('before any build, and when the reader does not work, the tile is grey and says why', () {
    final none = Task.from(
      said(
        contract.Task.fromJson,
        aTask(const <String, dynamic>{'buildReader': 'github', 'buildProblem': '', 'builds': <Object>[]}),
      ),
    );
    final broken = Task.from(
      said(
        contract.Task.fromJson,
        aTask(const <String, dynamic>{'buildReader': 'github', 'buildProblem': 'not installed'}),
      ),
    );

    expect(
      (BuildsSaid.onTheTile(none)!.look, BuildsSaid.onTheTile(none)!.headline, BuildsSaid.onTheTile(none)!.detail),
      (BuildLook.none, 'No build yet', 'no push yet; its builds are read from github'),
    );
    expect(
      (BuildsSaid.onTheTile(broken)!.headline, BuildsSaid.onTheTile(broken)!.detail),
      ('Builds not followed', 'not installed'),
    );
  });

  test('the age is said only when the machine gave a time it can read', () {
    final now = DateTime.utc(2026, 10, 6, 13, 0);
    expect(
      BuildsSaid.onTheTile(withBuild('success', since: '2026-10-06T12:59:40Z'), now: now)!.detail,
      '0123456789ab · just now',
    );
    expect(
      BuildsSaid.onTheTile(withBuild('success', since: '2026-10-06T10:00:00Z'), now: now)!.detail,
      '0123456789ab · 3 h ago',
    );
    expect(BuildsSaid.onTheTile(withBuild('success', since: 'yesterday'), now: now)!.detail, '0123456789ab');
  });

  test('each workflow takes its own verdict from its run', () {
    final build = Build(
      commit: '0123456789abcdef',
      verdict: 'failure',
      runs: const <BuildRun>[
        BuildRun(name: 'Build', result: 'success'),
        BuildRun(name: 'Acceptance', result: 'in_progress'),
        BuildRun(name: 'Shared rules check', result: 'failure'),
        BuildRun(name: 'Nightly', result: 'skipped'),
        BuildRun(name: 'Docs', result: 'cancelled'),
      ],
    );

    expect(
      <(String, BuildLook, String)>[
        for (final line in BuildsSaid.workflowsOf(build)) (line.name, line.look, line.words),
      ],
      <(String, BuildLook, String)>[
        ('Build', BuildLook.passed, 'passed'),
        ('Acceptance', BuildLook.running, 'running'),
        ('Shared rules check', BuildLook.failed, 'failed'),
        ('Nightly', BuildLook.none, 'skipped'),
        ('Docs', BuildLook.none, 'cancelled'),
      ],
    );
  });

  test('a success over a workflow that did not pass is never said to be a passed build', () {
    Task over(List<BuildRun> runs) => built(Build(commit: '0123456789abcdef', verdict: 'success', runs: runs));

    final cancelled = BuildsSaid.onTheTile(
      over(const <BuildRun>[BuildRun(name: 'Build', result: 'success'), BuildRun(name: 'Docs', result: 'cancelled')]),
    )!;
    expect((cancelled.look, cancelled.headline), (BuildLook.none, 'Not every workflow passed'));
    final both = BuildsSaid.onTheTile(
      over(const <BuildRun>[
        BuildRun(name: 'Build', result: 'success'),
        BuildRun(name: 'Shared rules check', result: 'success'),
      ]),
    )!;
    expect((both.look, both.headline), (BuildLook.passed, 'Every workflow passed'));
    final skipped = BuildsSaid.onTheTile(over(const <BuildRun>[BuildRun(name: 'Nightly', result: 'skipped')]))!;
    expect((skipped.look, skipped.headline), (BuildLook.none, 'No workflow ran'));
  });

  test('a workflow that timed out or could not start is failed and named, whatever the verdict', () {
    Task over(String verdict, List<BuildRun> runs) =>
        built(Build(commit: '0123456789abcdef', verdict: verdict, runs: runs));

    final timedOut = BuildsSaid.onTheTile(
      over('success', const <BuildRun>[
        BuildRun(name: 'Build', result: 'timed_out'),
        BuildRun(name: 'Shared rules check', result: 'success'),
      ]),
    )!;
    expect((timedOut.look, timedOut.headline), (BuildLook.failed, 'Build failed'));
    final notStarted = BuildsSaid.onTheTile(
      over('cancelled', const <BuildRun>[BuildRun(name: 'Acceptance', result: 'startup_failure')]),
    )!;
    expect((notStarted.look, notStarted.headline), (BuildLook.failed, 'Acceptance failed'));
  });

  test('a workflow the forge left unnamed is said so, never as a blank', () {
    final build = Build(
      commit: '0123456789abcdef',
      verdict: 'success',
      runs: const <BuildRun>[BuildRun(name: '', result: 'success')],
    );

    expect(BuildsSaid.workflowsOf(build).map((line) => line.name), <String>['unnamed workflow']);
  });

  group('the runs the machine lists for a commit', () {
    Task withRuns(String verdict, Object? runs, {List<BuildJob> jobs = const <BuildJob>[]}) => Task.from(
      said(
        contract.Task.fromJson,
        aTask(<String, dynamic>{
          'buildReader': 'github',
          'buildProblem': '',
          'builds': <Map<String, dynamic>>[
            <String, dynamic>{
              'commit': '0123456789abcdef',
              'verdict': verdict,
              'jobs': <Map<String, dynamic>>[
                for (final job in jobs) <String, dynamic>{'name': job.name, 'result': job.result},
              ],
              'runs': ?runs,
            },
          ],
        }),
      ),
    );

    Map<String, dynamic> run(String name, String result) => <String, dynamic>{'name': name, 'result': result};

    // The harm: a parser that throws on what it does not know takes the whole task list with it,
    // and one that drops a run leaves the failed one out of the verdict.
    test('runs are read field by field, and without them, or with an entry that is no run, nothing is read', () {
      for (final wrong in <Object?>[
        'no list',
        <Object?>[run('Build', 'success'), 'no run'],
        <Object?>[
          <String, dynamic>{'name': 7, 'result': 'success'},
        ],
      ]) {
        expect(() => withRuns('success', wrong), throwsA(isA<BrokenAnswer>()), reason: '$wrong');
      }
      expect(
        () => contract.Build.fromJson(said(contract.Build.fromJson).toJson()..remove('runs')),
        throwsA(isA<BrokenAnswer>()),
      );
      final read = withRuns('success', <Object?>[
        <String, dynamic>{...run('Build', 'in_progress'), 'attempt': 2},
      ]).builds!.single.runs.single;
      expect((read.name, read.result), ('Build', 'in_progress'));
    });

    // The harm: the jobs the forge listed so far all passed, and the workflow that failed after
    // them is not in them, so the tile says passed.
    test('a failed run is named as failed, whatever the jobs and the verdict say', () {
      final said = BuildsSaid.onTheTile(
        withRuns(
          'success',
          <Object?>[run('Build', 'success'), run('Acceptance', 'failure')],
          jobs: const <BuildJob>[BuildJob(name: 'Build / unit tests', result: 'success')],
        ),
      )!;

      expect((said.look, said.headline), (BuildLook.failed, 'Acceptance failed'));
      expect(said.workflows.map((line) => (line.name, line.look)), <(String, BuildLook)>[
        ('Build', BuildLook.passed),
        ('Acceptance', BuildLook.failed),
      ]);
    });

    // The harm: a workflow still queued or running is not in the jobs yet, and the tile says passed
    // before it has ended.
    test('a run not finished keeps the tile from saying passed', () {
      for (final unfinished in <String>['queued', 'in_progress']) {
        final said = BuildsSaid.onTheTile(
          withRuns(
            'success',
            <Object?>[run('Build', 'success'), run('Acceptance', unfinished)],
            jobs: const <BuildJob>[BuildJob(name: 'Build / unit tests', result: 'success')],
          ),
        )!;

        expect(said.look, isNot(BuildLook.passed), reason: unfinished);
        expect(said.workflows.last.look, BuildLook.running, reason: unfinished);
      }
    });

    // The harm: a result this interface does not know, or none, is counted as a pass.
    test('a result not known here is shown as the forge says it, and is no pass', () {
      final said = BuildsSaid.onTheTile(
        withRuns('success', <Object?>[run('Build', 'success'), run('Deploy', 'action_required'), run('Docs', '')]),
      )!;

      expect(said.look, isNot(BuildLook.passed));
      expect(said.workflows.map((line) => line.words), <String>['passed', 'action_required', 'no result given']);
    });

    // The harm: a commit no workflow ran on is said to have passed.
    test('runs listed and empty say no workflow ran, never passed', () {
      final said = BuildsSaid.onTheTile(withRuns('success', const <Object?>[]))!;

      expect((said.look, said.headline), (BuildLook.none, 'No workflow ran'));
      expect(said.workflows, isEmpty);
    });

    // The harm: a reading that failed, or one not yet made, reads as a commit no workflow ran on.
    // Harm: a push the forge will never build reads as a workflow that did not run, a verdict still to come.
    test('a push that will not be built reads so beside runs listed empty', () {
      final listed = BuildsSaid.onTheTile(withRuns('none', const <Object?>[]))!;
      expect((listed.look, listed.headline), (BuildLook.none, 'No build for this push'));
    });

    test('no runs beside a verdict that is not final keeps that verdict, never no workflow ran', () {
      final unknown = BuildsSaid.onTheTile(withRuns('unknown', const <Object?>[]))!;
      final queued = BuildsSaid.onTheTile(withRuns('queued', const <Object?>[]))!;

      expect(unknown.headline, isNot('No workflow ran'));
      expect(queued.headline, isNot('No workflow ran'));
      expect(queued.look, BuildLook.running);
    });

    test('every run passed says so, one line per run, and two runs of one name both stand', () {
      final said = BuildsSaid.onTheTile(
        withRuns('success', <Object?>[run('Build', 'success'), run('Build', 'success'), run('Docs', 'success')]),
      )!;

      expect(said.look, BuildLook.passed);
      expect(said.workflows.map((line) => line.name), <String>['Build', 'Build', 'Docs']);
    });

    // The harm: the runs all passed while the machine still says the build is running or failed.
    test('every run passed beside a verdict that is not success is no pass', () {
      for (final verdict in <String>['running', 'failure', 'unknown']) {
        final said = BuildsSaid.onTheTile(withRuns(verdict, <Object?>[run('Build', 'success')]))!;

        expect(said.look, isNot(BuildLook.passed), reason: verdict);
      }
    });
  });
}
