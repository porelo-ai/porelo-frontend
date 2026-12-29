@TestOn('linux')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/task_view.dart';
import 'package:porelo_frontend/src/app/viewer_systems.dart';

/// The real TigerVNC viewer against a real Xvnc, both on displays nobody sees, through [TaskView]; run where
/// `PORELO_VIEWER_TEST=1` says that Xvfb, Xtigervnc, xtigervncviewer, xdotool, xev, setxkbmap and python3 are on the
/// `PATH`.
void main() {
  final asked = Platform.environment['PORELO_VIEWER_TEST'] == '1';

  // Harm: the viewer does not take what the window starts it with, or a German keyboard's letters or a click are lost.
  test('a click and the letters of a German keyboard arrive through the real viewer', () async {
    final folder = Directory.systemTemp.createTempSync('viewer');
    addTearDown(() => folder.deleteSync(recursive: true));
    Process.runSync('chmod', ['700', folder.path]);
    final started = <Process>[];
    addTearDown(() async {
      for (final each in started.reversed) {
        each.kill();
        await each.exitCode;
      }
    });
    Future<Process> start(List<String> line, [String? display]) async {
      final process = await Process.start(line.first, line.sublist(1), environment: {'DISPLAY': ?display});
      started.add(process);
      unawaited(process.stderr.drain<void>());
      return process;
    }

    // Each chooses a free number and says it on its output.
    Future<String> screen(List<String> line) async {
      final process = await start(['sh', '-c', r'exec "$@" -displayfd 3 3>&1 >/dev/null', 'sh', ...line]);
      final said = await process.stdout.transform(utf8.decoder).transform(const LineSplitter()).first;
      return ':$said';
    }

    void on(String display, List<String> line) {
      final ran = Process.runSync(line.first, line.sublist(1), environment: {'DISPLAY': display});
      expect(ran.exitCode, 0, reason: '${line.join(' ')}: ${ran.stderr}');
    }

    final outer = await screen(['Xvfb', '-screen', '0', '1280x800x24', '-noreset', '-nolisten', 'tcp']);
    final socket = '${folder.path}/x';
    final inner = await screen([
      'Xtigervnc', '-geometry', '800x500', '-depth', '24', '-SecurityTypes', 'None', //
      '-rfbunixpath', socket, '-rfbunixmode', '0600', '-rfbport', '-1', '-noreset', '-nolisten', 'tcp',
    ]);
    on(outer, ['setxkbmap', 'de']);
    on(inner, ['setxkbmap', 'eu']);
    final seen = StringBuffer();
    final xev = await start(['stdbuf', '-oL', 'xev', '-geometry', '800x500+0+0'], inner);
    xev.stdout.transform(utf8.decoder).listen(seen.write);
    Future<void> until(bool Function() there, String what) async {
      for (var tries = 0; !there(); tries++) {
        if (tries == 100) fail('$what did not come within 10 s; seen: $seen');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }

    await until(() => '$seen'.contains('MapNotify'), 'the window on the screen');

    final environment = {...Platform.environment, 'DISPLAY': outer, 'XDG_RUNTIME_DIR': folder.path};
    final path = Process.runSync('sh', ['-c', 'command -v xtigervncviewer']).stdout.toString().trim();
    // Joins its input and output to the screen's socket, as the command in a task does.
    const join =
        'import socket,sys,threading,os\n'
        's=socket.socket(socket.AF_UNIX);s.connect(sys.argv[1])\n'
        'def out():\n'
        ' while (d:=s.recv(65536)): os.write(1,d)\n'
        ' os._exit(0)\n'
        'threading.Thread(target=out,daemon=True).start()\n'
        'while (d:=os.read(0,65536)): s.sendall(d)\n';
    final view = TaskView(_At(path, environment), (_) => ['python3', '-I', '-c', join, socket]);
    final done = view.run();
    var window = '';
    await until(() {
      window = Process.runSync(
        'xdotool',
        ['search', '--onlyvisible', '--name', 'TigerVNC'],
        environment: {'DISPLAY': outer},
      ).stdout.toString().trim().split('\n').last;
      return window.isNotEmpty;
    }, 'the viewer');
    on(outer, ['xdotool', 'windowfocus', window]);
    final before = '$seen'.length;
    await until(() {
      on(outer, ['xdotool', 'mousemove', '--window', window, '300', '200', 'click', '1']);
      return '$seen'.substring(before).contains('ButtonPress');
    }, 'the click');
    // The keys of a German keyboard by their place: ä ö ü ß, then the dead acute and e.
    for (final key in ['48', '47', '34', '20', '21', '26']) {
      on(outer, ['xdotool', 'key', '--delay', '60', key]);
    }
    for (final letter in ['ä', 'ö', 'ü', 'ß', 'é']) {
      await until(() => RegExp('KeyPress event[^}]*?"$letter"').hasMatch('$seen'), letter);
    }
    await view.end();
    expect(await done, isNull);
    expect(folder.listSync().map((each) => each.path), [socket], reason: 'nothing of the view is left');
  }, skip: asked ? null : 'PORELO_VIEWER_TEST is not 1: no viewer and no display to run on');
}

class _At extends LinuxViewer {
  _At(this._path, Map<String, String> environment) : super(environment: environment);

  final String _path;

  @override
  String? find() => _path;
}
