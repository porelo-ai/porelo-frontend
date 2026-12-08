import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: I press Go on once and confirm
Future<void> iPressGoOnOnceAndConfirm(WidgetTester tester) =>
    eachStep(tester, 16, 'I press Go on once and confirm', () async {
      await toTheMachines(tester);
      await tester.tap(machineEntry(EachMachine.host).first);
      await pumpFor(tester);
      await pumpUntilShown(tester, const Key('host-go-on'));
      await tester.tap(find.byKey(const Key('host-go-on')));
      await pumpUntilShown(tester, const Key('host-go-on-confirm'));
      await tester.tap(find.byKey(const Key('host-go-on-confirm')));
      await pumpFor(tester);
    });
