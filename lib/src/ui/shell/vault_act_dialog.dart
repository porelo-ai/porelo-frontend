import 'package:material_ui/material_ui.dart';

import '../../app/this_computer.dart';
import '../../app/vault.dart';
import '../../app/vault_acts.dart';
import '../vault_actions.dart';

/// Shows the dialog of [act] on the vault, whose acts [acting] runs: this device named and enrolled, the store opened
/// with it or shut.
Future<void> showVaultAct(BuildContext context, VaultAct act, VaultActing acting) {
  final storage = acting.storage;
  return showDialog<void>(
    context: context,
    builder: (context) => switch (act) {
      VaultAct.enroll => EnrollDialog(
        storage: storage,
        suggested: localHostname(),
        onEnroll: acting.enroll,
        answer: acting.devicesSaid,
      ),
      VaultAct.open => OpenDialog(onOpen: acting.open, answer: acting.devicesSaid),
      VaultAct.shut => ShutDialog(onShut: acting.shut, answer: acting.shutSaid),
    },
  );
}
