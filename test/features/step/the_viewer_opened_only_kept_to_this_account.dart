import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';

/// Usage: the viewer opened only {'porelo-checkout-shell-1.png'} kept to this account
Future<void> theViewerOpenedOnlyKeptToThisAccount(WidgetTester tester, String name) async {
  expect(DraftsDesk.opened, hasLength(1), reason: 'one click opens one copy');
  final path = DraftsDesk.opened.single;
  expect(path.split('/').last, name, reason: 'the copy carries the window\'s own name, never the task\'s');
  expect(path, startsWith('${DraftsDesk.drafts.path}/'), reason: 'copies are kept in the window\'s drafts folder');
  expect(path.endsWith('.svg'), isFalse, reason: 'a drawing never reaches an outside program');
  expect(File(path).statSync().mode & 0x1ff, 0x180, reason: 'the copy is this account\'s alone (0600)');
  for (var folder = File(path).parent; folder.path != DraftsDesk.cache.path; folder = folder.parent) {
    if (folder.path == '${DraftsDesk.cache.path}/porelo') break;
    expect(folder.statSync().mode & 0x1ff, 0x1c0, reason: '${folder.path} is this account\'s alone (0700)');
  }
}
