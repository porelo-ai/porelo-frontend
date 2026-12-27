import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/wire/daemon_transport.dart';

import '../features/support/world.dart';
import '../support/said.dart';

const _commit = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d';
const _both = <String>['libs/core', 'apps/web'];

Map<String, dynamic> _got(String directory, String state, {String detail = ''}) => <String, dynamic>{
  'directory': directory,
  'address': 'https://tok:s3cret@forge.example.org/$directory',
  'branch': 'porelo/fix',
  'state': state,
  'commit': state == 'pushed' ? _commit : '',
  'at': state == 'pushed' ? '2026-11-12T14:10:05Z' : '',
  'detail': detail,
};

GateState _waiting(String commit) => GateState.from(
  said(contract.PendingAnswer.fromJson, <String, dynamic>{
    'mode': 'gatekeeping',
    'pending': <Map<String, dynamic>>[
      <String, dynamic>{'name': 'fix', 'commit': commit, 'subject': 'Round up', 'waiting': '1 minute'},
    ],
  }),
);

/// Answers each approval as a test says, and keeps what each was asked with.
class _Machine extends FakeBackend {
  _Machine() : super(<Task>[]) {
    theGate = _waiting(_commit);
  }

  final asked = <(String?, String?)>[];
  Object answer = const <String, dynamic>{};

  /// Holds the next answers back until it is completed.
  Completer<void>? holding;

  @override
  Future<ForwardedPush> approve(
    String projectFile,
    String name,
    String? branch, {
    String? repository,
    String? commit,
  }) async {
    asked.add((branch, commit));
    await holding?.future;
    if (answer case final DaemonRefusal refusal) throw refusal;
    try {
      return ForwardedPush.from(said(contract.ApproveAnswer.fromJson, answer as Map<String, dynamic>));
    } on contract.BrokenAnswer catch (broken) {
      throw asTheWindowSaysIt(broken);
    }
  }
}

SourcePushRefused _refusal(List<dynamic> sources) =>
    SourcePushRefused(DaemonRefusal('SourcePushRefused', <String, dynamic>{'name': 'fix', 'sources': sources}));

Project _project(String name, {String securityClass = 'guarded'}) => Project.from(
  said(contract.Project.fromJson, <String, dynamic>{
    'name': name,
    'file': '/srv/$name/project.yml',
    'securityClass': securityClass,
  }),
);

void main() {
  late _Machine machine;
  late Gate gate;

  Future<void> open({String securityClass = 'guarded'}) async {
    machine = _Machine();
    gate = Gate();
    addTearDown(gate.dispose);
    await gate.lookAt(machine, _project('checkout', securityClass: securityClass));
    await gate.look(machine, gate.waiting.single);
  }

  Future<void> refused() async {
    await open();
    machine.answer = _refusal([_got('libs/core', 'pushed'), _got('apps/web', 'refused', detail: 'no write access')]);
    await gate.approve(machine, 'porelo/fix', directories: _both, machine: 'saturn');
    expect(gate.sourcesHeld, isNotNull);
  }

  // Harm: work that did not reach a repository is taken as released, and its review is gone.
  for (final (what, sources) in <(String, Object?)>[
    ('no repository named', null),
    ('an empty list', <dynamic>[]),
    ('one of them missing', <dynamic>[_got('libs/core', 'pushed')]),
    for (final state in <String>['refused', 'uncertain', 'queued', ''])
      ('one "$state"', <dynamic>[_got('libs/core', 'pushed'), _got('apps/web', state)]),
    (
      'one pushed without a commit',
      <dynamic>[_got('libs/core', 'pushed'), _got('apps/web', 'pushed')..['commit'] = ''],
    ),
  ]) {
    test('an answer with $what is no forward, and the review stays open', () async {
      await open();
      machine.answer = <String, dynamic>{'forwarded': 'fix', 'branch': 'porelo/fix', 'sources': ?sources};

      final answer = await gate.approve(machine, 'porelo/fix', directories: _both, machine: 'saturn');

      expect(answer.forwarded, isFalse);
      expect(answer.said, isNot(contains('was forwarded')));
      expect(gate.looking, isNotNull);
      expect(gate.sourcesHeld, isNotNull);
    });
  }

  // Harm: work that may have gone out is said as lost or refused, or is open to approve as if nothing had been sent.
  for (final directories in <List<String>?>[_both, null]) {
    test('an answer that cannot be read is no forward, and is held as not known, on $directories', () async {
      await open();
      machine.answer = <String, dynamic>{
        'forwarded': 'fix',
        'branch': 'porelo/fix',
        'sources': <dynamic>[_got('libs/core', 'pushed'), 'apps/web'],
      };

      final answer = await gate.approve(machine, 'porelo/fix', directories: directories, machine: 'saturn');

      expect(answer.forwarded, isFalse);
      expect(answer.said, allOf(contains('cannot read'), contains('is not known'), isNot(contains('Lost contact'))));
      expect(answer.said, isNot(contains('does not say what each repository got')));
      expect(gate.looking, isNotNull);
      expect(gate.sourcesHeld?.commit, _commit);
      expect(gate.sourcesHeld?.branch, 'porelo/fix');
    });
  }

  test('an answer naming a refused repository of a task not known here is no forward either', () async {
    await open();
    machine.answer = <String, dynamic>{
      'forwarded': 'fix',
      'branch': 'main',
      'sources': <dynamic>[_got('apps/web', 'uncertain')],
    };
    expect((await gate.approve(machine, 'main', machine: 'saturn')).forwarded, isFalse);
  });

  test('pushed and unchanged everywhere is a forward, said for each repository', () async {
    await open();
    machine.answer = <String, dynamic>{
      'forwarded': 'fix',
      'branch': 'porelo/fix',
      'sources': <dynamic>[_got('libs/core', 'pushed'), _got('apps/web', 'unchanged')],
    };
    final answer = await gate.approve(machine, 'porelo/fix', directories: _both, machine: 'saturn');
    expect(answer.forwarded, isTrue);
    expect(answer.said, contains('was forwarded to porelo/fix. libs/core: pushed to porelo/fix, 9a3c1f2e4b5d'));
    expect(answer.said, contains('apps/web: the task changed nothing there'));
    expect((gate.looking, gate.sourcesHeld), (null, null));
  });

  test('a made checkout goes nowhere itself, so no forward to an empty name is said', () async {
    await open();
    machine.answer = <String, dynamic>{
      'forwarded': '',
      'branch': '',
      'sources': <dynamic>[_got('libs/core', 'pushed'), _got('apps/web', 'pushed')],
      'outsideSources': <dynamic>['README.md', 'a\nb'],
    };
    final answer = await gate.approve(machine, null, directories: _both, machine: 'saturn');
    expect(answer.forwarded, isTrue);
    expect(answer.said, isNot(contains('was forwarded')));
    expect(answer.said, contains(r'No repository got README.md, a\nb'));
  });

  test('in an offline project no repository is named, and the answer is judged as for one repository', () async {
    await open(securityClass: 'offline');
    machine.answer = const <String, dynamic>{'forwarded': 'fix', 'branch': 'porelo/fix'};
    final answer = await gate.approve(machine, 'porelo/fix', directories: _both, machine: 'saturn');
    expect((answer.forwarded, gate.sourcesHeld), (true, null));
    expect(answer.said, contains('was forwarded to porelo/fix'));
  });

  test('in an offline project a made checkout is not said to be forwarded', () async {
    await open(securityClass: 'offline');
    machine.answer = const <String, dynamic>{'forwarded': '', 'branch': ''};
    final answer = await gate.approve(machine, null, directories: _both, machine: 'saturn');
    expect(answer.forwarded, isTrue);
    expect(answer.said, 'Round up was approved. In an offline project no repository gets it.');
  });

  test('what is said of a refusal carries no token', () async {
    await open();
    machine.answer = _refusal([_got('apps/web', 'refused', detail: 'https://tok:s3cret@forge.example.org/x said\nno')]);
    final answer = await gate.approve(machine, 'porelo/fix', directories: _both, machine: 'saturn');
    expect(answer.said, contains(r'apps/web: refused, nothing went: https://forge.example.org/x said\nno'));
    expect(answer.said, isNot(contains('s3cret')));
  });

  group('a kept refusal', () {
    test('is approved again with the same commit and branch, and goes once every repository has the work', () async {
      await refused();
      machine.answer = <String, dynamic>{
        'forwarded': 'fix',
        'branch': 'porelo/fix',
        'sources': <dynamic>[_got('libs/core', 'pushed'), _got('apps/web', 'pushed')],
      };
      final answer = await gate.approveAgain(machine, machine: 'saturn');
      expect(answer.forwarded, isTrue);
      expect(machine.asked, <(String?, String?)>[('porelo/fix', _commit), ('porelo/fix', _commit)]);
      expect(gate.sourcesHeld, isNull);
    });

    test('stays while the same push is read again at the same commit', () async {
      await refused();
      await gate.look(machine, gate.waiting.single);
      expect(gate.sourcesHeld, isNotNull);
      await gate.lookAt(machine, _project('checkout'));
      expect(gate.sourcesHeld, isNull, reason: 'no push is on screen');
      await gate.look(machine, gate.waiting.single);
      expect(gate.sourcesHeld, isNotNull);
    });

    test('goes with a moved commit', () async {
      await refused();
      machine.theGate = _waiting('b7e21d4e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d');
      await gate.look(machine, gate.waiting.single);
      expect(gate.sourcesHeld, isNull);
      expect((await gate.approveAgain(machine, machine: 'saturn')).forwarded, isFalse);
      expect(machine.asked, hasLength(1), reason: 'nothing more was sent');
    });

    test('goes with another push, project or machine', () async {
      await refused();
      gate.looking = gate.waiting.single.inRepository('other');
      expect(gate.sourcesHeld, isNull);

      await refused();
      await gate.lookAt(machine, _project('billing'));
      await gate.look(machine, gate.waiting.single);
      expect(gate.sourcesHeld, isNull);

      await refused();
      final another = _Machine();
      await gate.lookAt(another, _project('checkout'));
      await gate.look(another, gate.waiting.single);
      expect(gate.sourcesHeld, isNull);
      expect((await gate.approveAgain(another, machine: 'saturn')).forwarded, isFalse);
      expect(another.asked, isEmpty);
    });

    test('goes once another window decided the push', () async {
      await refused();
      machine
        ..theGate = GateState.from(
          said(contract.PendingAnswer.fromJson, const <String, dynamic>{'mode': 'gatekeeping', 'pending': <dynamic>[]}),
        )
        ..answer = const DaemonRefusal('NoSuchPush', <String, dynamic>{'name': 'fix'});
      final answer = await gate.approveAgain(machine, machine: 'saturn');
      expect(answer.forwarded, isFalse);
      expect(gate.sourcesHeld, isNull);
    });
  });

  // Harm: one decision is sent twice, and the second answer is said over the first one's.
  test('a second approval again of the same push is not sent while the first is on its way', () async {
    await refused();
    machine.holding = Completer<void>();
    final first = gate.approveAgain(machine, machine: 'saturn');
    final second = gate.approveAgain(machine, machine: 'saturn');
    await pumpEventQueue();
    expect(machine.asked, hasLength(2), reason: 'the refused one and one again');
    machine.holding!.complete();
    expect((await second).said, contains('on its way'));
    expect((await second).forwarded, isFalse);
    await first;
    expect(gate.sourcesHeld, isNotNull);
    expect(gate.forwardRefused, isNull);
  });

  test('a made checkout, approved without a question, is not approved twice either', () async {
    await open();
    machine
      ..holding = Completer<void>()
      ..answer = <String, dynamic>{
        'forwarded': '',
        'branch': '',
        'sources': <dynamic>[_got('libs/core', 'pushed'), _got('apps/web', 'pushed')],
      };
    final first = gate.approve(machine, null, directories: _both, machine: 'saturn');
    final second = gate.approve(machine, null, directories: _both, machine: 'saturn');
    await pumpEventQueue();
    expect(machine.asked, hasLength(1));
    expect(gate.forwardRefused, contains('on its way'));
    machine.holding!.complete();
    expect((await first).forwarded, isTrue);
    expect((await second).said, contains('on its way'));
  });

  // Harm: the person's decision is swallowed because something else is being read.
  test('an approval is sent while something else of the gate is being read', () async {
    await refused();
    gate.busy = true;
    await gate.approveAgain(machine, machine: 'saturn');
    expect(machine.asked, hasLength(2));
  });

  // Harm: the person is told only a refusal's name, and cannot tell which branch would be taken.
  test('a branch the project does not accept is refused with the pattern it must match', () async {
    await open();
    machine.answer = const DaemonRefusal('BranchRefused', <String, dynamic>{'branch': 'mine', 'pattern': 'porelo/*'});
    final answer = await gate.approve(machine, 'mine', directories: _both, machine: 'saturn');
    expect(answer.forwarded, isFalse);
    expect(answer.said, allOf(contains('mine'), contains('porelo/*'), contains('Nothing was forwarded')));
  });

  test("the files no repository gets are the shown review's alone", () async {
    await open();
    machine.outsideSources = <String>['README.md'];
    await gate.look(machine, gate.waiting.single);
    expect(gate.outsideSources, <String>['README.md']);
    await gate.lookAt(machine, _project('checkout'));
    expect(gate.outsideSources, isEmpty);
  });
}
