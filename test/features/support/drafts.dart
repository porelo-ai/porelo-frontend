import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';

/// A one-pixel PNG.
final onePixelPng = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// A one-pixel GIF.
final onePixelGif = base64.decode('R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==');

/// A small drawing with nothing in it a guard refuses.
final plainSvg = utf8.encode(
  '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20" viewBox="0 0 40 20">'
  '<rect x="1" y="1" width="38" height="18" fill="#3366cc"/></svg>',
);

/// Bytes of [kind] for a draft a scenario shows.
List<int> draftBytesOf(String kind) => switch (kind) {
  'png' => onePixelPng,
  'gif' => onePixelGif,
  'svg' => plainSvg,
  _ => utf8.encode('not a picture'),
};

/// The draft a machine names for [bytes], numbered [number].
ShownDraft draftNamed(int number, String kind, List<int> bytes, String name) => ShownDraft(
  number: number,
  kind: kind,
  size: bytes.length,
  sha256: crypto.sha256.convert(bytes).toString(),
  at: '2026-12-01T10:00:00Z',
  name: name,
  width: kind == 'svg' ? 40 : 1,
  height: kind == 'svg' ? 20 : 1,
);

/// The desktop a scenario's drafts are kept and opened on: a cache folder of its own, a real `chmod`, and an opener
/// that only records what it was asked to open.
abstract final class DraftsDesk {
  /// The folder the desk's cache lies under.
  static late Directory cache;

  /// Every path the opener was asked to open.
  static final opened = <String>[];

  /// Puts this desk in place of the computer's for one scenario.
  static void install() {
    final before = desk;
    cache = Directory.systemTemp.createTempSync('drafts');
    opened.clear();
    // Linux's desk on every system: the frame under test runs as on Linux wherever it runs, and a Windows desk here
    // makes the whole window wait on the WSL machine it would be.
    desk = LinuxDesk(
      <String, String>{'HOME': cache.path, 'XDG_CACHE_HOME': cache.path},
      run: (executable, arguments) async => Process.runSync(executable, arguments),
      openAndWait: (executable, arguments) async {
        opened.add(arguments.last);
        return ProcessResult(0, 0, '', '');
      },
    );
    addTearDown(() {
      desk = before;
      if (cache.existsSync()) cache.deleteSync(recursive: true);
    });
  }

  /// The folder every copy of the scenario lies under.
  static Directory get drafts => Directory(desk.join(<String>[desk.cache, 'drafts']));
}
