@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/start_sources.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

/// Starts work on several repositories against a **real** `porelod`, through the very form the window shows: what the
/// stand-in cannot say is whether the machine lists, checks, makes and hands back what was chosen.
///
/// It needs a daemon (`PORELO_SOCKET`), a forge that lists the repositories of `PORELO_SOURCES` (their full names,
/// with commas), and for the project's own a project `PORELO_SOURCES_PROJECT` that names repositories of the same short
/// names. `PORELO_SOURCES_WORK` names a program that commits a change to every directory of the task whose name it is
/// given, and pushes it to the gate. `PORELO_SOURCES_AGENT` names the agent, where the machine has several.
void main() {
  final environment = Platform.environment;
  final socket = environment['PORELO_SOCKET'] ?? '';
  final wanted = (environment['PORELO_SOURCES'] ?? '').split(',').where((each) => each.isNotEmpty).toList();
  final own = environment['PORELO_SOURCES_PROJECT'] ?? '';
  final work = environment['PORELO_SOURCES_WORK'] ?? '';
  final agent = environment['PORELO_SOURCES_AGENT'] ?? '';
  final there = wanted.isNotEmpty && File(socket).statSync().type != FileSystemEntityType.notFound;

  group('work on several repositories, on a running daemon', () {
    late PoreloBackend backend;
    late PoreloClient client;
    late StartSources sources;
    final started = <String>[];

    setUpAll(() async {
      backend = PoreloBackend(Backend(socketPath: socket, label: 'the live daemon'));
      await backend.open();
      client = await PoreloClient.connect(Backend(socketPath: socket, label: 'the live daemon'));
      sources = StartSources(backend);
      await sources.reached.read();
    });

    tearDownAll(() async {
      for (final task in started) {
        await backend.stopTask(task);
        await backend.removeTask(task, force: true);
      }
      sources.dispose();
    });

    Iterable<ReachedRepository> chosen() => sources.reached.rows.where((each) => wanted.contains(each.fullName));

    Future<Task> start(StartWay way, Project project, List<ChosenSource> from) async {
      final form = StartWork();
      addTearDown(form.dispose);
      await form.open(backend, project);
      form.chooseMode(Mode.shell);
      if (agent.isNotEmpty) form.chooseAgent(agent);
      await form.chooseWay(way);
      expect(form.wayProblem, isNull, reason: 'this daemon starts work this way');
      from.forEach(form.putIn);
      form.callTheCheckout('live-${way.name.toLowerCase()}-$pid');
      // As the window's own press, which waits for the answer about what was typed last.
      for (var i = 0; i < 1200 && (form.machineProblem?.startsWith('Wait') ?? false); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await form.confirm();
      expect(form.ready, isTrue, reason: '${form.repositoryProblem} ${form.taskProblem}');
      expect([for (var at = 0; at < from.length; at++) form.checkOf(at)?.ready], everyElement(isTrue));
      final pressed = form.press()!;
      final last = await pressed.send().last;
      final tasks = await backend.tasks();
      final made = tasks.singleWhere((each) => each.project == form.startsIn && each.task == pressed.named);
      started.add(made.name);
      expect(made.checkoutMade?.repository, form.checkoutName, reason: 'said by the list, after $last');
      expect(made.sources?.map((each) => each.directory).toSet(), from.map((each) => each.takes).toSet());
      return made;
    }

    test('the forge lists what is chosen from, and its branches are read', () async {
      expect(sources.reached.problem, isNull);
      expect(chosen().map((each) => each.fullName).toSet(), wanted.toSet());
      for (final each in chosen()) {
        final branches = sources.branchesOf(BranchesOf.address(each.https));
        await branches.read();
        expect(branches.problem, isNull, reason: each.fullName);
        expect(branches.rows.map((row) => row.name), contains(each.defaultBranch), reason: each.fullName);
      }
    });

    test('repositories of the person\'s forges start in Default', () async {
      final anywhere = (await backend.projects()).first;
      final made = await start(StartWay.myForges, anywhere, [for (final each in chosen()) ChosenSource(each.https)]);
      expect(made.project, 'default');
    }, timeout: const Timeout(Duration(minutes: 20)));

    test(
      'the project\'s own repositories start in it, and an approval hands each its part on a branch of its own',
      () async {
        final project = (await backend.projects()).singleWhere((each) => each.name == own);
        final names = [for (final each in wanted) each.split('/').last];
        final made = await start(StartWay.theProjects, project, [for (final each in names) ChosenSource(each)]);
        expect(made.project, own);

        final worked = await Process.run(work, [made.name]);
        expect(worked.exitCode, 0, reason: '${worked.stdout}${worked.stderr}');
        final gate = await client.gate(own, repository: made.checkoutMade!.repository);
        final push = gate.pending.single;
        final review = await client.review(own, push.name, repository: made.checkoutMade!.repository);
        final sent = await backend.approve(
          own,
          push.name,
          null,
          repository: made.checkoutMade!.repository,
          commit: review.commit,
        );
        expect(
          {for (final each in sent.sources!) each.directory: each.state},
          {for (final name in names) name: 'pushed'},
        );
        final after = (await backend.tasks()).singleWhere((each) => each.name == made.name);
        for (final each in after.sources!) {
          expect(each.push?.branch, isNotEmpty, reason: each.directory);
          expect(each.push?.commit, isNotEmpty, reason: each.directory);
        }
      },
      timeout: const Timeout(Duration(minutes: 30)),
      skip: own.isEmpty || work.isEmpty ? 'set PORELO_SOURCES_PROJECT and PORELO_SOURCES_WORK' : false,
    );
  }, skip: there ? false : 'needs a daemon and a forge it lists: set PORELO_SOCKET and PORELO_SOURCES');
}
