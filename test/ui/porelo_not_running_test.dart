import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart' show Reachability;
import 'package:porelo_frontend/src/app/run_porelo.dart' show poreloClientInTests;
import 'package:porelo_frontend/src/app/shell_model.dart' show Section;
import 'package:porelo_frontend/src/wire/limit_factors.dart';

import '../features/support/world.dart';

/// This computer with a Porelo whose daemon does not answer.
void main() {
  // Harm: work started on a server is refused, since nobody was asked how long a certificate of this person may live.
  testWidgets("the account's settings are read without the daemon", (tester) async {
    final folder = Directory.systemTemp.createTempSync('porelo-client');
    addTearDown(() => folder.deleteSync(recursive: true));
    final client = File('${folder.path}/porelo-client');
    void answers(int days) => client.writeAsStringSync(
      '#!/bin/sh\n'
      'echo \'{"certificateDays":$days,"cardDays":30,"renewNoticeDays":7,"askedAboutDays":90,"keptDays":60,"checkouts":""}\'\n',
    );
    answers(5);
    Process.runSync('chmod', ['700', client.path]);
    final before = poreloClientInTests;
    poreloClientInTests = client.path;
    addTearDown(() => poreloClientInTests = before);
    await World.startBackend(const <Task>[]);
    World.backend.absent = const Disconnected('Nothing answers here.');
    await World.startApp(tester);
    final here = World.machines.all.firstWhere((machine) => machine.isAlwaysListed);
    addTearDown(() => machineSettings.forget(here.name));
    machineSettings.forget(here.name);
    Future<void> until(int days) async {
      for (var i = 0; i < 100 && machineSettings.of(null)?.certificateDays != days; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await World.settle(tester);
      }
      expect(machineSettings.of(null)?.certificateDays, days);
    }

    await until(5);
    expect(World.machines.watching(here)?.reachability, Reachability.unreachable);
    expect(World.machines.lacksPorelo(here), isFalse);

    // Harm: a person who allowed fewer days since is still certified for the earlier ones.
    answers(1);
    World.shell.goTo(Section.machines);
    await World.settle(tester);
    await tester.tap(find.text('Refresh').first);
    await until(1);
  }, skip: Platform.isWindows); // The program that stands in for porelo-client is a shell script.
}
