import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/project_workspace.dart';

/// One git command a working folder ran, with the environment it handed it.
typedef _Call = ({List<String> arguments, Map<String, String> environment});

ForgeRepository _repository({String? sshUrl}) => ForgeRepository(
  fullName: 'alice/one',
  sshUrl: sshUrl ?? 'git@github.com:alice/one.git',
  httpsUrl: 'https://github.com/alice/one.git',
  defaultBranch: 'main',
  admin: true,
  push: true,
  private: true,
);

/// A working folder under a fresh root whose git only records what it was asked; `remote get-url` answers [origin].
({ProjectWorkspace workspace, List<_Call> calls, String root}) _workspace(
  String? token, {
  String? sshUrl,
  String origin = '',
  String sshCommand = '',
  bool cloned = false,
}) {
  final root = Directory.systemTemp.createTempSync('porelo-by-key-');
  addTearDown(() => root.deleteSync(recursive: true));
  if (cloned) Directory('${root.path}/alice/one/.git').createSync(recursive: true);
  final calls = <_Call>[];
  Future<Ran> recording(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const <String, String>{},
    String? input,
  }) async {
    // The person's ssh setup is read, not recorded: it answers [sshCommand], or nothing where none is set.
    if (arguments.isNotEmpty && arguments.first == 'config') {
      return (code: sshCommand.isEmpty ? 1 : 0, out: sshCommand.isEmpty ? '' : '$sshCommand\n', err: '');
    }
    if (program == 'git') calls.add((arguments: arguments, environment: Map<String, String>.of(environment)));
    final asked = arguments.length >= 2 && arguments[0] == 'remote' && arguments[1] == 'get-url';
    return (code: 0, out: asked ? '$origin\n' : '', err: '');
  }

  final workspace = ProjectWorkspace(
    _repository(sshUrl: sshUrl),
    token,
    root: root.path,
    run: recording,
  );
  return (workspace: workspace, calls: calls, root: root.path);
}

void main() {
  test('a forge git reaches by key is cloned from its SSH address with no token anywhere in git', () async {
    final o = _workspace(null);

    await o.workspace.open();

    final clone = o.calls.single;
    expect(clone.arguments, <String>[
      'clone',
      '--branch',
      'main',
      '--',
      'git@github.com:alice/one.git',
      '${o.root}/alice/one',
    ]);
    // A token the window was started with is emptied, and nothing asks for one.
    expect(clone.environment['PORELO_FORGE_TOKEN'], '');
    expect(clone.environment['PORELO_CENTRAL_TOKEN'], '');
    expect(clone.environment['GIT_ASKPASS'], '');
    expect(clone.environment['SSH_ASKPASS_REQUIRE'], 'never');
  });

  test('a forge git reaches by token is cloned over HTTPS with its askpass', () async {
    final o = _workspace('a-token');

    await o.workspace.open();

    final clone = o.calls.single;
    expect(clone.arguments, contains('https://github.com/alice/one.git'));
    expect(clone.environment['PORELO_FORGE_TOKEN'], 'a-token');
    expect(clone.environment['GIT_ASKPASS'], isNotEmpty);
  });

  test('an SSH address on another host than the forge is never cloned', () async {
    final o = _workspace(null, sshUrl: 'git@elsewhere.example:alice/one.git');

    await expectLater(
      o.workspace.open(),
      throwsA(isA<WorkspaceRefused>().having((e) => e.words, 'words', contains('git@elsewhere.example'))),
    );
    expect(o.calls, isEmpty);
  });

  test('an SSH address git would read as an option is never cloned', () async {
    final o = _workspace(null, sshUrl: '--upload-pack=echo marker');

    await expectLater(o.workspace.open(), throwsA(isA<WorkspaceRefused>()));
    expect(o.calls, isEmpty);
  });

  test('a folder cloned over HTTPS is not fetched by key', () async {
    final o = _workspace(null, origin: 'https://github.com/alice/one.git');
    Directory('${o.root}/alice/one/.git').createSync(recursive: true);

    await expectLater(
      o.workspace.open(),
      throwsA(isA<WorkspaceRefused>().having((e) => e.words, 'words', contains('Move it away'))),
    );
    expect(o.calls.map((each) => each.arguments.first), <String>['remote']);
  });

  // Harm: a missing key or an unknown host key holds git at a prompt on the terminal the window was started from.
  test('git by key runs ssh in batch mode', () async {
    final o = _workspace(null);

    await o.workspace.open();

    expect(o.calls.single.environment['GIT_SSH_COMMAND'], 'ssh -o BatchMode=yes');
  });

  // Harm: batch mode replaces the ssh the person set up for git, with its own key or port.
  test("git by key keeps the person's own ssh command, in batch mode", () async {
    final o = _workspace(null, sshCommand: 'ssh -i /keys/work');

    await o.workspace.open();

    expect(o.calls.single.environment['GIT_SSH_COMMAND'], 'ssh -i /keys/work -o BatchMode=yes');
  });

  // Harm: a folder cloned with a token whose origin git spells otherwise is no longer fetched.
  test('a folder cloned with a token is fetched without asking its origin', () async {
    final o = _workspace('a-token', origin: 'git@github.com:alice/one.git', cloned: true);

    await o.workspace.open();

    expect(o.calls.map((each) => each.arguments.first), <String>['fetch', 'checkout']);
    expect(o.calls.first.environment.containsKey('GIT_SSH_COMMAND'), isFalse);
  });

  test('a folder cloned by key is fetched by key, without a token', () async {
    final o = _workspace(null, origin: 'git@github.com:alice/one.git');
    Directory('${o.root}/alice/one/.git').createSync(recursive: true);

    await o.workspace.open();

    final fetch = o.calls.firstWhere((each) => each.arguments.first == 'fetch');
    expect(fetch.environment['PORELO_FORGE_TOKEN'], '');
    expect(fetch.environment['GIT_ASKPASS'], '');
  });
}
