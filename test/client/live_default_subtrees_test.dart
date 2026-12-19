@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/default_sources.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

/// Starts work in Default from a checkout with a subtree against a **real** `porelod`, through the form's own models:
/// what the stand-in cannot say is whether the machine keeps the confirmed address for the repository and starts on it.
///
/// It needs a daemon (`PORELO_SOCKET`) and, on its machine, a checkout (`PORELO_SUBTREE_CHECKOUT`) of the repository
/// at `PORELO_SUBTREE_ORIGIN`, which is not in Default, with one subtree whose source is `PORELO_SUBTREE_ADDRESS`.
/// `PORELO_SOURCES_AGENT` names the agent where the machine has several.
void main() {
  final environment = Platform.environment;
  final socket = environment['PORELO_SOCKET'] ?? '';
  final folder = environment['PORELO_SUBTREE_CHECKOUT'] ?? '';
  final origin = environment['PORELO_SUBTREE_ORIGIN'] ?? '';
  final source = environment['PORELO_SUBTREE_ADDRESS'] ?? '';
  final agent = environment['PORELO_SOURCES_AGENT'] ?? '';
  final named = <String>[folder, origin, source].every((each) => each.isNotEmpty);
  final there = named && File(socket).statSync().type != FileSystemEntityType.notFound;

  group('a subtree address confirmed in the first step, on a running daemon', () {
    late PoreloBackend backend;
    late PoreloClient client;

    setUpAll(() async {
      backend = PoreloBackend(Backend(socketPath: socket, label: 'the live daemon'));
      await backend.open();
      client = await PoreloClient.connect(Backend(socketPath: socket, label: 'the live daemon'));
    });

    Future<Project?> inDefault() async =>
        (await backend.projects()).where((each) => each.name == defaultProject).firstOrNull;

    Future<void> forgetTheAddress(String directory) async {
      final kept = (await backend.sources.subtrees(CheckoutAt.path(folder))).subtrees
          .singleWhere((each) => each.directory == directory);
      if (kept.addressConfirmed) await backend.sources.forgetSubtreeSource(CheckoutAt.path(folder), directory);
    }

    Future<void> startsWithoutAskingAgain() async {
      final subtree = (await backend.sources.subtrees(CheckoutAt.path(folder))).subtrees.single;
      addTearDown(() => forgetTheAddress(subtree.directory));
      final form = StartWork();
      await form.open(backend, (await inDefault())!, namesFirst: true);
      final named = DefaultSources(
        form,
        DefaultStart(
          machineName: 'the live machine',
          thisComputer: true,
          readAgain: inDefault,
          startProject: (project, _, _) async => 'the checkout named the project $project',
          say: (words) => fail(words),
        ),
        ask: (_) async => null,
        pickAFolder: () async => folder,
        runGit: (program, arguments, {inDirectory, environment = const <String, String>{}, input}) async =>
            arguments.first == 'remote' ? (code: 0, out: origin, err: '') : (code: 0, out: 'main', err: ''),
      );
      addTearDown(named.dispose);
      addTearDown(form.dispose);
      form.chooseMode(Mode.shell);
      if (agent.isNotEmpty) form.chooseAgent(agent);
      named.choosePlace(DefaultPlace.checkout);
      await named.pickACheckout();
      await backend.sources.keepSubtreeSource(
        CheckoutAt.path(folder),
        directory: subtree.directory,
        address: source,
        branch: subtree.branch,
      );
      expect(await named.settle(), isTrue, reason: named.problem);
      final repository = form.repository!;
      addTearDown(() => client.removeFromDefault(repository));
      // As the window's own press, which waits for the answer about what was chosen last.
      for (var i = 0; i < 1200 && (form.machineProblem?.startsWith('Wait') ?? false); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await form.confirm();
      expect(form.ready, isTrue, reason: '${form.repositoryProblem} ${form.taskProblem}');
      final pressed = form.press()!;
      // A start that still lacks the address ends here, as the machine's refusal.
      await pressed.send().drain<void>();
      named.keep();
      final made = (await backend.tasks()).singleWhere(
        (each) => each.project == defaultProject && each.task == pressed.named,
      );
      addTearDown(() async {
        await backend.stopTask(made.name);
        await backend.removeTask(made.name, force: true);
      });
      expect(made.running, isTrue);
      final kept = await backend.sources.subtrees(CheckoutAt.repository(defaultProject, repository));
      expect(kept.subtrees.single.addressConfirmed, isTrue);
      expect(kept.subtrees.single.address, source);
    }

    test('starts work on a repository new in Default', () async {
      expect((await client.defaultRepositories()).map((each) => each.upstream), isNot(contains(origin)));
      await startsWithoutAskingAgain();
    }, timeout: const Timeout(Duration(minutes: 20)));

    test('starts work on one added to Default earlier and never started', () async {
      final held = await client.addToDefault(origin);
      addTearDown(() => client.removeFromDefault(held.name));
      await startsWithoutAskingAgain();
    }, timeout: const Timeout(Duration(minutes: 20)));
  }, skip: there ? false : 'needs a daemon and a checkout with a subtree: set PORELO_SOCKET and PORELO_SUBTREE_*');
}
