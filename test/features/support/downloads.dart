import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/shell_services.dart' show placeABlocksFile;

import 'world.dart';

/// The folder of this computer the files of a test are saved in.
late Directory downloads;

/// Has the desktop's save dialog answer [name] in a folder of the test's own; null puts it away.
void saveAs(String? name) {
  final before = placeABlocksFile;
  downloads = Directory.systemTemp.createTempSync('downloads-');
  final at = downloads;
  addTearDown(() {
    placeABlocksFile = before;
    at.deleteSync(recursive: true);
  });
  placeABlocksFile = ({suggestedName}) async => name == null ? null : '${at.path}/$name';
}

/// What the file of [bytes] in a task holds: no part of it is as another.
Uint8List contentOf(int bytes) => Uint8List.fromList([for (var i = 0; i < bytes; i++) (i * 31 + i ~/ 251) % 253]);

/// Puts a file of [bytes] at [path] into every task, with the folders that lead to it.
void putIntoTheTasks(String path, int bytes) {
  World.backend.inTheTask[path] = contentOf(bytes);
  final at = path.lastIndexOf('/');
  final folders = World.backend.foldersInTheTask;
  folders
      .putIfAbsent(path.substring(0, at), () => <FolderEntry>[])
      .add(FolderEntry(name: path.substring(at + 1), path: path, kind: FolderEntryKind.file, bytes: bytes));
}

/// Presses the row of [path] in the dialog a file is chosen in, scrolled to first.
Future<void> pressTheFile(WidgetTester tester, String path) async {
  final row = find.byKey(ValueKey<String>('folder $path'));
  if (row.hitTestable().evaluate().isEmpty) {
    final list = find.descendant(of: find.byKey(const Key('choose-folder')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(row, 60, scrollable: list.last);
    await tester.ensureVisible(row);
    await World.settle(tester);
  }
  await tester.tap(row);
  await World.settle(tester);
}

/// Lets what is read and written on this computer go on, which the widget test's clock does not carry, until [done].
Future<void> letItGoOn(WidgetTester tester, bool Function() done) async {
  for (var round = 0; round < 2000 && !done(); round++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(
    done(),
    isTrue,
    reason:
        'it went on for 2000 rounds and did not come there; the window says '
        '"${tester.widget<Text>(find.byKey(const Key('status-line'))).data}", and was asked for '
        '${World.backend.partsOut}',
  );
  await World.settle(tester);
}
