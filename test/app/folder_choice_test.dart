import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/folder_choice.dart';
import 'package:porelo_frontend/src/app/take_out.dart';

import '../support/fake_sources.dart';

const _silent = Disconnected('gone');

void main() {
  late FakeSources machine;

  setUp(() {
    machine = FakeSources()
      ..putACheckout('/home/me/git/shop', branch: 'feature-x', origin: 'https://example.org/acme/shop.git')
      ..putACheckout('/home/me/git/tools')
      ..putAFolder('/home/me/git/archive')
      ..putAFolder('/home/me/git/private', readable: false)
      ..putAFolder('/home/me/.config')
      ..putAFolder('/opt/src');
  });

  FolderChoice choice({bool ofACheckout = true}) {
    final made = FolderChoice(machine, machineName: 'build-host', ofACheckout: ofACheckout);
    addTearDown(made.dispose);
    return made;
  }

  List<String> shown(FolderChoice on) => <String>[for (final each in on.shown) each.name];
  List<String> steps(FolderChoice on) => <String>[for (final each in on.steps) each.name];

  test('it opens in the account\'s home, and the path line leads back there', () async {
    final on = choice();
    await on.open(null);
    expect(on.path, '/home/me');
    expect(shown(on), <String>['git']);
    await on.open('/home/me/git');
    expect(steps(on), <String>['Home', 'git']);
    expect(on.steps.first.path, '/home/me');
    expect(on.usable, isNull, reason: 'an open folder is no checkout');
  });

  test('outside the home the path line leads back to the root', () async {
    final on = choice();
    await on.open('/opt/src');
    expect(on.steps, <FolderStep>[
      (name: '/', path: '/'),
      (name: 'opt', path: '/opt'),
      (name: 'src', path: '/opt/src'),
    ]);
  });

  // Harm: the start takes a branch or an address that is another checkout's.
  test('the checkout chosen last is the one used, whatever answers last', () async {
    final on = choice();
    await on.open('/home/me/git');
    machine.held['Checkout'] = Completer<void>();
    final slow = machine.held['Checkout']!;
    on.press('/home/me/git/shop');
    expect(on.usable, isNull, reason: 'nothing was said of it yet');
    machine.held.clear();
    on.press('/home/me/git/tools');
    await pumpEventQueue();
    slow.complete();
    await pumpEventQueue();
    expect(on.usable, '/home/me/git/tools');
    expect(on.checkout?.branch, isNull);
    expect(on.checkout?.origin, isEmpty);
  });

  test('a checkout git does not take cannot be used, and says so', () async {
    final on = choice();
    await on.open('/home/me/git');
    machine.readings.remove('/home/me/git/shop');
    on.press('/home/me/git/shop');
    await pumpEventQueue();
    expect(on.usable, isNull);
    expect(on.checkoutProblem, contains('no git checkout'));
  });

  // Harm: the folders of one folder are shown as another's, and the checkout is made there.
  test('what answers for a folder already left is dropped', () async {
    final on = choice(ofACheckout: false);
    await on.open(null);
    final slow = machine.held['Folder'] = Completer<void>();
    final leaving = on.open('/home/me/git');
    expect(on.usable, isNull, reason: 'it is not read yet');
    machine.held.clear();
    await on.open('/opt');
    slow.complete();
    await leaving;
    expect(on.usable, '/opt');
    expect(shown(on), <String>['src']);
  });

  test('the first page shows at once, and nothing is called read until the last came', () async {
    for (var at = 0; at < 5; at++) {
      machine.putAFolder('/opt/many/f$at');
    }
    machine.rows = 2;
    final on = choice();
    final counts = <(int, bool)>[];
    on.addListener(() => counts.add((on.entries.length, on.reading)));
    await on.open('/opt/many');
    expect(counts, containsAllInOrder(<(int, bool)>[(0, true), (2, true), (4, true), (5, false)]));
  });

  test('a page that fails says so instead of showing a part as the whole', () async {
    for (var at = 0; at < 5; at++) {
      machine.putAFolder('/opt/many/f$at');
    }
    machine.rows = 2;
    final on = choice(ofACheckout: false);
    on.addListener(() {
      if (on.entries.length == 2) machine.failing['Folder'] = _silent;
    });
    await on.open('/opt/many');
    expect(on.silent, isTrue);
    expect(on.entries, isEmpty);
    expect(on.usable, isNull);
  });

  test('a machine that does not answer is said by its name, and read again in the same folder', () async {
    final on = choice(ofACheckout: false);
    await on.open(null);
    machine.failing['Folder'] = _silent;
    await on.open('/home/me/git');
    expect(on.problem, 'build-host does not answer now.');
    expect(on.silent, isTrue);
    expect(steps(on), <String>['Home', 'git']);
    expect(on.usable, isNull);
    machine.failing.clear();
    await on.again();
    expect(on.problem, isNull);
    expect(on.usable, '/home/me/git');
  });

  test('a folder nobody may enter is neither opened nor chosen', () async {
    final on = choice();
    await on.open('/home/me/git');
    machine.asked.clear();
    on.press('/home/me/git/private');
    await pumpEventQueue();
    expect(machine.asked, isEmpty);
    expect(on.path, '/home/me/git');
    expect(on.chosen, isNull);
  });

  test('the filter narrows the folders shown, and is gone in the next folder', () async {
    final on = choice();
    await on.open('/home/me/git');
    on.type('SHO');
    expect(shown(on), <String>['shop']);
    await on.open(null);
    expect(on.filter, isEmpty);
  });

  test('hidden folders show only when asked for, and the checkout chosen stays', () async {
    final on = choice();
    await on.open('/home/me');
    expect(shown(on), isNot(contains('.config')));
    await on.showHidden(shown: true);
    expect(shown(on), contains('.config'));
    await on.open('/home/me/git');
    on.press('/home/me/git/shop');
    await pumpEventQueue();
    await on.showHidden(shown: false);
    expect(on.usable, '/home/me/git/shop');
  });

  test('a typed path opens once the typing rests, and the field is free again', () async {
    final on = choice();
    await on.open(null);
    machine.asked.clear();
    for (final typed in <String>['/o', '/opt', '/opt/src']) {
      on.type(typed);
    }
    expect(on.path, '/home/me');
    await Future<void>.delayed(FolderChoice.rests * 1.5);
    expect(machine.asked, <String>['Folder /opt/src']);
    expect(on.path, '/opt/src');
    expect(on.filter, isEmpty);
  });

  test('a typed path that is a checkout counts as chosen', () async {
    final on = choice();
    await on.open(null);
    on
      ..type('/home/me/git/shop')
      ..openTyped();
    await pumpEventQueue();
    expect(on.path, '/home/me/git/shop');
    expect(on.usable, '/home/me/git/shop');
    expect(on.checkout?.branch, 'feature-x');
  });

  test('a typed path that leads nowhere says so and leaves the open folder', () async {
    final on = choice();
    await on.open('/home/me/git');
    on
      ..type('/home/me/gone')
      ..openTyped();
    await pumpEventQueue();
    expect(on.typedProblem, '/home/me/gone is not there on build-host.');
    expect(on.path, '/home/me/git');
    expect(on.entries, isNotEmpty);
    on.type('/home/me/g');
    expect(on.typedProblem, isNull);
  });

  test('the keys choose the checkout they rest on, and ask about no other', () async {
    final on = choice();
    await on.open('/home/me/git');
    machine.asked.clear();
    on
      ..moveTo('/home/me/git/shop')
      ..moveTo('/home/me/git/tools');
    await Future<void>.delayed(FolderChoice.rests * 1.5);
    expect(machine.asked, <String>['Checkout /home/me/git/tools']);
    expect(on.usable, '/home/me/git/tools');
    on.moveTo('/home/me/git/archive');
    expect(on.usable, isNull, reason: 'a folder is no checkout');
  });

  // Harm: the checkout shown as chosen is never asked about, and cannot be used.
  test('a key that stays on the last checkout still chooses it', () async {
    final on = choice();
    await on.open('/home/me/git');
    on
      ..moveTo('/home/me/git/tools')
      ..moveTo('/home/me/git/tools');
    await Future<void>.delayed(FolderChoice.rests * 2);
    expect(on.usable, '/home/me/git/tools');
  });

  test('a dialog put away hears no answer any more', () async {
    final on = FolderChoice(machine, machineName: 'build-host', ofACheckout: true);
    final slow = machine.held['Folder'] = Completer<void>();
    final reading = on.open(null);
    on.dispose();
    slow.complete();
    await reading;
    expect(on.entries, isEmpty);
  });

  // Harm: a name that turns the text around, or holds a line break, reads as another folder.
  test('a name shows its control characters, and keeps what looks like a user name', () {
    expect(folderShown('a${String.fromCharCode(0x202e)}b\nc'), r'a\u{202e}b\nc');
    expect(folderShown('me:x@forge'), 'me:x@forge');
  });

  // Harm: the start in a machine's folder with more than a task may show leaves the wanted folder out.
  test('a machine\'s folder is read to its end, however many it holds', () async {
    machine
      ..folders['/opt/all'] = [for (var at = 0; at < 10500; at++) FolderEntry(name: 'f$at', path: '/opt/all/f$at')]
      ..rows = 1000;
    final on = choice(ofACheckout: false);
    await on.open('/opt/all');
    expect(on.entries, hasLength(10500));
    expect(on.more, isFalse);
  });

  group('a file of a task', () {
    late _Inside task;

    setUp(() => task = _Inside());

    FolderChoice ofATask({int? limit}) {
      final made = FolderChoice.ofATask(task.reads, machineName: 'shop-shell', limit: limit);
      addTearDown(made.dispose);
      return made;
    }

    FolderEntry file(String name, [int bytes = 10]) =>
        FolderEntry(name: name, path: '/workspace/$name', kind: FolderEntryKind.file, bytes: bytes);

    // Numbered at run time, so that no two are one and the same object.
    FolderEntry unnamed(int bytes) => FolderEntry(name: 'x', path: null, kind: FolderEntryKind.file, bytes: bytes);

    test('a file is chosen, and a folder is opened', () async {
      task.folders['/workspace'] = [const FolderEntry(name: 'build', path: '/workspace/build'), file('a.txt', 12)];
      task.folders['/workspace/build'] = [];
      final on = ofATask();
      await on.open(null);
      on.press('/workspace/a.txt');
      expect(on.usable, '/workspace/a.txt');
      expect(on.file?.bytes, 12);
      on.press('/workspace/build');
      await pumpEventQueue();
      expect(on.path, '/workspace/build');
      expect(on.usable, isNull, reason: 'the file chosen lies elsewhere');
      expect(on.steps, <FolderStep>[
        (name: '/', path: '/'),
        (name: 'workspace', path: '/workspace'),
        (name: 'build', path: '/workspace/build'),
      ]);
    });

    // Harm: the person downloads another file than the one the row shows, or presses one that can only fail.
    test('an entry without a path or access is never chosen, by pointer or key, and each keeps its row', () async {
      task.folders['/workspace'] = [
        file('a.txt'),
        unnamed(1),
        unnamed(2),
        const FolderEntry(name: 'locked', path: '/workspace/locked', kind: FolderEntryKind.file, readable: false),
        const FolderEntry(name: 'pipe', path: '/workspace/pipe', kind: FolderEntryKind.other),
      ];
      final on = ofATask();
      await on.open(null);
      expect(on.entries, hasLength(5));
      final rows = [for (final each in on.entries) each.row];
      expect(rows.toSet(), hasLength(5));
      for (final row in rows.skip(1)) {
        on.press(rows.first);
        on.press(row);
        expect(on.usable, '/workspace/a.txt', reason: '$row does nothing');
        on.moveTo(row);
        expect(on.at, row);
        expect(on.usable, isNull, reason: '$row is walked over and not chosen');
      }
    });

    test('a file above the limit cannot be downloaded, one of exactly the limit can', () async {
      task.folders['/workspace'] = [file('at', 100), file('above', 101)];
      final on = ofATask(limit: 100);
      await on.open(null);
      on.press('/workspace/above');
      expect(on.tooLarge, isTrue);
      expect(on.usable, isNull);
      expect(on.file?.name, 'above', reason: 'it is chosen all the same, so that both sizes can be said');
      on.press('/workspace/at');
      expect(on.tooLarge, isFalse);
      expect(on.usable, '/workspace/at');
      final unknown = ofATask();
      await unknown.open(null);
      unknown.press('/workspace/above');
      expect(unknown.usable, '/workspace/above', reason: 'nothing is held back where the limit is not known');
    });

    // Harm: a task makes the window read for ever, or a part is shown as the whole.
    test('more than 10,000 entries are read no further, and said', () async {
      task.folders['/workspace'] = [for (var at = 0; at < 12000; at++) file('f$at')];
      final on = ofATask();
      await on.open(null);
      expect(on.entries, hasLength(10000));
      expect(on.more, isTrue);
      expect(on.reading, isFalse);
      expect(task.asked, 10);
    });

    test('short pages that come twice count by what arrived, not by what is shown', () async {
      task
        ..rows = 900
        ..folders['/workspace'] = [for (var at = 0; at < 12000; at++) file('f${at % 100}')];
      final on = ofATask();
      await on.open(null);
      expect(on.more, isTrue);
      expect(task.asked, 12, reason: 'the twelfth page passes 10,000');
      expect(on.entries, hasLength(100));
    });

    // Harm: a file of one folder stands in the list of another one, and is chosen there.
    test('a page of another folder is refused, and nothing of it is shown', () async {
      task.folders['/workspace'] = [for (var at = 0; at < 1500; at++) file('f$at')];
      final on = FolderChoice.ofATask(({path, hidden = false, from, left}) async {
        final page = await task.reads(path: path, hidden: hidden, from: from, left: left);
        return from == null || from == 0
            ? page
            : FolderListing(
                path: '/workspace/other',
                home: page.home,
                entries: const [
                  FolderEntry(name: 'x', path: '/workspace/other/x', kind: FolderEntryKind.file, bytes: 1),
                ],
              );
      }, machineName: 'a-task');
      addTearDown(on.dispose);
      await on.open(null);
      expect(on.problem, contains('cannot read'));
      expect(on.entries.where((each) => each.name == 'x'), isEmpty);
    });

    test('exactly 10,000 say nothing of more', () async {
      task.folders['/workspace'] = [for (var at = 0; at < 10000; at++) file('f$at')];
      final on = ofATask();
      await on.open(null);
      expect(on.entries, hasLength(10000));
      expect(on.more, isFalse);
    });

    // Harm: the file chosen is forgotten or shown with no size, because another box was pressed.
    test('hidden files shown and put away again leave the file chosen', () async {
      task.folders['/workspace'] = [file('.env', 5)];
      final on = ofATask();
      await on.open(null);
      await on.showHidden(shown: true);
      on.press('/workspace/.env');
      await on.showHidden(shown: false);
      expect(on.entries, isEmpty);
      expect(on.usable, '/workspace/.env');
      expect(on.file?.bytes, 5);
    });

    test('a typed path opens a folder and never chooses a file', () async {
      task.folders['/workspace'] = [file('a.txt')];
      final on = ofATask();
      await on.open(null);
      on
        ..type('/workspace/a.txt')
        ..openTyped();
      await pumpEventQueue();
      expect(on.usable, isNull);
      expect(on.typedProblem, '/workspace/a.txt is no folder.');
    });

    // Harm: the file lands in another folder, or under a name that says something else.
    test('the name proposed never holds a path or unseen characters', () {
      final turned = String.fromCharCode(0x202e);
      expect(FileDownload.nameFor('report.pdf'), 'report.pdf');
      expect(FileDownload.nameFor('../../.bashrc'), isNot(contains('/')));
      expect(FileDownload.nameFor(r'a\b.txt'), isNot(contains(r'\')));
      for (final bad in ['', '..', '.', 'a$turned.pdf', 'a\nb', 'x/']) {
        expect(FileDownload.nameFor(bad), 'download', reason: bad);
      }
    });
  });
}

/// The folders of a task, listed in pages of [rows].
class _Inside {
  final folders = <String, List<FolderEntry>>{};
  int rows = 1000;
  int asked = 0;

  Future<FolderListing> reads({String? path, bool hidden = false, int? from, Future<void>? left}) async {
    asked++;
    final at = path ?? '/workspace';
    final isAFile = folders.values.expand((each) => each).any((each) => each.path == at);
    final there =
        folders[at] ??
        (throw FolderRefused(
          DaemonRefusal('FolderRefused', <String, dynamic>{'path': at, 'reason': isAFile ? 'NO_FOLDER' : 'NOT_THERE'}),
        ));
    final all = [
      for (final each in there)
        if (hidden || !each.name.startsWith('.')) each,
    ];
    final next = (from ?? 0) + rows;
    return FolderListing(
      path: at,
      home: '/workspace',
      entries: all.skip(from ?? 0).take(rows).toList(),
      next: next < all.length ? next : null,
    );
  }
}
