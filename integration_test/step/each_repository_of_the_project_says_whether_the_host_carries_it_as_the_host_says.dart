import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/rehearsal.dart';

/// Usage: each repository of the project says whether the host carries it, as the host says
Future<void> eachRepositoryOfTheProjectSaysWhetherTheHostCarriesItAsTheHostSays(WidgetTester tester) =>
    pictured(tester, () async {
      final project = await theProjectOnTheHost();
      expect(project, isNotNull, reason: 'the host lists ${Rehearsal.project}');
      // Not the project's own repository: no work starts there, and the page lists only those it can.
      final repositories = (project!['repositories'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .where((each) => each['own'] != true);
      expect(repositories, isNotEmpty, reason: 'the host names its repositories');
      for (final each in repositories) {
        final name = each['name'] as String;
        final row = find.byKey(Key('repository $name'));
        await pumpUntil(tester, () => row.evaluate().isNotEmpty, what: 'a row for $name');
        bool standsUnder(String part) =>
            find.descendant(of: find.byKey(Key(part)), matching: row).evaluate().isNotEmpty;
        final carried = each['carriedHere'];
        // Where the host does not say it, the organization's word may place it.
        if (carried is! bool) continue;
        expect(standsUnder('project-repositories'), carried, reason: '$name among the repositories here');
        expect(standsUnder('project-repositories-not-here'), !carried, reason: '$name among those not here');
      }
    });
