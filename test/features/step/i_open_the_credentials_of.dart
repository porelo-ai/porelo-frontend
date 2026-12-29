import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../support/world.dart';

/// Usage: I open the credentials of {'the build machine'}
///
/// Its entry in the side bar, which is there before the machine answered.
Future<void> iOpenTheCredentialsOf(WidgetTester tester, String machine) =>
    World.tapInView(tester, 'rail ${ShellPlace.machineKey(machine)} ${MachineSection.credentials.name}');
