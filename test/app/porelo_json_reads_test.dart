// Linux only: the shell reader runs in Bash with python3.
@Tags(<String>['linux'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/remote.dart';
import '../../integration_test/support/story_play.dart';

/// Holds the integration steps' readers of porelo's JSON to failing, naming what was printed, wherever the listing is
/// not the one agreed: a renamed field, another shape or text never reads as a listing that lists nothing.
void main() {
  // A task list --json as porelo answers it, trimmed to one row.
  const taskList =
      '{"tasks": [{"name": "porelo-e2e-play_play", "task": "play", "project": "e2e-play", '
      '"state": "Up 3 minutes", "activity": "WORKING", "forgeBranch": ""}], "unrecognized": [], "startsHeld": false}';
  const projectList = '{"revision": "", "stale": false, "projects": [{"project": "e2e-play", "source": "local"}]}';

  group('listedAsJson', () {
    test('answers the entries of an array that carry every field', () {
      expect(listedAsJson('[{"name": "a", "upstream": "u"}]', const <String>['name']), <Map<String, Object?>>[
        <String, Object?>{'name': 'a', 'upstream': 'u'},
      ]);
      expect(listedAsJson('[]', const <String>['name']), isEmpty);
      expect(listedAsJson(taskList, const <String>['name', 'state'], under: 'tasks'), hasLength(1));
    });

    test('fails naming the field an entry lacks', () {
      expect(
        () => listedAsJson('[{"name": "a"}, {"upstream": "u"}]', const <String>['name']),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('"name"'))),
      );
    });

    test('fails on an object where an array was asked for, and on an array where an object was', () {
      expect(
        () => listedAsJson(taskList, const <String>['name']),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('no JSON array'))),
      );
      expect(
        () => listedAsJson('[]', const <String>['name'], under: 'tasks'),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('"tasks"'))),
      );
    });

    test('fails on text, naming what was printed', () {
      expect(
        () => listedAsJson('no agents installed', const <String>['name']),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('no agents installed'))),
      );
      expect(
        () => listedAsJson('', const <String>['name']),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('no JSON'))),
      );
    });

    test('fails on an entry that is no object', () {
      expect(() => listedAsJson('["a"]', const <String>['name']), throwsStateError);
    });
  });

  test('answeredAsJson fails naming the field the answer lacks', () {
    expect(answeredAsJson('{"forgeBranch": ""}', const <String>['forgeBranch']), <String, Object?>{'forgeBranch': ''});
    expect(
      () => answeredAsJson('{"name": "x", "state": "absent", "running": false}', const <String>['forgeBranch']),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('"forgeBranch"'))),
    );
    expect(() => answeredAsJson('[]', const <String>['forgeBranch']), throwsStateError);
  });

  test('textOf fails where the field holds no text', () {
    expect(() => textOf(<String, Object?>{'name': null}, 'name'), throwsStateError);
  });

  group('the listings of work', () {
    test('name each task, its project and each project', () {
      expect(tasksAndProjectsListed('$taskList\n---\n$projectList'), <String>[
        'porelo-e2e-play_play',
        'e2e-play',
        'e2e-play',
      ]);
      expect(workListed('$taskList\n---\n$projectList\n---\ne2e-x-backend.git\nnotes\nLEFT:e2e-api\n'), <String>[
        'porelo-e2e-play_play',
        'e2e-play',
        'e2e-play',
        'e2e-x-backend.git',
        'e2e-x',
        'notes',
        'LEFT:e2e-api',
      ]);
    });

    test('fail where a field was renamed, rather than reading nothing left', () {
      final renamed = taskList.replaceAll('"name"', '"container"');
      expect(
        () => tasksAndProjectsListed('$renamed\n---\n$projectList'),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('"name"'))),
      );
      expect(
        () => tasksAndProjectsListed('$taskList\n---\n${projectList.replaceAll('"project"', '"name"')}'),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('"project"'))),
      );
    });

    test('name a container porelo lists only as unrecognized, and fail where that list is not one of names', () {
      final unrecognized = taskList.replaceAll('"unrecognized": []', '"unrecognized": ["porelo-e2e-left_over"]');
      expect(tasksAndProjectsListed('$unrecognized\n---\n$projectList'), contains('porelo-e2e-left_over'));
      expect(
        () => tasksAndProjectsListed(
          '${taskList.replaceAll('"unrecognized": []', '"unrecognized": [{}]')}\n---\n$projectList',
        ),
        throwsStateError,
      );
      expect(
        () => tasksAndProjectsListed('${taskList.replaceAll(', "unrecognized": []', '')}\n---\n$projectList'),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('"unrecognized"'))),
      );
    });

    test('fail where porelo printed nothing, as a refused listing does', () {
      expect(() => tasksAndProjectsListed('\n---\n$projectList'), throwsStateError);
      expect(() => workListed('$taskList\n---\n$projectList'), throwsStateError);
    });

    test("the story's row reader fails where the task's state is renamed", () {
      final renamed = taskList.replaceAll('"state"', '"status"');
      expect(
        () => listedAsJson(renamed, const <String>['name', 'project', 'state'], under: 'tasks'),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('"state"'))),
      );
    });
  });

  test('the default listing names its repositories, and fails on another shape', () {
    expect(
      defaultListed('[{"name": "my-first", "upstream": "https://x/y.git", "usable": true, "claimedBy": null}]'),
      <String>['my-first'],
    );
    expect(defaultListed('[]'), isEmpty);
    expect(() => defaultListed('[{"project": "my-first", "upstream": "u", "usable": true}]'), throwsStateError);
    expect(() => defaultListed('my-first   https://x/y.git'), throwsStateError);
  });

  test('a state reads as the STATE column of porelo task list prints it', () {
    expect(printedState('Up 3 minutes'), 'Up');
    expect(printedState('Exited (143) 2 minutes ago'), 'Exited (143)');
    expect(printedState('Exited (0) Less than a second ago'), 'Exited (0)');
    expect(printedState('done'), 'done');
    expect(printedState('Restartingforeverandever 1'), 'Restartingforever…');
  });

  group('porelo_listed, the shell reader', () {
    Future<ProcessResult> listed(String printed, List<String> arguments) => Process.run(
      'bash',
      <String>['-c', '$readingPoreloJson\nporelo_listed "\$@" <<<"\$PRINTED"', 'porelo_listed', ...arguments],
      environment: <String, String>{'PRINTED': printed},
    );

    test('prints each named field, under a name or of a top-level array', () async {
      final agents = await listed('{"vault": "none", "agents": [{"name": "codex"}, {"name": "stub"}]}', const <String>[
        'agents',
        'name',
      ]);
      expect((agents.exitCode, agents.stdout), (0, 'codex\nstub\n'));
      final none = await listed('{"vault": "none", "agents": []}', const <String>['agents', 'name']);
      expect((none.exitCode, none.stdout), (0, ''));
    });

    test('prints only the entries whose field has the value asked for', () async {
      final held = await listed(
        '[{"message": "1.json", "standing": "refused-by-filter"}, {"message": "2.json", "standing": "held"}]',
        const <String>['-', 'message', 'standing', 'held'],
      );
      expect((held.exitCode, held.stdout), (0, '2.json\n'));
    });

    test('fails naming what was printed, where the listing does not read', () async {
      for (final (printed, arguments, said) in <(String, List<String>, String)>[
        ('no agents installed', const <String>['agents', 'name'], 'no agents installed'),
        ('[{"name": "codex"}]', const <String>['agents', 'name'], '"agents"'),
        ('{"agents": [{"executable": "codex"}]}', const <String>['agents', 'name'], '"name"'),
        ('[{"message": "1.json"}]', const <String>['-', 'message', 'standing', 'held'], '"standing"'),
        ('{"agents": {}}', const <String>['agents', 'name'], 'no JSON array'),
      ]) {
        final ran = await listed(printed, arguments);
        expect(ran.exitCode, isNot(0), reason: printed);
        expect(ran.stdout, isEmpty, reason: printed);
        expect(ran.stderr, contains(said), reason: printed);
      }
    });
  });
}
