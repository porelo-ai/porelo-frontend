import 'package:flutter_test/flutter_test.dart';

/// Usage: the name is said to be taken by {'this machine'}
Future<void> theNameIsSaidToBeTakenBy(WidgetTester tester, String machine) async {
  expect(find.text('A machine called $machine is on the list already.'), findsOneWidget);
}
