@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/merge_by_git.dart';

final _commit = 'a' * 40;

PendingPush _change({String name = 'plan', String? commit, String? fetch}) => PendingPush(
  name: name,
  commit: commit ?? _commit,
  subject: 'Plan',
  waiting: 'a minute',
  at: '',
  fetch:
      fetch ??
      'git fetch ssh://agent@vm.internal/home/agent/api.git refs/porelo/incoming/$name:refs/remotes/porelo/$name',
);

const GitReach _reach = (login: 'me@192.0.2.10', sshConfig: null, whyNot: null);

/// What a POSIX shell hands to git for [line], each argument in brackets, with its ssh command first where it has one.
Future<String> _asTheShellReads(String line) async {
  final ran = await Process.run('/bin/sh', <String>[
    '-c',
    'git() { printf "%s" "\${GIT_SSH_COMMAND:+[\$GIT_SSH_COMMAND]}"; for each in "\$@"; do printf "[%s]" "\$each"; done; }\n$line',
  ]);
  expect(ran.stderr, isEmpty);
  return ran.stdout as String;
}

void main() {
  // Harm: a ref that moves between reading and merging has the person sign work they did not read.
  test('what is read and merged is the full commit, never what a fetch left behind', () async {
    final by = mergeByGit(_change(), branch: 'trunk', reach: _reach);

    expect(by.lines.join('\n'), isNot(contains('FETCH_HEAD')));
    expect(await Future.wait(by.lines.map(_asTheShellReads)), <String>[
      '[switch][trunk]',
      '[pull][--ff-only][origin][trunk]',
      '[fetch][ssh://me@192.0.2.10/home/agent/api.git][refs/porelo/incoming/plan]',
      '[diff][HEAD...$_commit]',
      '[merge][--no-ff][-S][$_commit]',
      '[push][origin][HEAD:refs/heads/trunk]',
    ]);
  });

  // Harm: a branch or a path a machine named runs a command of its own once the person pastes the line.
  test('a value a shell would act on reaches git as the text it is', () async {
    const branch = r"it's-$(echo-marker)`echo-marker`;echo-marker";
    final by = mergeByGit(
      _change(),
      branch: branch,
      reach: (login: 'orchard', sshConfig: r"/home/me/it's $(echo marker)/orchard.conf", whyNot: null),
    );

    expect(await _asTheShellReads(by.lines.first), '[switch][$branch]');
    expect(await _asTheShellReads(by.lines.last), '[push][origin][HEAD:refs/heads/$branch]');
    final fetch = await _asTheShellReads(by.lines[2]);
    expect(fetch, startsWith(r"[ssh -F '/home/me/it'\''s $(echo marker)/orchard.conf'][fetch][ssh://orchard/"));
  });

  // Harm: a line the machine wrote is offered to a shell as it came.
  test('a fetch that is not of the one shape, or of another change, is not offered', () {
    for (final fetch in <String>[
      '',
      'git fetch ssh://vm/api.git refs/porelo/incoming/plan:refs/remotes/porelo/plan; echo marker',
      r'git fetch ssh://vm/$(echo) refs/porelo/incoming/plan:refs/remotes/porelo/plan',
      'git fetch ext::echo refs/porelo/incoming/plan:refs/remotes/porelo/plan',
      'git fetch ssh://vm/api.git refs/porelo/incoming/other:refs/remotes/porelo/other',
    ]) {
      final by = mergeByGit(
        _change(fetch: fetch),
        branch: 'main',
        reach: _reach,
      );
      expect(by.lines, isEmpty, reason: fetch);
      expect(by.whyNot, isNotNull, reason: fetch);
    }
  });

  // Harm: a branch read as an option, or a commit another one can be met by, is merged and pushed.
  test('no line is made for a branch git takes for none, or a commit not named in full', () {
    for (final branch in <String>['', '-f', 'a b', 'a..b', 'a:b', 'main\necho marker', 'a.lock', '/main']) {
      expect(
        mergeByGit(_change(), branch: branch, reach: _reach).lines,
        isEmpty,
        reason: branch,
      );
    }
    expect(isBranchName('main${String.fromCharCode(0x202e)}niam'), isFalse, reason: 'it reads as another branch');
    expect(isBranchName('release/2026.12'), isTrue);
    expect(
      mergeByGit(
        _change(commit: 'abc1234'),
        branch: 'main',
        reach: _reach,
      ).lines,
      isEmpty,
    );
  });

  // Harm: the person is given a line that asks a host of that name anywhere, or none and no reason.
  test('a machine git cannot reach from here says so', () {
    const local = Machine(name: 'socket', socketPath: '/run/porelo.sock');
    const byHost = Machine(name: 'vm', socketPath: '/t.sock', host: 'me@vm', remoteSocket: '/run/porelo.sock');
    const managed = Machine(
      name: 'rented',
      kind: 'host',
      socketPath: '/t.sock',
      host: 'porelo-rented',
      remoteSocket: '/run/porelo.sock',
      hostProject: 'api',
    );
    expect(gitReachOf(local, windows: false).whyNot, contains('not reached over ssh'));
    expect(gitReachOf(managed, windows: false).whyNot, isNotNull);
    expect(gitReachOf(byHost, windows: false), (login: 'me@vm', sshConfig: null, whyNot: null));
    expect(mergeByGit(_change(), branch: 'main', reach: gitReachOf(local, windows: false)).lines, isEmpty);
  });
}
