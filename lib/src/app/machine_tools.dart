import 'agent_inventory.dart';
import 'authentication.dart';
import 'clean_up.dart';
import 'connections.dart';
import 'device_key.dart';
import 'host_readiness.dart';
import 'installation.dart';
import 'vault.dart';

/// Observations and pending answers belonging to exactly one watched machine.
class MachineTools {
  /// Creates independent observations sharing only this device's key store.
  MachineTools(DeviceKeyStore keys)
    : _ownsModels = true,
      vault = Vault(keys: keys),
      connections = Connections(),
      inventory = AgentInventory(),
      authentication = Authentication(),
      readiness = HostReadiness(),
      installation = MachineInstallation() {
    _shareAnswers();
  }

  /// Keeps the observations supplied by the application for its initial machine.
  MachineTools.existing({
    required this.vault,
    required this.connections,
    required this.inventory,
    required this.authentication,
    required this.readiness,
  }) : _ownsModels = false,
       installation = MachineInstallation() {
    _shareAnswers();
  }

  /// The vault and the credentials are the same call's answer, so neither is shown older than the other.
  void _shareAnswers() {
    final answers = connections.answers = vault.answers;
    answers
      ..join(vault, vault.take)
      ..join(connections, connections.take);
  }

  /// The machine's vault, never another machine's pending answer.
  final Vault vault;

  /// The machine's declared connections.
  final Connections connections;

  /// The machine's installed agents.
  final AgentInventory inventory;

  /// The machine's providers and credential imports.
  final Authentication authentication;

  /// The machine's readiness checks.
  final HostReadiness readiness;

  /// The machine's installation and its features; always this machine's own, never supplied by the application.
  final MachineInstallation installation;

  /// The clean-up of what is left over on the machine; always this machine's own.
  final CleanUp cleanUp = CleanUp();

  final bool _ownsModels;
  int _pending = 0;
  bool _released = false;

  /// Whether the machine is no longer watched.
  bool get released => _released;

  /// Keeps observations alive until this asynchronous action has delivered its final notification.
  Future<T> run<T>(Future<T> Function() action) async {
    if (_released) throw StateError('This machine page has been closed.');
    _pending++;
    try {
      return await action();
    } finally {
      _pending--;
      if (_released && _pending == 0) _dispose();
    }
  }

  /// Releases frame-owned observations once their pending actions finish.
  void dispose() {
    if (_released) return;
    _released = true;
    if (_ownsModels) connections.letGo();
    if (_pending == 0) _dispose();
  }

  void _dispose() {
    installation.dispose();
    cleanUp.dispose();
    // Supplied observations are still listened to and eventually disposed by the application.
    if (!_ownsModels) return;
    vault.devices.dispose();
    vault.dispose();
    connections.dispose();
    inventory.dispose();
    authentication.dispose();
    readiness.dispose();
  }
}
