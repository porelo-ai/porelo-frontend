import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

/// A credential a host's vault lacks beside the agent, as `CanStart` and a task carry it.
void main() {
  const need = <String, dynamic>{
    'instance': {'adapter': 'github', 'address': 'https://github.com/'},
    'service': 'build',
    'function': 'read-status',
    'holder': {'kind': 'PERSON'},
  };

  Map<String, dynamic> entry({Object? storeCommand = const <String>['porelo', 'host', 'forge-token']}) =>
      <String, dynamic>{'for': 'builds', 'need': need, 'storeCommand': storeCommand, 'afterStore': 'ask-again'};

  Map<String, dynamic> ready(Map<String, dynamic> more) => <String, dynamic>{
    'ready': true,
    'outcome': 'READY',
    'agent': 'an-agent',
    'provider': 'a-provider',
    'credential': 'a-provider',
    ...more,
  };

  Task task(Map<String, dynamic> more) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      'name': 'porelo-checkout-fix',
      'project': 'checkout',
      'buildReader': 'host-forge',
      'buildProblem': 'your vault does not hold forge.person; run porelo host forge-token on this host',
      ...more,
    }),
  );

  // Harm: a host's ask lost on the way leaves a task blind to its builds, and nobody is told.
  test('a start names each credential the host lacks, with its command and what follows it', () {
    final answer = Readiness.from(
      said(
        contract.CanStartAnswer.fromJson,
        ready(<String, dynamic>{
          'missing': <Object?>[entry()],
        }),
      ),
    );
    expect(answer.ready, isTrue, reason: 'what is missing beside the agent holds nothing back');
    final only = answer.missing.single;
    expect((only.purpose, only.need?.service, only.afterStore), ('builds', 'build', 'ask-again'));
    expect(only.storeCommand, <String>['porelo', 'host', 'forge-token']);
  });

  // Harm: a button that runs a command on a host where the daemon named none.
  test('a daemon that names nothing missing says none, and a task from it carries no credential', () {
    expect(Readiness.from(said(contract.CanStartAnswer.fromJson, ready(const <String, dynamic>{}))).missing, isEmpty);
    expect(task(const <String, dynamic>{}).buildsCredential, isNull);
    expect(task(<String, dynamic>{'buildsCredential': null}).buildsCredential, isNull);
    for (final odd in <Object?>['builds', 7, <Object?>[]]) {
      expect(() => task(<String, dynamic>{'buildsCredential': odd}), throwsA(isA<BrokenAnswer>()), reason: '$odd');
    }
    expect(
      () => said(contract.CanStartAnswer.fromJson, ready(<String, dynamic>{'missing': 'builds'})),
      throwsA(isA<BrokenAnswer>()),
    );
  });

  // Harm: a word the window cannot show as it is, or that ends the line, runs something else in the host's shell.
  test('a store command with a word that is no plain text is never offered to run', () {
    for (final words in <Object?>[
      <Object?>['porelo', 'host', 'forge-token\necho marker'],
      <Object?>['porelo', '', 'forge-token'],
      <Object?>['porelo', 'host\u2028forge-token'],
    ]) {
      final missing = Readiness.from(
        said(
          contract.CanStartAnswer.fromJson,
          ready(<String, dynamic>{
            'missing': <Object?>[entry(storeCommand: words)],
          }),
        ),
      ).missing;
      expect(missing.single.storeCommand, isEmpty, reason: '$words');
      expect(missing.single.need?.service, 'build', reason: 'what is missing is still said');
    }
    for (final words in <Object?>[
      <Object?>['porelo', 7, 'forge-token'],
      'porelo host forge-token',
      null,
    ]) {
      expect(
        () => said(
          contract.CanStartAnswer.fromJson,
          ready(<String, dynamic>{
            'missing': <Object?>[entry(storeCommand: words)],
          }),
        ),
        throwsA(isA<BrokenAnswer>()),
        reason: '$words',
      );
    }
  });

  // Harm: an unknown value read as a known one sends the person to the wrong remedy.
  test('a task names the credential its builds wait for, and an unknown value stays as it came', () {
    final waiting = task(<String, dynamic>{
      'buildsCredential': <String, dynamic>{...entry(), 'for': 'mirrors', 'afterStore': 'reboot'},
    }).buildsCredential!;
    expect((waiting.purpose, waiting.need?.service, waiting.afterStore), ('mirrors', 'build', 'reboot'));
    expect(waiting.storeCommand, <String>['porelo', 'host', 'forge-token']);
  });

  // Harm: a start that names no need, or the wrong one, sends the person to make a credential for another service.
  test('an entry names its need: service, instance and holder', () {
    final read = Readiness.from(
      said(
        contract.CanStartAnswer.fromJson,
        ready(<String, dynamic>{
          'missing': <Object?>[entry()],
        }),
      ),
    ).missing.single.need!;
    expect(
      (read.service, read.function, read.instance.adapter, read.instance.address, read.holder.kind),
      ('build', 'read-status', 'github', 'https://github.com/', 'PERSON'),
    );
  });

  // Harm: a reply of before the need shows a forge or a vault entry's name as what is needed.
  test('a reply with only a forge and a vault entry names no need', () {
    final older = Readiness.from(
      said(
        contract.CanStartAnswer.fromJson,
        ready(<String, dynamic>{
          'missing': <Object?>[
            <String, dynamic>{
              'for': 'builds',
              'credential': 'forge.person',
              'forge': 'github',
              'afterStore': 'ask-again',
            },
          ],
        }),
      ),
    ).missing.single;
    expect(older.need, isNull);
  });

  // Harm: a need named with a line break or a control shows the person words the machine did not mean.
  test('a need with a word that is no plain text, or that names nothing, is none', () {
    for (final odd in <Map<String, dynamic>>[
      {...need, 'service': 'build\necho marker'},
      {...need, 'service': ''},
      {
        ...need,
        'instance': {'adapter': 'git\u2028hub', 'address': 'https://github.com/'},
      },
      {
        ...need,
        'instance': {'adapter': 'github', 'address': '\x1b[31mhttps://github.com/'},
      },
      {
        ...need,
        'holder': {'kind': 'PERSON\x00'},
      },
      {'service': 'build', 'holder': need['holder']},
      {...need, 'address': 'https://github.com/acme/x.git'},
      {
        ...need,
        'address': 'https://github.com/acme/x.git',
        'instance': {'path': 'acme/'},
      },
      {
        ...need,
        'instance': {'adapter': 'github'},
      },
      {...need, 'holder': <String, dynamic>{}},
    ]) {
      final read = task(<String, dynamic>{
        'buildsCredential': <String, dynamic>{...entry(), 'need': odd},
      }).buildsCredential!;
      expect(read.need, isNull, reason: '$odd');
    }
    for (final odd in <Object?>[
      null,
      'build',
      7,
      {...need, 'service': 7},
      {...need, 'holder': null},
    ]) {
      expect(
        () => task(<String, dynamic>{
          'buildsCredential': <String, dynamic>{...entry(), 'need': odd},
        }),
        throwsA(isA<BrokenAnswer>()),
        reason: '$odd',
      );
    }
  });
}
