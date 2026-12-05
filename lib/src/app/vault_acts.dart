import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'machine_tools.dart';
import 'machines.dart' show Machine;
import 'vault.dart';

/// The acts of the vault's button on one watched machine: enrolling this device, opening the store with it and shutting
/// the store, each only while that machine is still the one watched.
class VaultActing {
  /// Constructor taking the [machine], what is kept for it in [tools], the [backend] it answers by and whether it is
  /// [stillWatching].
  VaultActing({required this.machine, required this.tools, required this.backend, required this.stillWatching});

  /// The machine acted on.
  final Machine machine;

  /// What is kept for the machine.
  final MachineTools tools;

  /// What the machine's daemon is asked through.
  final FleetBackend backend;

  /// Whether the machine is still watched as it was when the act began.
  final bool Function() stillWatching;

  /// The machine's vault.
  Vault get vault => tools.vault;

  /// Where this device's keys are kept.
  KeyslotStorage get storage => vault.devices.store.storage;

  /// What the device enrolment says now: the machine going away is said first.
  String devicesSaid() =>
      !stillWatching() ? '${machine.name} is no longer watched.' : vault.devices.problem ?? vault.devices.said ?? '';

  /// What shutting the store says now.
  String shutSaid() =>
      !stillWatching() ? '${machine.name} is no longer watched.' : vault.problem ?? vault.shut?.words ?? '';

  Future<void> _runIfWatching(Future<void> Function() action) async {
    if (!stillWatching()) return;
    await tools.run(action);
  }

  /// Enrolls this device under [name].
  Future<void> enroll(String name) => _runIfWatching(() => vault.devices.enroll(backend, name));

  /// Opens the store with this device's key, for [minutes], and reads it again.
  Future<void> open(int? minutes) => _runIfWatching(() async {
    await vault.devices.unlock(backend, minutes: minutes);
    if (stillWatching()) await vault.look(backend);
  });

  /// Shuts the store.
  Future<void> shut() => _runIfWatching(() => vault.lock(backend));
}
