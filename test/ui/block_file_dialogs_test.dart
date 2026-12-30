import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show BlockRefusal;
import 'package:porelo_frontend/src/ui/pick_a_file.dart';
import 'package:porelo_frontend/src/ui/shell/shell_block_frame.dart';
import 'package:porelo_frontend/src/ui/shell_services.dart';
import 'package:porelo_frontend/src/ui/work_page.dart';

Matcher _refused(String name) => throwsA(isA<BlockRefusal>().having((each) => each.name, 'name', name));

/// What this system opens as a device.
final _device = Platform.isWindows ? 'NUL' : '/dev/null';

void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('block-files');
    final opened = openABlocksFile;
    final placed = placeABlocksFile;
    addTearDown(() {
      openABlocksFile = opened;
      placeABlocksFile = placed;
      folder.deleteSync(recursive: true);
    });
  });

  Future<ShellBlockFrame> frame(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    final work = WorkView();
    addTearDown(work.dispose);
    Never unused() => throw StateError('not used by a file dialog');
    return ShellBlockFrame(
      mounted: () => true,
      services: unused,
      context: () => context,
      workView: work,
      openPageMachine: (_) => unused(),
      beforeNavigation: (_, _) => unused(),
      notWatchedYet: (_) => unused(),
      openWork: unused,
      openSessionOn: (_, {on}) => unused(),
      unlockMachine: (_) => unused(),
      signInOn: (_, _) => unused(),
      openNeedsYouRow: (_) => unused(),
      sayOn: (_, {on}) => unused(),
      openChat: (_, _, _) => unused(),
      showConsoleIn: (_, _, _) => unused(),
      closeConsoleIn: (_) => unused(),
      isInNoOrganization: (_, _) => unused(),
    );
  }

  // Harm: a block reads a folder or a device as if it were the file the person chose.
  testWidgets('a file is answered by its path, and what is no file is refused', (tester) async {
    final made = await frame(tester);
    final file = File('${folder.path}/a.png')..writeAsStringSync('x');
    openABlocksFile = () async => file.path;
    expect(await made.chooseFile(), file.path);
    openABlocksFile = () async => null;
    expect(await made.chooseFile(), isNull);
    openABlocksFile = () async => folder.path;
    await expectLater(made.chooseFile(), _refused('NotAFile'));
    openABlocksFile = () async => _device;
    await expectLater(made.chooseFile(), _refused('NotAFile'));
  });

  // Harm: a file of the person's is written over without their word, or they are shown another name than its own.
  testWidgets('a file that stands there is replaced only on the person\'s word, its path written out', (tester) async {
    final made = await frame(tester);
    final turned = String.fromCharCode(0x202e);
    final file = File('${folder.path}/a${turned}gnp.exe')..writeAsStringSync('x');
    placeABlocksFile = ({suggestedName}) async => '${folder.path}/$suggestedName';
    expect(await made.chooseSaveLocation('new.png', wanted: () => true), '${folder.path}/new.png');
    expect(find.byType(AlertDialog), findsNothing);

    placeABlocksFile = ({suggestedName}) async => file.path;
    for (final (press, answer) in [('Cancel', null), ('Replace it', file.path)]) {
      final asked = made.chooseSaveLocation('new.png', wanted: () => true);
      await tester.pumpAndSettle();
      expect(find.textContaining(r'a\u{202e}gnp.exe'), findsOneWidget);
      expect(find.textContaining(turned), findsNothing);
      expect(fileDialogStands, isTrue, reason: 'the question belongs to the dialog');
      await tester.tap(find.widgetWithText(TextButton, press));
      await tester.pumpAndSettle();
      expect(await asked, answer);
    }

    placeABlocksFile = ({suggestedName}) async => folder.path;
    await expectLater(made.chooseSaveLocation('new.png', wanted: () => true), _refused('NotAFile'));
    placeABlocksFile = ({suggestedName}) async => _device;
    await expectLater(made.chooseSaveLocation('new.png', wanted: () => true), _refused('NotAFile'));
    final dangling = Link('${folder.path}/link.png')..createSync('${folder.path}/nowhere');
    placeABlocksFile = ({suggestedName}) async => dangling.path;
    final linked = made.chooseSaveLocation('new.png', wanted: () => true);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(await linked, isNull);

    placeABlocksFile = ({suggestedName}) async => file.path;
    expect(await made.chooseSaveLocation('new.png', wanted: () => false), isNull);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing, reason: 'nobody waits for the answer');
  });

  // Harm: a second dialog takes the answer meant for the first, and a file goes where it was not meant to.
  testWidgets('one file dialog stands at a time, the window\'s own and a block\'s alike', (tester) async {
    final made = await frame(tester);
    final own = Completer<String?>();
    final first = oneFileDialog(() => own.future);
    await expectLater(made.chooseFile(), _refused('DialogOpen'));
    await expectLater(made.chooseSaveLocation('a.png', wanted: () => true), _refused('DialogOpen'));
    await expectLater(made.chooseDirectory(null), _refused('DialogOpen'));
    own.complete('/tmp/own');
    expect(await first, '/tmp/own');

    final block = Completer<String?>();
    openABlocksFile = () => block.future;
    final asked = made.chooseFile();
    expect(await pickWithTheDesktop(), isNull);
    expect(await pickFolderWithTheDesktop(), isNull);
    expect(await chooseWithTheDesktop(), isNull);
    block.completeError(const FileSystemException('no portal'));
    await expectLater(asked, _refused('DialogFailed'));
    expect(fileDialogStands, isFalse, reason: 'a failed dialog leaves the next one free');
  });
}
