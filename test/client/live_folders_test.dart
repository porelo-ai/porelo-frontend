@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/default_sources.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/folder_choice.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

/// Chooses a checkout among the folders of a **real** `porelod` and starts work from it in Default, through the
/// dialog's and the form's own models: what the stand-in cannot say is whether the machine lists, names and starts on
/// what was chosen.
///
/// It needs a daemon (`PORELO_SOCKET`) and on its machine a checkout (`PORELO_FOLDERS_CHECKOUT`) on the branch
/// `PORELO_FOLDERS_BRANCH`, whose origin is not in Default and is a repository of the machine's own project
/// `PORELO_FOLDERS_PROJECT`, which names several. `PORELO_FOLDERS_MANY` names a folder there with more
/// folders than one page holds, `PORELO_SOURCES_AGENT` the agent where the machine has several.
void main() {
  final environment = Platform.environment;
  final socket = environment['PORELO_SOCKET'] ?? '';
  final checkout = environment['PORELO_FOLDERS_CHECKOUT'] ?? '';
  final branch = environment['PORELO_FOLDERS_BRANCH'] ?? '';
  final many = environment['PORELO_FOLDERS_MANY'] ?? '';
  final own = environment['PORELO_FOLDERS_PROJECT'] ?? '';
  final agent = environment['PORELO_SOURCES_AGENT'] ?? '';
  final named = <String>[checkout, branch, many, own].every((each) => each.isNotEmpty);
  final there = named && File(socket).statSync().type != FileSystemEntityType.notFound;

  group('the folders of a running daemon', () {
    late PoreloBackend backend;
    late PoreloClient client;

    setUpAll(() async {
      backend = PoreloBackend(Backend(socketPath: socket, label: 'the live daemon'));
      await backend.open();
      client = await PoreloClient.connect(Backend(socketPath: socket, label: 'the live daemon'));
    });

    FolderChoice choice() {
      final made = FolderChoice(backend.sources, machineName: 'the live machine', ofACheckout: true);
      addTearDown(made.dispose);
      return made;
    }

    Future<void> read(FolderChoice of) async {
      for (var i = 0; i < 600 && (of.reading || (of.chosen != null && of.checkout == null)); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(of.problem, isNull);
    }

    test('a folder with more than one page is listed whole', () async {
      final folders = choice();
      await folders.open(many);
      await read(folders);
      expect(folders.shown.length, greaterThan(1000));
      expect(folders.shown.map((each) => each.path).toSet(), hasLength(folders.shown.length));
    });

    test('a folder that is not there and one that is no checkout are refused as that', () async {
      Future<FolderRefused> refused(Future<Object> asked) async {
        try {
          await asked;
        } on FolderRefused catch (refusal) {
          return refusal;
        }
        fail('it was not refused');
      }

      expect((await refused(backend.sources.folder(path: '$many/none'))).reason, 'NOT_THERE');
      expect((await refused(backend.sources.checkout(many))).reason, 'NO_CHECKOUT');
    });

    test('a folder nobody may enter says so, and a hidden one shows only when asked for', () async {
      final folders = choice();
      await folders.open(many.substring(0, many.lastIndexOf('/')));
      await read(folders);
      expect(folders.shown.where((each) => each.name.startsWith('.')), isEmpty);
      await folders.showHidden(shown: true);
      await read(folders);
      expect(folders.shown.where((each) => each.name.startsWith('.')), isNotEmpty);
      final shut = folders.shown.singleWhere((each) => !each.readable);
      expect(
        () => backend.sources.folder(path: shut.path),
        throwsA(isA<FolderRefused>().having((each) => each.reason, 'reason', 'NO_ACCESS')),
      );
    });

    test('work starts in Default from a checkout chosen there, on its branch', () async {
      final folders = choice();
      await folders.open(checkout.substring(0, checkout.lastIndexOf('/')));
      await read(folders);
      folders.press(checkout);
      await read(folders);
      expect((folders.checkout?.path, folders.checkout?.branch), (checkout, branch));
      final origin = folders.checkout!.origin;
      expect((await client.defaultRepositories()).map((each) => each.upstream), isNot(contains(origin)));

      Future<Project?> inDefault() async =>
          (await backend.projects()).where((each) => each.name == defaultProject).firstOrNull;
      final form = StartWork();
      await form.open(backend, (await inDefault())!, namesFirst: true);
      final sources = DefaultSources(
        form,
        DefaultStart(machineName: 'the live machine', readAgain: inDefault, say: (words) => fail(words)),
        ask: (_) async => null,
        chooseACheckout: () async => folders.checkout,
      );
      addTearDown(sources.dispose);
      addTearDown(form.dispose);
      form.chooseMode(Mode.shell);
      if (agent.isNotEmpty) form.chooseAgent(agent);
      await sources.pickACheckout();
      expect(await sources.settle(), isTrue, reason: sources.problem);
      final repository = form.repository!;
      addTearDown(() => client.removeFromDefault(repository));
      expect(form.checkoutBranch, branch);
      // As the window's own press, which waits for the answer about what was chosen last.
      for (var i = 0; i < 1200 && (form.machineProblem?.startsWith('Wait') ?? false); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await form.confirm();
      expect(form.ready, isTrue, reason: '${form.repositoryProblem} ${form.taskProblem} ${form.machineProblem}');
      final pressed = form.press()!;
      await pressed.send().drain<void>();
      sources.keep();
      final made = (await backend.tasks()).singleWhere(
        (each) => each.project == defaultProject && each.task == pressed.named,
      );
      addTearDown(() async {
        await backend.stopTask(made.name);
        await backend.removeTask(made.name, force: true);
      });
      expect(made.running, isTrue);
    }, timeout: const Timeout(Duration(minutes: 20)));

    test('a new checkout of the project is made in the folder chosen', () async {
      final folder = checkout.substring(0, checkout.lastIndexOf('/'));
      final project = (await backend.projects()).singleWhere((each) => each.name == own);
      final form = StartWork();
      addTearDown(form.dispose);
      await form.open(backend, project);
      form.chooseMode(Mode.shell);
      if (agent.isNotEmpty) form.chooseAgent(agent);
      await form.chooseWay(StartWay.theProjects);
      // The project's own repository stands among them, and has no address where only this machine knows the project.
      project.repositories.where((each) => each != own).map(ChosenSource.new).forEach(form.putIn);
      form
        ..makeItIn(folder)
        ..callTheCheckout('made-$pid');
      for (var i = 0; i < 1200 && (form.machineProblem?.startsWith('Wait') ?? false); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await form.confirm();
      final said = [for (final each in form.readiness?.sources ?? const <SourceCheck>[]) (each.directory, each.detail)];
      expect(form.ready, isTrue, reason: '$said ${form.repositoryProblem} ${form.taskProblem}');
      final pressed = form.press()!;
      await pressed.send().drain<void>();
      final made = (await backend.tasks()).singleWhere((each) => each.project == own && each.task == pressed.named);
      addTearDown(() async {
        await backend.stopTask(made.name);
        await backend.removeTask(made.name, force: true);
      });
      expect((await backend.sources.checkout('$folder/made-$pid')).path, '$folder/made-$pid');
    }, timeout: const Timeout(Duration(minutes: 20)));
  }, skip: there ? false : 'needs a daemon and a checkout on it: set PORELO_SOCKET and PORELO_FOLDERS_*');
}
