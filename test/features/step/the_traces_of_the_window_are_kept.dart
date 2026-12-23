import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';

/// Usage: the traces of the window are kept
Future<void> theTracesOfTheWindowAreKept(WidgetTester tester) async {
  KeptSpans.start();
  addTearDown(() => Trace.sink = null);
}
