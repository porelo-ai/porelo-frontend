import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/task_certifying.dart';

import '../support/said.dart';

/// A certificate lasts a week; work whose certificate ended has its commits refused, so a person
/// is told before, and can renew it from the window.
void main() {
  final now = DateTime.utc(2026, 11, 4, 20);
  Task task({bool certified = true, DateTime? until, bool meantToEnd = false}) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      'name': 'p-work',
      'task': 'work',
      'project': 'p',
      'running': true,
      'certified': certified,
      'certificateMeantToEnd': meantToEnd,
      'certifiedUntil': ?until?.toIso8601String(),
    }),
  );

  // Harm: an end nobody hears of stops the work's pushes with no warning.
  test('it says within a day of the end, and after it', () {
    expect(certificateEnding(task(until: now.add(const Duration(days: 2))), now: now), isNull);
    expect(certificateEnding(task(until: now.add(const Duration(hours: 5))), now: now), contains('ends in 5 hours'));
    expect(
      certificateEnding(task(until: now.add(const Duration(minutes: 9))), now: now),
      contains('ends in 9 minutes'),
    );
    expect(certificateEnding(task(until: now.subtract(const Duration(hours: 1))), now: now), contains('has ended'));
  });

  // Harm: a person is asked to certify for a week what was released for an hour.
  test('one meant to end asks for nothing before its end, and only says it after', () {
    expect(certificateEnding(task(until: now.add(const Duration(minutes: 58)), meantToEnd: true), now: now), isNull);
    expect(
      certificateEnding(task(until: now.subtract(const Duration(minutes: 1)), meantToEnd: true), now: now),
      'Its certificate has ended, so its commits and pushes are refused.',
    );
    expect(
      certificateEnding(task(until: now.add(const Duration(minutes: 58))), now: now),
      'Its certificate ends in 58 minutes. Certify it for another week.',
    );
  });

  // Harm: the tile tells a person to do what its menu refuses, or says "0 minutes".
  test('a stopped task is told nothing, and the last minute is said as such', () {
    final stopped = Task.from(
      said(contract.Task.fromJson, <String, dynamic>{
        'name': 'p-work',
        'task': 'work',
        'project': 'p',
        'running': false,
        'certified': true,
        'certifiedUntil': now.toIso8601String(),
      }),
    );
    expect(certificateEnding(stopped, now: now.add(const Duration(hours: 1))), isNull);
    expect(certificateEnding(task(until: now.add(const Duration(seconds: 30))), now: now), contains('within a minute'));
  });

  // Harm: a warning about a certificate nobody has, or a guess where the machine does not say.
  test('it says nothing for work not certified, or where the machine does not say', () {
    expect(certificateEnding(task(certified: false, until: now), now: now), isNull);
    expect(certificateEnding(task(), now: now), isNull);
  });

  test('a task reads its certificate, and one without says so', () {
    final read = Task.from(
      said(contract.Task.fromJson, <String, dynamic>{'certified': true, 'certifiedUntil': '2026-11-05T20:00:00Z'}),
    );
    expect(read.certified, isTrue);
    expect(read.certifiedUntil, DateTime.utc(2026, 11, 5, 20));
    final without = Task.from(
      said(contract.Task.fromJson, <String, dynamic>{'certified': false, 'certifiedUntil': ''}),
    );
    expect(without.certified, isFalse);
    expect(without.certifiedUntil, isNull);
  });

  // Harm: the wrong task on the wrong host, or `--host` without the project it requires.
  test('renewal names the task by itself, here or on its host', () {
    expect(certifyAgainArguments(task(), project: 'p'), <String>['task', 'certify', 'work', '--project', 'p']);
    expect(certifyAgainArguments(task(), host: 'alice@host', project: 'p'), <String>[
      'task',
      'certify',
      'work',
      '--host',
      'alice@host',
      '--project',
      'p',
    ]);
  });

  // Harm: a name a machine sent becomes an option of the command, which then reports a success.
  test('a name that could be an option is not offered', () {
    Task named(String name) => Task.from(
      said(contract.Task.fromJson, <String, dynamic>{
        'name': 'p-x',
        'task': name,
        'project': 'p',
        'running': true,
        'certified': true,
      }),
    );
    expect(whyNoCertifyAgain(named('work')), isNull);
    expect(whyNoCertifyAgain(named('--help')), isNotNull);
    expect(whyNoCertifyAgain(named('')), isNotNull);
    expect(whyNoCertifyAgain(task(certified: false)), isNotNull);
  });
}
