// Linux only: porelo-planner is built for Linux, and its mock mode is started in a runtime directory set to mode
// 700 with chmod.
@Tags(<String>['linux'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/owned_process.dart';
import 'package:porelo_frontend/src/app/planner.dart';
import 'package:porelo_planning/porelo_planning.dart';

/// Where the planner's package puts the planner, which its user service runs.
const _installed = '/usr/libexec/porelo/planner';

/// The window against porelo-planner's mock mode, in a runtime directory of the test's own, never the person's. The
/// test starts the mock itself, as the window starts no planner on Linux, and the window finds it by its address file.
void main() {
  final planner = [
    _installed,
    for (final folder in (Platform.environment['PATH'] ?? '').split(':'))
      if (folder.startsWith('/')) '$folder/$plannerOnThePath',
  ].where((each) => File(each).existsSync()).firstOrNull;
  final skip = planner == null
      ? 'porelo-planner is neither at $_installed nor on the path, so its mock mode cannot be started'
      : null;

  late Directory runtime;
  // Null until made, so a setUpAll that fails before it leaves the tear-downs nothing to trip over.
  LocalPlanner? window;
  var repository = 'https://example.org/demo.git';

  /// Every start the window was asked for: none may be, on Linux.
  final starts = <String>[];

  Future<void> reset() async {
    // Signed as every call to the planner is: it refuses a bearer token.
    final answer = await callPlanner('POST', const ['mock', 'reset'], runtimeDirectory: runtime.path);
    expect(answer.status, HttpStatus.noContent, reason: 'the mock resets its board between cases');
  }

  setUpAll(() async {
    if (planner == null) return;
    // Under the system's temporary directory, so the mock never meets the person's own runtime directory.
    runtime = await Directory.systemTemp.createTemp('planner-e2e-');
    // Tear-downs added here run once the group is done, the last added first: the window, the mock, then its folder.
    addTearDown(() => runtime.delete(recursive: true));
    // As the system makes a runtime directory: the planner refuses one others may read.
    await Process.run('chmod', ['700', runtime.path]);
    // The mock mode, as a process the test can stop; its output is drained so it never blocks on a full pipe.
    final process = await Process.start(planner, ['--mock'], environment: {'XDG_RUNTIME_DIR': runtime.path});
    // Stopped whatever fails after this line: SIGTERM, then SIGKILL after a bound, as the window stops its own.
    addTearDown(() => stopOwnedProcess(process, grace: const Duration(seconds: 5)));
    process.stdout.drain<void>().ignore();
    process.stderr.drain<void>().ignore();
    final address = File('${runtime.path}/porelo-planner/planner.json');
    final waited = Stopwatch()..start();
    while (!address.existsSync()) {
      if (waited.elapsed > const Duration(seconds: 60)) fail('the started mock wrote no address within 60 s');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final made = window = LocalPlanner(
      projects: () => ['demo'],
      repositories: (_) => PlannerProject(repository),
      runtimeDirectory: runtime.path,
      candidates: const [],
      start: (executable, _) async {
        starts.add(executable);
        throw ProcessException(executable, const [], 'the test starts none');
      },
    );
    addTearDown(made.dispose);
    await made.reach();
    expect(made.notReached, isNull, reason: 'the window found the mock by its address');
  });

  tearDown(() {
    // Recorded rather than failed in the start itself, whose failure the window takes for a start refused.
    expect(starts, isEmpty, reason: 'the window starts no planner on Linux');
  });

  setUp(() async {
    if (planner == null) return;
    repository = 'https://example.org/demo.git';
    await reset();
  });

  // Harm: the window's planning place shows nothing, or something other than the planner's board, from the planner
  // that runs.
  test('the window reads the mock board through the planner it found', () async {
    final snapshot = await window!.providers.single.source.stories('demo');

    expect(snapshot.stories, isNotEmpty);
  }, skip: skip);

  // Harm: a card or an issue row opens nothing, another item, or an item stripped of what its screen shows, when the
  // window's planner is what serves the board.
  test('a story and one of its issues are read alone through the window\'s planner, with their details', () async {
    final source = window!.providers.single.source;

    // ST291 and B541 as the planner's mock board holds them.
    final read = await source.getStory('demo', 'ST291');
    final issues = await source.listStoryIssues('demo', 'ST291');
    final issue = await source.getIssue('demo', 'B541');

    expect(read.revision, isNotEmpty);
    expect(read.story?.id, 'ST291');
    expect(read.story?.title, 'The host run by a program of its own, built like porelo');
    expect(read.story?.priority, 'Highest');
    expect(read.story?.description, startsWith('# The host tool'));
    expect(read.story?.link, 'https://example.org/stories/ST291');

    expect(issues.reported, isTrue, reason: 'the planner lists the story\'s issues in full');
    final row = issues.issues.singleWhere((each) => each.id == 'B541');
    expect(row.state, 'Implementing');
    expect(row.link, 'https://example.org/issues/B541');

    final detail = issue.issue;
    expect(detail?.id, 'B541');
    expect(detail?.repository, 'porelo');
    expect(detail?.title, 'The host tool reads the organization and a task by its signature');
    expect(detail?.state, 'Implementing');
    expect(detail?.size, 'L');
    expect(detail?.blockedBy, ['B540']);
    expect(detail?.link, 'https://example.org/issues/B541');
    expect(issue.criteriaReported, isTrue);
    expect(issue.whatMustBeTrue, ['The work meets the story description.']);
    // No story is asserted: the planner's issue read names none, and the screen finds the issue's story on the board,
    // where ST291 lists B541.
    expect(issues.issues.map((each) => each.id), contains('B541'));
  }, skip: skip);

  // Harm: moves saved over a story that changed since it was read overwrite another window's moves.
  test('a batch saved over a story changed since it was read is refused as changed, naming it', () async {
    final source = window!.providers.single.source;
    final read = await source.stories('demo');
    final seen = read.versionsOf({'ST293'});
    expect(seen.keys, ['ST293'], reason: 'the board names the version it shows');

    await expectLater(
      source.saveMoves(
        'demo',
        const [PlanningStoryMove('ST293', 'Accepted')],
        {'ST293': seen['ST293'] == '0' * 40 ? '1' * 40 : '0' * 40},
        digest: _noPreview,
      ),
      throwsA(
        isA<PlanningRefusal>().having((refusal) => refusal.name, 'name', 'ItemChanged').having(
          (refusal) => refusal.parameters['changed'],
          'changed',
          ['ST293'],
        ),
      ),
    );
    expect((await source.stories('demo')).revision, read.revision, reason: 'a refused batch writes nothing');
  }, skip: skip);

  // Harm: a move the planner does not allow is shown saved, or shown refused without the planner's reason.
  test('a move the planner does not allow is refused with the reason the board shows beside the card', () async {
    final source = window!.providers.single.source;
    final read = await source.stories('demo');

    // The planner takes each item once in a batch; the board never sends one twice, so the call is made here.
    await expectLater(
      source.saveMoves(
        'demo',
        const [PlanningStoryMove('ST293', 'Accepted'), PlanningStoryMove('ST293', 'Idea')],
        read.versionsOf({'ST293'}),
        digest: _noPreview,
      ),
      throwsA(
        isA<PlanningRefusal>()
            .having((refusal) => refusal.name, 'name', 'MoveNotAllowed')
            .having((refusal) => refusal.parameters['item'], 'item', 'ST293')
            .having(
              (refusal) => planningFailureWords(refusal),
              'words shown',
              'Each move must name exactly one item, once.',
            ),
      ),
    );
    expect((await source.stories('demo')).revision, read.revision, reason: 'a refused batch writes nothing');
  }, skip: skip);

  // Harm: a move of a story the planner does not hold is lost silently or shown as saved.
  test('a move of a story the planner does not hold is refused as unknown, in the planner\'s words', () async {
    final source = window!.providers.single.source;

    await expectLater(
      source.saveMoves(
        'demo',
        const [PlanningStoryMove('ST9999', 'Accepted')],
        {'ST9999': '0' * 40},
        digest: _noPreview,
      ),
      throwsA(
        isA<PlanningRefusal>()
            .having((refusal) => refusal.name, 'name', 'NoSuchStory')
            .having((refusal) => planningFailureWords(refusal), 'words shown', 'There is no story ST9999.'),
      ),
    );
  }, skip: skip);

  // Harm: a refusal of the planner's is lost, turned into an empty board, or shown by its name alone.
  test('the planner refuses a project whose repository is a local path, and the refusal keeps its words', () async {
    repository = '/srv/git/demo';

    await expectLater(
      window!.providers.single.source.stories('demo'),
      throwsA(
        isA<PlanningRefusal>()
            .having((refusal) => refusal.name, 'name', 'NotACloneUrl')
            .having((refusal) => refusal.description.trim(), 'words', isNotEmpty),
      ),
    );
  }, skip: skip);
}

/// A digest of the right form that no preview answered, for a save the planner refuses before it compares one: a
/// stale revision, a batch naming an item twice, or a story it does not hold.
final _noPreview = '0' * 64;
