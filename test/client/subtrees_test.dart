// The subtrees of a checkout as the machine names them. A subtree read short would offer work a repository without its
// address, or pass one whose whole history would reach the task.
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

Map<String, dynamic> _whole() => <String, dynamic>{
  'directory': 'libs/core',
  'address': 'https://forge.example.org/acme/core.git',
  'addressFrom': 'remote',
  'remote': 'core',
  'branch': 'main',
  'split': '0123456789abcdef0123456789abcdef01234567',
  'squashed': true,
  'moved': false,
  'movedWhy': null,
  'build': <String, dynamic>{
    'adapter': 'forgejo',
    'address': 'https://forge.example.org/acme/core',
    'api': 'https://forge.example.org/api/v1',
    'credential': 'core-builds',
    'logs': 'failed',
  },
};

void main() {
  test('every field of a subtree and of its build source is read', () {
    final subtree = Subtree.from(contract.Subtree.fromJson(_whole()));
    expect(subtree.directory, 'libs/core');
    expect(subtree.address, 'https://forge.example.org/acme/core.git');
    expect(subtree.addressFrom, 'remote');
    expect(subtree.remote, 'core');
    expect(subtree.branch, 'main');
    expect(subtree.split, startsWith('0123456789ab'));
    expect(subtree.squashed, isTrue);
    expect(subtree.moved, isFalse);
    expect(subtree.movedWhy, isNull);
    expect(subtree.build!.toWire().toJson(), _whole()['build']);
  });

  test('what the machine leaves out stays unknown', () {
    final subtree = Subtree.from(
      contract.Subtree.fromJson(<String, dynamic>{'directory': 'a', 'split': 'f00', 'squashed': false}),
    );
    expect([
      subtree.address,
      subtree.addressFrom,
      subtree.remote,
      subtree.branch,
      subtree.moved,
      subtree.build,
    ], everyElement(isNull));
    expect(subtree.squashed, isFalse);
  });

  test('a later word for where an address came from is kept as it came', () {
    expect(Subtree.from(contract.Subtree.fromJson(_whole()..['addressFrom'] = 'mirrored')).addressFrom, 'mirrored');
  });

  for (final (field, value) in <(String, Object?)>[
    ('directory', null),
    ('split', 7),
    ('squashed', null),
    ('squashed', 'true'),
    ('moved', 'no'),
    ('address', 7),
    ('build', 'forgejo'),
    ('build', <String, dynamic>{'adapter': 'forgejo'}),
  ]) {
    test('a subtree whose $field is $value makes the whole list unread', () {
      expect(
        () => contract.SubtreesAnswer.fromJson(<String, dynamic>{
          'subtrees': [_whole(), _whole()..[field] = value],
          'submodules': <String>[],
          'origin': '',
          'branch': '',
        }),
        throwsA(isA<BrokenAnswer>().having((broken) => broken.place, 'place', startsWith('subtrees[1]'))),
      );
    });
  }

  test('a repository keeps its subtrees apart from none said and from an empty list', () {
    Repository read(Map<String, dynamic> more) =>
        Repository.from(said(contract.Repository.fromJson, <String, dynamic>{'name': 'all', ...more}));
    final made = read(<String, dynamic>{
      'keptHere': true,
      'subtrees': [_whole()],
    });
    expect(made.keptHere, isTrue);
    expect(made.subtrees!.single.directory, 'libs/core');
    expect(read(const {}).keptHere, isNull);
    expect(read(const {}).subtrees, isNull);
    expect(read(const {'subtrees': <dynamic>[]}).subtrees, isEmpty);
    expect(
      () => read(const {
        'subtrees': <dynamic>['libs/core'],
      }),
      throwsA(isA<BrokenAnswer>()),
    );
  });
}
