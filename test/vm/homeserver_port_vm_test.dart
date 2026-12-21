@Tags(<String>['live'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/homeserver_forwards.dart';
import 'package:porelo_frontend/src/app/homeserver_ports.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/person_only_relay.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

/// Against a real machine named by `PORELO_VM_HOST` (an ssh host): a homeserver whose Matrix port is held by another
/// program on this computer is reached through a free local port, and that port is kept across a restart. The machine
/// is added as the window's machine list adds one reached over plain ssh, its Matrix port is read as the plan chat
/// reads it, and the forward is raised through [HomeserverForwards] as the plan chat raises it before it opens Element.
void main() {
  final host = Platform.environment['PORELO_VM_HOST'] ?? '';
  const wait = Duration(seconds: 30);
  const name = 'vm-homeserver';

  void say(String what, Object? value) {
    // ignore: avoid_print
    print('VM: $what = $value');
  }

  /// Polls [ready] until it holds, for at most [wait].
  Future<bool> within(FutureOr<bool> Function() ready) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < wait) {
      if (await ready()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return ready();
  }

  /// Whether [port] can be bound on every loopback the forward uses: nothing holds it.
  Future<bool> free(int port) async {
    final held = <ServerSocket>[];
    try {
      held.add(await PersonOnlyRelay.bindExclusive(InternetAddress.loopbackIPv4, port));
      if (HostCardSsh.ipv6Loopback) held.add(await PersonOnlyRelay.bindExclusive(InternetAddress.loopbackIPv6, port));
      return true;
    } on SocketException {
      return false;
    } finally {
      for (final each in held) {
        await each.close();
      }
    }
  }

  /// The homeserver's answer to the Matrix versions call at [port] here: its status and its decoded body.
  Future<(int, Object?)> versionsAt(int port) async {
    final client = HttpClient()..connectionTimeout = wait;
    try {
      final request = await client.getUrl(Uri.parse('http://127.0.0.1:$port/_matrix/client/versions')).timeout(wait);
      final response = await request.close().timeout(wait);
      final body = await response.transform(utf8.decoder).join().timeout(wait);
      Object? json;
      try {
        json = jsonDecode(body);
      } on FormatException {
        json = body;
      }
      return (response.statusCode, json);
    } finally {
      client.close(force: true);
    }
  }

  /// What the plan chat does before it opens Element: holds the forward, asks its port, and makes the address.
  Future<(int?, String?)> reach(HomeserverForwards forwards, Machine machine, int port) async {
    await forwards.hold(machine, port).timeout(wait);
    final here = forwards.portOf(machine);
    return (here, here == null ? null : homeserverAddress(machine, here));
  }

  test(
    'a homeserver whose Matrix port is held here is reached through a free local port, kept across a restart',
    () async {
      // The window binds the fixed port itself; the suite's own binding (a port of the system's choosing) is undone.
      final suiteBinding = PersonOnlyRelay.bindPort;
      PersonOnlyRelay.bindPort = PersonOnlyRelay.bindExclusive;
      addTearDown(() => PersonOnlyRelay.bindPort = suiteBinding);

      // 1. A program of this computer on the same port.
      const matrixPort = 8448;
      var reachedHere = 0;
      final listeners = <ServerSocket>[
        await ServerSocket.bind(InternetAddress.loopbackIPv4, matrixPort),
        if (HostCardSsh.ipv6Loopback) await ServerSocket.bind(InternetAddress.loopbackIPv6, matrixPort, v6Only: true),
      ];
      addTearDown(() async {
        for (final each in listeners) {
          await each.close();
        }
      });
      for (final each in listeners) {
        each.listen((socket) {
          reachedHere++;
          socket.destroy();
        });
      }
      say('held here', listeners.map((each) => '${each.address.address}:${each.port}').join(', '));

      // 2. The machine as the machine list adds one over plain ssh, and its Matrix port as the plan chat reads it.
      final store = MemorySettingsStore();
      final settings = Settings(store);
      await settings.load();
      addTearDown(settings.dispose);
      final machines = Machines(settings);
      addTearDown(() async {
        await letGoOfTheForwards();
        await machines.letGoOfTheTunnels();
        machines.dispose();
      });
      final remote = await machines.socketAt(host).timeout(wait);
      say('remote socket', remote ?? 'none: ${machines.tunnels.lastLoginRefusal}');
      expect(remote, isNotNull, reason: 'ssh $host did not say where Porelo is for its account');
      final machine = Machine(name: name, socketPath: Machine.endpointFor(name), host: host, remoteSocket: remote!);
      await machines.add(machine).timeout(wait);
      final connected = await within(() => machines.watching(machine)?.reachability == Reachability.connected);
      say('daemon reachability', machines.watching(machine)?.reachability);
      var port = matrixPort;
      if (connected) {
        final said = await machines.watching(machine)!.backend.matrixPort().timeout(wait);
        say('matrixPort', '${said.port} (refused: ${said.refused})');
        expect(said.refused, isNull);
        expect(said.port, matrixPort);
        port = said.port!;
      } else {
        say('matrixPort', '$matrixPort (not observed: the daemon was not reached through the path the window takes)');
      }

      // 3. The forward, raised as the plan chat raises it, with the window's own look started first.
      final forwards = HomeserverForwards(settings);
      var forwardsDisposed = false;
      addTearDown(() {
        if (!forwardsDisposed) forwards.dispose();
      });
      await forwards.restore(machines).timeout(wait);
      final (here, address) = await reach(forwards, machine, port);
      say('problem', forwards.problemOf(machine));
      say('local port', here);
      say('homeserver address', address);
      say('saved', settings.homeservers);

      // 4. Another local port, named in the address, answering for the machine's homeserver; nothing reached here.
      expect(here, isNotNull);
      expect(here, isNot(matrixPort));
      expect(address, 'http://127.0.0.1:$here');
      expect(settings.homeservers.single, (machine: name, port: port, here: here));
      final (status, versions) = await versionsAt(here!);
      say('versions status', status);
      say('versions body', versions);
      expect(status, 200);
      expect(
        versions,
        isA<Map<String, dynamic>>().having((each) => each['versions'], 'versions', isA<List<dynamic>>()),
      );
      say('connections to the held port here', reachedHere);
      expect(reachedHere, 0);

      // 5. Dropped and let go of; then raised again by a window started anew on the same settings.
      forwards.dispose();
      forwardsDisposed = true;
      await letGoOfTheForwards();
      final dropped = await within(() => free(here));
      say('local port free after the drop', dropped);
      expect(dropped, isTrue);

      final again = Settings(store);
      await again.load();
      addTearDown(again.dispose);
      say('saved after a restart', again.homeservers);
      final restarted = HomeserverForwards(again);
      addTearDown(restarted.dispose);
      await restarted.restore(machines).timeout(wait);
      final (hereAgain, addressAgain) = await reach(restarted, machine, port);
      say('problem after a restart', restarted.problemOf(machine));
      say('local port after a restart', hereAgain);
      say('homeserver address after a restart', addressAgain);
      expect(hereAgain, here);
      expect(addressAgain, address);
      final (statusAgain, versionsAgain) = await versionsAt(hereAgain!);
      say('versions status after a restart', statusAgain);
      expect(statusAgain, 200);
      expect(
        versionsAgain,
        isA<Map<String, dynamic>>().having((each) => each['versions'], 'versions', isA<List<dynamic>>()),
      );
      say('connections to the held port here after a restart', reachedHere);
      expect(reachedHere, 0);
    },
    timeout: const Timeout(Duration(minutes: 5)),
    skip: host.isEmpty ? 'PORELO_VM_HOST names no machine to check against' : false,
  );
}
