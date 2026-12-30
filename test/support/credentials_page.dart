import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/vault.dart';
import 'package:porelo_frontend/src/ui/connections_view.dart';
import 'package:porelo_frontend/src/ui/credentials_blocks.dart';

/// What the page of a machine's credentials was asked to do, in order.
class Asked {
  /// The credentials to remove, by id.
  final removed = <String>[];

  /// The ways into the vault to revoke, by id.
  final revoked = <String>[];

  /// How often the secret a removal left was asked to go.
  int left = 0;
}

/// Shows the page of [connections] and [vault] alone, [width] wide, and answers what it is asked to do.
Future<Asked> showCredentials(
  WidgetTester tester, {
  required Connections connections,
  Vault? vault,
  bool stale = false,
  bool atTheMachine = false,
  List<AdapterInfo>? adapters,
  double width = 1280,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 800);
  addTearDown(tester.view.reset);
  final asked = Asked();
  final filter = TextEditingController();
  addTearDown(filter.dispose);
  final shown = vault ?? Vault(keys: MemoryDeviceKeyStore());
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ConnectionsView(
          connections: connections,
          adapters: adapters,
          onAdd: () {},
          onRemove: (each) => asked.removed.add(each.id),
          onRemoveWhatIsLeft: () => asked.left++,
          vaultPart: VaultPart(
            vault: shown,
            commands: const [],
            atTheMachine: atTheMachine,
            showsDevices: true,
            hostRuns: null,
            onGiveUp: (_) {},
            onRevoke: (slot) => asked.revoked.add(slot.id),
            onGrant: (_) {},
            highlight: null,
            onShown: () {},
          ),
          head: (
            id: 'connections laptop',
            path: const [],
            pathKey: const Key('path'),
            notices: const [],
            stale: stale,
            filter: filter,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return asked;
}

/// A vault that is there, [open] or not, holding [entries] beside [records].
Vault vaultOf({
  bool open = true,
  List<CredentialRecord> records = const [],
  List<Credential> entries = const [],
  List<Keyslot> slots = const [],
}) => Vault(keys: MemoryDeviceKeyStore())
  ..state = VaultState(vault: '/vault', exists: true, readable: open, credentials: entries, records: records)
  ..devices.slots = slots;

/// Taps [key] and lets what opens or closes end, where a running bar never lets the page settle.
Future<void> tapOn(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey<String>(key)));
  await pumpOpen(tester);
}

/// Pumps a menu or a question open or closed.
Future<void> pumpOpen(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
