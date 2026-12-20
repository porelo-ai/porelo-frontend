import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/choose_folder_dialog.dart';

import '../features/support/world.dart';
import '../support/fake_sources.dart';

void main() {
  late FakeSources machine;
  CheckoutReading? answered;
  String? folder;

  Future<void> open(WidgetTester tester, {bool ofACheckout = true, Size size = const Size(1280, 900)}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    answered = null;
    folder = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                if (ofACheckout) {
                  answered = await chooseACheckout(context, sources: machine, machine: 'saturn', thisComputer: false);
                } else {
                  folder = await chooseAFolder(
                    context,
                    sources: machine,
                    machine: 'saturn',
                    thisComputer: false,
                    making: 'api-web',
                  );
                }
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await World.settle(tester);
  }

  VoidCallback? use(WidgetTester tester) =>
      tester.widget<ButtonStyleButton>(find.byKey(const Key('folder-use'))).onPressed;

  setUp(() {
    machine = FakeSources()
      ..putAFolder('/home/me/empty')
      ..putAFolder('/home/me/shut', readable: false)
      ..putACheckout('/home/me/src/tools', branch: 'feature/x', origin: 'https://example.org/acme/tools.git');
  });

  // Harm: the dialog cannot be worked without a pointer, or Enter in it starts something else.
  testWidgets('a checkout is found and chosen with the keyboard alone', (tester) async {
    await open(tester);
    expect(use(tester), isNull, reason: 'none is chosen yet');
    await tester.enterText(find.byKey(const Key('folder-filter')), 'sr');
    await World.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await World.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(find.byKey(const ValueKey<String>('folder /home/me/src/tools')), findsOneWidget);
    expect(use(tester), isNull, reason: 'a folder opened is no checkout chosen');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await World.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(find.text('/home/me/src/tools'), findsOneWidget);
    expect(find.textContaining('On branch feature/x'), findsOneWidget);
    use(tester)!();
    await World.settle(tester);
    expect((answered?.path, answered?.branch), ('/home/me/src/tools', 'feature/x'));
  });

  // Harm: a folder nobody can enter is taken for the place of a checkout, which the machine then cannot make.
  testWidgets('a folder without access is said and opens nothing', (tester) async {
    await open(tester, ofACheckout: false);
    expect(find.text('no access'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('folder /home/me/shut')));
    await World.settle(tester);
    expect(find.text('/home/me'), findsOneWidget, reason: 'the home stays the folder chosen');
    expect(machine.asked.where((each) => each.contains('/home/me/shut')), isEmpty);
    use(tester)!();
    await World.settle(tester);
    expect(folder, '/home/me');
  });

  // Harm: a machine that does not answer reads as one with no folders, and a folder is used nobody saw.
  testWidgets('a machine that does not answer is said by its name, holds the button and is asked again', (
    tester,
  ) async {
    machine.failing['Folder'] = const VarlinkDisconnected('gone');
    await open(tester, ofACheckout: false);
    expect(tester.widget<Text>(find.byKey(const Key('folder-problem'))).data, contains('saturn'));
    expect(find.text('No folder here.'), findsNothing);
    expect(use(tester), isNull);
    machine.failing.clear();
    await tester.tap(find.byKey(const Key('folder-again')));
    await World.settle(tester);
    expect(find.byKey(const ValueKey<String>('folder /home/me/src')), findsOneWidget);
    expect(use(tester), isNotNull);
  });

  // Harm: on a narrow window the button that uses the folder, or the list, lies outside the screen.
  testWidgets('the dialog fits a narrow window', (tester) async {
    machine.putACheckout(
      '/home/me/src/a-checkout-with-a-name-that-does-not-fit-on-a-narrow-window',
      origin: 'https://example.org/an-organization-with-a-long-name/a-repository-with-quite-a-long-name.git',
    );
    await open(tester, size: const Size(390, 800));
    await tester.tap(find.byKey(const ValueKey<String>('folder /home/me/src')));
    await World.settle(tester);
    await tester.tap(find.textContaining('a-checkout-with-a-name'));
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('On no branch'), findsOneWidget);
    expect(tester.getRect(find.byKey(const Key('folder-use'))).bottom, lessThanOrEqualTo(800));
  });
}
