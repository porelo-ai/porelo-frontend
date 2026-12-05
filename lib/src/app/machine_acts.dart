import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'emergency_stop.dart';
import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'granting.dart';
import 'machine_actions.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'new_connection.dart';

/// What a person does to one machine from its page or its menu: a connection declared, a key stored or sent, a vault
/// made, opened or looked at, a grant given, the emergency stop. Each act first finds the machine still listed and
/// watched, says so where it is not, and then asks the use cases of [MachineActions] to run it.
class MachineActs {
  /// Constructor taking the machines watched, the use cases run on one machine, how a machine's tools are found and
  /// told to have been left, how a machine not watched yet is said, whether the window is still open, and what runs
  /// after the next frame.
  MachineActs({
    required this.machines,
    required this.stopping,
    required this.actions,
    required this.toolsFor,
    required this.stillWatching,
    required this.notWatchedYet,
    required this.open,
    required this.afterTheFrame,
  });

  /// The machines watched.
  final Machines machines;

  /// What the emergency stop would stop, asked before it is agreed to.
  final EmergencyStop stopping;

  /// The use cases run on one machine, asking the window through what it is given.
  final MachineActions Function() actions;

  /// The tools of a machine, made on first use.
  final MachineTools Function(Machine machine) toolsFor;

  /// Whether the window is open and the tools are still the machine's.
  final bool Function(Machine machine, MachineTools tools) stillWatching;

  /// Says a machine is not watched yet, so nothing was done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Whether the window is still open.
  final bool Function() open;

  /// Runs its argument after the frame being drawn.
  final void Function(void Function() run) afterTheFrame;

  /// Which machine, and in which state, the vault's button was last asked about.
  final Map<Machine, Reachability> vaultAskedFor = <Machine, Reachability>{};

  /// Runs [act] on [on] (the machine acted on where none is named), found listed and watched, with its tools.
  Future<void> _acting(
    Machine? on,
    Future<void> Function(Machine machine, FleetModel fleet, MachineTools tools) act,
  ) async {
    final machine = on ?? machines.current;
    if (!open() || !machines.all.contains(machine)) return;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    await act(machine, fleet, toolsFor(machine));
  }

  /// Asks step by step, through [ask], what to declare, declares it, and brings its value to the machine the way the
  /// wizard settled on. What stays on the view afterwards is the way to try the value again.
  Future<void> addAConnection({
    required Future<NewCredential?> Function(
      Machine machine,
      FleetModel fleet,
      MachineTools tools,
      Future<CredentialDeclared> Function(NewCredential asked) check,
    )
    ask,
    Machine? on,
  }) => _acting(
    on,
    (machine, fleet, tools) => actions().addAConnection(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => stillWatching(machine, tools),
      ask: (check) => ask(machine, fleet, tools, check),
    ),
  );

  /// Stores the declared value by typing it into a terminal on the machine, then reads again.
  Future<void> storeInATerminal({Machine? on}) => _acting(
    on,
    (machine, fleet, tools) => actions().storeInATerminal(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => stillWatching(machine, tools),
    ),
  );

  /// Sends a key to the declared store command on its standard input: a file of this computer's, read at the moment
  /// it is sent, or what was pasted. Answers why nothing was stored, or null once it was.
  Future<String?> sendAKey({String? file, String? pasted, Machine? on}) async {
    final machine = on ?? machines.current;
    if (!open() || !machines.all.contains(machine)) return 'This machine is no longer watched.';
    final fleet = machines.watching(machine);
    if (fleet == null) return '${machine.name} is not answering yet, as it is being opened, so nothing was sent.';
    final tools = toolsFor(machine);
    return actions().sendAKey(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => stillWatching(machine, tools),
      file: file,
      pasted: pasted,
    );
  }

  /// Makes the machine's vault by a passphrase chosen in a terminal there, then asks the machine whether it is there:
  /// the terminal's exit code is not the verdict.
  Future<void> makeTheVault({Machine? on}) => _acting(
    on,
    (machine, fleet, tools) =>
        actions().makeTheVault(machine, fleet: fleet, tools: tools, stillWatching: () => stillWatching(machine, tools)),
  );

  /// Grants what [credential] names, through [grant], then asks the vault again: the grant is kept there.
  Future<void> grant(Credential credential, {required Future<void> Function(Granting granting) grant, Machine? on}) =>
      _acting(on, (machine, fleet, tools) async {
        final vault = tools.vault;
        await grant(Granting(fleet.backend, machine, credential.name));
        if (!stillWatching(machine, tools)) return;
        await tools.run(() => vault.lookAt(fleet.backend, machine.name));
      });

  /// Opens [machine]'s vault by its passphrase, in the terminal [unlockInATerminal] opens there.
  Future<void> unlock(
    Machine machine, {
    required Future<void> Function(Machine machine, List<String> command) unlockInATerminal,
  }) => _acting(
    machine,
    (machine, fleet, tools) => actions().unlock(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => stillWatching(machine, tools),
      unlockInATerminal: (command) => unlockInATerminal(machine, command),
    ),
  );

  /// Asks the machine in the title about its store whenever it becomes the one shown or answers again, so the button
  /// beside the stop is never a guess.
  void keepTheVaultButtonTrue(Machine machine, FleetModel? fleet) {
    // Asked again once the machine is watched: until then it is not answering.
    if (fleet == null) {
      vaultAskedFor.remove(machine);
      return;
    }
    if (vaultAskedFor[machine] == fleet.reachability) return;
    vaultAskedFor[machine] = fleet.reachability;
    if (fleet.reachability != Reachability.connected) return;
    final tools = toolsFor(machine);
    afterTheFrame(() {
      if (stillWatching(machine, tools) && identical(machines.watching(machine), fleet)) {
        unawaited(tools.run(() => tools.vault.lookAt(fleet.backend, machine.name)));
      }
    });
  }

  /// Opens the emergency stop for [on] (the machine acted on where none is named) through [openStop], having first
  /// asked what it would stop. Agreeing is a second, separate act.
  Future<void> stopEverything({
    required Future<void> Function(EmergencyStop stopping, FleetBackend backend) openStop,
    Machine? on,
  }) async {
    final machine = on ?? machines.current;
    if (!open() || !machines.all.contains(machine)) return;
    final backend = machines.watching(machine)?.backend;
    if (backend == null) return notWatchedYet(machine);
    stopping.letItBe();
    unawaited(stopping.consider(backend));
    await openStop(stopping, backend);
    stopping.letItBe();
  }
}
