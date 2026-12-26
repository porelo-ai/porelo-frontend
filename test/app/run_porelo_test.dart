import 'dart:convert';
import 'dart:io' show Process, ProcessException, systemEncoding;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/core_credentials.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/forge_key_check.dart';
import 'package:porelo_frontend/src/app/identity.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/porelo_organization_source.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart';

// Guards a person's organization change, token or key sent nowhere on Windows, or to a distribution they do not watch,
// and a Windows path handed to Linux as it is.
void main() {
  late Desk previous;
  setUp(() => previous = desk);
  tearDown(() => desk = previous);
  void windows() => desk = Desk.of('windows', const <String, String>{'SystemRoot': r'D:\Windows'});

  // Harm: a refusal reads as a fragment, or an address or a command in it is changed and copied wrong.
  test("a program's reason reads as a sentence, and an address, a path or a command in it stays as it is", () {
    for (final (said, shown) in [
      ('only an organization owner may do this', 'Only an organization owner may do this.'),
      ('The forge refused this token.', 'The forge refused this token.'),
      ('may it be filed?', 'May it be filed?'),
      ('it holds 16 (at most)', 'It holds 16 (at most).'),
      ('add this entry: …', 'Add this entry: …'),
      ('it is read at git@forge.example.org:acme/org.git', 'It is read at git@forge.example.org:acme/org.git'),
      ('the file is /home/olive/keys.kdbx', 'The file is /home/olive/keys.kdbx'),
      ('go on with porelo identity revoke --lost', 'Go on with porelo identity revoke --lost'),
      ('first run porelo org setup', 'First run porelo org setup'),
      ('porelo org setup', 'porelo org setup'),
      ('porelo-client org ended', 'porelo-client org ended'),
      ('ssh: no route to host', 'ssh: no route to host.'),
      ('', ''),
    ]) {
      expect(asSentence(said), shown);
    }
  });

  // Harm: a person types a master password into a terminal and is told a program gets it that does not ask for it.
  test('who asks for the password of a KeePassXC file is said as it is on this system', () {
    final command = [poreloClient, 'identity', ...forgeTokenOption('/keys.kdbx')];
    windows();
    expect(keePassXcTerminalAsks, startsWith('Porelo asks for the master password of your KeePassXC file'));
    expect(keePassXcTerminalAsks, isNot(contains('never through this program')));
    expect(keePassXcTerminalOpens, contains('where Porelo asks'));
    expect(forgeTokenWords(command), contains('Porelo then asks for the password of /keys.kdbx'));
    for (final system in ['linux', 'macos']) {
      desk = Desk.of(system, const <String, String>{});
      expect(keePassXcTerminalAsks, startsWith('KeePassXC asks for its master password'));
      expect(keePassXcTerminalOpens, contains('where KeePassXC asks'));
      expect(forgeTokenWords(command), contains('KeePassXC then asks for the password of /keys.kdbx'));
    }
  });

  final ran = <String>[];
  final inputs = <String?>[];
  final encodings = <Encoding>[];
  setUp(() {
    ran.clear();
    inputs.clear();
    encodings.clear();
  });

  // What the distribution is when it runs; a stopped one is named by its own test.
  Future<String?> runs(String name) async => null;

  Future<Ran> fake(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const <String, String>{},
    String? input,
    Encoding encoding = systemEncoding,
  }) async {
    final line = [program, ...arguments].join(' ');
    ran.add(line);
    inputs.add(input);
    encodings.add(encoding);
    if (line.startsWith(r'wsl.exe -d Ubuntu --exec wslpath -a C:\')) {
      return (code: 0, out: '/mnt/c/Users/p/keys.kdbx\n', err: '');
    }
    if (line.contains('wslpath')) return (code: 1, out: '', err: 'wslpath: no such path');
    return (code: 0, out: '{}', err: '');
  }

  test('on Windows Porelo runs in the distribution that is this computer, with its input, read as UTF-8', () async {
    windows();
    final run = poreloRunner(run: fake, distribution: () => 'Ubuntu', whyNotNow: runs);
    await run('porelo', const ['org', 'show', '--json'], input: 'token');

    expect(ran, ['wsl.exe -d Ubuntu --exec porelo org show --json']);
    expect(inputs, ['token']);
    expect(encodings, [utf8]);
  });

  test('a Windows path goes as the distribution names it, and one it cannot name runs nothing', () async {
    windows();
    final run = poreloRunner(run: fake, distribution: () => 'Ubuntu', whyNotNow: runs);
    await run('porelo', const ['identity', 'rotate', '--keepassxc', r'C:\Users\p\keys.kdbx']);
    expect(ran, [
      r'wsl.exe -d Ubuntu --exec wslpath -a C:\Users\p\keys.kdbx',
      'wsl.exe -d Ubuntu --exec porelo identity rotate --keepassxc /mnt/c/Users/p/keys.kdbx',
    ]);

    ran.clear();
    await expectLater(
      run('porelo', const ['identity', 'backup-key', '--out', r'\\server\share\key']),
      throwsA(isA<WorkspaceRefused>()),
    );
    expect(ran.where((each) => each.contains('--exec porelo')), isEmpty);
  });

  test('a forge address is no path, and the distribution is this computer by default', () async {
    windows();
    Machine.thisComputersDistribution = 'Debian';
    addTearDown(() => Machine.thisComputersDistribution = null);
    await poreloRunner(run: fake, whyNotNow: runs)('porelo', const ['org', 'create', 'g:/owner/repository.git']);
    expect(ran, ['wsl.exe -d Debian --exec porelo org create g:/owner/repository.git']);
  });

  test('a refusal before the start is an answer: the organization keeps no change waiting for one', () async {
    windows();
    final source = PoreloOrganizationSource(
      run: poreloClientRunner(
        run: (program, arguments, {inDirectory, environment = const {}, input, encoding = utf8}) =>
            throw ProcessException(program, arguments, 'no such file', 2),
      ),
    );
    await expectLater(
      source.read(),
      throwsA(isA<OrganizationRefused>().having((refused) => refused.answered, 'answered', isTrue)),
    );
  });

  test('in a distribution that is stopped nothing runs, which would start it, and the refusal says so', () async {
    windows();
    Future<String?> stopped(String name) async => '$name is stopped.';
    final run = poreloRunner(run: fake, distribution: () => 'Ubuntu', whyNotNow: stopped);
    final refused = throwsA(isA<WorkspaceRefused>().having((each) => each.words, 'words', 'Ubuntu is stopped.'));
    await expectLater(run('porelo', const ['identity', 'show', '--json']), refused);
    // A Windows path is named by a command in the distribution too.
    await expectLater(run('porelo', const ['identity', 'rotate', '--keepassxc', r'C:\Users\p\keys.kdbx']), refused);
    await expectLater(
      poreloCommandHere(
        const ['porelo', 'identity', 'create'],
        run: fake,
        distribution: () => 'Ubuntu',
        whyNotNow: stopped,
      ),
      refused,
    );
    expect(ran, isEmpty);
  });

  test('on Windows with no distribution nothing runs, and the refusal says where work runs', () async {
    windows();
    final run = poreloRunner(run: fake, distribution: () => null, whyNotNow: runs);
    await expectLater(
      run('porelo', const ['org', 'show', '--json']),
      throwsA(
        isA<WorkspaceRefused>().having(
          (refused) => refused.words,
          'words',
          contains('Work runs on the machines you add'),
        ),
      ),
    );
    expect(ran, isEmpty);
  });

  test('on Linux Porelo runs here as it is', () async {
    final run = poreloRunner(run: fake, distribution: () => 'Ubuntu', whyNotNow: runs);
    await run('porelo', const ['org', 'show', r'C:\not-a-path-here']);
    expect(ran, [r'porelo org show C:\not-a-path-here']);
  });

  // Harm: on a Windows without WSL the organization is refused with words on a distribution, and nobody can connect.
  test('the organization is asked on Windows with no distribution, by the command every system asks', () async {
    Future<List<String>> askedOn(String system, String client) async {
      desk = Desk.of(system, const <String, String>{'SystemRoot': r'D:\Windows'});
      ran.clear();
      final source = PoreloOrganizationSource(
        run: poreloClientRunner(run: fake, client: () => client),
      );
      // The answer is empty, so it is refused; what was started is what counts here.
      await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
      return [for (final each in ran) each.substring(client.length)];
    }

    final linux = await askedOn('linux', 'porelo-client');
    expect(linux.first, ' org --json');
    expect(await askedOn('windows', r'C:\Program Files\Porelo\porelo-client.exe'), linux);
    expect(encodings.toSet(), {utf8});
  });

  // Harm: one caller still asks a Porelo in WSL, and only on Windows, where no test here would see it.
  test('every caller of the organization and the identity asks the command by itself', () async {
    windows();
    Future<String> refusal(Future<Object?> Function() call) async {
      try {
        final said = await call();
        return said is ForgeKeyUnavailable ? said.words : 'answered';
      } on OrganizationRefused catch (refused) {
        return refused.words;
      } on WorkspaceRefused catch (refused) {
        return refused.words;
      }
    }

    // No such command is installed where the tests run, so each says that very one is missing.
    for (final (name, call) in <(String, Future<Object?> Function())>[
      ('organization', () => PoreloOrganizationSource().read()),
      ('identity', () => Identity().show()),
      ('host keys', () => CoreCredentials().offered('forge.example.org')),
      ('forge key', () => ForgeKeyCheckCli().read()),
    ]) {
      expect(await refusal(call), poreloClientMissing(), reason: name);
    }
  }, skip: Process.runSync('sh', const ['-c', 'command -v porelo-client']).exitCode == 0);

  // Harm: an older command's refusal names no way out, or its refusal of a value is taken for its age.
  test('a command that does not know the question is too old, and one that answers its refusal is not', () async {
    RunHere answers(Ran said) => poreloClientRunner(
      run: (program, arguments, {inDirectory, environment = const {}, input, encoding = systemEncoding}) async => said,
      client: () => 'porelo-client',
    );
    for (final (code, words) in [
      (2, "'porelo-client' has no command called 'settings'"),
      (64, "'porelo-client org' has no command called 'host'"),
      (64, "'--ask-token' is not an option of 'porelo-client org'"),
    ]) {
      await expectLater(
        answers((code: code, out: jsonEncode({'reason': 'usage', 'words': words}), err: ''))(poreloClient, const [
          'org',
        ]),
        throwsA(isA<PoreloNotStarted>().having((refused) => refused.words, 'words', poreloClientTooOld())),
        reason: words,
      );
    }
    for (final Ran refused in [
      (code: 64, out: '{"reason":"usage","words":"that address is none","revision":null}', err: ''),
      (code: 65, out: '{"reason":"no-identity","words":"no card is kept here"}', err: ''),
      (code: 64, out: '', err: 'porelo: --host takes <login>@<host>'),
    ]) {
      expect(await answers(refused)(poreloClient, const ['org']), refused);
    }
  });

  // Harm: the app starts whatever program of that name comes first on this computer, not the one it brings.
  test('the command is the one beside the app on Windows and inside it on a Mac', () {
    // The folder is cut by this computer's own separator, so each is asked in a form this one reads.
    expect(poreloClientHere(system: 'windows', app: '/porelo/porelo_frontend.exe'), r'/porelo\porelo-client.exe');
    expect(
      poreloClientHere(system: 'macos', app: '/Applications/P.app/Contents/MacOS/porelo_frontend'),
      '/Applications/P.app/Contents/Helpers/porelo-client',
    );
    expect(poreloClientHere(system: 'linux', app: '/usr/lib/porelo-frontend/porelo_frontend'), 'porelo-client');
  });

  // Harm: a missing command is said as an organization that cannot be read, and nobody knows what to install.
  test('a missing command is said with the package, and nothing else is run in its place', () async {
    final run = poreloClientRunner(
      run: (program, arguments, {inDirectory, environment = const {}, input, encoding = utf8}) {
        ran.add(program);
        throw ProcessException(program, arguments, 'no such file', 2);
      },
    );
    await expectLater(
      run('porelo-client', const ['org', '--json']),
      throwsA(isA<PoreloNotStarted>().having((each) => each.words, 'words', contains('porelo-client'))),
    );
    expect(ran, hasLength(1));
  });
}
