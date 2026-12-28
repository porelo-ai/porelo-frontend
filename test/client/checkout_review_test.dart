// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The two calls of a review started from a checkout, over a real socket.
void main() {
  late MockDaemon daemon;
  late PoreloBackend backend;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
    backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
  });

  test('the pull requests of a branch are asked page by page and read whole', () async {
    final asked = <contract.CheckoutPullRequestsRequest>[];
    daemon.method('CheckoutPullRequests', (parameters) {
      asked.add(contract.CheckoutPullRequestsRequest.fromJson(parameters));
      return const contract.CheckoutPullRequestsAnswer(
        pullRequests: [
          contract.CheckoutPullRequest(
            number: 131,
            url: 'https://git.example.org/example/shop/pulls/131',
            title: 'Keep the cart',
            target: 'main',
            task: 'review-131',
            working: true,
          ),
          contract.CheckoutPullRequest(
            number: 119,
            url: 'https://git.example.org/example/shop/pulls/119',
            title: '',
            working: false,
          ),
        ],
        cursor: 'next',
      ).toJson();
    });
    await backend.open();
    final page = await backend.sources.openPullRequests('/shop', 'fix', cursor: 'before');
    expect((asked.single.checkout, asked.single.branch, asked.single.cursor), ('/shop', 'fix', 'before'));
    expect(page.cursor, 'next');
    final [first, second] = page.rows;
    expect((first.number, first.title, first.target), (131, 'Keep the cart', 'main'));
    expect((first.reviewedBy, first.beingReviewed), ('review-131', true));
    expect((second.title, second.target, second.reviewedBy, second.beingReviewed), ('', null, null, false));
  });

  test('a review names its task once, then prints as a start does, and a refused one fails as it', () async {
    final asked = <contract.StartReviewRequest>[];
    var exitCode = 0;
    daemon.stream('StartReview', (parameters) async* {
      asked.add(contract.StartReviewRequest.fromJson(parameters));
      for (final start in [
        const contract.StartAnswer(line: 'Fetching the pull request'),
        contract.StartAnswer(exitCode: exitCode, reason: exitCode == 0 ? null : 'UNKNOWN_AGENT'),
      ]) {
        yield contract.StartReviewAnswer(task: 'review-128-2', start: start).toJson();
      }
    }, isFinal: (reply) => contract.StartReviewAnswer.fromJson(reply).start.exitCode != null);
    await backend.open();
    Stream<StartEvent> start() => backend.startReview(
      checkout: '/shop',
      url: 'https://git.example.org/example/shop/pulls/128',
      agent: 'an-agent',
      text: 'Look at the payment.',
    );
    final events = await start().toList();
    expect([for (final each in events.whereType<StartNamed>()) each.task], ['review-128-2']);
    expect(events.first, isA<StartNamed>());
    expect([for (final each in events.whereType<StartLine>()) each.line], contains('Fetching the pull request'));
    expect(
      (asked.single.checkout, asked.single.agent, asked.single.text),
      ('/shop', 'an-agent', 'Look at the payment.'),
    );
    exitCode = 64;
    await expectLater(start().drain<void>(), throwsA(isA<OperationFailed>()));
  });
}
