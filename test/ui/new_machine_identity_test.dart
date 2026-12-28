// Linux only: the public key is written with the owner-only mode of a POSIX file.
@Tags(<String>['linux'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/identity.dart';

import '../features/step/i_choose.dart';
import '../features/step/i_go_on.dart';
import '../features/step/i_open_the_machine_dialog.dart';
import '../features/step/i_say_it_is_called.dart';
import '../features/step/i_use_my_person_identity.dart';
import '../features/support/world.dart';
import '../support/persons_card.dart';

/// Opens the wizard of a new machine from the whole window and uses the identity [card] gives.
Future<void> _useIdentity(WidgetTester tester, Map<String, Object?>? card) async {
  await World.startBackend(World.work);
  await World.startApp(tester, identity: IdentityModel(Identity(run: showingCard(card))));
  await iOpenTheMachineDialog(tester);
  await iChoose(tester, 'Yes: I may run commands as root there');
  await iSayItIsCalled(tester, 'the build machine');
  await iChoose(tester, 'A new machine');
  await iGoOn(tester);
  await iUseMyPersonIdentity(tester);
  await World.settle(tester);
}

bool _goesOn(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(find.byKey(const Key('setup-next'))).onPressed != null;

void main() {
  // Harm: a new machine can never be set up, since the window gives its wizard no card and every person is refused.
  testWidgets('a card whose key the agent holds takes the wizard on with that key', (tester) async {
    await _useIdentity(tester, personsCard);
    expect(find.textContaining('Your person identity is selected'), findsOneWidget);
    expect(_goesOn(tester), isTrue);
    final file = File('${World.setup.home.path}/.ssh/porelo-person-${'a' * 16}.pub');
    expect(file.readAsStringSync(), '${personsCard['key']}\n');
  });

  // Harm: a person without a card is told to unlock a key they do not have.
  testWidgets('without a card the first step says so and where one is made', (tester) async {
    await _useIdentity(tester, null);
    expect(
      find.text('You have no card on this computer yet. Make it under “My cards & keys”, then use your identity here.'),
      findsOneWidget,
    );
    expect(_goesOn(tester), isFalse);
  });

  // Harm: a person whose KeePassXC is locked is sent to make a second card.
  testWidgets('a key the agent does not hold is said, and where it shows', (tester) async {
    await _useIdentity(tester, {...personsCard, 'agent': 'not-held', 'agent_holds_key': false});
    expect(
      find.text(
        'Your SSH agent does not hold your key. Open KeePassXC and load the entry. “My cards & keys” shows whether '
        'your key is ready.',
      ),
      findsOneWidget,
    );
    expect(_goesOn(tester), isFalse);
  });

  // Harm: a person who only wanted to look has base packages and a package source on a server they did not decide on.
  testWidgets('what the list already changes on the server is said before it is asked for', (tester) async {
    await _useIdentity(tester, personsCard);
    await World.tapInView(tester, 'setup-next');
    expect(find.textContaining('and here only checks that this works'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('new-host')), '203.0.113.10');
    await World.settle(tester);
    await World.tapInView(tester, 'try-root-login');
    expect(World.setup.asRootRan, isEmpty, reason: 'the step before only checks');
    await World.tapInView(tester, 'setup-next');
    expect(find.byKey(const Key('list-packages')), findsOneWidget);
    expect(
      find.textContaining('“See what it can install” already changes the machine: it puts the script'),
      findsOneWidget,
    );
    expect(find.textContaining('nothing changes until'), findsNothing);
    expect(World.setup.asRootRan, isEmpty);
  });
}
