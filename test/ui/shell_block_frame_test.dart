import 'dart:io' show FileSystemException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/forge.dart' show MemoryForgeTokens;
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/ui/shell/shell_block_frame.dart';
import 'package:porelo_frontend/src/ui/work_page.dart';

void main() {
  /// The frame of a mounted window whose token hand-on ends as [handOn] does, with every other port unused.
  Future<(ShellBlockFrame, List<String>)> frame(WidgetTester tester, Future<void> Function() handOn) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    final forges = ForgeConnection(MemoryForgeTokens());
    addTearDown(forges.dispose);
    final work = WorkView();
    addTearDown(work.dispose);
    final asked = <String>[];
    Never unused() => throw StateError('not used by a hand-on');
    return (
      ShellBlockFrame(
        mounted: () => true,
        services: unused,
        context: () => context,
        forges: () => forges,
        workView: work,
        openPageMachine: (_) => unused(),
        beforeNavigation: (_, _) => unused(),
        notWatchedYet: (_) => unused(),
        openWork: unused,
        openSessionOn: (_, {on}) => unused(),
        unlockMachine: (_) => unused(),
        openNeedsYouRow: (_) => unused(),
        sayOn: (_, {on}) => unused(),
        openChat: (_, _, _) => unused(),
        showConsoleIn: (_, _, _) => unused(),
        closeConsoleIn: (_) => unused(),
        handOn: (_, origin, given) async {
          expect(given, same(forges));
          asked.add(origin);
          await handOn();
        },
      ),
      asked,
    );
  }

  // Harm: a token the person did not hand on is taken by a block as handed on.
  testWidgets('a hand-on refused in the dialog answers the block false', (tester) async {
    final (made, asked) = await frame(tester, () async => throw const OrganizationRefused('canceled'));
    expect(await made.handOnForgeTokenHere('https://github.com'), isFalse);
    expect(asked, ['https://github.com']);
  });

  // Harm: as above, for a hand-on that failed: the window keeps it a plain no, never a yes.
  testWidgets('a hand-on that fails answers the block false', (tester) async {
    final (made, _) = await frame(tester, () async => throw const FileSystemException('the vault could not be read'));
    expect(await made.handOnForgeTokenHere('https://github.com'), isFalse);
  });

  // Harm: a token that stands there now is said to be missing, and the block asks for it again.
  testWidgets('a hand-on that ends answers the block true', (tester) async {
    final (made, _) = await frame(tester, () async {});
    expect(await made.handOnForgeTokenHere('https://github.com'), isTrue);
  });

  // Harm: a token goes to an address that only looks like the forge.
  testWidgets('a forge not named as an https origin alone is never handed a token', (tester) async {
    final (made, asked) = await frame(tester, () async {});
    expect(await made.handOnForgeTokenHere('http://github.com'), isFalse);
    expect(asked, isEmpty);
  });
}
