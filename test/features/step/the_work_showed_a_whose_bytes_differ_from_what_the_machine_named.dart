import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';
import '../support/world.dart';

/// Usage: the work {'porelo-checkout-shell'} showed a {'png'} whose bytes differ from what the machine named
Future<void> theWorkShowedAWhoseBytesDifferFromWhatTheMachineNamed(
  WidgetTester tester,
  String work,
  String kind,
) async {
  final bytes = draftBytesOf(kind);
  final named = draftNamed(1, kind, bytes, 'named.png');
  final sent = List<int>.of(bytes)..[bytes.length - 1] ^= 0xff;
  World.backend.showDraft(work, named, sent);
  await World.settle(tester);
}
