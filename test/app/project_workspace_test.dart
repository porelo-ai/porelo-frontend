// Linux only: it runs chmod, ssh-agent and ssh-keygen as on Linux.
@Tags(<String>['linux'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/project_workspace.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The workspace against a real git and a real ssh agent: a bare repository stands in for the forge,
/// a throwaway key in a throwaway agent for the person's own.
void main() {
  late Directory here;
  late String agentSocket;
  late int agentPid;
  final seen = <List<String>>[];
  late MockDaemon daemon;

  // The daemon's answer to VerifyCommitSignature, from what the test tells it: the fingerprint it vouches for, and
  // what it saw. It reads the commit as the window sent it, bytes and all.
  var vouchesFor = '';
  final asked = <({String commit, List<int> bytes, List<String> signers})>[];

  Future<({String fingerprint, String principal})> check(List<int> commit, List<String> allowedSigners) async {
    final client = await PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));
    return client.verifyCommitSignature(commit, allowedSigners);
  }

  Future<Ran> recording(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const <String, String>{},
    String? input,
  }) {
    seen.add(<String>[program, ...arguments]);
    return runHere(
      program,
      arguments,
      inDirectory: inDirectory,
      environment: <String, String>{...environment, 'SSH_AUTH_SOCK': agentSocket, ..._alone(here.path)},
      input: input,
    );
  }

  setUp(() async {
    seen.clear();
    asked.clear();
    vouchesFor = '';
    daemon = MockDaemon();
    await daemon.start();
    daemon.method('VerifyCommitSignature', (parameters) {
      final bytes = base64.decode(parameters['commit'] as String);
      final commit = utf8.decode(bytes, allowMalformed: true);
      asked.add((
        commit: commit,
        bytes: bytes,
        signers: (parameters['allowedSigners'] as List<dynamic>).cast<String>(),
      ));
      return <String, dynamic>{'fingerprint': vouchesFor, 'principal': 'alice'};
    });
    here = await Directory.systemTemp.createTemp('porelo-workspace-');
    // The forge: a bare repository with a first commit on main.
    Future<void> git(List<String> args, [String? dir]) async {
      final ran = await Process.run('git', args, workingDirectory: dir, environment: _alone(here.path));
      expect(ran.exitCode, 0, reason: '${ran.stderr}');
    }

    await git(<String>['init', '-q', '--bare', '-b', 'main', '${here.path}/forge.git']);
    await git(<String>['clone', '-q', '${here.path}/forge.git', '${here.path}/seed']);
    await File('${here.path}/seed/README.md').writeAsString('hello\n');
    await git(<String>[
      '-c',
      'user.name=seed',
      '-c',
      'user.email=seed@example.invalid',
      'commit',
      '-q',
      '--allow-empty',
      '-m',
      'first',
    ], '${here.path}/seed');
    await git(<String>['push', '-q', 'origin', 'HEAD:main'], '${here.path}/seed');
    // The person's key, in an agent of this test's own.
    _ran(
      await Process.run('ssh-keygen', <String>[
        '-q',
        '-t',
        'ed25519',
        '-N',
        '',
        '-C',
        'person@test',
        '-f',
        '${here.path}/key',
      ]),
    );
    agentSocket = '${here.path}/agent.sock';
    final agent = await Process.run('ssh-agent', <String>['-a', agentSocket]);
    agentPid = int.parse(RegExp(r'SSH_AGENT_PID=(\d+)').firstMatch('${agent.stdout}')!.group(1)!);
    _ran(
      await Process.run(
        'ssh-add',
        <String>['${here.path}/key'],
        environment: <String, String>{'SSH_AUTH_SOCK': agentSocket},
      ),
    );
  });

  tearDown(() async {
    await daemon.stop();
    Process.killPid(agentPid);
    await here.delete(recursive: true);
  });

  ProjectWorkspace workspace() => ProjectWorkspace(
    ForgeRepository(
      fullName: 'acme/api',
      sshUrl: '',
      httpsUrl: '${here.path}/forge.git',
      defaultBranch: 'main',
      admin: true,
      push: true,
      private: true,
    ),
    'ghp_never-on-a-command-line',
    root: '${here.path}/work',
    run: recording,
    sshDirectory: '${here.path}/.ssh',
  );

  test('a repository name that would leave the working folders gets no folder', () {
    final outside = ProjectWorkspace(
      const ForgeRepository(
        fullName: '../../outside',
        sshUrl: '',
        httpsUrl: '',
        defaultBranch: 'main',
        admin: false,
        push: false,
        private: true,
      ),
      'ghp_never-on-a-command-line',
      root: '${here.path}/work',
      run: recording,
    );
    expect(() => outside.folder, throwsA(isA<ForgeRefused>()));
    expect(outside.open(), throwsA(isA<ForgeRefused>()));
  });

  test('project.yml is committed signed with the person’s key and pushed to the default branch', () async {
    final work = workspace();
    await work.open();
    expect(await work.read(), isNull, reason: 'no project.yml yet');
    await work.write('project:\n  name: "api"\n');
    expect(await work.diff(), contains('+  name: "api"'));

    final keys = await work.signingKeys();
    expect(keys.single.comment, 'person@test');
    expect(keys.single.fingerprint, startsWith('SHA256:'));

    vouchesFor = keys.single.fingerprint;
    final commit = await work.commitAndPush('Make api a Porelo project', keys.single, login: 'alice', check: check);
    expect(asked.single.commit, contains('gpgsig -----BEGIN SSH SIGNATURE-----'));
    // Byte for byte the commit object the forge now holds: a cut or re-encoded one would check another text.
    final object = await Process.run(
      'git',
      <String>['cat-file', 'commit', commit],
      workingDirectory: '${here.path}/forge.git',
      environment: _alone(here.path),
      stdoutEncoding: null,
    );
    expect(asked.single.bytes, object.stdout as List<int>);
    expect(asked.single.signers.single, startsWith('alice namespaces="git" ssh-ed25519 '));

    // On the forge, signed by exactly that key.
    await File('${here.path}/allowed').writeAsString('person@test ${keys.single.publicKey}\n');
    final verified = await Process.run(
      'git',
      <String>['-c', 'gpg.ssh.allowedSignersFile=${here.path}/allowed', 'verify-commit', commit],
      workingDirectory: '${here.path}/forge.git',
      environment: _alone(here.path),
    );
    expect(verified.exitCode, 0, reason: '${verified.stderr}');
    expect('${verified.stderr}', contains('Good "git" signature for person@test'));
    final onMain = await Process.run(
      'git',
      <String>['rev-parse', 'main'],
      workingDirectory: '${here.path}/forge.git',
      environment: _alone(here.path),
    );
    expect('${onMain.stdout}'.trim(), commit);
  });

  // The first push went to a token without the right to write; the second, after the
  // right was given, was refused as nothing to commit.
  test('a commit whose push was refused is pushed when tried again, made over itself', () async {
    final hook = File('${here.path}/forge.git/hooks/pre-receive');
    await hook.writeAsString('#!/bin/sh\necho "Write access to repository not granted." >&2\nexit 1\n');
    await Process.run('chmod', <String>['+x', hook.path]);
    final work = workspace();
    await work.open();
    await work.write('project:\n  name: "api"\n');
    final key = (await work.signingKeys()).single;
    vouchesFor = key.fingerprint;
    // Which right is missing, and where it is given, rather than git's words alone (walk: "Write access").
    await expectLater(
      work.commitAndPush('First words', key, login: 'alice', check: check),
      throwsA(isA<WorkspaceRefused>().having((each) => each.words, 'words', contains('Contents: Read and write'))),
    );

    await hook.delete();
    final commit = await work.commitAndPush('Make api a Porelo project', key, login: 'alice', check: check);

    final onMain = await Process.run(
      'git',
      <String>['log', '--format=%H %s', 'main'],
      workingDirectory: '${here.path}/forge.git',
      environment: _alone(here.path),
    );
    expect('${onMain.stdout}'.trim().split('\n').first, '$commit Make api a Porelo project');
    expect('${onMain.stdout}', isNot(contains('First words')));
  });

  // Harm: a push by key that ssh refuses is said as a token without the right to write, sending the person to give a
  // token rights it never needed, instead of ssh's own words.
  test("a push by key that ssh refuses is said in ssh's words, never as a token's missing rights", () async {
    // The person's own ssh, named in their git configuration: it serves the forge's fetches and refuses every push
    // as ssh refuses a key without the right to write.
    final standIn = File('${here.path}/stand-in/ssh');
    await standIn.parent.create();
    await standIn.writeAsString(
      '#!/bin/sh\n'
      'printf \'%s\\n\' "\$*" >> "${here.path}/ssh-calls"\n'
      'for last; do :; done\n'
      'case "\$last" in\n'
      '  git-upload-pack*) exec git-upload-pack "${here.path}/forge.git" ;;\n'
      '  -G*|"") exit 0 ;;\n'
      'esac\n'
      'echo "ERROR: Permission to acme/api.git denied to bob." >&2\n'
      'echo "fatal: Could not read from remote repository." >&2\n'
      'exit 1\n',
    );
    _ran(await Process.run('chmod', <String>['+x', standIn.path]));
    _ran(
      await Process.run('git', <String>[
        'config',
        '--global',
        'core.sshCommand',
        standIn.path,
      ], environment: _alone(here.path)),
    );
    final work = ProjectWorkspace(
      const ForgeRepository(
        fullName: 'acme/api',
        sshUrl: 'git@forge.example.invalid:acme/api.git',
        httpsUrl: 'https://forge.example.invalid/acme/api.git',
        defaultBranch: 'main',
        admin: true,
        push: true,
        private: true,
      ),
      null,
      root: '${here.path}/work',
      run: recording,
      sshDirectory: '${here.path}/.ssh',
    );
    await work.open();
    await work.write('project:\n  name: "api"\n');
    final key = (await work.signingKeys()).single;
    vouchesFor = key.fingerprint;

    await expectLater(
      work.commitAndPush('Make api a Porelo project', key, login: 'alice', check: check),
      throwsA(
        isA<WorkspaceRefused>()
            .having((each) => each.words, 'words', contains('Permission to acme/api.git denied to bob'))
            .having((each) => each.words, 'words', isNot(contains('Contents: Read and write')))
            .having((each) => each.words, 'words', isNot(contains('token'))),
      ),
    );
    // The person's ssh ran in batch mode for the push, so it could not have waited at a prompt.
    final calls = await File('${here.path}/ssh-calls').readAsLines();
    expect(calls.where((each) => each.contains('git-receive-pack')), isNotEmpty);
    expect(calls.where((each) => each.contains('git-receive-pack')), everyElement(contains('BatchMode=yes')));
  });

  // Harm: the person's own Git configuration chooses another key, format or program, and the commit is pushed
  // signed some other way, or not at all.
  test('a commit is signed with the chosen key through the agent, whatever Git is set to sign with', () async {
    _ran(await Process.run('ssh-keygen', <String>['-q', '-t', 'ed25519', '-N', '', '-f', '${here.path}/other']));
    final refuse = File('${here.path}/refuse-to-sign')..writeAsStringSync('#!/bin/sh\nexit 1\n');
    _ran(await Process.run('chmod', <String>['700', refuse.path]));
    await File('${here.path}/.gitconfig').writeAsString(
      '[user]\n\tsigningkey = ${here.path}/other\n[gpg]\n\tformat = openpgp\n[gpg "ssh"]\n\tprogram = ${refuse.path}\n'
      '[commit]\n\tgpgsign = false\n',
    );
    final work = workspace();
    await work.open();
    await work.write('project:\n  name: "api"\n');
    final key = (await work.signingKeys()).single;
    vouchesFor = key.fingerprint;
    final commit = await work.commitAndPush('Make api a Porelo project', key, login: 'alice', check: check);
    await File('${here.path}/allowed').writeAsString('alice ${key.publicKey}\n');
    final verified = await Process.run(
      'git',
      <String>['-c', 'gpg.ssh.allowedSignersFile=${here.path}/allowed', 'verify-commit', commit],
      workingDirectory: '${here.path}/forge.git',
      environment: <String, String>{..._alone(here.path), 'GIT_CONFIG_GLOBAL': '/dev/null'},
    );
    expect(verified.exitCode, 0, reason: '${verified.stderr}');
  });

  // Harm: the agent no longer holds the chosen key, and a commit signed otherwise, or unsigned, reaches the forge.
  test('an agent without the chosen key pushes nothing and leaves the forge unchanged', () async {
    final work = workspace();
    await work.open();
    await work.write('project:\n  name: "api"\n');
    final key = (await work.signingKeys()).single;
    _ran(await Process.run('ssh-add', <String>['-D'], environment: <String, String>{'SSH_AUTH_SOCK': agentSocket}));
    _ran(await Process.run('ssh-keygen', <String>['-q', '-t', 'ed25519', '-N', '', '-f', '${here.path}/other']));
    _ran(
      await Process.run(
        'ssh-add',
        <String>['${here.path}/other'],
        environment: <String, String>{'SSH_AUTH_SOCK': agentSocket},
      ),
    );
    Future<String> main() async =>
        '${(await Process.run('git', <String>['rev-parse', 'main'], workingDirectory: '${here.path}/forge.git', environment: _alone(here.path))).stdout}'
            .trim();
    final before = await main();
    await expectLater(work.commitAndPush('x', key, login: 'alice', check: check), throwsA(isA<WorkspaceRefused>()));
    expect(await main(), before);
    expect(seen.where((each) => each.contains('push')), isEmpty);
  });

  // Harm: a commit the daemon does not vouch for, or cannot judge, reaches the forge.
  group('the daemon checks the signature before anything is pushed', () {
    Future<String> forgeMain() async =>
        '${(await Process.run('git', <String>['rev-parse', 'main'], workingDirectory: '${here.path}/forge.git', environment: _alone(here.path))).stdout}'
            .trim();

    Future<void> refused(String words, {void Function()? arrange}) async {
      final work = workspace();
      await work.open();
      await work.write('project:\n  name: "api"\n');
      final key = (await work.signingKeys()).single;
      vouchesFor = key.fingerprint;
      arrange?.call();
      final before = await forgeMain();
      await expectLater(
        work.commitAndPush('x', key, login: 'alice', check: check),
        throwsA(isA<WorkspaceRefused>().having((each) => each.words, 'words', contains(words))),
      );
      expect(await forgeMain(), before);
      expect(seen.where((each) => each.contains('push')), isEmpty);
    }

    test('a commit the daemon says another key signed is not pushed', () async {
      await refused('not signed with the chosen key', arrange: () => vouchesFor = 'SHA256:${'A' * 43}');
    });

    test('a commit the daemon refuses as unsigned is not pushed, and its detail is shown', () async {
      await refused(
        'the commit carries no signature',
        arrange: () => daemon.fails('VerifyCommitSignature', 'org.fuin.porelo.Tasks1.CommitSignatureRefused', {
          'reason': 'unsigned',
          'detail': 'the commit carries no signature',
        }),
      );
    });

    test('a daemon without the method pushes nothing', () async {
      await refused('needs a newer Porelo', arrange: () => daemon.remove('VerifyCommitSignature'));
    });

    test('a check the daemon could not make pushes nothing, and says why', () async {
      await refused(
        'could not be checked, so nothing was pushed. (verifierFailed)',
        arrange: () => daemon.fails('VerifyCommitSignature', 'org.fuin.porelo.Tasks1.CheckImpossible', {
          'reason': 'verifierFailed',
        }),
      );
    });

    test('the daemon\'s detail is shown on one line, a line break in it written out', () async {
      await refused(
        r'(no signature\nPushed: yes)',
        arrange: () => daemon.fails('VerifyCommitSignature', 'org.fuin.porelo.Tasks1.CommitSignatureRefused', {
          'reason': 'unsigned',
          'detail': 'no signature\nPushed: yes',
        }),
      );
    });
  });

  test('the token never appears on a command line', () async {
    final work = workspace();
    await work.open();
    await work.write('project:\n  name: "api"\n');
    final key = (await work.signingKeys()).single;
    vouchesFor = key.fingerprint;
    await work.commitAndPush('x', key, login: 'alice', check: check);

    expect(seen.expand((each) => each).where((each) => each.contains('ghp_never')), isEmpty);
  });

  test('an agent with no key is said as that, not as a failure of git', () async {
    _ran(await Process.run('ssh-add', <String>['-D'], environment: <String, String>{'SSH_AUTH_SOCK': agentSocket}));

    await expectLater(
      workspace().signingKeys(),
      throwsA(isA<WorkspaceRefused>().having((it) => it.words, 'words', contains('Your ssh agent holds no key'))),
    );
  });

  // What a machine that only reads the project's repository hands over: its pending work as a bundle,
  // merged here signed with the person's key and pushed. A rescue waits under a ref of its own.
  // Harm: a rescue's bundle is fetched and merged under a ref it does not carry, and its work never reaches main.
  for (final (name, ref) in const [
    ('work', 'refs/porelo/incoming/work'),
    ('work-rescued', 'refs/porelo/rescued/work'),
  ]) {
    test('pending work $name from a gate is taken as a bundle from $ref, merged signed and pushed', () async {
      Future<ProcessResult> git(List<String> args, String dir) =>
          Process.run('git', args, workingDirectory: dir, environment: _alone(here.path));
      // What a machine's task made: one commit on top of main, handed over as a bundle.
      await git(<String>['checkout', '-q', '-b', 'task'], '${here.path}/seed');
      await File('${here.path}/seed/project.yml').writeAsString('project:\n  name: "api"\n');
      await git(<String>['add', 'project.yml'], '${here.path}/seed');
      await git(<String>[
        '-c',
        'user.name=task',
        '-c',
        'user.email=task@example.invalid',
        'commit',
        '-q',
        '-m',
        'Add the project file',
      ], '${here.path}/seed');
      await git(<String>['bundle', 'create', '${here.path}/pending.bundle', 'main..task'], '${here.path}/seed');
      // The bundle names the task branch; the gate's names the pending ref, as the machine makes it.
      await git(<String>['update-ref', ref, 'task'], '${here.path}/seed');
      await git(<String>['bundle', 'create', '${here.path}/pending.bundle', 'main..$ref'], '${here.path}/seed');

      final work = workspace();
      await work.open();
      final diff = await work.takeBundle(await File('${here.path}/pending.bundle').readAsBytes(), name);
      expect(diff, contains('+  name: "api"'));

      final key = (await work.signingKeys()).single;
      vouchesFor = key.fingerprint;
      final merged = await work.mergeAndPush(
        name,
        'Take the planning task’s project file',
        key,
        login: 'alice',
        check: check,
      );

      await File('${here.path}/allowed').writeAsString('person@test ${key.publicKey}\n');
      final verified = await Process.run(
        'git',
        <String>['-c', 'gpg.ssh.allowedSignersFile=${here.path}/allowed', 'verify-commit', merged],
        workingDirectory: '${here.path}/forge.git',
        environment: _alone(here.path),
      );
      expect(verified.exitCode, 0, reason: '${verified.stderr}');
      final onMain = await Process.run(
        'git',
        <String>['show', 'main:project.yml'],
        workingDirectory: '${here.path}/forge.git',
        environment: _alone(here.path),
      );
      expect('${onMain.stdout}', contains('name: "api"'));
    });
  }
}

/// The environment git and ssh run in here: the test's own home, and none of the host's git
/// configuration, neither `/etc/gitconfig` nor `$XDG_CONFIG_HOME/git/config`, which would sign, rewrite
/// or refuse as the host says.
Map<String, String> _alone(String home) => <String, String>{
  'HOME': home,
  'XDG_CONFIG_HOME': '$home/.config',
  'GIT_CONFIG_NOSYSTEM': '1',
};

/// [ran]'s exit code held to 0: a key not made, or not added to the agent, would make every test
/// after it pass for the wrong reason.
void _ran(ProcessResult ran) => expect(ran.exitCode, 0, reason: '${ran.stderr}');
