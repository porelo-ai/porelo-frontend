import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/ui/release_notices.dart';

import '../features/support/world.dart';

void main() {
  // Harm: an approval that may have reached the forge is said as one the machine is only too old to speak of.
  testWidgets('an approval whose answer cannot be read says that what it sent is not known', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotEverywhere(
            held: SourcesHeld(
              machine: FakeBackend(const <Task>[]),
              project: 'checkout',
              push: 'fix',
              commit: '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d',
              branch: 'porelo/fix',
              directories: null,
              sources: null,
              unread: true,
            ),
            busy: false,
            onApproveAgain: () {},
          ),
        ),
      ),
    );

    expect(find.textContaining('what reached the forge is not known'), findsOneWidget);
    expect(find.textContaining('Not every repository'), findsNothing);
    expect(find.textContaining('does not say what each repository got'), findsNothing);
  });
}
