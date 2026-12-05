import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the key {'SHA256:personalKeyOfThePerson'} was kept for {'ssh://git@github.com/acme/money.git'}, from {'AGENT'}
///
/// Exactly one key, as a push exception at the instance the machine named: a wider one forwards with a key nobody chose.
Future<void> theKeyWasKeptForFrom(WidgetTester tester, String key, String address, String source) async {
  final kept = World.backend.declared.single;
  expect(kept.kind, 'ssh-key');
  expect(kept.instance.address, 'https://github.com/');
  expect(kept.exception?.service, 'git');
  expect(kept.exception?.functions, <String>['push']);
  expect(kept.location, key);
  expect(kept.source, source);
}
