import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/folder_choice.dart';

import '../support/fake_sources.dart';

const _silent = VarlinkDisconnected('gone');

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
}
