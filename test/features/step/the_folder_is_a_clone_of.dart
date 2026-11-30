import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the folder {'/home/me/checkout'} is a clone of {'git@github.com:acme/checkout.git'}
Future<void> theFolderIsACloneOf(WidgetTester tester, String folder, String origin) async {
  World.clonesHere[folder] = origin;
}
