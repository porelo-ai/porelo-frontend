import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: it offers to set a planner up
Future<void> itOffersToSetAPlannerUp(WidgetTester tester) =>
    eachStep(tester, 19, 'it offers to set a planner up', () async {
      await openPlanningOf(tester, EachMachine.third);
      await pumpUntil(
        tester,
        () =>
            find.byKey(const ValueKey<String>('planning-install-planner')).evaluate().isNotEmpty ||
            find.byKey(const ValueKey<String>('planning-start-service')).evaluate().isNotEmpty,
        what: 'the offer to set a planner up on ${EachMachine.third}',
        timeout: const Duration(minutes: 2),
      );
    });
