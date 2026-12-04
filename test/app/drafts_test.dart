import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/drafts.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

/// A one-pixel PNG.
final _png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

ShownDraft _draft(int number, List<int> bytes, {String kind = 'png', bool dropped = false}) => ShownDraft(
  number: number,
  kind: kind,
  size: bytes.length,
  sha256: crypto.sha256.convert(bytes).toString(),
  at: '2026-12-01T10:00:00Z',
  name: 'the task wrote this',
  dropped: dropped,
);

/// A machine whose `Shown` and `ShownContent` the test drives.
class _Machine extends Fake implements FleetBackend {
  final watches = <StreamController<ShownChange>>[];
  final bytes = <int, Uint8List>{};
  final reads = <int>[];

  /// Where set, a read waits for it before it answers.
  Completer<void>? holdReads;

  /// Where set, a read fails with it.
  Object? failReads;

  StreamController<ShownChange> get latest => watches.last;

  @override
  Stream<ShownChange> shown(String task) {
    final controller = StreamController<ShownChange>();
    watches.add(controller);
    return controller.stream;
  }

  @override
  Future<Uint8List> shownContent(String task, ShownDraft draft) async {
    reads.add(draft.number);
    if (holdReads case final hold?) await hold.future;
    if (failReads case final failure?) throw failure;
    return checkedDraftBytes(bytes[draft.number]!, draft);
  }
}

void main() {
  late Directory cache;
  late List<String> opened;
  late Desk onDesk;
  late _Machine machine;
  late TaskDrafts drafts;
  var closed = false;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('drafts-model');
    addTearDown(() => cache.deleteSync(recursive: true));
    opened = <String>[];
    onDesk = LinuxDesk(
      <String, String>{'HOME': cache.path, 'XDG_CACHE_HOME': cache.path},
      run: Process.run,
      openAndWait: (executable, arguments) async {
        opened.add(arguments.last);
        return ProcessResult(0, 0, '', '');
      },
    );
    machine = _Machine();
    drafts = TaskDrafts(
      backend: machine,
      machine: 'laptop',
      task: 'porelo-checkout-shell',
      drawingAsPng: (drawing, {width, height}) async => Uint8List.fromList(_png),
      onDesk: onDesk,
    )..start();
    closed = false;
    addTearDown(() {
      if (!closed) drafts.dispose();
    });
  });

  Future<void> show(List<ShownDraft> listed, {bool whole = false}) async {
    machine.latest.add(ShownChange(drafts: listed, whole: whole));
    await pumpEventQueue();
  }

  List<String> filesHere() => Directory(drafts.folder).existsSync()
      ? Directory(drafts.folder).listSync().map((entry) => entry.uri.pathSegments.last).toList()
      : const <String>[];

  test('a draft whose bytes are not the kind the machine named is not opened, and says so', () async {
    final html = utf8.encode('<html><script>alert(1)</script></html>');
    machine.bytes[1] = Uint8List.fromList(html);
    await show(<ShownDraft>[_draft(1, html)], whole: true);

    final problem = await drafts.open(drafts.drafts.single);

    expect(problem, contains('not a PNG picture'), reason: 'size and digest match, the bytes do not');
    expect(opened, isEmpty, reason: 'nothing that is not the picture it claims reaches the viewer');
    expect(filesHere(), isEmpty, reason: 'nor is it written where the viewer could find it');
  });

  test('two clicks while it opens open it once', () async {
    machine.bytes[1] = Uint8List.fromList(_png);
    await show(<ShownDraft>[_draft(1, _png)], whole: true);
    final draft = drafts.drafts.single;

    await Future.wait(<Future<String?>>[drafts.open(draft), drafts.open(draft)]);

    expect(opened, hasLength(1), reason: 'a double click opens one viewer');
    expect(machine.reads, <int>[1], reason: 'and reads the bytes once');
    expect(filesHere(), <String>['porelo-checkout-shell-1.png'], reason: 'no half-written copy is left beside it');
    if (!Platform.isWindows) {
      expect(File(opened.single).statSync().mode & 0x1ff, 0x180, reason: 'the copy is this account\'s alone');
    }
  });

  test('a draft pushed out while it is read is neither kept nor opened', () async {
    machine.bytes[1] = Uint8List.fromList(_png);
    await show(<ShownDraft>[_draft(1, _png)], whole: true);
    final draft = drafts.drafts.single;
    machine.holdReads = Completer<void>();

    final opening = drafts.open(draft);
    await pumpEventQueue();
    await show(<ShownDraft>[_draft(1, _png, dropped: true)]);
    machine.holdReads!.complete();

    expect(await opening, isNotNull);
    expect(opened, isEmpty);
    expect(filesHere(), isEmpty, reason: 'no copy of a draft the machine no longer keeps stays here');
    expect(drafts.copyOf(1), isNull);
  });

  test('a draft pushed out takes its copy with it', () async {
    machine.bytes[1] = Uint8List.fromList(_png);
    await show(<ShownDraft>[_draft(1, _png)], whole: true);
    expect(await drafts.open(drafts.drafts.single), isNull);
    expect(filesHere(), isNotEmpty, reason: 'the search is shown to find the copy that is there');

    await show(<ShownDraft>[_draft(1, _png, dropped: true)]);

    expect(filesHere(), isEmpty);
  });

  test('the window removing the task removes its copies', () async {
    machine.bytes[1] = Uint8List.fromList(_png);
    await show(<ShownDraft>[_draft(1, _png)], whole: true);
    expect(await drafts.open(drafts.drafts.single), isNull);

    removeDraftCopies('laptop', 'porelo-checkout-shell', on: onDesk);

    expect(Directory(drafts.folder).existsSync(), isFalse);
  });

  test('a read that failed is read again when it is asked for again', () async {
    machine.bytes[1] = Uint8List.fromList(_png);
    await show(<ShownDraft>[_draft(1, _png)], whole: true);
    machine.failReads = const VarlinkDisconnected('cut');
    final first = await drafts.fetch(drafts.drafts.single);
    expect(first.problem, contains('Lost contact'));

    machine.failReads = null;
    expect(await drafts.open(drafts.drafts.single), isNull);
    expect(opened, hasLength(1));
  });

  test('a read is answered to every asker also when the page closes meanwhile', () async {
    machine.bytes[1] = Uint8List.fromList(_png);
    await show(<ShownDraft>[_draft(1, _png)], whole: true);
    final draft = drafts.drafts.single;
    machine.holdReads = Completer<void>();
    final preview = drafts.fetch(draft);
    final click = drafts.fetch(draft);

    closed = true;
    drafts.dispose();
    machine.holdReads!.complete();

    await expectLater(Future.wait(<Future<DraftCopy>>[preview, click]).timeout(const Duration(seconds: 5)), completes);
  });

  test('names that differ only where they are written out never share a folder', () {
    expect(fileNamePart('Laptop A'), isNot(fileNamePart('Laptop_A')));
    expect(fileNamePart('../../etc'), isNot(contains('/')));
    expect(fileNamePart('-rf'), startsWith('_'));
    expect(fileNamePart('.hidden'), startsWith('_'));
    expect(fileNamePart('porelo-checkout-shell'), 'porelo-checkout-shell', reason: 'a plain name stays as it is');
  });
}
