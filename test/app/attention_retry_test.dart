import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/wsl.dart';

import '../features/support/world.dart';

void main() {
  // Harm: the number in the side bar flips between unknown and one every few seconds, so a person looks again and
  // again at a page on which nothing changed.
  for (final (what, runningList, count) in [
    ('says that it is stopped', 0, 0),
    ('is stopped and WSL does not list what runs', 1, 1),
  ]) {
    test('the count of Needs you stands while a distribution that $what is tried again', () async {
      final before = desk;
      desk = Desk.of('windows', const {'USERPROFILE': r'C:\Users\alice', 'LOCALAPPDATA': r'C:\Users\alice\Local'});
      addTearDown(() => desk = before);
      var tries = 0;
      final settings = Settings(MemorySettingsStore());
      await settings.load();
      final machines = Machines(
        settings,
        reach: (_) => FakeBackend(const <Task>[]),
        tunnels: FakeTunnels(),
        thisComputersDistribution: () async => 'Ubuntu',
        retryAfter: const Duration(milliseconds: 5),
        wsl: Wsl(
          run: (arguments) async {
            // A turn of its own, as a process takes: the machine is being tried meanwhile.
            await Future<void>.delayed(const Duration(milliseconds: 1));
            if (arguments.contains('--running')) {
              tries++;
              return (code: runningList, printed: utf8.encode(''));
            }
            return (
              code: 0,
              printed: utf8.encode(
                arguments.contains('-v') ? '  NAME    STATE    VERSION\n* Ubuntu  Stopped  2' : 'Ubuntu',
              ),
            );
          },
        ),
      );
      final attention = Attention(machines);
      addTearDown(() {
        attention.dispose();
        machines.dispose();
        settings.dispose();
      });
      await machines.load();
      await machines.of(machines.current).untilAsked();
      await pumpEventQueue();
      final counts = <int?>[attention.needingCount];
      attention.addListener(() => counts.add(attention.needingCount));
      final asked = tries;
      while (tries < asked + 3) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(counts.toSet(), {count});
      expect(attention.openRows, hasLength(count));
    });
  }

  // Harm: a machine nobody heard of yet counts as one that asks for nothing.
  test('a machine tried for the first time leaves the count unknown', () async {
    final settings = Settings(MemorySettingsStore());
    final backend = FakeBackend(const <Task>[])..answersLater = Completer<void>();
    final machines = Machines(
      settings,
      reach: (_) => backend,
      tunnels: FakeTunnels(),
      // Whatever stands on the computer the test runs on: one without a Porelo is no machine to count.
      poreloIsInstalledHere: () => true,
    );
    final attention = Attention(machines);
    addTearDown(() {
      attention.dispose();
      machines.dispose();
      settings.dispose();
    });
    await settings.load();
    await machines.load();
    await pumpEventQueue();
    expect(attention.needingCount, isNull);
    backend.answersLater!.complete();
    await machines.of(machines.current).untilAsked();
    await pumpEventQueue();
    expect(attention.needingCount, 0);
  });
}
