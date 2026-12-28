import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/branch_review.dart';

import '../support/fake_sources.dart';

OpenPullRequest _open(int number) => OpenPullRequest(number, url: 'https://git.example.org/example/shop/pulls/$number');

void main() {
  late FakeSources machine;
  late BranchReview open;

  setUp(() {
    machine = FakeSources();
    open = BranchReview(machine.openPullRequests);
  });

  List<int> numbers() => [for (final each in open.rows) each.number];

  test('every page is read by itself, an empty one between them too', () async {
    machine.openPages['fix'] = [
      [_open(131)],
      [],
      [_open(131), _open(128)],
    ];
    open.follow('/shop', 'fix');
    expect(open.reading, isTrue);
    await pumpEventQueue();
    // The second 131 moved on with a pull request opened meanwhile.
    expect(numbers(), [131, 128]);
    expect(open.reading, isFalse);
    expect(open.problem, isNull);
  });

  test('those of a branch left meanwhile never show, and the machine is told that nobody waits', () async {
    machine.openPages['fix'] = [
      [_open(131)],
    ];
    final held = machine.held['CheckoutPullRequests'] = Completer<void>();
    open.follow('/shop', 'fix');
    await pumpEventQueue();
    open.follow('/shop', 'main');
    held.complete();
    await pumpEventQueue();
    expect(numbers(), isEmpty);
    expect(open.reading, isFalse);
    expect(machine.asked, contains('left fix'));
  });

  test('why they were not read is said, those found before stay, and they can be read again', () async {
    machine.openPages['fix'] = [
      [_open(131)],
      [_open(128)],
    ];
    open
      ..follow('/shop', 'fix')
      ..addListener(() {
        if (open.rows.isNotEmpty && open.reading) {
          machine.failing['CheckoutPullRequests'] = const DaemonRefusal('PlaceUnreadable', {
            'detail': 'The forge did not answer.',
          });
        }
      });
    await pumpEventQueue();
    expect(numbers(), [131]);
    expect(open.problem, 'The forge did not answer');
    machine.failing.clear();
    unawaited(open.read());
    expect(open.problem, isNull);
  });

  test('a machine that names the same page for ever is not asked for ever', () async {
    var asked = 0;
    final endless = BranchReview((checkout, branch, {cursor, abandoned}) async {
      asked++;
      return (rows: const <OpenPullRequest>[], cursor: 'again');
    });
    endless.follow('/shop', 'fix');
    await pumpEventQueue();
    expect(asked, 2);
    expect(endless.reading, isFalse);
    expect(endless.problem, isNotNull);
  });

  test('without a checkout or a branch nothing is asked', () async {
    open.follow('/shop', null);
    await pumpEventQueue();
    expect(machine.asked, isEmpty);
    expect(open.reading, isFalse);
  });
}
