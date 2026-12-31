// Linux only: it stands the mock daemon on a unix socket, and on GitHub's Windows runner a test
// through it hung where no timeout could end it.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/take_out.dart';
import 'package:porelo_host/porelo_host.dart' show HostFileWriter;
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// Holds taking a file out of a task to what the machine answers, over a real socket.
///
/// Each part is a call of its own, so these run the client against the stand-in machine rather
/// than in a widget test, whose clock cannot carry a socket.
void main() {
  late MockDaemon daemon;
  late MockMachine machine;
  late _Asking backend;
  late Directory here;
  late TakingOut taking;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    machine = MockMachine(daemon, pace: Duration.zero);
    backend = _Asking(Backend(socketPath: daemon.socketPath, label: 'mock'));
    await backend.open();
    here = await Directory.systemTemp.createTemp('take-out-');
    taking = TakingOut();
  });

  tearDown(() async {
    taking.dispose();
    await machine.close();
    await daemon.stop();
    await here.delete(recursive: true);
  });

  const path = '/workspace/build/report.pdf';

  MockTask inside({bool running = true}) => machine.tasks.firstWhere((each) => each.running == running);

  Future<Task> theTask({bool running = true}) async {
    final name = inside(running: running).name;
    return (await backend.tasks()).firstWhere((each) => each.name == name);
  }

  Uint8List content(int bytes) => Uint8List.fromList(List<int>.generate(bytes, (i) => (i * 31 + 7) % 251));

  String to([String name = 'report.pdf']) => '${here.path}/$name';

  /// What lies in the folder the file is saved in.
  List<String> left() => [for (final each in here.listSync()) each.path.split('/').last]..sort();

  /// Downloads [from] to [at], and answers what the window says of it.
  Future<String> download(String at, {String from = path, bool replace = false, bool running = true}) async {
    final going = taking.of(backend, await theTask(running: running));
    return await going.begin(from) ?? await going.save((path: at, replace: replace));
  }

  // Harm: a broken file that looks whole.
  test('a file of several parts arrives whole after a lost reply, fetched on with the same copy', () async {
    final whole = content(2500);
    inside().inside[path] = MockInside.file(whole);
    machine.takeOutPart = 1000;
    backend.loseTheReplyAt = 1000;

    expect(await download(to()), 'Saved report.pdf as ${to()}.');

    expect(File(to()).readAsBytesSync(), whole);
    expect(backend.asked.first, (0, null));
    final copy = backend.copies.first;
    expect(backend.asked.skip(1).take(3), [(1000, copy), (1000, copy), (2000, copy)]);
    expect(left(), ['report.pdf']);
  });

  // Harm: a file that is not the task's stands under the name the person trusts.
  test('a wrong SHA-256 leaves no unfinished file and the older one', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    File(to()).writeAsStringSync('older');
    backend.changes = (part) => part.changed(sha256: 'a' * 64);

    expect(await download(to(), replace: true), startsWith('Not saved: what arrived is not the file'));

    expect(File(to()).readAsStringSync(), 'older');
    expect(left(), ['report.pdf']);
  });

  // Harm: a file whose first half is of one state and whose second is of another.
  test('a copy that is gone ends the download, and no new one is taken for it', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    File(to()).writeAsStringSync('older');
    backend.before = (offset) {
      if (offset > 0) machine.copies.clear();
    };

    expect(await download(to(), replace: true), contains('its copy of the file any more. Download it again.'));

    expect(backend.asked.where((each) => each.$2 == null), hasLength(1));
    expect(File(to()).readAsStringSync(), 'older');
    expect(left(), ['report.pdf']);
  });

  test('an empty file is saved', () async {
    inside().inside[path] = const MockInside.file(<int>[]);

    expect(await download(to()), 'Saved report.pdf as ${to()}.');

    expect(File(to()).lengthSync(), 0);
    expect(left(), ['report.pdf']);
  });

  test('a stopped task gives its file too', () async {
    machine.tasks.firstWhere((each) => each.running).stop();
    inside(running: false).inside[path] = MockInside.file(content(10));

    expect(await download(to(), running: false), 'Saved report.pdf as ${to()}.');

    expect(File(to()).readAsBytesSync(), content(10));
  });

  // Harm: the window asks for ever, or writes what is no part of the file.
  final wrong = <String, FilePart Function(FilePart part)>{
    'another copy': (part) => part.changed(copy: 'another'),
    'another size': (part) => part.changed(bytes: part.bytes + 1),
    'another SHA-256': (part) => part.changed(sha256: 'b' * 64),
    'another offset': (part) => part.changed(offset: part.offset + 1),
    'more than the file has': (part) => part.changed(part: content(1501)),
    'no byte before the end': (part) => part.changed(part: Uint8List(0)),
  };
  for (final MapEntry(key: what, value: change) in wrong.entries) {
    test('a later part with $what ends the download at once', () async {
      inside().inside[path] = MockInside.file(content(2500));
      machine.takeOutPart = 1000;
      File(to()).writeAsStringSync('older');
      backend.changes = (part) => part.offset == 0 ? part : change(part);

      expect(await download(to(), replace: true), startsWith('Not saved: The machine answered what this window'));

      expect(backend.asked, hasLength(2), reason: 'a wrong answer is no lost connection, so it is not asked again');
      expect(File(to()).readAsStringSync(), 'older');
      expect(left(), ['report.pdf']);
    });
  }

  test('a part larger than the machine may send is not written', () async {
    inside().inside[path] = MockInside.file(content(3 * 1024 * 1024));
    machine.takeOutPart = 2 * 1024 * 1024 + 1;

    expect(await download(to()), contains('answered what this window cannot read'));

    expect(left(), isEmpty);
  });

  test('a first part that is no beginning of a file is refused in words', () async {
    inside().inside[path] = MockInside.file(content(10));
    for (final change in <FilePart Function(FilePart part)>[
      (part) => part.changed(copy: ''),
      (part) => part.changed(bytes: -1),
      (part) => part.changed(sha256: 'A' * 64),
      (part) => part.changed(sha256: ''),
      (part) => part.changed(offset: 1),
    ]) {
      backend.changes = change;
      expect(await download(to()), contains('answered what this window cannot read'));
      expect(taking.whyNot(await theTask(), backend), isNull, reason: 'the next one is free');
    }
    expect(left(), isEmpty);
  });

  // Harm: a lost end is taken for the file, or fetched from its start.
  test('the reply to the last part lost is asked for again with the same copy', () async {
    final whole = content(2500);
    inside().inside[path] = MockInside.file(whole);
    machine.takeOutPart = 1000;
    backend.loseTheReplyAt = 2000;

    expect(await download(to()), startsWith('Saved '));

    expect(backend.asked.take(4).map((each) => each.$1), [0, 1000, 2000, 2000]);
    expect(File(to()).readAsBytesSync(), whole);
  });

  test('three losses in a row end it, and nothing is left', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    backend.before = (offset) {
      if (offset > 0) throw const Disconnected('the reply never arrived');
    };

    expect(await download(to()), startsWith('Not saved: Lost contact'));

    expect(backend.asked, hasLength(4));
    expect(left(), isEmpty);
  });

  test('once the file is whole the machine may let its copy go, and nothing is said where it does not', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;

    expect(await download(to()), startsWith('Saved '));
    for (var round = 0; round < 200 && machine.copies.isNotEmpty; round++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(machine.copies, isEmpty);

    backend.before = (offset) {
      if (offset == 2500) throw const Disconnected('gone');
    };
    expect(await download(to('second.pdf')), startsWith('Saved '));
  });

  test('what the machine refuses is said in words', () async {
    final task = inside();
    task.inside[path] = MockInside.file(content(101));
    task.inside['/workspace/pipe'] = const MockInside.special('PIPE');
    machine.takeOutLimit = 100;

    expect(await download(to()), contains('has 101 bytes, and at most 100 bytes can be downloaded'));
    expect(await download(to(), from: '/workspace/gone'), 'It is not there any more.');
    expect(await download(to(), from: '/workspace/pipe'), contains('Only a plain file can be downloaded'));
    expect(left(), isEmpty);
  });

  test('a list of more than one page is read whole, and what has no path keeps its row', () async {
    final task = inside();
    for (var at = 0; at < 5; at++) {
      task.inside['/workspace/many/f$at'] = MockInside.file(content(at));
    }
    task.inside['/workspace/many/g\x01'] = const MockInside.file(<int>[1], named: false);
    task.inside['/workspace/many/g\x02'] = const MockInside.file(<int>[2], named: false);
    task.inside['/workspace/many/pipe'] = const MockInside.special('PIPE');
    machine.entriesOfAPage = 2;

    final read = <FolderEntry>[];
    int? from;
    do {
      final page = await backend.filesOf(task.name, path: '/workspace/many', from: from);
      read.addAll(page.entries);
      from = page.next;
    } while (from != null);

    expect(read, hasLength(8));
    expect([for (final each in read.take(5)) each.bytes], [0, 1, 2, 3, 4]);
    expect(
      [
        for (final each in read)
          if (each.path == null) each.usable,
      ],
      [false, false],
    );
    expect(read.last.kind, FolderEntryKind.other);
    expect(read.last.usable, isFalse);
  });

  // Harm: a list that never ends, or a part of it shown as the whole.
  test('a page that does not go on is refused', () async {
    for (final (entries, next) in [
      (<Map<String, dynamic>>[], 1000),
      (
        [
          <String, dynamic>{'name': 'a', 'path': '/workspace/a', 'folder': true, 'link': false, 'readable': true},
        ],
        0,
      ),
    ]) {
      daemon.method(
        'FilesOf',
        (_) => <String, dynamic>{
          'path': '/workspace',
          'parent': '/',
          'home': '/workspace',
          'entries': entries,
          'next': next,
        },
      );
      await expectLater(backend.filesOf('any'), throwsFormatException);
    }
  });

  test('a full disk leaves no unfinished file and the older one', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    File(to()).writeAsStringSync('older');
    var written = 0;
    taking.dispose();
    taking = TakingOut(
      writer: HostFileWriter(
        writeBytes: (file, handle, bytes) async {
          if ((written += bytes.length) > 1000) {
            throw FileSystemException('write', file.path, const OSError('No space left on device', 28));
          }
          await handle.writeFrom(bytes);
        },
      ),
    );

    expect(await download(to(), replace: true), 'Not saved: ${to()} cannot be written: No space left on device.');

    expect(File(to()).readAsStringSync(), 'older');
    expect(left(), ['report.pdf']);
  });

  // Harm: two presses fetch two files, and the second is saved under the first one's name.
  test('a second press while the first part is awaited asks for nothing', () async {
    inside().inside[path] = MockInside.file(content(10));
    final task = await theTask();
    final held = backend.held = Completer<void>();
    final first = taking.of(backend, task);
    final waits = first.begin(path);
    expect(taking.whyNot(task, backend), 'a file of it is being downloaded already');
    final other = (await backend.tasks()).firstWhere((each) => each.name != task.name);
    expect(taking.whyNot(other, backend), 'a file of other work is being downloaded already');
    expect(
      taking.whyNot(task, PoreloBackend(Backend(socketPath: '/unused', label: 'other'))),
      'a file of other work is being downloaded already',
      reason: 'a task of the same name on another machine is other work',
    );

    expect(await taking.of(backend, task).begin(path), contains('being downloaded already'));

    held.complete();
    expect(await waits, isNull);
    expect(backend.asked, [(0, null)]);
    expect(taking.whyNot(task, backend), isNotNull, reason: 'it is not saved yet');
    first.giveUp();
    expect(taking.whyNot(task, backend), isNull);
  });

  // Harm: what one press asked for is saved as what the next one chose.
  test('the answer to a press given up lands nowhere, also after the next press', () async {
    inside().inside
      ..[path] = MockInside.file(content(10))
      ..['/workspace/other.txt'] = MockInside.file(content(20));
    final going = taking.of(backend, await theTask());
    final slow = backend.held = Completer<void>();
    final first = going.begin(path);
    await pumpEventQueue();
    going.giveUp();
    expect(taking.whyNot(await theTask(), backend), isNull);
    backend.held = null;
    expect(await going.begin('/workspace/other.txt'), isNull);
    slow.complete();
    expect(await first, isNotNull);
    expect(going.name, 'other.txt');
    expect(await going.save((path: to('other.txt'), replace: false)), startsWith('Saved other.txt'));
    expect(File(to('other.txt')).lengthSync(), 20);
  });

  // Harm: a machine that took another's place gives the rest of a file, or the exclusion stays for good.
  test('a machine no longer watched gives nothing more, and the next download is free', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    var watched = true;
    final task = await theTask();
    final going = taking.of(backend, task, still: () => watched);
    expect(await going.begin(path), isNull);
    backend.before = (offset) => watched = false;
    expect(await going.save((path: to(), replace: false)), startsWith('Not saved: The machine is not watched'));
    expect(backend.asked, hasLength(2));
    expect(left(), isEmpty);
    expect(taking.whyNot(task, backend), isNull);

    watched = true;
    expect(await going.begin(path), contains('is not watched any more'));
    expect(taking.whyNot(task, backend), isNull);
  });

  // Harm: a file of a machine that was forgotten takes the place of the person's own, and nothing says so.
  test('a machine forgotten once the last part is there publishes nothing', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    File(to()).writeAsStringSync('older');
    var watched = true;
    final going = taking.of(backend, await theTask(), still: () => watched);
    expect(await going.begin(path), isNull);
    backend.before = (offset) {
      if (offset == 2500) watched = false;
    };

    expect(await going.save((path: to(), replace: true)), startsWith('Not saved: The machine is not watched'));

    expect(File(to()).readAsStringSync(), 'older');
    expect(left(), ['report.pdf']);
  });

  // Harm: the yes to a file of one task fetches it from another one made under its name.
  test('a task made anew under the name gives nothing on the yes to the one before', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    final task = await theTask();
    String? run = 'another';
    final going = taking.of(backend, task, runNow: () => run);
    expect(await going.begin(path), '${task.shown} is not on this machine any more.');
    expect(backend.asked, isEmpty);

    run = task.run;
    expect(await going.begin(path), isNull);
    backend.before = (offset) => run = 'another';
    expect(await going.save((path: to(), replace: false)), 'Not saved: ${task.shown} is not on this machine any more.');
    expect(backend.asked, hasLength(2));
    expect(left(), isEmpty);
    expect(taking.whyNot(task, backend), isNull);
  });

  // Harm: something of an unreviewed file lies on this computer, and the person does not know.
  test('what cannot be removed again is named, and the next download is free', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    late String own;
    backend.before = (offset) {
      if (offset != 1000) return;
      own = here.listSync().whereType<Directory>().single.path;
      File('$own/not-the-downloads').writeAsStringSync('in the way');
      throw const DaemonRefusal('CopyGone', <String, dynamic>{});
    };

    final said = await download(to());

    expect(said, startsWith('Not saved: The machine does not have its copy'));
    expect(said, endsWith('Its folder $own could not be removed.'));
    expect(File('$own/unfinished').existsSync(), isFalse);
    expect(taking.whyNot(await theTask(), backend), isNull);
  });

  // Harm: a file the person made meanwhile is lost to a download they never let replace it.
  test('a file that came meanwhile is left as it is without the yes to replacing', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    backend.before = (offset) {
      if (offset == 2000) File(to()).writeAsStringSync('came meanwhile');
    };

    expect(await download(to()), startsWith('Not saved: ${to()} is there now'));

    expect(File(to()).readAsStringSync(), 'came meanwhile');
    expect(left(), ['report.pdf']);
  });

  // Harm: a link at the chosen place has the download write into the file it leads to.
  test('a link there is replaced itself, and what it leads to stays', () async {
    inside().inside[path] = MockInside.file(content(10));
    final secret = File(to('secret'))..writeAsStringSync('kept');
    Link(to()).createSync(secret.path);

    expect(await download(to()), contains('is there now'), reason: 'a link is something that stands there');
    expect(await download(to(), replace: true), startsWith('Saved '));

    expect(secret.readAsStringSync(), 'kept');
    expect(FileSystemEntity.isLinkSync(to()), isFalse);
    expect(File(to()).readAsBytesSync(), content(10));
  });

  // Harm: another account reads what is still coming in, or a file that is not the download's goes with it.
  test('the unfinished file is closed to others, and nothing else beside it is touched', () async {
    inside().inside[path] = MockInside.file(content(2500));
    machine.takeOutPart = 1000;
    File('${to()}.part').writeAsStringSync("somebody's");
    Directory(to('.porelo-download-mine')).createSync();
    final seen = <int>[];
    backend.before = (offset) {
      if (offset != 1000) return;
      for (final each in here.listSync().whereType<Directory>()) {
        if (each.path != to('.porelo-download-mine')) seen.add(each.statSync().mode & 0x1ff);
      }
      throw const DaemonRefusal('CopyGone', <String, dynamic>{});
    };

    expect(await download(to()), startsWith('Not saved: '));

    expect(seen, [0x1c0]);
    expect(left(), ['.porelo-download-mine', 'report.pdf.part']);
  });

  // Harm: the stand-in gives the rest of a file to who asks for another one, and a test of that stays green.
  test('a copy goes on only for its own task, run and path', () async {
    final task = inside();
    final other = machine.tasks.firstWhere((each) => each.name != task.name);
    for (final each in [task, other]) {
      each.inside[path] = MockInside.file(content(2500));
      each.inside['/workspace/other.txt'] = MockInside.file(content(2500));
    }
    machine.takeOutPart = 1000;
    final copy = (await backend.takeOut(task.name, path: path, accepted: true, offset: 0)).copy;
    for (final (name, at) in [(other.name, path), (task.name, '/workspace/other.txt')]) {
      await expectLater(
        backend.takeOut(name, path: at, accepted: true, offset: 1000, copy: copy),
        throwsA(isA<DaemonRefusal>().having((each) => each.name, 'name', 'CopyGone')),
      );
    }
    expect((await backend.takeOut(task.name, path: path, accepted: true, offset: 1000, copy: copy)).offset, 1000);
  });

  test('a folder that takes no file ends the download in words', () async {
    inside().inside[path] = MockInside.file(content(10));

    expect(await download('${here.path}/gone/report.pdf'), startsWith('Not saved: '));

    expect(taking.whyNot(await theTask(), backend), isNull);
  });

  test('both calls stand by their own function, and not by the one of handing in', () async {
    final task = inside();
    task.inside[path] = MockInside.file(content(10));
    daemon.offered = {...daemon.offered}..remove('TaskFiles');
    await backend.capabilities();
    expect((await backend.filesOf(task.name, path: '/workspace/build')).entries.single.name, 'report.pdf');
    daemon.offered = {...daemon.offered, 'TaskFiles'}..remove('TakeOut');
    await backend.capabilities();
    await expectLater(backend.filesOf(task.name), throwsA(isA<FeatureNotSupported>()));
  });
}

extension on FilePart {
  FilePart changed({String? copy, int? bytes, String? sha256, int? offset, Uint8List? part}) => FilePart(
    copy: copy ?? this.copy,
    name: name,
    bytes: bytes ?? this.bytes,
    sha256: sha256 ?? this.sha256,
    offset: offset ?? this.offset,
    part: part ?? this.part,
  );
}

/// The real backend, telling what it asked for and changing what comes back.
class _Asking extends PoreloBackend {
  _Asking(super.backend);

  /// Every part asked for: its offset and its copy.
  final asked = <(int, String?)>[];

  /// The copy each answer named.
  final copies = <String>[];

  /// Loses the reply to the part at this offset, once, after the machine gave it.
  int? loseTheReplyAt;

  /// Changes each answer as it comes.
  FilePart Function(FilePart part)? changes;

  /// Runs before a part is asked for at an offset, and may fail it.
  void Function(int offset)? before;

  /// Holds each answer until it completes.
  Completer<void>? held;

  @override
  Future<FilePart> takeOut(
    String task, {
    required String path,
    required bool accepted,
    required int offset,
    String? copy,
  }) async {
    asked.add((offset, copy));
    before?.call(offset);
    final said = await super.takeOut(task, path: path, accepted: accepted, offset: offset, copy: copy);
    await held?.future;
    copies.add(said.copy);
    if (loseTheReplyAt == offset) {
      loseTheReplyAt = null;
      throw const Disconnected('the reply never arrived');
    }
    return changes?.call(said) ?? said;
  }
}
