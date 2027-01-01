import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/testing.dart' show KeptSpans;
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/window_log.dart';
import 'package:porelo_frontend/src/telemetry/telemetry.dart';

void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('window-log-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  String logs() => '${scratch.path}/logs';
  List<String> lines([String name = WindowLog.fileName]) => File('${logs()}/$name').readAsLinesSync();
  final at = DateTime.utc(2026, 11, 11, 9, 30, 5, 120);
  // A folder the log made takes its lines once it is closed to others, which is asked of the desk and answered later.
  Future<void> closed() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  // Harm: an entry split over lines, or missing its time, level or machine, cannot be told apart from the next one
  // when a person reads what happened.
  test('each entry is one line with its time, level, machine and words', () async {
    final log = WindowLog(logs(), clock: () => at, keepPrivate: (_, {directory = false}) async {});
    log.info('Connected to orchard.', machine: 'orchard');
    log.warn('Lost contact:\nthe tunnel closed.\r\nTrying again.');
    await closed();
    expect(lines(), <String>[
      '2026-11-11T09:30:05.120Z INFO  [orchard] Connected to orchard.',
      r'2026-11-11T09:30:05.120Z WARN  Lost contact:\nthe tunnel closed.\r\nTrying again.',
    ]);
  });

  // Harm: a log at a level nobody set either floods the disk with what was asked and answered, or keeps back what
  // a person raised the level to see; a change that waited for a restart would miss what was happening now.
  test('only entries at the level in force or above are written, and a change counts at once', () async {
    final level = ValueNotifier<LogLevel>(LogLevel.info);
    addTearDown(level.dispose);
    final log = WindowLog(logs(), level: level, clock: () => at, keepPrivate: (_, {directory = false}) async {});
    log.debug('Asked orchard for its tasks.');
    log.info('Refreshed orchard.');
    level.value = LogLevel.debug;
    log.debug('Asked apple for its tasks.');
    level.value = LogLevel.error;
    log.warn('Cannot reach apple.');
    log.error('The settings could not be written.');
    await closed();
    expect(lines().map((line) => line.substring(25)), <String>[
      'INFO  Refreshed orchard.',
      'DEBUG Asked apple for its tasks.',
      'ERROR The settings could not be written.',
    ]);
  });

  // Harm: a name, a refusal's words or an address in the log leaves this computer for a collector.
  test('a collector is told the fixed sentence, the machine, the trace and the type of error alone', () async {
    final kept = KeptSpans.start();
    addTearDown(kept.stop);
    final log = WindowLog(logs(), clock: () => at, keepPrivate: (_, {directory = false}) async {});
    final sent = <SentLine>[];
    log.onward = sent.add;
    log.debug('Asked orchard.', sent: 'Asked a machine.');
    late TraceContext context;
    Trace.run('refresh', () {
      context = Trace.current!;
      const words = 'secret-repository: no such ref';
      log.warn('Lost: $words', machine: 'orchard', sent: 'A read failed.', error: const FormatException(words));
    });
    log.info('secret-task ended.');
    final own = kept.named('log/entry').context;
    await closed();
    expect(
      [for (final each in sent) (each.level, each.words, each.machine, each.errorType, each.context)],
      [
        (SentLevel.warn, 'A read failed.', 'orchard', 'FormatException', context),
        (SentLevel.info, WindowLog.withoutSentence, null, null, own),
      ],
      reason: 'below the level in force nothing is told',
    );
    expect(lines(), [
      '2026-11-11T09:30:05.120Z WARN  [orchard] Lost: secret-repository: no such ref trace=${context.traceId}',
      '2026-11-11T09:30:05.120Z INFO  secret-task ended. trace=${own.traceId}',
    ], reason: 'an entry where nothing runs gets a trace of its own');
  });

  // Harm: an entry in a host's collector names a trace that collector never gets.
  test('the trace of an entry about a machine, written where nothing runs, reaches that machine', () async {
    final kept = KeptSpans.start();
    addTearDown(kept.stop);
    final log = WindowLog(logs(), clock: () => at, keepPrivate: (_, {directory = false}) async {})..onward = (_) {};
    log.info('Lost orchard.', machine: 'orchard');
    expect(kept.named('log/entry').machines, {'orchard'});
    await closed();
  });

  test('the level is INFO where none is set', () {
    expect(WindowLog(logs()).level.value, LogLevel.info);
  });

  // Harm: a window left open for weeks fills the disk with its log.
  test('past its bound a new file is started and three older ones are kept', () async {
    final log = WindowLog(logs(), clock: () => at, maxBytes: 100, keepPrivate: (_, {directory = false}) async {});
    for (var i = 0; i < 12; i++) {
      log.info('entry $i ${'x' * 40}');
    }
    await closed();
    final names = Directory(logs()).listSync().map((each) => each.uri.pathSegments.last).toList()..sort();
    expect(names, <String>['frontend.log', 'frontend.log.1', 'frontend.log.2', 'frontend.log.3']);
    for (final name in names) {
      expect(File('${logs()}/$name').lengthSync(), lessThanOrEqualTo(100), reason: '$name stays within the bound');
    }
    expect(lines().last, contains('entry 11 '), reason: 'the newest entry is in the current file');
    expect(lines('frontend.log.3').first, contains('entry 8 '), reason: 'the oldest kept is the one three files back');
  });

  // Harm: a second window writes to the same file and starts a new one; the first, counting only its own lines,
  // would start yet another too early and delete the oldest file kept.
  test('a file another writer started anew is not rotated early', () async {
    final log = WindowLog(logs(), clock: () => at, maxBytes: 100, keepPrivate: (_, {directory = false}) async {});
    log.info('first ${'x' * 30}');
    await closed();
    File('${logs()}/${WindowLog.fileName}').renameSync('${logs()}/${WindowLog.fileName}.1');
    File('${logs()}/${WindowLog.fileName}').writeAsStringSync('');
    log.info('second ${'x' * 30}');
    expect(lines(), hasLength(1), reason: 'the new file takes the line');
    expect(File('${logs()}/${WindowLog.fileName}.2').existsSync(), isFalse, reason: 'nothing was rotated');
  });

  // Harm: the planner shares this folder; a line written into it before it is closed to others can be read by them.
  test('no line is written before the folder it made is closed to others, and none is lost', () async {
    final closing = Completer<void>();
    final log = WindowLog(logs(), clock: () => at, keepPrivate: (_, {directory = false}) => closing.future);
    log.info('one');
    log.warn('two');
    await closed();
    expect(File('${logs()}/${WindowLog.fileName}').existsSync(), isFalse, reason: 'held until the folder is closed');

    closing.complete();
    await closed();
    log.info('three');
    expect(lines().map((line) => line.substring(25)), <String>['INFO  one', 'WARN  two', 'INFO  three']);
  });

  // Harm: a desk that cannot close the folder silences the window's log for good.
  test('a folder that could not be closed to others takes the lines all the same', () async {
    final log = WindowLog(
      logs(),
      clock: () => at,
      keepPrivate: (_, {directory = false}) async => throw const FileSystemException('no'),
    );
    log.info('one');
    await closed();
    expect(lines().map((line) => line.substring(25)), <String>['INFO  one']);
  });

  // Harm: a log that cannot be written stops the window, or says so on every line until the terminal is unreadable.
  test('a directory that cannot be written is said once, and the window goes on', () {
    File('${scratch.path}/blocked').writeAsStringSync('a file where the directory should be');
    final said = <String>[];
    final log = WindowLog('${scratch.path}/blocked/logs', clock: () => at, complain: said.add);
    log.info('first');
    log.warn('second');
    log.error('third');
    expect(said, hasLength(1));
    expect(said.single, contains('${scratch.path}/blocked/logs'));
  });

  test('a log that is off writes nothing anywhere', () {
    WindowLog.off().error('nothing');
    expect(Directory(logs()).existsSync(), isFalse);
  });

  test('a directory it makes is kept to its owner', () {
    final kept = <String>[];
    final log = WindowLog(logs(), keepPrivate: (path, {directory = false}) async => kept.add(path));
    log.info('one');
    log.info('two');
    expect(kept, <String>[logs()]);
  });

  group('a file of it', () {
    int mode(String name) => File('${logs()}/$name').statSync().mode & 0x1ff;
    const ownersAlone = 0x180;

    /// Makes a file others may read, as a umask of 0002 leaves one.
    void readByOthers(String name, [String words = '']) {
      final file = File('${logs()}/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync(words);
      Process.runSync('chmod', <String>['0664', file.path]);
      expect(mode(name), 0x1b4);
    }

    // Harm: whoever shares a group with the person reads the log, its first lines or what it holds since long ago.
    test('is its owner’s alone before its first line, in a folder that was there', () async {
      Directory(logs()).createSync();
      final closed = <(int, int)>[];
      final log = WindowLog(
        logs(),
        clock: () => at,
        keepPrivate: (path, {directory = false}) async {
          // As a umask of 0002 leaves the new file, whatever the one here is.
          Process.runSync('chmod', <String>['0664', path]);
          await desk.keepPrivate(path, directory: directory);
          closed.add((mode(WindowLog.fileName), File(path).lengthSync()));
        },
      );
      log.info('one');
      await log.ready();
      expect(closed, <(int, int)>[(ownersAlone, 0)]);
      expect(mode(WindowLog.fileName), ownersAlone);
      expect(lines(), hasLength(1));
    });

    test('that others may read is closed to them at the start, the older ones too, without a line written', () async {
      final names = <String>[WindowLog.fileName, for (var each = 1; each <= 3; each++) '${WindowLog.fileName}.$each'];
      for (final name in names) {
        readByOthers(name, 'from before\n');
      }
      await WindowLog(logs(), clock: () => at).ready();
      expect(names.map(mode), everyElement(ownersAlone));
      expect(names.map(lines), everyElement(<String>['from before']));
    });

    test('started anew is its owner’s alone, and no line is lost or out of order meanwhile', () async {
      final log = WindowLog(logs(), clock: () => at, maxBytes: 200, kept: 9);
      await log.ready();
      for (var each = 0; each < 20; each++) {
        log.info('entry ${'$each'.padLeft(2, '0')} ${'x' * 30}');
      }
      await log.ready();
      final names = <String>[
        for (var each = 9; each >= 1; each--) '${WindowLog.fileName}.$each',
        WindowLog.fileName,
      ].where((each) => File('${logs()}/$each').existsSync()).toList();
      expect(names.length, greaterThan(3));
      expect(names.map(mode), everyElement(ownersAlone));
      expect(
        [for (final name in names) ...lines(name).map((line) => line.substring(37, 39))],
        [for (var each = 0; each < 20; each++) '$each'.padLeft(2, '0')],
      );
    });

    // Harm: a log removed while the window runs comes back readable by others.
    test('removed meanwhile comes back as its owner’s alone', () async {
      final log = WindowLog(logs(), clock: () => at);
      await log.ready();
      File('${logs()}/${WindowLog.fileName}').deleteSync();
      log.info('one');
      await log.ready();
      expect(mode(WindowLog.fileName), ownersAlone);
      expect(lines(), hasLength(1));
    });

    // Harm: a program that never ends keeps every line from the log, and a second window from ever leaving.
    test('whose closing never returns holds the lines for a bounded time, and that is said once', () {
      fakeAsync((time) {
        final said = <String>[];
        final log = WindowLog(
          logs(),
          clock: () => at,
          complain: said.add,
          keepPrivate: (_, {directory = false}) => Completer<void>().future,
        );
        log.info('one');
        var left = false;
        unawaited(log.ready().then((_) => left = true));
        time.elapse(const Duration(seconds: 4));
        expect(File('${logs()}/${WindowLog.fileName}').existsSync(), isFalse);
        expect(left, isFalse);
        time.elapse(const Duration(seconds: 2));
        expect(left, isTrue);
        log.info('two');
        expect(lines(), <Matcher>[endsWith(' one'), endsWith(' two')]);
        expect(said, hasLength(1));
      });
    });

    // Harm: a file that cannot be closed silences the log, or nobody hears that others may read it.
    test('that cannot be closed is written all the same, and that is said once', () async {
      final said = <String>[];
      final log = WindowLog(
        logs(),
        clock: () => at,
        maxBytes: 60,
        complain: said.add,
        keepPrivate: (_, {directory = false}) async => throw const FileSystemException('no'),
      );
      for (var each = 0; each < 3; each++) {
        log.info('entry $each');
      }
      await log.ready();
      expect(lines().single, contains('entry 2'));
      expect(said, hasLength(1));
      expect(said.single, contains(WindowLog.fileName));
    });
  }, skip: Platform.isWindows ? 'Windows keeps no such modes' : null);
}
