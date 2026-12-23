import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/said.dart';

/// What a run's row says of its place, and of whose work it is, read from the machine's task record.
void main() {
  Task task(String name, {Object? workspace, Object? place, int? pullRequestNumber}) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      'name': 'porelo-walk_$name',
      'task': name,
      'project': 'walk',
      'running': true,
      'mode': 'UNATTENDED',
      'workspace': ?workspace,
      'place': ?place,
      'pullRequestNumber': ?pullRequestNumber,
    }),
  );

  Future<void> onTheWork(WidgetTester tester, List<Task> tasks) async {
    await World.startBackend(tasks);
    await World.startApp(tester);
    await toThePlace(tester, 'work');
    await World.settle(tester);
  }

  Finder run(String words) => find.descendant(
    of: workRows(),
    matching: find.byWidgetPredicate(
      (widget) => widget is Text && widget.key == const Key('tile-run') && widget.data == words,
    ),
  );

  // Harm: a person cannot tell which run reads which pull request, and decides or stops the wrong one.
  testWidgets("a task reading another task's work and one on its own each say their place on the row", (tester) async {
    await onTheWork(tester, [
      task(
        'reviewer',
        workspace: 'foreign',
        place: {'pullRequest': 'https://forge.example.org/owner/repo/pulls/17'},
        pullRequestNumber: 17,
      ),
      task(
        'author',
        workspace: 'own',
        place: {
          'gatePush': {'name': 'author'},
        },
      ),
    ]);
    expect(run("reading another task's work at pull request owner/repo#17"), findsOneWidget);
    expect(run('at the gate push author'), findsOneWidget);
  });

  // Harm: a place made up where the machine said none is believed.
  testWidgets('a task the machine names no place for says none', (tester) async {
    await onTheWork(tester, [task('plain')]);
    expect(find.byKey(const Key('tile-run')), findsNothing);
  });

  group('the place as the machine says it', () {
    // Harm: a pull request is named by another one's repository or number, and the wrong one is judged.
    test('a pull request is named by the number the machine says, whatever its forge, else by its address', () {
      String? words(String address, [int? number]) => RunPlace.from(
        said(contract.Place.fromJson, <String, dynamic>{'pullRequest': address}),
        number: number,
      )?.words;
      expect(words('https://forge.example.org/acme/web/pulls/12', 12), 'pull request acme/web#12');
      expect(words('https://forge.example.org/acme/team/web/-/merge_requests/12', 12), 'pull request acme/team/web#12');
      for (final (address, number) in <(String, int?)>[
        ('https://forge.example.org/acme/web/pull/12', null),
        ('https://forge.example.org/acme/web/pull/12', 13),
        ('https://forge.example.org/web/pull/12', 12),
      ]) {
        expect(words(address, number), 'pull request $address');
      }
    });

    // Harm: a place in a shape not understood is shown as some other place.
    test('a place with none or several parts set is not read', () {
      expect(RunPlace.from(said(contract.Place.fromJson, <String, dynamic>{})), isNull);
      expect(
        RunPlace.from(
          said(contract.Place.fromJson, <String, dynamic>{
            'pullRequest': 'https://github.com/owner/repo/pull/3',
            'ownPullRequest': true,
          }),
        ),
        isNull,
      );
      expect(
        () => task('odd', workspace: 'foreign', place: {'gatePush': 'not a record'}),
        throwsA(isA<contract.BrokenAnswer>()),
      );
    });

    // Harm: a kind of workspace a newer machine adds is dropped or crashes the row instead of being kept.
    test('an unknown kind of workspace is kept as the machine says it', () {
      expect(task('x', workspace: 'shared').workspace, 'shared');
      expect(() => task('x', workspace: 7), throwsA(isA<contract.BrokenAnswer>()));
    });
  });
}
