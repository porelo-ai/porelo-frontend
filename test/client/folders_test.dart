@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The folders of a machine and what it says of a checkout, over a real socket.
void main() {
  late MockDaemon daemon;
  final asked = <String, Map<String, dynamic>>{};

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    asked.clear();
  });
  tearDown(() => daemon.stop());

  Future<SourcesApi> connect() async =>
      (await PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'))).sources;

  void answers(String method, Map<String, dynamic> reply) => daemon.method(method, (parameters) {
    asked[method] = parameters;
    return reply;
  });

  const listed = <String, dynamic>{
    'path': '/home/me/git',
    'parent': '/home/me',
    'home': '/home/me',
    'checkout': false,
    'entries': <Map<String, dynamic>>[
      <String, dynamic>{'name': 'shop', 'path': '/home/me/git/shop', 'checkout': true, 'link': false, 'readable': true},
      <String, dynamic>{
        'name': 'shut',
        'path': '/home/me/git/shut',
        'checkout': false,
        'link': true,
        'readable': false,
      },
    ],
    'next': 1000,
  };

  test('a folder is asked for by its path and the page, and read whole', () async {
    answers('Folder', listed);
    final machine = await connect();
    final page = await machine.folder(path: '/home/me/git', hidden: true, from: 2);
    expect(asked['Folder'], <String, dynamic>{'path': '/home/me/git', 'hidden': true, 'from': 2});
    expect((page.path, page.home, page.next), ('/home/me/git', '/home/me', 1000));
    expect(page.entries.first.checkout, isTrue);
    expect(page.entries.last.readable, isFalse);
    await machine.folder();
    expect(asked['Folder'], isEmpty, reason: 'the home is the machine\'s to know');
  });

  // Harm: a list that never ends keeps the machine reading, or a broken one passes as a folder with nothing in it.
  test('a list that leads nowhere on or cannot be read whole is refused', () async {
    final machine = await connect();
    answers('Folder', <String, dynamic>{...listed, 'next': 2});
    await expectLater(machine.folder(path: '/home/me/git', from: 2), throwsFormatException);
    for (final broken in <Map<String, dynamic>>[
      <String, dynamic>{...listed}..remove('entries'),
      <String, dynamic>{
        ...listed,
        'entries': <Object>[
          <String, dynamic>{'name': 'x'},
        ],
      },
      <String, dynamic>{...listed}..remove('home'),
    ]) {
      answers('Folder', broken);
      await expectLater(machine.folder(path: '/home/me/git', from: 2), throwsA(isA<UnreadableAnswer>()));
    }
  });

  test('a checkout on no branch and without an origin says both as absent', () async {
    answers('Checkout', <String, dynamic>{'path': '/home/me/git/shop', 'branch': '', 'origin': '', 'central': ''});
    final said = await (await connect()).checkout('/home/me/git/shop');
    expect(asked['Checkout'], <String, dynamic>{'path': '/home/me/git/shop'});
    expect((said.branch, said.origin), (null, ''));
    answers('Checkout', <String, dynamic>{'path': '/home/me/git/shop', 'origin': '', 'central': ''});
    await expectLater((await connect()).checkout('/home/me/git/shop'), throwsA(isA<UnreadableAnswer>()));
  });

  test('a refusal names its reason, and an older machine that it lacks the call', () async {
    final machine = await connect();
    daemon.fails('Folder', 'FolderRefused', <String, dynamic>{'path': '/x', 'reason': 'NOT_THERE'});
    await expectLater(
      machine.folder(path: '/x'),
      throwsA(isA<FolderRefused>().having((each) => each.reason, 'reason', 'NOT_THERE')),
    );
    await expectLater(machine.checkout('/x'), throwsA(isA<FeatureNotSupported>()));
  });

  // Harm: a mount that does not answer keeps the machine's call, and its connection, for a folder nobody looks at.
  test('a folder left closes its connection', () async {
    final never = Completer<Map<String, dynamic>>();
    daemon.method('Folder', (_) => never.future);
    final machine = await connect();
    final left = Completer<void>();
    final reading = machine.folder(path: '/mnt/gone', left: left.future);
    final ended = expectLater(reading, throwsA(isA<Disconnected>()));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    left.complete();
    await ended.timeout(const Duration(seconds: 5));
    never.complete(listed);
  });
}
