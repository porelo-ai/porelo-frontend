import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/planner.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/planning_embedding.dart';
import 'package:porelo_planning/porelo_planning.dart' show PlanningVaultUnlock;

void main() {
  // Harm: the board's notice opens nothing, opens a vault the planner does not read, or says open what is still shut.
  test('the window opens this computer\'s vault for its planner, and says open only where Porelo says so', () async {
    var unlocks = 0;
    final host = ShellPlanningHost(
      ShellModel(),
      needsYou: () {},
      unlock: () async => unlocks++,
      vaultOpen: () async => true,
    );

    expect(host, isA<PlanningVaultUnlock>());
    expect(await host.unlockVault(provider: LocalPlanner.name), isTrue);
    expect(unlocks, 1);
  });

  test('an unlock after which the vault is still shut, or unanswered, is no open vault', () async {
    final host = ShellPlanningHost(ShellModel(), needsYou: () {}, unlock: () async {}, vaultOpen: () async => false);
    expect(await host.unlockVault(provider: LocalPlanner.name), isFalse);
  });

  test('an unlock the window can no longer ask for is no open vault, and its vault is not asked', () async {
    var asked = false;
    final host = ShellPlanningHost(
      ShellModel(),
      needsYou: () {},
      unlock: () async => throw StateError('closed'),
      vaultOpen: () async => asked = true,
    );
    expect(await host.unlockVault(provider: LocalPlanner.name), isFalse);
    expect(asked, isFalse);
  });

  test('another provider\'s vault, or a window without the unlock, opens nothing', () async {
    var unlocks = 0;
    final host = ShellPlanningHost(
      ShellModel(),
      needsYou: () {},
      unlock: () async => unlocks++,
      vaultOpen: () async => true,
    );
    expect(await host.unlockVault(provider: 'another-planner'), isFalse);
    expect(unlocks, 0);
    expect(await ShellPlanningHost(ShellModel(), needsYou: () {}).unlockVault(provider: LocalPlanner.name), isFalse);
  });

  test('a second ask while the first waits on the person shares its answer and opens nothing more', () async {
    var unlocks = 0;
    final person = Completer<void>();
    final host = ShellPlanningHost(
      ShellModel(),
      needsYou: () {},
      unlock: () {
        unlocks++;
        return person.future;
      },
      vaultOpen: () async => true,
    );

    final first = host.unlockVault(provider: LocalPlanner.name);
    final second = host.unlockVault(provider: LocalPlanner.name);
    person.complete();

    expect(await Future.wait([first, second]), [true, true]);
    expect(unlocks, 1);
  });
}
