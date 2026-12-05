import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';

import '../../support/kept_private.dart';
import '../support/drafts.dart';

/// Usage: the viewer opened only {'porelo-checkout-shell-1.png'} kept to this account
Future<void> theViewerOpenedOnlyKeptToThisAccount(WidgetTester tester, String name) async {
  expect(DraftsDesk.opened, hasLength(1), reason: 'one click opens one copy');
  final path = DraftsDesk.opened.single;
  final separator = desk.join(const <String>['', '']);
  expect(path.split(separator).last, name, reason: 'the copy carries the window\'s own name, never the task\'s');
  expect(
    path,
    startsWith('${DraftsDesk.drafts.path}$separator'),
    reason: 'copies are kept in the window\'s drafts folder',
  );
  expect(path.endsWith('.svg'), isFalse, reason: 'a drawing never reaches an outside program');
  // Held on Windows: the frame runs on Linux's desk there, so chmod, not icacls, kept the copy; drafts_test checks the
  // ACL Windows really gives it.
  if (Platform.isWindows) return;
  expectTheOwnersAlone(File(path), mode: 0x180);
  // Every folder the window made on the way, up to the cache the desk names.
  for (var folder = File(path).parent; folder.path != desk.cache; folder = folder.parent) {
    expectTheOwnersAlone(folder, mode: 0x1c0);
  }
}
