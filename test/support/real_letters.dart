import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the letters the window is drawn with, for a test that depends on how wide words are: the ones a test draws
/// with otherwise are all as wide as high.
Future<void> loadRealLetters() async {
  var sdk = Platform.environment['FLUTTER_ROOT'] ?? '';
  if (sdk.isEmpty) sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final loader = FontLoader('Roboto');
  for (final weight in const ['Regular', 'Medium', 'Bold']) {
    final file = File('$sdk/bin/cache/artifacts/material_fonts/Roboto-$weight.ttf');
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}
