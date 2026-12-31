import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/carry_credential_dialog.dart';

import '../features/step/a_backend_with_work_on_it.dart';
import '../features/step/a_host_that_carries_credentials.dart';
import '../features/step/i_import_from_this_computer.dart';
import '../features/step/i_open_the_provider.dart';
import '../features/step/i_pick_to_carry.dart';
import '../features/step/i_show_what_this_machine_can_authenticate_against.dart';
import '../features/step/i_switch_to_the_machine.dart';
import '../features/step/the_app_is_running.dart';
import '../features/step/the_carry_says.dart';
import '../features/step/the_vault_here_holds_of_kind.dart';
import '../features/support/carrying.dart';
import '../features/support/world.dart';

final _dialog = find.byType(CarryCredentialDialog);
final _says = find.byKey(const Key('carry-says'));

CarryingFakeBackend get _here => World.here;
CarryingFakeBackend get _host => World.elsewhere as CarryingFakeBackend;

/// The dialog on the host's page, with the vault's API key picked and carried as far as something holds it.
Future<void> _carry(WidgetTester tester) async {
  await iPickToCarry(tester, 'vault other-provider-api-key');
  await tester.tap(find.byKey(const Key('carry-it')));
  await World.settle(tester);
}

Future<void> _open(WidgetTester tester) async {
  await aBackendWithWorkOnIt(tester);
  await theAppIsRunning(tester);
  await aHostThatCarriesCredentials(tester, 'elsewhere');
  await iSwitchToTheMachine(tester, 'elsewhere');
  await iShowWhatThisMachineCanAuthenticateAgainst(tester);
  await theVaultHereHoldsOfKind(tester, 'other-provider', 'api-key');
  await iOpenTheProvider(tester, 'Another Provider');
  await iImportFromThisComputer(tester, 'other-provider');
}

/// The ways a person puts the dialog away.
final _ways = <String, Future<void> Function(WidgetTester tester)>{
  'Cancel': (tester) => tester.tap(find.text('Cancel')),
  'the escape key': (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
  'a press beside it': (tester) => tester.tapAt(const Offset(4, 4)),
};

/// What becomes of a carry the person cancels.
void main() {
  for (final MapEntry(key: way, value: leave) in _ways.entries) {
    // Harm: a key reaches a host after the person said no.
    testWidgets('$way while the host makes its key takes nothing from this computer', (tester) async {
      await _open(tester);
      final held = _host.receiverHeld = Completer<void>();
      await _carry(tester);
      expect(_host.receiversAsked, 1);
      await leave(tester);
      // Answered at once, while the dialog still fades.
      await tester.pump();
      held.complete();
      await World.settle(tester);
      expect(_dialog, findsNothing);
      expect(_here.sealsAsked, isEmpty);
      expect(_host.receiptsAsked, isEmpty);
    });

    testWidgets('$way while this computer seals hands the host nothing', (tester) async {
      await _open(tester);
      final held = _here.sealHeld = Completer<void>();
      await _carry(tester);
      expect(_here.sealsAsked, hasLength(1));
      await leave(tester);
      await tester.pump();
      held.complete();
      await World.settle(tester);
      expect(_dialog, findsNothing);
      expect(_host.receiptsAsked, isEmpty);
      expect(_host.kindsOf('other-provider'), isEmpty);
    });

    // Harm: the person takes the key for not carried, while the host holds it.
    testWidgets('$way once the host was given it is said to be too late, and then what became of it', (tester) async {
      await _open(tester);
      final held = _host.receiptHeld = Completer<void>();
      await _carry(tester);
      expect(_host.receiptsAsked, hasLength(1));
      await leave(tester);
      await World.settle(tester);
      expect(_dialog, findsOneWidget);
      await theCarrySays(tester, 'The host was given it already, so this cannot be canceled.');
      held.complete();
      await World.settle(tester);
      await theCarrySays(tester, 'Too late to cancel. Carried: the host holds it as other-provider.');
      await tester.tap(find.text('Close'));
      await World.settle(tester);
      expect(_dialog, findsNothing);
    });
  }

  for (final MapEntry(key: way, value: leave) in _ways.entries) {
    // Harm: the dialog closes on a key the host was just given, and nobody learns what became of it.
    testWidgets('$way right as the host is given it leaves the dialog standing', (tester) async {
      await _open(tester);
      final sealed = _here.sealHeld = Completer<void>();
      final held = _host.receiptHeld = Completer<void>();
      await _carry(tester);
      sealed.complete();
      // Handed on, and nothing drawn since.
      await tester.idle();
      expect(_host.receiptsAsked, hasLength(1));
      await leave(tester);
      await World.settle(tester);
      expect(_dialog, findsOneWidget);
      await theCarrySays(tester, 'The host was given it already, so this cannot be canceled.');
      held.complete();
      await World.settle(tester);
    });
  }

  // Harm: a carry nobody canceled says that it was, since an earlier one in the dialog was.
  testWidgets('a carry nobody cancels says what became of it alone, also after one that was', (tester) async {
    await _open(tester);
    _host.holds('other-provider', 'api-key');
    final held = _host.receiptHeld = Completer<void>();
    await _carry(tester);
    await tester.tap(find.text('Cancel'));
    await World.settle(tester);
    held.complete();
    await World.settle(tester);
    await theCarrySays(tester, 'The host already holds other-provider and kept it.');
    await tester.tap(find.text('Replace it on the host'));
    await World.settle(tester);
    expect(tester.widget<Text>(_says).data, 'Carried: the host holds it as other-provider.');
  });

  // Harm: the person is told that it could not be carried, and the host holds it.
  testWidgets('an answer lost once the host was given it says that the host may hold it', (tester) async {
    await _open(tester);
    final held = _host.receiptHeld = Completer<void>();
    await _carry(tester);
    held.completeError(const Disconnected('the line went away'));
    await World.settle(tester);
    await theCarrySays(tester, 'The host was given it and may hold it; its answer did not arrive: ');
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await World.settle(tester);
    expect(_dialog, findsNothing);
  });

  // Harm: the person looks on the host for a key that never left this computer.
  testWidgets('a call that never went out does not say that the host may hold it', (tester) async {
    await _open(tester);
    final held = _host.receiptHeld = Completer<void>();
    await _carry(tester);
    held.completeError(const NotNow('the machine is stopped', stopped: true));
    await World.settle(tester);
    await theCarrySays(tester, 'It could not be carried: ');
  });
}
