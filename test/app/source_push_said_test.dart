import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/builds.dart';
import 'package:porelo_frontend/src/app/sources_said.dart';

import '../support/said.dart' as answers;

const _commit = '0123456789abcdef0123456789abcdef01234567';

SourcePush _push(String state, {String directory = 'libs/core', String detail = '', String? commit}) => SourcePush(
  directory: directory,
  state: state,
  branch: 'porelo/fix',
  commit: commit ?? (state == 'pushed' ? _commit : ''),
  at: state == 'pushed' ? '2026-01-02T03:04:05Z' : '',
  detail: detail,
);

Map<String, dynamic> _source({String directory = 'libs/core', Object? push, Object? builds, String? problem}) =>
    <String, dynamic>{
      'directory': directory,
      'address': 'https://forge.example.org/acme/core.git',
      'branch': 'porelo/fix',
      'push': ?push,
      'builds': builds ?? <dynamic>[],
      'buildReader': 'forgejo',
      'buildProblem': problem ?? '',
    };

Map<String, dynamic> _pushed(String state) => <String, dynamic>{
  'directory': 'libs/core',
  'state': state,
  'commit': state == 'pushed' ? _commit : '',
};

Task _task(List<dynamic>? sources, {String securityClass = 'online', String? built, int waiting = 0}) => Task.from(
  answers.said(contract.Task.fromJson, <String, dynamic>{
    'name': 'porelo-checkout-fix',
    'securityClass': securityClass,
    'waiting': waiting,
    'sources': ?sources,
    'built': ?built,
  }),
);

void main() {
  group('each state of a push has its own words', () {
    for (final (push, words) in <(SourcePush, String)>[
      (_push('pushed'), 'pushed to porelo/fix, 0123456789ab, 2026-01-02T03:04:05Z'),
      (_push('pushed', commit: ''), 'not taken as pushed'),
      (_push('unchanged'), 'the task changed nothing there, so it has no branch'),
      (_push('refused', detail: 'no write access'), 'refused, nothing went: no write access'),
      (_push('refused'), 'refused, nothing went: the machine did not say why'),
      (_push('uncertain'), 'may or may not have arrived'),
      (_push('queued'), 'the machine says: queued'),
      (_push(''), 'the machine did not say what became of it'),
    ]) {
      test('"${push.state}" ${push.commit.isEmpty ? 'without a commit' : ''} says $words', () {
        expect(SourcesSaid.said(push), contains(words));
      });
    }
  });

  // Harm: a refusal's words forge a line, hide text or carry a token.
  test('a detail is cleaned, written out on one line and cut', () {
    final rlo = String.fromCharCode(0x202E);
    final said = SourcesSaid.said(
      _push('refused', detail: "a\nb $rlo'https://tok:s3cret@f.example.org/x' ${'y' * 400}"),
    );
    expect(said, contains(r'a\nb \u{202e}'));
    expect(said, allOf(isNot(contains('s3cret')), isNot(contains('\n')), endsWith('… cut')));
  });

  test('work waiting at the gate leads, and the push before it is only the last release', () {
    final task = _task([_source(push: _pushed('pushed'))], securityClass: 'guarded', waiting: 1);
    final lines = SourcesSaid.standing(task, task.sources!.single);
    expect(lines.first, 'Waits for review');
    expect(lines[1], startsWith('Last release: pushed'));
  });

  test('a right to push that could not be checked is said until a push exists', () {
    final before = _task([_source()..['pushChecked'] = false]);
    expect(SourcesSaid.standing(before, before.sources!.single).join(), contains('could not be checked'));
    final after = _task([_source(push: _pushed('pushed'))..['pushChecked'] = false]);
    expect(SourcesSaid.standing(after, after.sources!.single).join(), isNot(contains('could not be checked')));
  });

  test('a directory named by nothing is still headed', () {
    expect(SourcesSaid.heading('.', 1), 'Repository 2, no directory named');
    expect(SourcesSaid.heading(' ', 0), 'Repository 1, no directory named');
  });

  group('the headline over several repositories', () {
    BuildLine? tile(String? built, {String state = 'pushed', String securityClass = 'online'}) => BuildsSaid.onTheTile(
      _task(
        [_source(push: _pushed(state))],
        built: built,
        securityClass: securityClass,
      ),
    );

    test("is the machine's own word, and nothing said is no pass", () {
      expect(tile('success')!.look, BuildLook.passed);
      expect(tile('pending')!.look, BuildLook.running);
      expect(tile('failure')!.look, BuildLook.failed);
      expect((tile(null)!.look, tile(null)!.headline), (BuildLook.none, 'Builds not said'));
      expect((tile('partly')!.look, tile('partly')!.headline), (BuildLook.none, 'Builds: partly'));
    });

    for (final state in <String>['refused', 'uncertain', 'queued', '']) {
      test('never says passed while a last push is "$state"', () {
        expect(tile('success', state: state)!.look, BuildLook.none);
        expect(tile('success', state: state)!.detail, contains('libs/core'));
      });
    }

    // Harm: the tile says every repository passed while one never got the work.
    test('never says passed while a repository was never released', () {
      final line = BuildsSaid.onTheTile(
        _task([_source(push: _pushed('pushed')), _source(directory: 'vendor/deep/lib')], built: 'success'),
      )!;
      expect((line.look, line.headline), (BuildLook.none, 'Not every repository got the work'));
      expect(line.detail, contains('not known to hold the work: vendor/deep/lib'));
    });

    // Harm: the tile says every repository passed while nobody could read the build of one, which the machine's word
    // leaves out.
    test('never says passed while the builds of a pushed repository could not be read', () {
      BuildLine line(String built, {String state = 'pushed'}) => BuildsSaid.onTheTile(
        _task([
          _source(push: _pushed('pushed')),
          _source(directory: 'vendor/deep/lib', push: _pushed(state), problem: 'not reachable'),
        ], built: built),
      )!;
      expect((line('success').look, line('success').headline), (BuildLook.none, 'Not every build could be read'));
      expect(line('success').detail, contains('builds not read: vendor/deep/lib'));
      expect(line('failure').look, BuildLook.failed);
      expect(line('success', state: 'unchanged').look, BuildLook.passed, reason: 'it has no build to read');
    });

    test('is not there outside an online project', () {
      expect(tile('success', securityClass: 'guarded'), isNull);
      expect(tile('success', securityClass: ''), isNull);
    });

    test('a list that cannot be read is refused with its whole row, and no build is said in its place', () {
      expect(() => _task(['x'], built: 'success'), throwsA(isA<contract.BrokenAnswer>()));
    });
  });

  group("one repository's own builds", () {
    List<String> lines(Map<String, dynamic> source, {String securityClass = 'online'}) {
      final task = _task([source], securityClass: securityClass);
      return BuildsSaid.ofASource(task, task.sources!.single);
    }

    test('wait for a first build only once it was pushed', () {
      expect(lines(_source(push: _pushed('pushed'))), <String>['no build read yet; read from forgejo']);
      expect(lines(_source(push: _pushed('refused'))), isEmpty);
    });

    test('are refused with their whole row where the list cannot be read', () {
      expect(() => lines(_source(builds: <dynamic>['x'])), throwsA(isA<contract.BrokenAnswer>()));
    });

    test('are not shown outside an online project, whatever the machine sends', () {
      final built = <dynamic>[
        <String, dynamic>{'commit': _commit, 'verdict': 'success'},
      ];
      expect(
        lines(
          _source(builds: built, problem: 'x'),
          securityClass: 'guarded',
        ),
        isEmpty,
      );
    });
  });

  // Harm: a job's name forges a line that reads as another job that passed.
  test('no word of a build forges a line, on a task of one repository too', () {
    const evil = 'x\n  deploy: success';
    final task = Task.from(
      answers.said(contract.Task.fromJson, const <String, dynamic>{
        'name': 'porelo-checkout-fix',
        'buildReader': 'r$evil',
        'builds': <dynamic>[
          <String, dynamic>{
            'commit': 'c$evil',
            'verdict': 'v$evil',
            'since': 's$evil',
            'detail': 'd$evil',
            'jobs': <dynamic>[
              <String, dynamic>{'name': 'j$evil', 'result': 'r$evil', 'log': 'l$evil'},
            ],
            'runs': <dynamic>[
              <String, dynamic>{'name': 'n$evil', 'result': 'q$evil'},
            ],
          },
        ],
      }),
    );
    expect(BuildsSaid.inTheDetail(task), hasLength(2));
    expect(BuildsSaid.inTheDetail(task).join(), isNot(contains('\n')));
    final tile = BuildsSaid.onTheTile(task)!;
    expect('${tile.headline}${tile.detail}', isNot(contains('\n')));
    expect(tile.workflows.map((each) => '${each.name}${each.words}').join(), isNot(contains('\n')));
    final broken = Task.from(
      answers.said(contract.Task.fromJson, const <String, dynamic>{'buildReader': 'r', 'buildProblem': evil}),
    );
    expect(BuildsSaid.inTheDetail(broken).single, isNot(contains('\n')));
    expect(BuildsSaid.onTheTile(broken)!.detail, isNot(contains('\n')));
  });
}
