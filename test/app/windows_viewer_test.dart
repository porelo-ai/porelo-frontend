@TestOn('windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/viewer_systems.dart';
import 'package:porelo_frontend/src/app/windows_viewer.dart';

/// Whether [end], which completes on the process's own handle, is still to come.
Future<bool> _runs(Future<Object?> end) =>
    end.then((_) => false).timeout(const Duration(milliseconds: 500), onTimeout: () => true);

/// With the real port, table, job object and process of Windows; `ping` stands for the viewer, as it runs on its own.
void main() {
  final system = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  final ping = '$system\\System32\\PING.EXE';
  const long = ['-n', '60', '127.0.0.1'];

  // Harm: another program is taken for the viewer, or the viewer for another program.
  test('only the process at the other end of the port is taken, never the one that listens', () async {
    final viewer = WindowsViewer();
    addTearDown(viewer.release);
    final door = await viewer.open();
    addTearDown(door.close);
    final port = int.parse(door.address.split('::').last);
    final arrived = door.arrivals.first;
    final other = await Process.start('$system\\System32\\curl.exe', ['-s', 'http://127.0.0.1:$port/']);
    addTearDown(other.kill);
    final socket = await arrived.timeout(const Duration(seconds: 10));
    addTearDown(socket.destroy);
    expect(door.isOf(socket, other.pid), isTrue);
    expect(door.isOf(socket, pid), isFalse);
    expect(door.isOf(socket, null), isFalse);
  });

  // Harm: a viewer that inherited the listening socket keeps the port open for any program of this computer.
  test('once the port is closed no connection to it is taken while the viewer still runs', () async {
    final viewer = WindowsViewer();
    addTearDown(viewer.release);
    final door = await viewer.open();
    final port = int.parse(door.address.split('::').last);
    final arriving = door.arrivals.listen((socket) => socket.destroy());
    final running = await viewer.startViewer(ping, long);
    final command = await viewer.startCommand([ping, ...long]);
    unawaited(command.stdout.drain<void>());
    await door.close();
    await arriving.cancel();
    expect(await _runs(running.ended), isTrue);
    await expectLater(
      Socket.connect(InternetAddress.loopbackIPv4, port, timeout: const Duration(seconds: 5)),
      throwsA(isA<SocketException>()),
    );
    expect(await _runs(running.ended), isTrue);
    await running.stop();
    expect(await _runs(running.ended), isFalse);
    command.kill();
    await command.exitCode;
  });

  // Harm: the viewer or the command stays behind a window that was killed. Windows closes a killed program's handles,
  // which is what closing the job's one here does.
  test("the viewer and the command end with the job's last handle", () async {
    final viewer = WindowsViewer();
    final door = await viewer.open();
    addTearDown(door.close);
    final RunningViewer running = await viewer.startViewer(ping, long);
    final command = await viewer.startCommand([ping, ...long]);
    unawaited(command.stdout.drain<void>());
    expect(await _runs(running.ended), isTrue);
    expect(await _runs(command.exitCode), isTrue);
    viewer.release();
    await running.ended.timeout(const Duration(seconds: 10));
    await command.exitCode.timeout(const Duration(seconds: 10));
  });
}
