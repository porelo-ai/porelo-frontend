@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/branch_review.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

/// Reads a branch's open pull requests from a **real** `porelod` and starts the review of one: what the stand-in cannot
/// say is whether the machine finds them, starts the review and holds a second one back.
///
/// It needs a daemon (`PORELO_SOCKET`), a checkout `PORELO_BRANCH_CHECKOUT` on it whose branch `PORELO_BRANCH` has two
/// open pull requests or more, and an agent `PORELO_BRANCH_AGENT` that works for some seconds, told `PORELO_BRANCH_TEXT`
/// where that is set.
void main() {
  final environment = Platform.environment;
  final socket = environment['PORELO_SOCKET'] ?? '';
  final checkout = environment['PORELO_BRANCH_CHECKOUT'] ?? '';
  final branch = environment['PORELO_BRANCH'] ?? '';
  final agent = environment['PORELO_BRANCH_AGENT'] ?? '';
  final text = environment['PORELO_BRANCH_TEXT'];

  test(
    'the open pull requests of a branch are found, and the review of one starts once',
    () async {
      final backend = PoreloBackend(Backend(socketPath: socket, label: 'the live daemon'));
      await backend.open();
      Future<List<OpenPullRequest>> found() async {
        final open = BranchReview(backend.sources.openPullRequests);
        addTearDown(open.dispose);
        open.follow(checkout, branch);
        for (var i = 0; i < 600 && open.reading; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(open.problem, isNull);
        expect(open.reading, isFalse, reason: 'the last page came');
        return open.rows;
      }

      final before = await found();
      // ignore: avoid_print
      print([for (final each in before) '#${each.number} into ${each.target}: ${each.title}'].join('\n'));
      expect(before.length, greaterThanOrEqualTo(2));
      final chosen = before.firstWhere((each) => each.reviewedBy == null);

      final said = await backend.startReview(checkout: checkout, url: chosen.url, agent: agent, text: text).toList();
      final named = said.whereType<StartNamed>().first.task;
      final made = (await backend.tasks()).singleWhere((each) => each.name == named || each.task == named);
      addTearDown(() async {
        await backend.stopTask(made.name);
        final removed = await backend.removeTask(made.name, force: true);
        // ignore: avoid_print
        print('removed: ${removed.outcome} ${removed.detail}');
        expect([for (final each in await backend.tasks()) each.name], isNot(contains(made.name)));
      });

      final during = (await found()).singleWhere((each) => each.url == chosen.url);
      expect(during.reviewedBy, isNotNull);
      expect(during.beingReviewed, isTrue);
      expect((await found()).where((each) => each.url != chosen.url).every((each) => !each.beingReviewed), isTrue);

      await expectLater(
        backend.startReview(checkout: checkout, url: chosen.url, agent: agent, text: text).drain<void>(),
        throwsA(isA<DaemonRefusal>().having((refusal) => refusal.name, 'name', 'ReviewWorking')),
      );
    },
    timeout: const Timeout(Duration(minutes: 20)),
    skip: socket.isEmpty || checkout.isEmpty || branch.isEmpty || agent.isEmpty
        ? 'needs PORELO_SOCKET, PORELO_BRANCH_CHECKOUT, PORELO_BRANCH and PORELO_BRANCH_AGENT'
        : false,
  );
}
