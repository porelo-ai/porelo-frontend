@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/folder_choice.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

/// Gives a task a folder of a **real** host through the form's and the folder dialog's own models: what the stand-in
/// cannot say is whether the person and the task really work on the same files, and whether the folder is there again
/// after a stop.
///
/// It needs a daemon (`PORELO_SOCKET`, for a host reached over ssh its forwarded socket) and on its host an empty
/// folder (`PORELO_HOST_FOLDER`), a project (`PORELO_HOST_FOLDER_PROJECT`), and two programs: `PORELO_HOST_FOLDER_ON_HOST`
/// runs the shell line it is given as the person on the host, and `PORELO_HOST_FOLDER_IN_TASK` runs the line after the
/// container's name as the agent in that container. `PORELO_SOURCES_AGENT` names the agent where the machine has several.
void main() {
  final environment = Platform.environment;
  final socket = environment['PORELO_SOCKET'] ?? '';
  final folder = environment['PORELO_HOST_FOLDER'] ?? '';
  final own = environment['PORELO_HOST_FOLDER_PROJECT'] ?? '';
  final onHost = environment['PORELO_HOST_FOLDER_ON_HOST'] ?? '';
  final inTask = environment['PORELO_HOST_FOLDER_IN_TASK'] ?? '';
  final agent = environment['PORELO_SOURCES_AGENT'] ?? '';
  final there = [socket, folder, own, onHost, inTask].every((each) => each.isNotEmpty);

  /// Where a task finds the folder it was given.
  const place = '/porelo/exchange';

  Future<String> run(String program, List<String> arguments) async {
    final ran = await Process.run(program, arguments);
    expect(ran.exitCode, 0, reason: '$arguments: ${ran.stdout}${ran.stderr}');
    return '${ran.stdout}'.trim();
  }

  test(
    'a file written on each side is read on the other, also after a stop and a new start',
    () async {
      final backend = PoreloBackend(Backend(socketPath: socket, label: 'the live daemon'), asksToCertify: false);
      await backend.open();
      final client = await PoreloClient.connect(Backend(socketPath: socket, label: 'the live daemon'));
      Future<void> until(bool Function() holds, String Function() what) async {
        for (var i = 0; i < 1200 && !holds(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(holds(), isTrue, reason: what());
      }

      final folders = FolderChoice(backend.sources, machineName: 'the live machine', ofACheckout: false);
      addTearDown(folders.dispose);
      await folders.open(folder);
      await until(() => !folders.reading && folders.usable != null, () => 'the folder: ${folders.problem}');

      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(backend, (await backend.projects()).firstWhere((each) => each.name == own));
      expect(starting.offersHostFolder, isTrue, reason: 'the machine does not name the function');
      if (starting.repository == null && starting.offeredRepositories.isNotEmpty) {
        starting.chooseRepository(starting.offeredRepositories.first);
      }
      final name = 'folder-${DateTime.now().millisecondsSinceEpoch}';
      starting
        ..chooseMode(Mode.shell)
        ..callIt(name);
      if (agent.isNotEmpty) starting.chooseAgent(agent);
      starting.giveHostFolder(folders.usable);
      await until(
        () => starting.ready,
        () => '${starting.repositoryProblem} ${starting.taskProblem} ${starting.machineProblem}',
      );
      expect(starting.press(), isNull, reason: 'nothing goes out without the acceptance');

      starting.acceptTheRisk();
      await starting.confirm();
      await starting.press()!.send().drain<void>();
      Future<Task> task() async => (await backend.tasks()).singleWhere((each) => each.task == name);
      final made = await task();
      addTearDown(() async {
        await client.stop(made.name);
        await client.remove(made.name, force: true);
      });
      expect(made.hostFolder, folder);

      await run(onHost, ["echo from-host > '$folder/of-the-person'"]);
      expect(await run(inTask, [made.name, 'cat $place/of-the-person']), 'from-host');
      await run(inTask, [made.name, 'echo from-task > $place/of-the-task']);
      expect(await run(onHost, ["cat '$folder/of-the-task'"]), 'from-task');

      await client.stop(made.name);
      final again = await backend.startAgain(project: own, task: name, repository: made.repository);
      expect((again.exitCode, again.reason), (0, null), reason: again.output.join('\n'));
      expect((await task()).hostFolder, folder, reason: 'the machine keeps it');
      expect(await run(inTask, [made.name, 'cat $place/of-the-person']), 'from-host');
      await run(onHost, ["echo again-from-host > '$folder/of-the-person'"]);
      expect(await run(inTask, [made.name, 'cat $place/of-the-person']), 'again-from-host');
      await run(inTask, [made.name, 'echo again-from-task > $place/of-the-task']);
      expect(await run(onHost, ["cat '$folder/of-the-task'"]), 'again-from-task');
    },
    timeout: const Timeout(Duration(minutes: 20)),
    skip: there
        ? false
        : 'needs a daemon and a folder of its host: set PORELO_SOCKET, PORELO_HOST_FOLDER, PORELO_HOST_FOLDER_PROJECT, '
              'PORELO_HOST_FOLDER_ON_HOST and PORELO_HOST_FOLDER_IN_TASK',
  );
}
