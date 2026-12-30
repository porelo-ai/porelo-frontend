import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: that VM is this computer under its name
Future<void> thatVmIsThisComputerUnderItsName(WidgetTester tester) =>
    played(tester, 'lima-here The VM is this computer', () async {
      final vm = await theVm(tester);
      expect(vm.isHere, isTrue, reason: '${vm.name} is not this computer');
      expect((await theMachines()).all, hasLength(1), reason: 'the Mac itself is still listed beside its VM');
      await toThePageOfTheVm(tester);
      expect(vm.name, 'porelo');
      await pumpUntilShown(tester, const Key('machine-kind'));
      expect(tester.widget<Text>(find.byKey(const Key('machine-kind'))).data, 'This computer, in a Lima VM');
    });
