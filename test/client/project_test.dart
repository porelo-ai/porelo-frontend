import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

/// What a project says about itself, held to the contract rather than to a screen.
///
/// `behind` is **meaningless unless `behindReason` is `MEASURED`** — the contract says so — and a
/// daemon reporting a failure may well leave the previous number in the field. Everything here is
/// about the difference between a number and a measurement.
void main() {
  Project projectWith(Map<String, dynamic> fields) => Project.from(
    said(contract.Project.fromJson, <String, dynamic>{
      'name': 'checkout',
      'securityClass': 'guarded',
      'file': '/srv/checkout/project.yml',
      'mirror': '',
      'pending': 0,
      'tasks': 0,
      'running': 0,
      ...fields,
    }),
  );

  group('the repositories work starts in', () {
    // Harm: a repository of the machine's is withheld from the person, or a start is sent where the
    // machine refuses it, because the guess at the own repository went the wrong way.
    test('states of which none is own hold no own repository, and offer every one', () {
      final project = projectWith(<String, dynamic>{
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'utils4j', 'own': false},
          <String, dynamic>{'name': 'units4j', 'own': false},
        ],
      });

      expect(project.ownRepository, isNull);
      expect(project.workRepositories, <String>['utils4j', 'units4j']);
    });

    test('a repository marked own is not offered', () {
      final project = projectWith(<String, dynamic>{
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'payments-api', 'own': false},
          <String, dynamic>{'name': 'checkout', 'own': true},
        ],
      });

      expect(project.ownRepository, 'checkout');
      expect(project.workRepositories, <String>['payments-api']);
    });

    test('bare names are no repositories, and never taken for them', () {
      expect(
        () => projectWith(<String, dynamic>{
          'repositories': <String>['checkout', 'payments-api'],
        }),
        throwsA(isA<BrokenAnswer>()),
      );
    });

    test('default never has an own repository, whatever its repositories say', () {
      final project = projectWith(<String, dynamic>{
        'name': defaultProject,
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'utils4j', 'own': true},
          <String, dynamic>{'name': 'units4j', 'own': false},
        ],
      });

      expect(project.ownRepository, isNull);
      expect(project.workRepositories, <String>['utils4j', 'units4j']);
    });
  });

  test('a count is only a measurement when the reason says it was measured', () {
    // The one that would be invisible: a stale 7 beside a failure, drawn as though somebody had
    // counted it this morning.
    expect(projectWith(<String, dynamic>{'behind': 7, 'behindReason': 'FAILED'}).hasFallenBehind, isFalse);
    expect(projectWith(<String, dynamic>{'behind': 7, 'behindReason': 'NEVER_CHECKED'}).hasFallenBehind, isFalse);
    expect(projectWith(<String, dynamic>{'behind': 7, 'behindReason': 'OFFLINE'}).hasFallenBehind, isFalse);
    expect(projectWith(<String, dynamic>{'behind': 7, 'behindReason': 'MEASURED'}).hasFallenBehind, isTrue);
  });

  test('measured and zero is up to date, and nothing else is', () {
    expect(
      projectWith(<String, dynamic>{'behind': 0, 'behindReason': 'MEASURED'}).behindWords,
      startsWith('Up to date'),
    );
    for (final reason in <String>['NEVER_CHECKED', 'NO_UPSTREAM', 'OFFLINE', 'FAILED']) {
      expect(
        projectWith(<String, dynamic>{'behind': 0, 'behindReason': reason}).behindWords,
        isNot(startsWith('Up to date')),
        reason: '$reason reports zero and means something else entirely',
      );
    }
  });

  test('a measurement carries its age, because a number without one reads as current', () {
    final measured = projectWith(<String, dynamic>{
      'behind': 3,
      'behindReason': 'MEASURED',
      'behindMeasured': DateTime.now().toUtc().subtract(const Duration(minutes: 20)).toIso8601String(),
    });

    expect(measured.behindWords, '3 behind, as of 20 minutes ago');
  });

  test('a measurement with no age says the number and claims nothing about when', () {
    final measured = projectWith(<String, dynamic>{'behind': 3, 'behindReason': 'MEASURED'});

    expect(measured.behindWords, '3 behind');
  });

  test('a reason added after this build shipped renders rather than throwing', () {
    final later = projectWith(<String, dynamic>{'behindReason': 'RATE_LIMITED'});

    expect(later.behindWords, 'rate limited');
    expect(later.hasFallenBehind, isFalse);
  });

  test('nothing said about it is its own sentence, not a blank', () {
    expect(projectWith(const <String, dynamic>{}).behindWords, 'Nothing said how far behind it is');
  });

  test('a failure says what failed when the daemon said what it was', () {
    expect(
      projectWith(<String, dynamic>{'behindReason': 'FAILED', 'behindDetail': 'the upstream refused the connection'})
          .behindWords,
      'The last check did not work: the upstream refused the connection',
    );
  });

  // Harm: *Start again* removes a task of Default and has nowhere to start its replacement.
  test('a task of default naming no repository stays in its first, as a start takes it', () {
    final project = Project.from(
      said(contract.Project.fromJson, <String, dynamic>{
        'name': defaultProject,
        'securityClass': 'guarded',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'utils4j'},
          <String, dynamic>{'name': 'units4j'},
        ],
      }),
    );
    final task = Task.from(
      said(contract.Task.fromJson, <String, dynamic>{'id': 'a', 'name': 'a', 'project': defaultProject}),
    );
    expect(project.ownRepository, isNull, reason: 'none of them is own');
    expect(project.repositoryOf(task), 'utils4j');
  });
}
