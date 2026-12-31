@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/folder_choice.dart';
import 'package:porelo_frontend/src/app/take_out.dart';

/// Takes a file out of a running and of a stopped task on a real machine, through the same code the interface uses.
///
/// Runs only when `PORELO_SOCKET` names a daemon's socket, a forwarded one of a host reached over ssh among them,
/// `PORELO_TAKE_OUT_RUNNING` and `PORELO_TAKE_OUT_STOPPED` a task of each kind on it, `PORELO_TAKE_OUT_PATH` a file that
/// lies in both, and `PORELO_TAKE_OUT_SHA256` what that file is to be. It changes nothing in the tasks.
void main() {
  String said(String name) => Platform.environment[name] ?? '';
  final socket = said('PORELO_SOCKET');
  final path = said('PORELO_TAKE_OUT_PATH');
  final sha256 = said('PORELO_TAKE_OUT_SHA256');
  final tasks = {true: said('PORELO_TAKE_OUT_RUNNING'), false: said('PORELO_TAKE_OUT_STOPPED')};
  final skip = [socket, path, sha256, ...tasks.values].any((each) => each.isEmpty)
      ? 'needs PORELO_SOCKET, PORELO_TAKE_OUT_RUNNING, PORELO_TAKE_OUT_STOPPED, PORELO_TAKE_OUT_PATH and '
            'PORELO_TAKE_OUT_SHA256'
      : null;

  for (final MapEntry(key: running, value: name) in tasks.entries) {
    test('a file is chosen in the list of a ${running ? 'running' : 'stopped'} task and saved whole', () async {
      final backend = PoreloBackend(Backend(socketPath: socket, label: 'live'));
      await backend.open();
      expect((await backend.capabilities()).offers(PoreloFunction.takeOut), isTrue);
      final here = await Directory.systemTemp.createTemp('live-take-out-');
      addTearDown(() => here.delete(recursive: true));
      final task = (await backend.tasks()).firstWhere((each) => each.name == name);
      expect(task.running, running);

      final choice = FolderChoice.ofATask(
        ({path, hidden = false, from, left}) =>
            backend.filesOf(name, path: path, hidden: hidden, from: from, left: left),
        machineName: task.shown,
        limit: task.takeOutLimit,
      );
      addTearDown(choice.dispose);
      final listing = Stopwatch()..start();
      await choice.open(File(path).parent.path);
      printOnFailure('the folder was listed in ${listing.elapsedMilliseconds} ms');
      expect(choice.problem, isNull);
      choice.press(path);
      expect(choice.usable, path);

      final taking = TakingOut();
      addTearDown(taking.dispose);
      final going = taking.of(backend, task);
      expect(await going.begin(choice.usable!), isNull);
      final to = File('${here.path}/${going.name}');
      expect(await going.save((path: to.path, replace: false)), startsWith('Saved '));

      expect((await crypto.sha256.bind(to.openRead()).first).toString(), sha256);
      expect(here.listSync(), hasLength(1), reason: 'nothing of the download is left beside it');
      expect(taking.whyNot(task, backend), isNull);
    }, skip: skip);
  }
}
