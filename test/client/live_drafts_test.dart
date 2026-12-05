@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/svg_guard.dart';

/// Reads a task's drafts from a **real** `porelod`, as the window does.
///
/// Skipped unless a daemon and a task that showed pictures are named:
///
/// ```bash
/// PORELO_SOCKET=$XDG_RUNTIME_DIR/porelo/porelod.sock PORELO_DRAFTS_TASK=<task> \
///   flutter test test/client/live_drafts_test.dart
/// ```
///
/// The task is one whose project allows `Show` and that showed at least one raster picture; where it also showed a
/// drawing, the drawing is the cleaned one the window's own guard lets through.
void main() {
  final socket = Platform.environment['PORELO_SOCKET'] ?? '';
  final task = Platform.environment['PORELO_DRAFTS_TASK'] ?? '';
  final there = socket.isNotEmpty && task.isNotEmpty && (File(socket).existsSync() || Link(socket).existsSync());

  group('a task\'s drafts on a running daemon', () {
    late PoreloClient client;

    setUpAll(() async {
      client = await PoreloClient.connect(Backend(socketPath: socket, label: 'the live daemon'));
    });

    test('the first answer lists what the task showed, and every draft reads whole and checked', () async {
      final first = await client.shown(task).first.timeout(const Duration(seconds: 30));

      expect(first.whole, isTrue);
      expect(first.drafts, isNotEmpty, reason: 'the task showed at least one picture');
      for (final draft in first.drafts) {
        expect(draft.known, isTrue, reason: 'draft ${draft.number} is of a kind the window opens: ${draft.kind}');
        expect(draft.dropped, isFalse, reason: 'a first answer lists only what is kept');
        final bytes = await client.shownContent(task, draft);
        expect(bytes, hasLength(draft.size));
        if (draft.kind == 'svg') {
          expect(svgRefused(bytes), isNull, reason: 'the host\'s cleaned drawing passes the window\'s second look');
        } else {
          expect(startsAsRaster(draft.kind, bytes), isTrue, reason: 'draft ${draft.number} is the picture it names');
        }
      }
      final numbers = first.drafts.map((draft) => draft.number).toList();
      expect(numbers, orderedEquals(List<int>.of(numbers)..sort()), reason: 'oldest first, as the contract says');
    });

    test('a draft the task never showed is NoSuchDraft', () async {
      final first = await client.shown(task).first.timeout(const Duration(seconds: 30));
      final past = first.drafts.map((draft) => draft.number).fold<int>(0, (a, b) => a > b ? a : b) + 1000;
      final missing = ShownDraft(number: past, kind: 'png', size: 1, sha256: '0' * 64);

      await expectLater(
        client.shownContent(task, missing),
        throwsA(isA<VarlinkException>().having((error) => error.simpleName, 'error', 'NoSuchDraft')),
      );
    });

    test('a task that showed nothing lists no drafts', () async {
      final first = await client.shown('${task}x').first.timeout(const Duration(seconds: 30));

      expect(first.drafts, isEmpty);
    });
  }, skip: there ? false : 'needs PORELO_SOCKET and PORELO_DRAFTS_TASK, a task that showed pictures');
}
