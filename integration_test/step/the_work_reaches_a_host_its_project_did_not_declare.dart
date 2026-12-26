import 'package:flutter_test/flutter_test.dart';

import '../support/story_play.dart';

/// The host the work reaches for: an address reserved for documentation, so nobody's. An address and no name, as porelo
/// refuses an undeclared name without asking anyone.
const undeclared = '192.0.2.1';

/// Usage: the work reaches a host its project did not declare
///
/// Reached from inside the work's container, as its agent would: porelo blocks it and asks a person, and the question
/// lapses unanswered after a minute.
Future<void> theWorkReachesAHostItsProjectDidNotDeclare(WidgetTester tester) => played(
  tester,
  '12 the work reaches $undeclared, which its project did not declare',
  () async {
    final container = Played.container ?? fail('no work was started');
    Played.reach = await startedInTheWork('exec timeout 50 bash -c "exec 3<>/dev/tcp/$undeclared/443"', user: 'agent');
    addTearDown(() => Played.reach?.kill());
    Map<String, dynamic>? work;
    await until(
      tester,
      () async {
        work = await theWork();
        return '${work?['waitingFor'] ?? ''}'.isNotEmpty;
      },
      within: const Duration(seconds: 45),
      asked: () =>
          'asked for porelo to list $container waiting for a clearance question; it listed '
          'waitingFor "${work?['waitingFor'] ?? ''}", activity ${work?['activity']}',
    );
  },
  goesOn: true,
);
