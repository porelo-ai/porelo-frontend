@Tags(<String>['repo'])
@TestOn('linux') // The gate runs on Linux and the API stand-in uses bash and jq.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final workflow = loadYaml(File('.github/workflows/windows.yml').readAsStringSync()) as YamlMap;
  final jobs = workflow['jobs'] as YamlMap;
  final gate = jobs['gate'] as YamlMap;
  final steps = (gate['steps'] as YamlList).cast<YamlMap>();
  final target = steps.singleWhere((step) => step['id'] == 'target');
  const repository = 'example/frontend';
  final sha = List.filled(40, 'a').join();
  late Directory work;

  Map<String, Object?> run(int id, {String event = 'push', String head = repository, String? commit}) => {
    'id': id,
    'head_sha': commit ?? sha,
    'run_number': id + 100,
    'event': event,
    'repository': {'full_name': repository},
    'head_repository': {'full_name': head},
    'head_branch': 'main',
    'status': 'completed',
    'conclusion': 'success',
  };

  setUp(() async {
    work = Directory.systemTemp.createTempSync('windows-build-run-');
    File('${work.path}/gh').writeAsStringSync(r'''#!/bin/bash
set -euo pipefail
printf '%s\n' "$2" >> "$CALLS"
case "$2" in
  */actions/workflows/build.yml/runs\?*)
    if [ -f "$FIXTURES/api-error" ]; then echo 'HTTP 403: API access refused' >&2; exit 1; fi
    if [ -f "$FIXTURES/unfiltered" ]; then cat "$FIXTURES/unfiltered"; exit 0; fi
    jq --arg endpoint "$2" '
      if ($endpoint | contains("event=push")) then .workflow_runs |= map(select(.event == "push")) else . end
      | if ($endpoint | contains("per_page=1") and (contains("per_page=100") | not))
        then .workflow_runs |= .[:1] else . end' "$FIXTURES/runs.json" > "$FIXTURES/response.json"
    jq -r "$4" "$FIXTURES/response.json" ;;
  */actions/runs/*/jobs\?*)
    id=${2#*/actions/runs/}; id=${id%%/*}
    if [ -f "$FIXTURES/jobs-error-$id" ]; then echo 'HTTP 403: jobs access refused' >&2; exit 1; fi
    jq -r "$4" "$FIXTURES/jobs-$id.json" ;;
  *) echo "::error::unexpected API request '$2'" >&2; exit 1 ;;
esac
''');
    final mode = await Process.run('chmod', ['+x', '${work.path}/gh']);
    expect(mode.exitCode, 0, reason: '${mode.stderr}');
  });
  tearDown(() => work.deleteSync(recursive: true));

  void publication(int id, String conclusion, {int total = 1}) {
    File('${work.path}/jobs-$id.json').writeAsStringSync(
      jsonEncode({
        'total_count': total,
        'jobs': [
          {'name': 'Publish to Artifactory', 'conclusion': conclusion},
        ],
      }),
    );
  }

  Future<ProcessResult> choose(
    List<Map<String, Object?>> runs, {
    bool publishOnly = true,
    String event = 'workflow_dispatch',
    String ref = 'refs/heads/main',
  }) async {
    File('${work.path}/runs.json').writeAsStringSync(jsonEncode({'workflow_runs': runs}));
    return Process.run(
      'bash',
      ['-c', target['run'] as String],
      environment: {
        'PATH': '${work.path}:${Platform.environment['PATH']}',
        'FIXTURES': work.path,
        'CALLS': '${work.path}/calls',
        'GITHUB_REPOSITORY': repository,
        'GITHUB_SHA': sha,
        'GITHUB_REF': ref,
        'GITHUB_EVENT_NAME': event,
        'GITHUB_OUTPUT': '${work.path}/output',
        'GITHUB_STEP_SUMMARY': '${work.path}/summary',
        'PUBLISH_ONLY': '$publishOnly',
      },
    );
  }

  String output() => File('${work.path}/output').readAsStringSync();
  List<String> calls() => File('${work.path}/calls').readAsLinesSync();

  // Harm: publishing alone uses an older push instead of the newest published Build version.
  for (final event in ['push', 'workflow_dispatch']) {
    test('publishing alone accepts the newest published Build $event and keeps its run number', () async {
      publication(24, 'success');
      final result = await choose([run(24, event: event), run(23)]);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(output(), contains('ref=$sha\nrun=124\n'));
      expect(calls().first, isNot(contains('event=')));
      expect(calls().first, contains('branch=main&status=success&per_page=100'));
      expect(calls().last, contains('/runs/24/jobs?filter=latest&per_page=100'));
      expect(((jobs['windows'] as YamlMap)['env'] as YamlMap)['PORELO_BUILD_RUN'], r'${{ needs.gate.outputs.run }}');
      expect(
        (target['env'] as YamlMap)['PUBLISH_ONLY'],
        r"${{ github.event_name == 'workflow_dispatch' && inputs.publish_only && github.ref == 'refs/heads/main' }}",
      );
    });
  }

  // Harm: a fork's head branch called main, a pull request, or an unfinished run supplies code for publication.
  test('the API filter rejects foreign, pull request and unsuccessful sources before checking publication', () async {
    publication(20, 'success');
    final result = await choose([
      run(26, event: 'pull_request', head: 'fork/frontend'),
      run(25, event: 'workflow_dispatch', head: 'fork/frontend'),
      run(24, event: 'pull_request'),
      run(23, event: 'schedule'),
      {...run(22), 'status': 'in_progress'},
      {...run(21), 'conclusion': 'failure'},
      {...run(21), 'head_branch': 'topic'},
      run(20),
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(output(), contains('run=120\n'));
    expect(calls().length, 2, reason: 'only the trusted run may reach the jobs API');
    expect(calls().last, contains('/runs/20/jobs?'));
  });

  // Harm: a malformed or untrusted API selection bypasses the repository and event check in the shell.
  for (final (label, event, head, commit) in [
    ('foreign head', 'push', 'fork/frontend', sha),
    ('pull request', 'pull_request', repository, sha),
    ('unexpected event', 'schedule', repository, sha),
    ('bad commit', 'push', repository, 'not-a-commit'),
  ]) {
    test('the shell refuses a selected $label', () async {
      File('${work.path}/unfiltered').writeAsStringSync('24\t$commit\t124\t$event\t$head\tmain\tcompleted\tsuccess\n');
      final result = await choose([]);
      expect(result.exitCode, isNot(0));
      expect('${result.stdout}${result.stderr}', contains('::error::'));
      expect(File('${work.path}/output').existsSync(), isFalse);
      expect(calls().length, 1, reason: 'untrusted code must not reach the publication check');
    });
  }

  // Harm: a green dispatch that published nothing creates a Windows version with no Linux packages.
  test('a nonpublishing green dispatch is passed over for the newest run that published Linux', () async {
    publication(24, 'skipped');
    publication(23, 'success');
    final result = await choose([run(24, event: 'workflow_dispatch'), run(23, event: 'workflow_dispatch'), run(22)]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(output(), contains('run=123\n'));
    expect('${result.stdout}', contains('published no Linux packages'));
    expect(calls().length, 3);
  });

  // Harm: a nightly run or ordinary dispatch silently changes from the newest green push to a manual Build.
  for (final event in ['schedule', 'workflow_dispatch']) {
    test('$event without publishing alone still takes only the newest green push', () async {
      final result = await choose(
        [run(24, event: 'workflow_dispatch'), run(23), run(22)],
        publishOnly: false,
        event: event,
      );
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(output(), contains('run=123\n'));
      expect(calls(), [
        'repos/$repository/actions/workflows/build.yml/runs?branch=main&event=push&status=success&per_page=1',
      ]);
    });
  }

  // Harm: exhausting the bounded search silently uses an untrusted run or pretends a snapshot was found.
  test('no eligible published run fails loudly and names the one-page limit', () async {
    publication(24, 'skipped');
    final result = await choose([
      run(24, event: 'workflow_dispatch'),
      run(23, event: 'pull_request', head: 'fork/frontend'),
    ]);
    expect(result.exitCode, isNot(0));
    expect('${result.stdout}${result.stderr}', contains('::error::no eligible green Build run'));
    expect('${result.stdout}', contains('first page of at most 100 runs'));
    expect(calls().any((call) => call.contains('page=2') || call.contains('--paginate')), isFalse);
    expect(File('${work.path}/output').existsSync(), isFalse);
  });

  // Harm: a failed API request is mistaken for no publication and an older snapshot is published instead.
  for (final endpoint in ['runs', 'jobs']) {
    test('an unreadable $endpoint response fails loudly without falling back', () async {
      File('${work.path}/${endpoint == 'runs' ? 'api-error' : 'jobs-error-24'}').writeAsStringSync('');
      final result = await choose([run(24), run(23)]);
      expect(result.exitCode, isNot(0));
      expect('${result.stdout}${result.stderr}', contains('::error::'));
      expect('${result.stderr}', contains('HTTP 403:'));
      expect(File('${work.path}/output').existsSync(), isFalse);
    });
  }

  // Harm: incomplete or ambiguous job evidence is treated as proof that the matching Linux packages exist.
  for (final problem in ['overflow', 'missing', 'duplicate', 'failure']) {
    test('$problem Linux publication evidence fails loudly', () async {
      publication(24, problem == 'failure' ? 'failure' : 'success', total: problem == 'overflow' ? 101 : 1);
      if (problem == 'missing' || problem == 'duplicate') {
        File('${work.path}/jobs-24.json').writeAsStringSync(
          jsonEncode({
            'total_count': problem == 'missing' ? 0 : 2,
            'jobs': [
              for (var i = 0; i < (problem == 'missing' ? 0 : 2); i++)
                {'name': 'Publish to Artifactory', 'conclusion': 'success'},
            ],
          }),
        );
      }
      final result = await choose([run(24), run(23)]);
      expect(result.exitCode, isNot(0));
      expect('${result.stdout}${result.stderr}', contains('::error::'));
      expect(File('${work.path}/output').existsSync(), isFalse);
    });
  }

  // Harm: a main-only option changes release tags or turns a branch trial into a publication.
  for (final (ref, channel, trial, publish) in [
    ('refs/tags/v1.2.3', 'releases', false, true),
    ('refs/heads/topic', 'snapshots', true, false),
  ]) {
    test('$ref keeps its release or trial behavior without reading Build runs', () async {
      final result = await choose([], ref: ref);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(output(), contains('ref=$sha\nrun=\ntrial=$trial\nchannel=$channel\npublish=$publish\n'));
      expect(File('${work.path}/calls').existsSync(), isFalse);
    });
  }
}
