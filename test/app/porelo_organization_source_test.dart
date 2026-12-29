import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/porelo_organization_source.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart' show PoreloNotStarted;
import 'package:porelo_frontend/src/app/window_log.dart';

/// The fields `porelo org --json` writes.
const _org = {
  'name': 'acme',
  'kept_in': 'the GitHub organization acme',
  'address': 'github.com:acme/org.git',
  'forge': 'github.com',
  'settings': 'adapter: git\nsettings:\n  repository: git@github.com:acme/org.git\n',
  'vouched_by': 'GitHub',
  'revision': '56420b3',
  'stale': false,
  'me': {
    'login': 'alice',
    'card': 'trusted',
    'owner': false,
    'admin_of_hosts': <String>[],
    'projects': [
      {'project': 'demo', 'role': 'admin'},
    ],
  },
  'owners': [
    {'login': 'mia', 'fingerprint': 'SHA256:m', 'backup': false},
  ],
  'people': [
    {
      'login': 'alice',
      'name': 'Alice Example',
      'email': 'alice@example.org',
      'fingerprint': 'SHA256:a',
      'state': 'trusted',
      'vouched': 'yes',
      'expires': '2028-11-02',
      'revoked': false,
      'why': '',
    },
    {'login': 'fay', 'fingerprint': 'SHA256:f', 'state': 'first-seen', 'vouched': 'cannot-say', 'revoked': false},
    {'login': 'rex', 'fingerprint': 'SHA256:r', 'state': 'trusted', 'vouched': 'yes', 'revoked': true},
    {'login': 'zed', 'fingerprint': null, 'state': 'refused', 'vouched': 'no', 'revoked': false, 'why': 'a bad card'},
  ],
  'projects': [
    {
      'project': 'demo',
      'admins': ['alice'],
      'members': ['carol'],
      'first_admin': 'alice',
      'opened': true,
      'host': 'build',
      'repositories': {'count': 2, 'read_at': '2026-12-29T08:55:10Z', 'cause': 'no-network'},
    },
  ],
  'hosts': [
    {
      'host': 'build',
      'address': 'build.example.org',
      'ssh_port': 22,
      'ssh_host_key': 'ssh-ed25519 AAAA',
      'services': [
        {'name': 'forge', 'port': 3000, 'opens': 'browser'},
        {'name': 'forge-git', 'port': 2222, 'opens': 'git'},
        {'name': 'chat', 'port': 8448, 'opens': 'messaging'},
      ],
      'admins': [
        {'login': 'hank', 'key': 'ssh-ed25519 AAAA', 'fingerprint': 'SHA256:h', 'backup': false},
      ],
      'projects': ['demo'],
    },
    {
      'host': 'new',
      'address': null,
      'ssh_port': null,
      'ssh_host_key': null,
      'services': null,
      'admins': [
        {'login': 'hank', 'key': 'ssh-ed25519 AAAA', 'fingerprint': 'SHA256:h', 'backup': false},
      ],
      'projects': <String>[],
    },
  ],
  'warnings': ['a warning'],
  'refusals': [
    {'revision': 'e3b390c', 'path': 'hosts/other/host.yml', 'why': 'signed by SHA256:x, not a host admin'},
  ],
  'sole_without_backup': [
    {'role': 'owner', 'host': null, 'login': 'mia'},
  ],
  'a_field_of_later': 1,
};

/// The fields `porelo project show demo --json` writes.
const _project = {
  'project': 'demo',
  'revision': '56420b3',
  'stale': false,
  'matrix_registration_entry': null,
  'first_admin': 'alice',
  'host': 'build',
  'opened': true,
  'address': 'git@github.com:acme/demo.git',
  'me': {'role': 'admin', 'locked': false},
  'members': [
    {'login': 'alice', 'role': 'admin', 'locked': false},
    {'login': 'fay', 'role': 'developer', 'locked': true},
  ],
  'repositories': {
    'state': 'read',
    'revision': 'a1b2c3d',
    'names': [
      {'name': 'app', 'upstream': 'git@github.com:acme/app.git'},
    ],
  },
};

class _CommandLog extends WindowLog {
  _CommandLog() : super.off();

  final lines = <String>[];
  final sent = <String?>[];

  @override
  void write(LogLevel at, String words, {String? machine, String? sent, Object? error}) {
    lines.add(words);
    this.sent.add(sent);
  }
}

void main() {
  late List<List<String>> asked;
  late FutureOr<Ran> Function(List<String>) answer;

  Future<Ran> run(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const {},
    String? input,
  }) async {
    // The vault's own token is handed on by the `porelo` that holds it; everything else is asked of one command.
    expect(program, arguments.take(3).join(' ') == 'org host refresh' ? 'porelo' : 'porelo-client');
    asked.add(arguments);
    return answer(arguments);
  }

  Ran says(Object? json) => (code: 0, out: jsonEncode(json), err: '');

  late PoreloOrganizationSource source;

  setUp(() {
    asked = [];
    answer = (_) => says(_org);
    source = PoreloOrganizationSource(run: run);
  });

  group('commands leave one safe ending line', () {
    late _CommandLog log;
    late WindowLog previous;
    final began = DateTime.utc(2026, 11, 11, 9, 30, 5);

    setUp(() {
      previous = windowLog;
      log = _CommandLog();
      windowLog = log;
      var tick = 0;
      source = PoreloOrganizationSource(
        run: run,
        clock: () => began.add(Duration(milliseconds: 37 * tick++)),
      );
    });
    tearDown(() => windowLog = previous);

    test('a name, address or secret never reaches the log, even when it looks like a fixed option', () async {
      answer = (_) => says(_project);
      for (final name in ['private-project', '--refresh', '--json', 'https://example.org/private', 'ghp_private']) {
        await source.readProject(name);
      }
      expect(log.lines, hasLength(5));
      for (final line in log.lines) {
        expect(line, startsWith('porelo project show … --json began='));
        expect(line, contains(' ms=37 done'));
        expect(line, isNot(contains('--refresh')));
        for (final value in ['private-project', 'https://', 'example.org', 'ghp_private']) {
          expect(line, isNot(contains(value)));
        }
      }
      expect(log.lines.first, contains('began=2026-11-11T09:30:05.000Z'));
      expect(log.sent, everyElement('A Porelo command ended.'));
    });

    test('option values cannot become option names in the log of a read or a change', () async {
      answer = (_) => says({'needs': <Object?>[]});
      await source.checkFounding('https://example.org/private', replace: true, forgeAdapter: 'git');
      answer = (_) => says(_org);
      await source.apply(
        const OrganizationWrite(
          change: OrganizationChange.addCard,
          input: {
            'login': '--refresh',
            'name': '--repositories',
            'email': 'private@example.org',
            'key': '/private/key',
          },
          person: 'private-person',
          base: '--check',
          id: 'private-id',
        ),
      );
      expect(log.lines, hasLength(2));
      expect(log.lines.first, startsWith('porelo org create … --check --replace --forge-adapter … --json began='));
      expect(
        log.lines.last,
        startsWith('porelo identity create --login … --name … --email … --key … --base … --id … --json began='),
      );
      for (final line in log.lines) {
        for (final value in ['--refresh', '--repositories', 'private', 'example.org']) {
          expect(line, isNot(contains(value)));
        }
      }
      expect(log.sent, everyElement('A Porelo command ended.'));
    });

    test('a refusal logs only a known reason word and never its answer or standard error', () async {
      for (final reason in ['cannot-say', 'https://example.org/private', 'ghp_private', 'cannot-say\nforged']) {
        answer = (_) => (
          code: 69,
          out: jsonEncode({'reason': reason, 'words': 'private answer', 'entry': 'private entry'}),
          err: 'private standard error',
        );
        await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
      }
      expect(log.lines, hasLength(4));
      expect(log.lines.first, endsWith(' ms=37 refused cannot-say'));
      for (final line in log.lines.skip(1)) {
        expect(line, endsWith(' ms=37 refused …'));
      }
      for (final line in log.lines) {
        for (final value in ['private', 'example.org', 'ghp_', 'forged', '\n']) {
          expect(line, isNot(contains(value)));
        }
      }
      expect(log.sent, everyElement('A Porelo command ended.'));
    });

    test('a command that throws or times out never loses its ending line', () async {
      for (final (error, end) in [
        (const ProcessException('porelo', [], 'private failure'), 'not started'),
        (const PoreloNotStarted('private failure'), 'not started'),
        (const WorkspaceRefused('private timeout'), 'timed out'),
        (TimeoutException('private timeout'), 'timed out'),
        (StateError('private failure'), 'not started'),
      ]) {
        answer = (_) => throw error;
        await expectLater(source.read(), throwsA(isA<Object>()));
        expect(log.lines.last, endsWith(' ms=37 $end'));
      }
      expect(log.lines, hasLength(5));
      expect(log.lines, everyElement(isNot(contains('private'))));
      expect(log.sent, everyElement('A Porelo command ended.'));
    });

    test('a refresh timeout leaves its line at once and a later answer never adds a second line', () async {
      final oldLimit = refreshLimit;
      addTearDown(() => refreshLimit = oldLimit);
      refreshLimit = Duration.zero;
      final late = Completer<Ran>();
      answer = (arguments) => arguments.contains('--refresh') ? late.future : says({..._org, 'stale': true});
      await source.read();
      expect(log.lines, hasLength(2));
      expect(log.lines.last, startsWith('porelo org --refresh --json began='));
      expect(log.lines.last, endsWith(' ms=37 timed out'));
      late.complete(says(_org));
      await pumpEventQueue();
      expect(log.lines, hasLength(2));
    });

    test('a pending host-key confirmation cannot leave a refresh running past its limit', () async {
      final oldLimit = refreshLimit;
      addTearDown(() => refreshLimit = oldLimit);
      refreshLimit = Duration.zero;
      final trust = Completer<bool>();
      source.confirmForgeHost = (_) => trust.future;
      answer = (arguments) => arguments.contains('--refresh')
          ? (
              code: 70,
              out: jsonEncode({
                'reason': 'unknown-host-key',
                'words': "Run 'porelo credentials trust-host forge.example.org' to trust it.",
              }),
              err: '',
            )
          : says({..._org, 'stale': true});
      final view = await source.read();
      expect(view.stale, isTrue);
      expect(view.staleWhy?.words, contains('did not end within'));
      expect(log.lines, hasLength(2));
      expect(log.lines.last, endsWith(' ms=37 refused unknown-host-key'));
      trust.complete(false);
      await pumpEventQueue();
      expect(log.lines, hasLength(2));
    });

    test('a command retried with a token never loses its safe line, even when it throws', () async {
      const write = OrganizationWrite(
        change: OrganizationChange.changeCard,
        input: {'key': 'private-key'},
        person: 'private-person',
        base: 'private-base',
        id: 'private-id',
      );
      answer = (_) => (code: 77, out: '{"reason":"forge-token-needed","words":"private answer"}', err: '');
      source.askForgeToken = (arguments, {changes = false}) async => (code: 0, answer: 'private answer');
      await source.apply(write);
      expect(log.lines, hasLength(2));
      expect(log.lines.last, endsWith(' ms=37 done'));
      source.askForgeToken = (arguments, {changes = false}) async => throw TimeoutException('private timeout');
      await expectLater(source.apply(write), throwsA(isA<TimeoutException>()));
      expect(log.lines, hasLength(4));
      expect(log.lines.last, endsWith(' ms=37 timed out'));
      source.askForgeToken = (arguments, {changes = false}) async => null;
      await expectLater(source.apply(write), throwsA(isA<OrganizationRefused>()));
      expect(log.lines, hasLength(5), reason: 'no command ran when the terminal was not opened');
      for (final line in log.lines) {
        expect(line, startsWith('porelo identity rotate --key … --base … --id … --json began='));
        expect(line, isNot(contains('private')));
      }
      expect(log.sent, everyElement('A Porelo command ended.'));
    });

    test('a read retried with a token leaves one safe line for the terminal command too', () async {
      var terminalRan = false;
      answer = (_) => says(
        terminalRan
            ? _org
            : {
                ..._org,
                'stale': true,
                'stale_why': {'cause': 'forge-token-needed'},
              },
      );
      source.askForgeToken = (arguments, {changes = false}) async {
        terminalRan = true;
        return (code: 0, answer: null);
      };
      await source.read();
      expect(log.lines, hasLength(4));
      expect(log.lines[2], startsWith('porelo org --refresh --json began='));
      expect(log.lines[2], endsWith(' ms=37 done'));
      expect(log.sent, everyElement('A Porelo command ended.'));
    });

    test('a host-key retry records each command once without the host or refusal words', () async {
      var calls = 0;
      source.confirmForgeHost = (_) async => true;
      answer = (_) => calls++ == 0
          ? (
              code: 70,
              out: jsonEncode({
                'reason': 'unknown-host-key',
                'words': "Run 'porelo credentials trust-host forge.example.org' to trust it.",
              }),
              err: 'private standard error',
            )
          : says(_org);
      await source.read();
      expect(log.lines, hasLength(2));
      expect(log.lines.first, endsWith(' ms=37 refused unknown-host-key'));
      expect(log.lines.last, endsWith(' ms=37 done'));
      expect(log.lines, everyElement(isNot(contains('forge.example.org'))));
      expect(log.sent, everyElement('A Porelo command ended.'));
    });
  });

  // Harm: a number nobody could read reads as none, or a kept one as new.
  test('the numbers of repositories are asked for apart, each with its time and why it is not new', () async {
    answer = (_) => says({
      ..._org,
      'projects': [
        ..._org['projects']! as List<Object?>,
        {
          'project': 'payroll',
          'admins': <String>[],
          'members': <String>[],
          'opened': true,
          'repositories': {'count': null, 'read_at': null, 'cause': 'missing-or-not-allowed'},
        },
      ],
    });
    final counted = await source.readCounted();
    expect(asked, [
      ['org', '--repositories', '--json'],
    ]);
    final [demo, payroll] = counted.projects;
    expect(
      (demo.repositories, demo.repositoriesReadAt, demo.repositoriesCause),
      (2, DateTime.utc(2026, 12, 29, 8, 55, 10), 'no-network'),
    );
    expect((payroll.repositories, payroll.repositoriesCause), (null, 'missing-or-not-allowed'));
  });

  // Harm: a canceled trust choice records a key, or retrying a write under another ID duplicates its effects.
  test('an unknown forge key is confirmed before one retry of the exact request', () async {
    const words =
        "the forge's ssh host key is not trusted: see 'porelo-client credentials trust-host forge.example.org:2222'";
    var confirms = 0;
    var trust = false;
    source.confirmForgeHost = (host) async {
      expect(host, 'forge.example.org:2222');
      confirms++;
      return trust;
    };
    answer = (_) => (code: 70, out: jsonEncode({'reason': 'unknown-host-key', 'words': words}), err: '');
    final write = OrganizationWrite(
      change: OrganizationChange.createOrganization,
      input: const {'address': 'git@forge.example.org:acme/access.git'},
      person: '',
      base: '',
      id: 'same-id',
    );
    await expectLater(source.apply(write), throwsA(isA<OrganizationRefused>()));
    expect(asked, hasLength(1), reason: 'cancel must never retry the operation');
    trust = true;
    asked.clear();
    await expectLater(source.apply(write), throwsA(isA<OrganizationRefused>()));
    expect(asked, hasLength(2), reason: 'a repeated unknown-key failure must stop instead of opening a loop');
    expect(asked.first, asked.last, reason: 'a retry must keep the operation ID and every argument');
    expect(confirms, 2, reason: 'each request may ask for trust at most once');
  });

  // Harm: a malformed refusal is interpreted as permission to connect or change a trust store.
  test('a malformed unknown-host refusal opens no trust prompt', () async {
    var confirms = 0;
    source.confirmForgeHost = (_) async {
      confirms++;
      return true;
    };
    answer = (_) => (code: 70, out: '{"reason":"unknown-host-key","words":[]}', err: '');
    await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
    expect(confirms, 0);
    expect(asked, hasLength(1));
  });

  group('an organization only the forge token can decide', () {
    final undecided = {
      ..._org,
      'owners': <Object?>[],
      'stale': true,
      'stale_why': {'cause': 'forge-token-needed', 'said': 'The forge needs a token.'},
    };

    // Harm: on a computer without a vault a private organization is never read, or its read asks for ever.
    test('is read again once the token was given in the terminal', () async {
      final inTheTerminal = <List<String>>[];
      source.askForgeToken = (arguments, {changes = false}) async {
        inTheTerminal.add(arguments);
        expect(changes, isFalse);
        answer = (_) => says({..._org, 'stale': false});
        return (code: 0, answer: null);
      };
      answer = (_) => says(undecided);
      expect((await source.read()).stale, isFalse);
      expect(inTheTerminal, [
        ['org', '--refresh'],
      ]);
      expect(asked, [
        ['org', '--json'],
        ['org', '--refresh', '--json'],
        ['org', '--json'],
      ]);
    });

    // Harm: a terminal put away without a token, or a token that decided nothing, opens the next terminal at once.
    test('stays undecided with its reason where the token did not decide it', () async {
      for (final given in [false, true]) {
        var terminals = 0;
        source.askForgeToken = (_, {changes = false}) async {
          terminals++;
          return given ? (code: 0, answer: null) : null;
        };
        answer = (_) => says(undecided);
        final view = await source.read();
        expect(terminals, 1);
        expect((view.staleWhy?.cause, view.staleWhy?.said), ('forge-token-needed', 'The forge needs a token.'));
        // Harm: the page says the same thing twice.
        expect(view.staleWhy?.words, "the forge's token is needed to say who the organization belongs to.");
      }
    });

    // Harm: the window opens a terminal by itself as it starts, or a second one right after the person closed the first.
    test('is asked for the token by no read the person did not ask for', () async {
      final inTheTerminal = <String>[];
      source.askForgeToken = (arguments, {changes = false}) async {
        inTheTerminal.add(arguments.first);
        return null;
      };
      answer = (arguments) => arguments.first == 'setup'
          ? (code: 77, out: '{"reason":"forge-token-needed","words":"The forge needs a token."}', err: '')
          : says(undecided);
      final organization = Organization(source);
      addTearDown(organization.dispose);
      await askingForNoToken(organization.refresh);
      expect(organization.view?.stale, isTrue);
      expect(inTheTerminal, isEmpty);

      const address = {'address': 'git@forge.example.org:acme/org.git'};
      expect(await organization.write(OrganizationChange.chooseOrganization, address), 'The forge needs a token.');
      expect(inTheTerminal, ['setup']);
      await organization.refresh();
      expect(inTheTerminal, ['setup', 'org']);
    });

    const needsAToken = '{"reason":"forge-token-needed","words":"The forge needs a token."}';
    const moved = OrganizationWrite(
      change: OrganizationChange.changeHost,
      input: {'host': 'build', 'address': '203.0.113.7', 'port': '22', 'hostKey': 'ssh-ed25519 AAAA'},
      person: 'alice',
      base: '56420b3',
      id: 'change-1',
    );

    // Harm: the set-up is made twice, or its terminal speaks of a change to the organization.
    test('is set up in the terminal alone', () async {
      final inTheTerminal = <(List<String>, bool)>[];
      source.askForgeToken = (arguments, {changes = false}) async {
        inTheTerminal.add((arguments, changes));
        return (code: 0, answer: null);
      };
      answer = (_) => (code: 77, out: needsAToken, err: '');
      await source.apply(
        const OrganizationWrite(
          change: OrganizationChange.chooseOrganization,
          input: {'address': 'git@forge.example.org:acme/org.git'},
          person: 'alice',
          base: 'base',
          id: 'id',
        ),
      );
      final (arguments, changes) = inTheTerminal.single;
      expect(arguments, ['setup', '--organization', 'git@forge.example.org:acme/org.git']);
      expect(changes, isFalse);
      expect(asked, hasLength(1));
    });

    // Harm: without a vault nothing in a private organization can be changed, or one change is written twice.
    test('takes a change by the same command, run once more in the terminal', () async {
      final inTheTerminal = <List<String>>[];
      source.askForgeToken = (arguments, {changes = false}) async {
        inTheTerminal.add(arguments);
        expect(changes, isTrue);
        return (code: 0, answer: null);
      };
      answer = (_) => (code: 77, out: needsAToken, err: '');
      await source.apply(moved);
      expect(asked, hasLength(1));
      expect([...inTheTerminal.single, '--json'], asked.single);
      expect(inTheTerminal.single, containsAllInOrder(['--base', '56420b3', '--id', 'change-1']));
    });

    // Harm: a change the terminal did not make is shown as made, or one it may have made is asked for under a new id.
    test('leaves a change refused where the terminal did not end well', () async {
      for (final (run, answered) in <(ForgeTokenRun?, bool)>[
        (null, true),
        ((code: 64, answer: null), true),
        ((code: 77, answer: needsAToken), true),
        ((code: 70, answer: null), false),
        ((code: 129, answer: null), false),
        ((code: null, answer: null), false),
      ]) {
        asked.clear();
        source.askForgeToken = (_, {changes = false}) async => run;
        answer = (_) => (code: 77, out: needsAToken, err: '');
        await expectLater(
          source.apply(moved),
          throwsA(
            isA<OrganizationRefused>()
                .having((refused) => refused.words, 'words', 'The forge needs a token.')
                .having((refused) => refused.reason, 'reason', forgeTokenNeeded)
                .having((refused) => refused.answered, 'answered', answered),
          ),
          reason: '$run',
        );
        expect(asked, hasLength(1));
      }
    });

    // Harm: the page goes on saying that the token is needed when the change was refused for something else, or a change
    // that may have been made is asked for under a new id.
    test('says what refused a change after the token', () async {
      for (final (code, reason, words, answered) in [
        (65, 'moved-on', 'The organization has moved on.', true),
        (69, 'cannot-say', 'The forge did not answer.', false),
        (null, 'cannot-say', 'The forge did not answer.', false),
      ]) {
        source.askForgeToken = (_, {changes = false}) async =>
            (code: code, answer: jsonEncode({'reason': reason, 'words': words}));
        answer = (_) => (code: 77, out: needsAToken, err: '');
        await expectLater(
          source.apply(moved),
          throwsA(
            isA<OrganizationRefused>()
                .having((refused) => refused.words, 'words', words)
                .having((refused) => refused.reason, 'reason', reason)
                .having((refused) => refused.answered, 'answered', answered),
          ),
          reason: '$code',
        );
      }
    });

    // Harm: a person who typed nothing is told to use an option of a command they never ran.
    test('says that no token was given, for a change and for a read', () async {
      source.askForgeToken = (_, {changes = false}) async =>
          (code: 64, answer: '{"reason":"no-token","words":"no token was typed"}');
      answer = (_) =>
          (code: 77, out: '{"reason":"forge-token-needed","words":"Run it again with --ask-token."}', err: '');
      await expectLater(
        source.apply(moved),
        throwsA(
          isA<OrganizationRefused>()
              .having((refused) => refused.words, 'words', 'No token was given.')
              .having((refused) => refused.reason, 'reason', 'no-token')
              .having((refused) => refused.answered, 'answered', isTrue),
        ),
      );
      answer = (_) => says(undecided);
      final view = await source.read();
      expect((view.stale, view.staleWhy?.cause), (true, 'no-token'));
      expect(view.staleWhy?.words, 'no token was given.');
    });

    // Harm: a terminal opens for a window that is gone, in another one, or for a change nobody asked for.
    test('asks for no change whose window is closed, and for none the window makes by itself', () async {
      var terminals = 0;
      Future<ForgeTokenRun?> terminal(List<String> _, {bool changes = false}) async {
        terminals++;
        return (code: 0, answer: null);
      }

      for (final AskForgeToken? later in [null, (_, {changes = false}) => terminal(const [])]) {
        source.askForgeToken = terminal;
        answer = (_) {
          source.askForgeToken = later;
          return (code: 77, out: needsAToken, err: '');
        };
        await expectLater(source.apply(moved), throwsA(isA<OrganizationRefused>()));
      }
      source.askForgeToken = terminal;
      answer = (_) => (code: 77, out: needsAToken, err: '');
      await expectLater(askingForNoToken(() => source.apply(moved)), throwsA(isA<OrganizationRefused>()));
      expect(terminals, 0);
    });
  });

  // Harm: a person without a vault is told their address does not do, and not which one does.
  test('an https address read over ssh alone is answered with its ssh form, where Porelo knows it', () async {
    for (final (address, words) in [
      ('git@forge.example.org:acme/org.git', 'It is private. Name it as git@forge.example.org:acme/org.git.'),
      (null, 'It is private.'),
    ]) {
      answer = (_) => (
        code: 77,
        out: jsonEncode({'reason': 'address-needs-ssh', 'words': 'It is private.', 'address': address}),
        err: '',
      );
      await expectLater(
        source.read(),
        throwsA(isA<OrganizationRefused>().having((refused) => refused.words, 'words', words)),
      );
    }
  });

  // Harm: an organization write reaches Core while its vault or token preparation was canceled.
  test('forge preparation precedes creation and opening and refusal prevents the write', () async {
    const repository = 'git@forge.example.org:acme/access.git';
    final prepared = <String>[];
    source.prepareForgeWrite = (address, {forgeAdapter}) async {
      prepared.add(address);
      throw const OrganizationRefused('The vault is shut.');
    };
    for (final change in [OrganizationChange.createOrganization, OrganizationChange.createProjectRepository]) {
      answer = (_) => says({..._org, 'address': repository});
      await expectLater(
        source.apply(
          OrganizationWrite(
            change: change,
            input: const {'address': repository, 'project': 'demo'},
            person: 'alice',
            base: 'base',
            id: 'id',
          ),
        ),
        throwsA(isA<OrganizationRefused>()),
      );
    }
    expect(prepared, [repository, repository]);
    expect(asked, [
      ['org', 'create', repository, '--check', '--json'],
      ['org', '--json'],
    ], reason: 'only what tells the forge and its adapter may run');
  });

  group('a central forge that several adapters fit', () {
    const repository = 'https://forge.example.org/acme/org.git';
    late List<String> fitting;
    late List<(String, String?)> prepared;

    // As Porelo does: a check names what it cannot choose between, and a write that was not told is refused.
    Ran porelo(List<String> arguments) {
      final option = arguments.indexOf('--forge-adapter');
      final chosen = option < 0 ? null : arguments[option + 1];
      final several = chosen == null && fitting.length > 1;
      if (arguments.contains('--check')) {
        return says({
          'needs': [
            {
              'name': 'forge-adapter',
              'state': several ? 'missing' : 'ready',
              'words': several ? 'Several adapters fit.' : 'One adapter fits.',
              'next': several ? 'Name one.' : '',
              'forge_adapters': fitting,
            },
          ],
        });
      }
      if (!several) return says({'revision': 'r'});
      return (
        code: 65,
        out: jsonEncode({'reason': 'several-forge-adapters', 'words': 'Name one.', 'forge_adapters': fitting}),
        err: '',
      );
    }

    Future<void> write(OrganizationChange change, [String? forgeAdapter]) => source.apply(
      OrganizationWrite(
        change: change,
        input: {'address': repository, 'forgeAdapter': ?forgeAdapter},
        person: '',
        base: '',
        id: 'i',
      ),
    );

    Matcher asksBetween(List<String> names) => throwsA(
      isA<OrganizationRefused>()
          .having((refused) => refused.reason, 'reason', severalForgeAdapters)
          .having((refused) => refused.forgeAdapters, 'adapters', names),
    );

    setUp(() {
      fitting = ['forgejo', 'gitlab'];
      prepared = [];
      answer = porelo;
      source.prepareForgeWrite = (address, {forgeAdapter}) async => prepared.add((address, forgeAdapter));
    });

    // Harm: the hand-over of the token ends the creation as ambiguous, or asks for a token of a forge nobody named.
    test('is asked about before a creation hands over a token or runs', () async {
      await expectLater(write(OrganizationChange.createOrganization), asksBetween(['forgejo', 'gitlab']));
      expect(prepared, isEmpty);
      expect(asked, [
        ['org', 'create', repository, '--check', '--json'],
      ]);
    });

    // Harm: the token goes to one adapter and the settings name another, or the person is asked twice.
    test('is created at the chosen adapter, its token too', () async {
      await write(OrganizationChange.createOrganization, 'gitlab');
      expect(prepared, [(repository, 'gitlab')]);
      expect(asked, [
        ['org', 'create', repository, '--forge-adapter', 'gitlab', '--id', 'i', '--json'],
      ]);
    });

    // Harm: joining, which has no check, ends on a refusal that names no choice to make.
    test('is asked about when joining is refused, and joined at the chosen adapter', () async {
      await expectLater(write(OrganizationChange.chooseOrganization), asksBetween(['forgejo', 'gitlab']));
      await write(OrganizationChange.chooseOrganization, 'forgejo');
      expect(asked.last, ['setup', '--organization', repository, '--forge-adapter', 'forgejo', '--json']);
    });

    // Harm: a person with one fitting adapter is asked a question that has one answer.
    test('is not asked about where one fits', () async {
      fitting = ['forgejo'];
      await write(OrganizationChange.createOrganization);
      expect(prepared, [(repository, null)]);
      expect(asked.last, ['org', 'create', repository, '--id', 'i', '--json']);
    });

    // Harm: the hand-over goes on without a choice and ends as ambiguous, which names no adapter to choose; or a check,
    // which writes nothing, is said to have perhaps created the organization.
    test('is not created where the check does not answer, in its own words', () async {
      answer = (arguments) => arguments.contains('--check') ? (code: 69, out: '', err: 'no forge') : porelo(arguments);
      await expectLater(
        write(OrganizationChange.createOrganization),
        throwsA(
          isA<OrganizationRefused>()
              .having((refused) => refused.words, 'words', contains('no forge'))
              .having((refused) => refused.answered, 'answered', isTrue),
        ),
      );
      expect(prepared, isEmpty);
      expect(asked, hasLength(1));
    });

    // Harm: what the person reads as ready is another adapter's, whose token and rights they do not use.
    test('is checked at the chosen adapter', () async {
      await source.checkFounding(repository, forgeAdapter: 'gitlab');
      expect(asked.single, ['org', 'create', repository, '--check', '--forge-adapter', 'gitlab', '--json']);
    });

    // Harm: a window closed during the check still opens its vault, or another window's.
    test('is not prepared for a window closed during the check', () async {
      fitting = ['forgejo'];
      final checking = Completer<Ran>();
      answer = (_) => checking.future;
      final outcome = expectLater(
        write(OrganizationChange.createOrganization),
        throwsA(isA<OrganizationRefused>().having((refused) => refused.words, 'words', contains('closed'))),
      );
      source.prepareForgeWrite = null;
      checking.complete(porelo(['--check']));
      await outcome;
      expect(prepared, isEmpty);
      expect(asked, hasLength(1));
    });

    // Harm: a name that is an option of its own changes what the command does.
    test('is never named by a word that reads as an option', () async {
      await expectLater(write(OrganizationChange.chooseOrganization, '--replace'), throwsA(isA<OrganizationRefused>()));
      expect(asked, isEmpty);
    });

    // Harm: a broken list is offered as a choice, or hides Porelo's words.
    test('whose names cannot be read is refused in words, with no choice', () async {
      answer = (_) => (
        code: 65,
        out: jsonEncode({
          'reason': 'several-forge-adapters',
          'words': 'Name one.',
          'forge_adapters': ['forgejo', 7],
        }),
        err: '',
      );
      await expectLater(
        write(OrganizationChange.chooseOrganization),
        throwsA(
          isA<OrganizationRefused>()
              .having((refused) => refused.words, 'words', 'Name one.')
              .having((refused) => refused.forgeAdapters, 'adapters', isEmpty),
        ),
      );
    });
  });

  // Harm: a write whose window closed during its read opens a dialog of that window anyway, reads its context, or asks
  // another window that stands in its place.
  for (final other in [false, true]) {
    test('a write whose window closed between its read and its preparation is refused and prepares nothing, '
        'another window open: $other', () async {
      const repository = 'git@forge.example.org:acme/access.git';
      final reading = Completer<Ran>();
      var prepared = 0;
      var preparedByOther = 0;
      source.prepareForgeWrite = (address, {forgeAdapter}) async => prepared++;
      answer = (_) => reading.future;
      final done = source.apply(
        const OrganizationWrite(
          change: OrganizationChange.createProjectRepository,
          input: {'address': repository, 'project': 'demo'},
          person: 'alice',
          base: 'base',
          id: 'id',
        ),
      );
      final outcome = expectLater(
        done,
        throwsA(
          isA<OrganizationRefused>()
              .having((refused) => refused.words, 'words', contains('closed'))
              .having((refused) => refused.words, 'words', contains('nothing was written'))
              .having((refused) => refused.answered, 'answered', isFalse),
        ),
      );
      // The window goes while the read is out; another may have put its own hook in its place.
      source.prepareForgeWrite = other ? (address, {forgeAdapter}) async => preparedByOther++ : null;
      reading.complete(says({..._org, 'address': repository}));
      await outcome;
      expect(prepared, 0);
      expect(preparedByOther, 0);
      expect(asked, [
        ['org', '--json'],
      ], reason: 'nothing but the read ran');
    });
  }

  group('reading', () {
    // Harm: a bad answer about who the Organization Admins are reads as the owners' rule, and widens rights.
    for (final (bad, name) in [
      ('nobody', 'a word'),
      (<Object?>['alice', 1], 'a list with something else'),
    ]) {
      test('Organization Admins given as $name cannot be said', () async {
        answer = (_) => says({..._org, 'organization_admins': bad});
        await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
      });
    }

    test('Organization Admins absent or listed read as they stand', () async {
      expect((await source.read()).organizationAdmins, isNull);
      answer = (_) => says({
        ..._org,
        'organization_admins': ['alice'],
      });
      expect((await source.read()).organizationAdmins, ['alice']);
    });

    // Harm: a page shows something Porelo did not say.
    test("the organization is read from the contract's example", () async {
      final view = await source.read();
      expect(asked.single, ['org', '--json']);
      expect(view.name, 'acme');
      expect(view.keptIn, 'the GitHub organization acme');
      expect(view.forge, 'github.com', reason: 'a host pins this forge by it');
      expect(view.settings, startsWith('adapter: git\n'), reason: 'a host follows the organization by it, unread');
      expect(view.vouchedBy, 'GitHub');
      expect(view.revision, '56420b3');
      expect(view.me, 'alice');
      expect(view.stale, isFalse);
      expect(view.owners, ['mia']);
      expect(view.projects.single.admins, ['alice']);
      expect(view.projects.single.members, ['carol']);
      expect(view.projects.single.host, 'build');
      expect(view.notes, [
        'a warning',
        'A change was refused at hosts/other/host.yml: signed by SHA256:x, not a host admin.',
        'mia is the only owner and has no backup key.',
      ]);
    });

    // Harm: an owner with no backup key reads as having one, and nobody makes the one that is missing.
    test('only an owner who has a backup key is said to have one', () async {
      answer = (_) => says({
        ..._org,
        'owners': [
          {'login': 'ana', 'fingerprint': 'SHA256:a', 'backup': false},
          {'login': 'mia', 'fingerprint': 'SHA256:m', 'backup': false},
          {'login': 'mia', 'fingerprint': 'SHA256:b', 'backup': true},
        ],
      });
      expect((await source.read()).ownersWithBackup, ['mia']);
    });

    // Harm: a backup key reads as a second owner or admin of the same login, and the last one's words go wrong.
    test('a backup key is no second owner or host admin, and a card says until when it holds', () async {
      answer = (_) => says({
        ..._org,
        'owners': [
          {'login': 'mia', 'fingerprint': 'SHA256:m', 'backup': false},
          {'login': 'mia', 'fingerprint': 'SHA256:b', 'backup': true},
        ],
        'hosts': [
          {
            ...((_org['hosts']! as List<Object?>).first! as Map<String, Object?>),
            'admins': [
              {'login': 'hank', 'key': 'ssh-ed25519 AAAA', 'fingerprint': 'SHA256:h', 'backup': false},
              {'login': 'hank', 'backup': true},
            ],
          },
        ],
      });
      final view = await source.read();
      expect(view.owners, ['mia']);
      expect(view.hosts.single.admins, ['hank']);
      expect(view.persons.first.login, 'alice');
      expect(view.persons.first.expires, '2028-11-02');
    });

    // Harm: a machine carrying only some of a project's repositories reads as carrying it whole.
    test('a host names the repositories it carries of a project carried in part, and no others', () async {
      answer = (_) => says({
        ..._org,
        'hosts': [
          {
            ...((_org['hosts']! as List<Object?>).first! as Map<String, Object?>),
            'projects': ['whole', 'part'],
            'repositories': {
              'part': ['api', 'web'],
            },
          },
        ],
      });
      final host = (await source.read()).hosts.single;
      expect(host.repositories, {
        'part': ['api', 'web'],
      });
      expect(host.carriesWhole('whole'), isTrue);
      expect(host.carriesWhole('part'), isFalse);
    });

    // Harm: a part the answer garbles reads as the whole project, and no other machine is offered the rest.
    test('a host whose carried repositories do not read is refused, never read as carrying the whole', () async {
      answer = (_) => says({
        ..._org,
        'hosts': [
          {
            ...((_org['hosts']! as List<Object?>).first! as Map<String, Object?>),
            'projects': ['part'],
            'repositories': {'part': 'api'},
          },
        ],
      });
      await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
    });

    // Harm: a card is shown as holding what it does not, and a role is taken from a card that holds it.
    test('a card stands as the rule says: trusted and first-seen hold, revoked and refused do not', () async {
      final view = await source.read();
      CardStanding standing(String login) => view.persons.singleWhere((each) => each.login == login).standing;
      expect(standing('alice'), CardStanding.trusted);
      expect(standing('fay'), CardStanding.notYet);
      expect(standing('rex'), CardStanding.revoked);
      expect(standing('zed'), CardStanding.refused);
      expect(view.holdingRoles.map((each) => each.login), ['alice', 'fay']);
      expect(view.persons.singleWhere((each) => each.login == 'fay').words, contains('GitHub cannot say'));
      expect(view.persons.singleWhere((each) => each.login == 'zed').words, 'a bad card');
    });

    // Harm: Connect is offered with no address, or pins nothing.
    test('a host is read with its services, and one just added with nothing yet', () async {
      final view = await source.read();
      final build = view.hosts.first;
      expect(build.address, 'build.example.org');
      expect(build.port, 22);
      expect(build.hostKey, 'ssh-ed25519 AAAA');
      expect((build.webPort, build.gitPort, build.matrixPort), (3000, 2222, 8448));
      expect(build.admins, ['hank']);
      final fresh = view.hosts.last;
      expect((fresh.address, fresh.port, fresh.hostKey, fresh.webPort), (null, null, null, null));
    });

    // Harm: one service of a newer Porelo makes the whole organization unreadable, or is lost without a word.
    test('a service that cannot be read leaves out itself alone, and is said', () async {
      final build = (_org['hosts']! as List<Object?>).first! as Map<String, Object?>;
      const git = {'name': 'forge-git', 'port': 2222, 'opens': 'git'};
      for (final (services, gitPort) in <(Object, int?)>[
        (
          [
            {'name': 'desk', 'port': 5900, 'opens': 'screen'},
            git,
          ],
          2222,
        ),
        (
          [
            {'name': 'desk', 'port': '5900', 'opens': 'browser'},
            git,
          ],
          2222,
        ),
        (
          [
            {'name': 'a,b=1:git', 'port': 5900, 'opens': 'browser'},
            git,
          ],
          2222,
        ),
        (['desk', git], 2222),
        (
          {
            'forge': {'web_port': 3000, 'git_port': 2222},
          },
          null,
        ),
      ]) {
        answer = (_) => says({
          ..._org,
          'hosts': [
            {...build, 'services': services},
          ],
        });
        final view = await source.read();
        expect((view.hosts.single.webPort, view.hosts.single.gitPort), (null, gitPort), reason: '$services');
        expect(view.notes, contains('The card of build lists a service that this window cannot read.'));
      }
    });

    // Harm: a person with no card is offered nothing, or is named someone.
    test('a person with no card is nobody, and sees Add me', () async {
      answer = (_) => says({..._org, 'me': null});
      final view = await source.read();
      expect(view.myCard, isNull);
      expect(view.holdsRoles, isFalse);
    });

    // Harm: a locked member reads as a working one, or a local project vanishes.
    // Harm: other programs' words read wrongly: Core's own answer is the contract.
    test('asking what founding needs takes Core\'s words and files nothing', () async {
      answer = (_) => says({
        'ready': false,
        'followable': true,
        'needs': [
          {'name': 'token', 'state': 'cannot-tell', 'words': 'The vault is shut.', 'next': 'porelo vault unlock'},
          {'name': 'card', 'state': 'ready', 'words': 'You have a card.', 'next': null},
        ],
      });
      final needs = await source.checkFounding('git@forge.example.org:acme/org.git', replace: true);
      expect(asked.single, ['org', 'create', 'git@forge.example.org:acme/org.git', '--check', '--replace', '--json']);
      expect(needs.first.state, 'cannot-tell');
      expect(needs.first.next, 'porelo vault unlock');
      expect(needs.last.next, isNull);
    });

    test('project list is read with where each comes from, and who is locked', () async {
      answer = (_) => says({
        'revision': 'r',
        'projects': [
          {
            'project': 'demo',
            'source': 'organization',
            'role': 'admin',
            'locked': true,
            'host': 'build',
            'opened': true,
          },
          {'project': 'mine', 'source': 'local', 'role': null, 'locked': false, 'host': null, 'opened': null},
          {'project': 'default', 'source': 'built-in', 'role': null, 'locked': false, 'host': null, 'opened': null},
        ],
      });
      final listed = await source.myProjects();
      expect(asked.single, ['project', 'list', '--json']);
      expect(listed.first.ofTheOrganization, isTrue);
      expect(listed.first.locked, isTrue);
      expect(listed.first.host, 'build');
      expect([for (final project in listed) project.source], ['organization', 'local', 'built-in']);
    });

    // Harm: a malformed word on freshness passes a state the store could not vouch for as fresh.
    test('an organization whose stale is no truth value is an unreadable answer', () async {
      answer = (_) => says({..._org, 'stale': 'true'});
      await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
    });

    // Harm: the built-in project, which a person with no organization always has, makes the whole list unreadable.
    test('a list as the command answers with no organization holds the built-in project', () async {
      answer = (_) => says({
        'revision': null,
        'stale': false,
        'projects': [
          {'project': 'default', 'source': 'built-in', 'role': null, 'locked': false, 'host': null, 'opened': null},
        ],
      });
      final listed = await source.myProjects();
      expect(listed.single.name, 'default');
      expect(listed.single.ofTheOrganization, isFalse);
    });

    // Harm: a card whose revocation the answer does not state counts as trusted, and goes into a new host's pin.
    for (final revoked in <Object?>[null, 'true', 0]) {
      test('a person whose revoked reads $revoked is not trusted', () async {
        answer = (_) => says({
          ..._org,
          'people': [
            {'login': 'alice', 'fingerprint': 'SHA256:a', 'state': 'trusted', 'vouched': 'yes', 'revoked': revoked},
          ],
        });
        final view = await source.read();
        expect(view.persons.single.standing, isNot(CardStanding.trusted));
      });
    }

    // Harm: a stale listing permits a removal based on an unverified source.
    test('a project list whose stale is no truth value is an unreadable answer', () async {
      answer = (_) => says({
        'revision': 'r',
        'stale': 'true',
        'projects': [
          {'project': 'demo', 'source': 'organization', 'role': 'admin', 'locked': false, 'host': 'b', 'opened': true},
        ],
      });
      await expectLater(source.myProjects(), throwsA(isA<OrganizationRefused>()));
    });

    // Harm: a row whose lock cannot be read is taken for one not locked, and a locked person moves work.
    test('a project row with no readable lock is an unreadable answer', () async {
      answer = (_) => says({
        'revision': 'r',
        'projects': [
          {'project': 'demo', 'source': 'organization', 'role': 'admin', 'host': 'build', 'opened': true},
        ],
      });
      await expectLater(source.myProjects(), throwsA(isA<OrganizationRefused>()));
    });

    // Harm: the last state read, from when the store was out of reach, passes as a fresh list and decides a removal.
    test('a project list the store could not vouch for says so on each project', () async {
      answer = (_) => says({
        'revision': 'r',
        'stale': true,
        'projects': [
          {'project': 'mine', 'source': 'local', 'role': null, 'locked': false, 'host': null, 'opened': null},
        ],
      });
      expect((await source.myProjects()).single.stale, isTrue);
    });

    // Harm: a person's Connect writes no key, or the whole of an answer whose other fields have moved on is refused.
    test("the person's public key is read from identity show, whatever else it answers", () async {
      answer = (_) => says({
        'key': 'ssh-ed25519 AAAA',
        'organization': <Object?>[],
        'pending': [
          {'id': 'old-change', 'action': 'rotate', 'fingerprint': 'SHA256:old'},
          {'id': 'lost-change', 'action': 'revoke-lost', 'fingerprint': 'SHA256:new'},
        ],
        'later': 1,
      });
      expect(await source.myPublicKey(), 'ssh-ed25519 AAAA');
      expect(asked.single, ['identity', 'show', '--json']);
    });

    // Harm: a state from before a store went away reads as today's.
    test('a stale state is said to be stale', () async {
      answer = (_) => says({..._org, 'stale': true});
      expect((await source.read()).stale, isTrue);
    });

    // Harm: a change to a member is refused because only project.yml moved, or the other way round.
    test('a project is read with both of its revisions, and its members as the organization stands them', () async {
      await source.read();
      answer = (_) => says(_project);
      final view = await source.readProject('demo');
      expect(asked.last, ['project', 'show', 'demo', '--json']);
      expect(view.revision, '56420b3');
      expect(view.repositoriesRevision, 'a1b2c3d');
      expect(view.address, 'git@github.com:acme/demo.git');
      expect(view.repositories.single.address, 'git@github.com:acme/app.git');
      final fay = view.members.singleWhere((each) => each.login == 'fay');
      expect((fay.role, fay.locked, fay.standing), ('developer', true, CardStanding.notYet));
      expect(view.roles, ['developer', 'admin']);
    });

    // Harm: a project read answering before the organization's first read calls every member's card "not yet".
    test("a project read answering before the organization's waits for it, for its members' cards", () async {
      final organization = Completer<void>();
      source = PoreloOrganizationSource(
        run:
            (
              String program,
              List<String> arguments, {
              String? inDirectory,
              Map<String, String> environment = const {},
              String? input,
            }) async {
              if (arguments.first == 'org') await organization.future;
              return says(arguments.first == 'org' ? _org : _project);
            },
      );
      final read = source.read();
      final project = source.readProject('demo');
      await pumpEventQueue();
      organization.complete();
      await read;
      final alice = (await project).members.singleWhere((each) => each.login == 'alice');
      expect(alice.standing, CardStanding.trusted);
    });

    // Harm: a card revoked since the last read still holds its roles on a project read while the organization is read.
    test("a project read answering during any of the organization's reads waits for it", () async {
      Completer<void>? holding;
      Map<String, Object?> organization = _org;
      source = PoreloOrganizationSource(
        run:
            (
              String program,
              List<String> arguments, {
              String? inDirectory,
              Map<String, String> environment = const {},
              String? input,
            }) async {
              if (arguments.first == 'org') await holding?.future;
              return says(arguments.first == 'org' ? organization : _project);
            },
      );
      await source.read();
      organization = {
        ..._org,
        'people': [
          for (final person in (_org['people']! as List<Object?>).cast<Map<String, Object?>>())
            {...person, if (person['login'] == 'alice') 'revoked': true},
        ],
      };
      holding = Completer<void>();
      final read = source.read();
      final project = source.readProject('demo');
      await pumpEventQueue();
      holding.complete();
      await read;
      final alice = (await project).members.singleWhere((each) => each.login == 'alice');
      expect(alice.standing, CardStanding.revoked);
    });

    // Harm: with the organization unread, every member's card reads as "not yet", which holds its roles.
    test('a project read is refused while no read of the organization has answered, never its cards guessed', () async {
      answer = (arguments) => arguments.first == 'org'
          ? (code: 69, out: jsonEncode({'reason': 'cannot-say', 'words': 'the organization cannot be read'}), err: '')
          : says(_project);
      await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
      await expectLater(source.readProject('demo'), throwsA(isA<OrganizationRefused>()));
    });

    // Harm: "could not say" reads as a project with no repositories.
    test('repositories that could not be read are said, never taken for none', () async {
      answer = (_) => says({
        ..._project,
        'repositories': {'state': 'cannot-say', 'revision': null, 'names': <Object>[]},
      });
      final view = await source.readProject('demo');
      expect(view.repositoriesProblem, contains('could not be read'));
      expect(view.repositoriesRevision, isNull);
    });

    // Harm: a project on this machine alone becomes unreadable, and is no longer matched to a forge by its upstreams.
    test('a project with no organization is read, its repositories with their upstreams', () async {
      answer = (_) => says({
        'project': 'solo',
        'revision': null,
        'first_admin': null,
        'host': null,
        'opened': null,
        'address': null,
        'me': null,
        'members': <Object>[],
        'repositories': {
          'state': 'read',
          'revision': null,
          'names': [
            {'name': 'app', 'upstream': 'git@github.com:acme/app.git'},
          ],
        },
      });
      final view = await source.readProject('solo');
      expect(view.name, 'solo');
      expect(view.repositoriesProblem, isNull);
      expect(view.repositories.single.name, 'app');
      expect(view.repositories.single.address, 'git@github.com:acme/app.git');
      expect(view.host, isNull);
      expect(view.members, isEmpty);
      final known = await Organization(source).readAddress('solo');
      expect((known.address, known.problem), (null, null));
    });

    // Harm: a repository without an upstream hides the whole project and its members.
    test('a repository with no upstream keeps its name and has no address', () async {
      answer = (_) => says({
        ..._project,
        'repositories': {
          'state': 'read',
          'revision': 'p1',
          'names': [
            {'name': 'scratch', 'upstream': null},
          ],
        },
      });
      final project = await source.readProject('demo');
      expect(project.repositories.single.name, 'scratch');
      expect(project.repositories.single.address, isNull);
      expect(project.members, hasLength(2));
    });

    // Harm: a project whose review is required reads as one nobody can say about, and its next repository loses the policy.
    test('the review policy of a project and of each repository is read as Core answers it', () async {
      answer = (_) => says({
        ..._project,
        'repositories': {
          'state': 'read',
          'revision': 'p1',
          'names': [
            {'name': 'app', 'upstream': 'git@github.com:acme/app.git', 'review': 'optional'},
            {'name': 'docs', 'upstream': 'git@github.com:acme/docs.git', 'review': 'required'},
          ],
          'review': 'required',
          'file_signer': 'alice',
        },
      });
      final project = await source.readProject('demo');
      expect(project.review, 'required');
      expect([for (final repository in project.repositories) repository.review], ['optional', 'required']);
    });

    // Harm: every row reads as fine, so one a machine takes nothing from goes unsaid; or every row of an
    // older Porelo, which does not say, is warned about.
    test('a row names no central only where Core says it is empty', () async {
      answer = (_) => says({
        ..._project,
        'repositories': {
          'state': 'read',
          'revision': 'p1',
          'names': [
            {'name': 'none', 'upstream': 'x', 'central': ''},
            {'name': 'has', 'upstream': 'x', 'central': 'y'},
            {'name': 'older', 'upstream': 'x'},
          ],
        },
      });
      final project = await source.readProject('demo');
      expect([for (final repository in project.repositories) repository.namesNoCentral], [true, false, false]);
    });

    // Harm: a project with its repository unmade reads as any other; or, on an older Porelo that does not
    // say, every project reads as one without.
    test('a project says whether its repository is filed only where Core says', () async {
      answer = (_) => says({
        ..._org,
        'projects': [
          {'project': 'none', 'admins': <String>[], 'members': <String>[], 'opened': false},
          {'project': 'has', 'admins': <String>[], 'members': <String>[], 'opened': true},
          {'project': 'older', 'admins': <String>[], 'members': <String>[]},
        ],
      });
      final view = await source.read();
      expect([for (final project in view.projects) project.hasNoRepository], [true, false, false]);
    });

    // Harm: a key that cannot sign is offered.
    test('only usable keys are offered, each as the forge lists it', () async {
      answer = (_) => says({
        'keys': [
          {'fingerprint': 'SHA256:a', 'key': 'ssh-ed25519 A', 'comment': 'mine', 'usable': true, 'key_listed': true},
          {'fingerprint': 'SHA256:b', 'key': 'ssh-ed25519 B', 'comment': 'x', 'usable': true, 'key_listed': false},
          {'fingerprint': 'SHA256:c', 'key': 'ssh-ed25519 C', 'comment': 'y', 'usable': true, 'key_listed': null},
          {'fingerprint': 'SHA256:d', 'key': 'ssh-rsa D', 'comment': 'z', 'usable': false, 'reason': 'key-not-ed25519'},
        ],
      });
      final keys = await source.myKeys();
      expect(asked.single, ['identity', 'keys', '--json']);
      expect(keys.map((key) => key.vouched), [true, false, null]);
      expect(keys.first.label, 'mine');
    });
  });

  group('a stale answer', () {
    Map<String, Object?> kept(Map<String, Object?> fresh) => {
      ...fresh,
      'stale': true,
      'checked_at': '2026-11-11T05:33:00Z',
      'stale_why': {'cause': 'kept', 'said': null, 'at': null},
      // As Porelo answers a stale project: its repositories cannot be judged by keys read earlier.
      if (fresh.containsKey('repositories'))
        'repositories': {'state': 'cannot-say', 'revision': null, 'names': <Object>[], 'why': 'kept'},
    };
    Map<String, Object?> refused(Map<String, Object?> fresh) => {
      ...fresh,
      'stale': true,
      'checked_at': '2026-11-11T05:33:00Z',
      'stale_why': {'cause': 'key-refused', 'said': 'git@github.com: Permission denied (publickey).', 'at': null},
      // As Porelo answers a stale project: its repositories cannot be judged by keys read earlier.
      if (fresh.containsKey('repositories'))
        'repositories': {'state': 'cannot-say', 'revision': null, 'names': <Object>[], 'why': 'kept'},
    };

    // Harm: the kept state stands although a check would succeed, so the page shows no repositories and no keys.
    test('a kept organization is checked again before it is shown', () async {
      answer = (arguments) => says(arguments.contains('--refresh') ? _org : kept(_org));
      final view = await source.read();
      expect(asked, [
        ['org', '--json'],
        ['org', '--refresh', '--json'],
      ]);
      expect(view.stale, isFalse, reason: 'the checked state replaces the kept one');
    });

    // Harm: a project page stays without repositories although a fresh read of them would succeed.
    test('a kept project is checked again before it is shown', () async {
      answer = (arguments) => says(arguments.contains('--refresh') ? _project : kept(_project));
      final view = await source.readProject('demo');
      expect(asked.last, ['project', 'show', 'demo', '--refresh', '--json']);
      expect(view.repositoriesProblem, isNull, reason: 'the checked repositories replace the unread ones');
      expect(view.repositories, isNotEmpty);
    });

    // Harm: the page waits for the check before it shows anything, or shows the kept state as if it were just read.
    test('the kept project is handed over at once, marked stale with its age, and the checked one answered', () async {
      final checked = Completer<Ran>();
      answer = (arguments) => switch ((arguments.first, arguments.contains('--refresh'))) {
        ('org', true) => says(_org),
        ('org', false) => says(kept(_org)),
        (_, true) => checked.future,
        _ => says(kept(_project)),
      };
      await source.read();
      final shown = <ProjectView>[];
      final reading = source.readProjectKeptFirst('demo', shown.add);
      await pumpEventQueue();
      expect(shown, hasLength(1), reason: 'the kept state is shown before the check answers');
      expect(shown.single.stale, isTrue);
      expect(shown.single.checkedAt, DateTime.utc(2026, 11, 11, 5, 33));
      checked.complete(says(_project));
      final view = await reading;
      expect(view.stale, isFalse, reason: 'the checked state replaces the kept one');
      expect(view.repositories, isNotEmpty);
      expect(shown, hasLength(1));
    });

    // Harm: the organization's page stays empty for as long as the check takes.
    test('the kept organization is handed over at once, and the checked one answered', () async {
      final checked = Completer<Ran>();
      answer = (arguments) => arguments.contains('--refresh') ? checked.future : says(kept(_org));
      final shown = <OrganizationView>[];
      final reading = source.readKeptFirst(shown.add);
      await pumpEventQueue();
      expect(shown, hasLength(1));
      expect(shown.single.stale, isTrue);
      checked.complete(says(_org));
      expect((await reading).stale, isFalse);
    });

    // Harm: a member's card nobody has read is shown as "not yet", which holds its roles.
    test('a kept project is not handed over while no card of its members is known', () async {
      answer = (arguments) => says(arguments.contains('--refresh') ? _project : kept(_project));
      final shown = <ProjectView>[];
      await source.readProjectKeptFirst('demo', shown.add);
      expect(shown, isEmpty);
    });

    // Harm: a member whose card no answer said is shown as "not yet", which holds its roles.
    test('a kept project is not handed over while the card of one of its members is not known', () async {
      final withoutFay = {
        ..._org,
        'people': [
          for (final person in _org['people']! as List<Object?>)
            if ((person! as Map<String, Object?>)['login'] != 'fay') person,
        ],
      };
      final checked = Completer<Ran>();
      answer = (arguments) => switch ((arguments.first, arguments.contains('--refresh'))) {
        ('org', true) => checked.future,
        ('org', false) => says(kept(withoutFay)),
        (_, true) => says(_project),
        _ => says(kept(_project)),
      };
      final organization = source.readKeptFirst((_) {});
      await pumpEventQueue();
      final shown = <ProjectView>[];
      final project = source.readProjectKeptFirst('demo', shown.add);
      await pumpEventQueue();
      expect(shown, isEmpty, reason: "fay's card is in no answer");
      checked.complete(says(_org));
      await organization;
      await project;
    });

    // Harm: the cards of an organization Porelo kept, never checked, stand in a project read as checked.
    test("a kept organization's cards never stand in a checked project", () async {
      var confirms = 0;
      source.confirmForgeHost = (_) async {
        confirms++;
        return false;
      };
      const words = "the forge's ssh host key is not trusted: see 'porelo credentials trust-host forge.example.org'";
      answer = (arguments) => switch ((arguments.first, arguments.contains('--refresh'))) {
        ('org', true) => (code: 70, out: jsonEncode({'reason': 'unknown-host-key', 'words': words}), err: ''),
        ('org', false) => says(kept(_org)),
        _ => says(_project),
      };
      await expectLater(source.readKeptFirst((_) {}), throwsA(isA<OrganizationRefused>()));
      expect(confirms, 1);
      await expectLater(
        source.readProject('demo'),
        throwsA(isA<OrganizationRefused>()),
        reason: 'no checked answer said how its members stand',
      );
    });

    // Harm: a check that failed leaves the state Porelo kept passing for the project as it stands.
    test('a project whose check stays stale is said to be stale, with when and why', () async {
      answer = (arguments) => says(arguments.contains('--refresh') ? refused(_project) : kept(_project));
      final view = await source.readProject('demo');
      expect(view.stale, isTrue);
      expect(view.checkedAt, DateTime.utc(2026, 11, 11, 5, 33));
      expect(view.staleWhy?.cause, 'key-refused');
    });

    // Harm: a person cannot tell why the organization stays out of reach, and tries again blind.
    test("a check that stays stale says why, in git's words", () async {
      answer = (arguments) => says(arguments.contains('--refresh') ? refused(_org) : kept(_org));
      final view = await source.read();
      expect(view.stale, isTrue);
      expect(view.staleWhy?.cause, 'key-refused');
      expect(view.staleWhy?.words, contains('Permission denied (publickey)'));
      answer = (arguments) => says(arguments.contains('--refresh') ? refused(_project) : kept(_project));
      final project = await source.readProject('demo');
      expect(project.repositoriesProblem, contains('SSH agent'), reason: 'the cause is worded for the person');
      expect(project.repositoriesProblem, contains('Permission denied (publickey)'));
    });

    // Harm: a failed check takes away the kept state, so the person sees nothing at all.
    test('a check that is refused leaves the kept state shown', () async {
      answer = (arguments) => arguments.contains('--refresh')
          ? (code: 69, out: '{"reason": "cannot-say", "words": "the store cannot be reached"}', err: '')
          : says(kept(_org));
      final view = await source.read();
      expect(view.stale, isTrue);
      expect(view.revision, '56420b3');
      // Harm: the refusal's own period and the page's stand side by side.
      expect(view.staleWhy?.words, 'the check was refused: The store cannot be reached.', reason: 'it is the why');
      expect(view.staleWhy?.words, isNot(contains('not checked')), reason: 'it was checked, and refused');
    });

    // Harm: a person declines to trust the forge's host key, and the write goes on to the forge regardless.
    test('a declined host key on the check stops the read, and is asked once', () async {
      var confirms = 0;
      source.confirmForgeHost = (_) async {
        confirms++;
        return false;
      };
      const words = "the forge's ssh host key is not trusted: see 'porelo credentials trust-host forge.example.org'";
      answer = (arguments) => arguments.contains('--refresh')
          ? (code: 70, out: jsonEncode({'reason': 'unknown-host-key', 'words': words}), err: '')
          : says(kept(_org));
      await expectLater(source.read(), throwsA(isA<OrganizationRefused>()));
      expect(confirms, 1);
    });

    // Harm: a card revoked in the newer read is called trusted again by an older read that ends later.
    test('an older read ending late does not undo how a newer one stands the cards', () async {
      final late = Completer<Ran>();
      final revoked = {
        ..._org,
        'people': [
          for (final person in _org['people']! as List<Object?>)
            if ((person! as Map<String, Object?>)['login'] == 'alice')
              {...person as Map<String, Object?>, 'revoked': true}
            else
              person,
        ],
      };
      answer = (arguments) => arguments.contains('--refresh') ? late.future : says(kept(_org));
      final older = source.read();
      await pumpEventQueue();
      answer = (_) => says(revoked);
      await source.read();
      late.complete((code: 69, out: '{"reason": "cannot-say", "words": "the store cannot be reached"}', err: ''));
      await older;
      answer = (_) => says(_project);
      final alice = (await source.readProject('demo')).members.singleWhere((each) => each.login == 'alice');
      expect(alice.standing, CardStanding.revoked);
    });

    // Harm: git's words for a check that failed may quote a secret, and Porelo keeps them back for that.
    test("a failed check never shows git's words", () async {
      answer = (_) => says({
        ..._org,
        'stale': true,
        'stale_why': {'cause': 'failed', 'said': 'https://alice:s3cret@example.org/org.git', 'at': null},
      });
      final view = await source.read();
      expect(view.staleWhy?.words, isNot(contains('s3cret')));
    });

    // Harm: a check that hangs holds the whole page empty until the command's limit of minutes.
    test('a check that does not end in time leaves the kept state shown, and says so', () async {
      final limit = refreshLimit;
      refreshLimit = const Duration(milliseconds: 50);
      addTearDown(() => refreshLimit = limit);
      answer = (arguments) => arguments.contains('--refresh') ? Completer<Ran>().future : says(kept(_org));
      final view = await source.read();
      expect(view.stale, isTrue);
      expect(view.staleWhy?.words, contains('did not end'));
    });

    // Harm: a fresh answer is asked twice, doubling every read's wait.
    test('a fresh answer is not checked again', () async {
      await source.read();
      expect(asked, [
        ['org', '--json'],
      ]);
    });
  });

  group('what is not an answer', () {
    Future<OrganizationRefused> refusal() async {
      try {
        await source.read();
      } on OrganizationRefused catch (refused) {
        return refused;
      }
      fail('it was not refused');
    }

    // Harm: a person reads a stack trace, or nothing.
    test("a refusal is said in Porelo's words, and its reason is kept", () async {
      answer = (_) => (
        code: 65,
        out: '{"reason": "moved-on", "words": "the organization moved on", "revision": "56420b3"}',
        err: 'the organization moved on',
      );
      final refused = await refusal();
      expect(refused.words, 'The organization moved on.');
      expect(refused.reason, 'moved-on');
      expect(refused.answered, isTrue);
    });

    // Harm: an empty organization repository is treated as a readable empty organization.
    test('an empty repository cannot say what the organization is', () async {
      answer = (_) => (
        code: 69,
        out: jsonEncode({'reason': 'cannot-say', 'words': 'the organization cannot be read', 'revision': null}),
        err: '',
      );
      final refused = await refusal();
      expect(refused.reason, 'cannot-say');
      expect(refused.answered, isFalse);
    });

    // Harm: a refusal hides the earlier change and sends the person into another rotation.
    test('a change that may have reached the store names its old id and lost key recovery', () async {
      answer = (_) => (
        code: 65,
        out: jsonEncode({
          'reason': 'exists',
          'words': 'the change old-change reached the organization or may have: go on with that id, or with porelo identity revoke --lost',
          'revision': 'r',
          'id': 'old-change',
        }),
        err: '',
      );
      await expectLater(
        source.apply(
          const OrganizationWrite(
            change: OrganizationChange.changeCard,
            input: {'key': 'SHA256:new'},
            person: 'alice',
            base: 'b',
            id: 'new-change',
          ),
        ),
        throwsA(
          isA<OrganizationRefused>()
              .having((refused) => refused.reason, 'reason', 'exists')
              .having((refused) => refused.words, 'old change', contains('old-change'))
              .having((refused) => refused.words, 'recovery command', contains('identity revoke --lost'))
              .having((refused) => refused.answered, 'new request was refused', isTrue),
        ),
      );
    });

    // Harm: asking again under a new id does the change twice; under the old one after it was refused, nothing.
    for (final (code, answered) in const [
      (64, true),
      (65, true),
      (66, true),
      (69, false),
      (70, false),
      (77, true),
      (78, true),
      (-9, false),
    ]) {
      test('exit $code ${answered ? 'made nothing' : 'may have made it, so the id stays'}', () async {
        answer = (_) => (code: code, out: '{"reason": "x", "words": "said"}', err: '');
        expect((await refusal()).answered, answered);
      });
    }

    // Harm: an older Porelo that does not know an option is said to have given no reason, or its lines forge others.
    test('a refusal without JSON is said as standard error says it, on one line', () async {
      final turned = String.fromCharCode(0x202e);
      answer = (_) => (code: 2, out: '', err: "Unknown option: '--forge-adapter'\nUsage: porelo$turned\n");
      final refused = await refusal();
      expect(refused.words, r"Unknown option: '--forge-adapter'\nUsage: porelo\u{202e}");
      expect(refused.reason, isNull);
    });

    // Harm: a trace beside an answer in JSON reaches the screen, or a silent refusal reads as no refusal.
    test('a refusal with JSON but no words, or with nothing at all, says that no reason was given', () async {
      for (final (out, err) in [('{"reason": "x"}', 'a trace'), ('', ' \n')]) {
        answer = (_) => (code: 70, out: out, err: err);
        expect((await refusal()).words, allOf(contains('did not say why'), isNot(contains('trace'))));
      }
    });

    // Harm: an answer that cannot be read is shown as an empty organization.
    for (final (name, out) in [
      ('no JSON', 'not json'),
      ('a list', '[]'),
      ('a field of the wrong kind', jsonEncode({..._org, 'name': 3})),
      (
        'a person of the wrong kind',
        jsonEncode({
          ..._org,
          'people': ['alice'],
        }),
      ),
    ]) {
      test('an unreadable answer, $name, is refused', () async {
        answer = (_) => (code: 0, out: out, err: '');
        final refused = await refusal();
        expect(refused.words, contains('could not be read'));
        expect(refused.answered, isFalse);
      });
    }

    // Harm: a field added later breaks every older interface.
    test('a field this build does not know is passed over', () async {
      expect((await source.read()).name, 'acme');
    });

    // Harm: a missing command line reads as a broken organization.
    test('no command line to run is said', () async {
      final none = PoreloOrganizationSource(
        run: (program, arguments, {inDirectory, environment = const {}, input}) async =>
            throw const ProcessException('porelo', []),
      );
      await expectLater(
        none.read(),
        throwsA(
          isA<OrganizationRefused>().having((refused) => refused.words, 'words', contains('could not be started')),
        ),
      );
    });
  });

  group('writes', () {
    Future<List<String>> asking(OrganizationChange change, Map<String, String> input) async {
      answer = (_) => says({'revision': '9d0fcc5', 'id': 'i', 'again': false});
      await source.apply(OrganizationWrite(change: change, input: input, person: 'alice', base: 'b', id: 'i'));
      return asked.last;
    }

    // Harm: a partial host update is refused locally instead of reaching the command that preserves other fields.
    test('changing a host address alone leaves the other fields to the command', () async {
      expect(await asking(OrganizationChange.changeHost, {'host': 'h', 'address': 'build.example.org'}), [
        'org',
        'host',
        'change',
        'h',
        '--address',
        'build.example.org',
        '--base',
        'b',
        '--id',
        'i',
        '--json',
      ]);
    });

    // Harm: founding from a local repository is shown as a successful organization.
    test('a file address is refused by org create', () async {
      answer = (arguments) {
        expect(arguments.take(3), ['org', 'create', 'file:///example/organization.git']);
        return (
          code: 64,
          out: jsonEncode({'reason': 'usage', 'words': 'that address is none', 'revision': null}),
          err: '',
        );
      };
      await expectLater(
        source.apply(
          const OrganizationWrite(
            change: OrganizationChange.createOrganization,
            input: {'address': 'file:///example/organization.git'},
            person: '',
            base: '',
            id: 'i',
          ),
        ),
        throwsA(isA<OrganizationRefused>().having((refused) => refused.reason, 'reason', 'usage')),
      );
    });

    // Harm: a page's change runs another command than the contract's, or as another person.
    for (final (change, input, command) in <(OrganizationChange, Map<String, String>, List<String>)>[
      (OrganizationChange.addOrganizationOwner, {'login': 'a'}, ['org', 'owner', 'add', 'a']),
      (OrganizationChange.addOrganizationAdmin, {'login': 'ann'}, ['org', 'admin', 'add', 'ann']),
      (OrganizationChange.removeOrganizationAdmin, {'login': 'ann'}, ['org', 'admin', 'remove', 'ann']),
      (OrganizationChange.removeOrganizationOwner, {'login': 'a'}, ['org', 'owner', 'remove', 'a']),
      (OrganizationChange.revokeCard, {'login': 'a'}, ['org', 'person', 'revoke', 'a']),
      (OrganizationChange.replaceCard, {'login': 'a', 'card': 'f'}, ['org', 'person', 'replace', 'a', '--card', 'f']),
      (OrganizationChange.addProject, {'project': 'p', 'admin': 'a'}, ['org', 'project', 'add', 'p', '--admin', 'a']),
      (OrganizationChange.removeProject, {'project': 'p'}, ['org', 'project', 'remove', 'p']),
      (OrganizationChange.changeProjectAdmin, {'project': 'p', 'admin': 'a'}, ['org', 'project', 'admin', 'p', 'a']),
      (OrganizationChange.addHost, {'host': 'h', 'admin': 'a'}, ['org', 'host', 'add', 'h', '--admin', 'a']),
      (OrganizationChange.removeHost, {'host': 'h'}, ['org', 'host', 'remove', 'h']),
      (
        OrganizationChange.changeHost,
        {'host': 'h', 'address': 'x', 'port': '22', 'hostKey': 'k', 'services': 'a=1:browser,b=2:git'},
        [
          'org',
          'host',
          'change',
          'h',
          '--address',
          'x',
          '--ssh-port',
          '22',
          '--host-key',
          'k',
          '--service',
          'a=1:browser',
          '--service',
          'b=2:git',
        ],
      ),
      (OrganizationChange.addHostAdmin, {'host': 'h', 'login': 'a'}, ['org', 'host', 'admin', 'add', 'h', 'a']),
      (OrganizationChange.removeHostAdmin, {'host': 'h', 'login': 'a'}, ['org', 'host', 'admin', 'remove', 'h', 'a']),
      (OrganizationChange.addProjectToHost, {'host': 'h', 'project': 'p'}, ['org', 'host', 'carry', 'h', 'p']),
      (OrganizationChange.removeProjectFromHost, {'host': 'h', 'project': 'p'}, ['org', 'host', 'uncarry', 'h', 'p']),
      // Harm: a whole project carried, or taken off, when some of its repositories were meant.
      (
        OrganizationChange.addProjectToHost,
        {'host': 'h', 'project': 'p', 'repositories': 'api,web'},
        ['org', 'host', 'carry', 'h', 'p', '--repository', 'api', '--repository', 'web'],
      ),
      (
        OrganizationChange.removeProjectFromHost,
        {'host': 'h', 'project': 'p', 'repositories': 'api'},
        ['org', 'host', 'uncarry', 'h', 'p', '--repository', 'api'],
      ),
      (
        OrganizationChange.addProject,
        {'project': 'p', 'admin': 'a', 'review': 'optional'},
        ['org', 'project', 'add', 'p', '--admin', 'a', '--create-repository', '--review', 'optional'],
      ),
      (OrganizationChange.createProjectRepository, {'project': 'p'}, ['project', 'create-repository', 'p']),
      (OrganizationChange.changeProjectRepository, {'project': 'p', 'address': 'x'}, ['project', 'address', 'p', 'x']),
      (
        OrganizationChange.addProjectMember,
        {'project': 'p', 'login': 'a', 'role': 'admin'},
        ['project', 'member', 'add', 'p', 'a', '--role', 'admin'],
      ),
      (
        OrganizationChange.changeProjectMemberRole,
        {'project': 'p', 'login': 'a', 'role': 'developer'},
        ['project', 'member', 'role', 'p', 'a', 'developer'],
      ),
      (
        OrganizationChange.removeProjectMember,
        {'project': 'p', 'login': 'a'},
        ['project', 'member', 'remove', 'p', 'a'],
      ),
      (OrganizationChange.lockProjectMember, {'project': 'p', 'login': 'a'}, ['project', 'member', 'lock', 'p', 'a']),
      (
        OrganizationChange.unlockProjectMember,
        {'project': 'p', 'login': 'a'},
        ['project', 'member', 'unlock', 'p', 'a'],
      ),
      (
        OrganizationChange.changeHost,
        {'host': 'h', 'address': 'x', 'port': '22', 'hostKey': 'k'},
        ['org', 'host', 'change', 'h', '--address', 'x', '--ssh-port', '22', '--host-key', 'k'],
      ),
      (
        OrganizationChange.changeHost,
        {'host': 'h', 'address': 'x', 'port': '22', 'hostKey': 'k', 'services': ''},
        ['org', 'host', 'change', 'h', '--address', 'x', '--ssh-port', '22', '--host-key', 'k', '--no-services'],
      ),
      (OrganizationChange.changeCard, {'key': 'SHA256:k'}, ['identity', 'rotate', '--key', 'SHA256:k']),
      (
        OrganizationChange.addCard,
        {'key': 'SHA256:k', 'login': 'a', 'name': 'A B'},
        ['identity', 'create', '--login', 'a', '--name', 'A B', '--key', 'SHA256:k'],
      ),
      (
        OrganizationChange.addCard,
        {'key': 'SHA256:k', 'login': 'a', 'name': 'A B', 'email': 'a@b'},
        ['identity', 'create', '--login', 'a', '--name', 'A B', '--email', 'a@b', '--key', 'SHA256:k'],
      ),
    ]) {
      test('${change.name} runs ${command.take(3).join(' ')}, with its base and id', () async {
        expect(await asking(change, input), [...command, '--base', 'b', '--id', 'i', '--json']);
      });
    }

    for (final (change, input, command) in <(OrganizationChange, Map<String, String>, List<String>)>[
      (
        OrganizationChange.addProjectRepository,
        {'project': 'p', 'repository': 'r', 'address': 'x'},
        ['project', 'repository', 'add', 'p', 'r', '--upstream', 'x'],
      ),
      (
        OrganizationChange.nameRepositoryCentral,
        {'project': 'p', 'repository': 'r', 'central': 'x'},
        ['project', 'repository', 'change', 'p', 'r', '--central', 'x'],
      ),
      (
        OrganizationChange.removeProjectRepository,
        {'project': 'p', 'repository': 'r'},
        ['project', 'repository', 'remove', 'p', 'r'],
      ),
      (
        OrganizationChange.changeProjectReview,
        {'project': 'p', 'review': 'optional'},
        ['project', 'review', 'p', 'optional'],
      ),
    ]) {
      // Harm: a revision or id Porelo no longer takes refuses every change to a project's own file, and the person never
      // learns the entry to write.
      test('${change.name} runs ${command.take(3).join(' ')} with no base or id, and answers the entry', () async {
        answer = (_) => (
          code: 65,
          out: jsonEncode({
            'reason': 'by-hand',
            'words': 'Porelo changes no project file: …',
            'entry': 'repositories:\n  r: {}\n',
            'revision': null,
          }),
          err: '',
        );
        await expectLater(
          source.apply(OrganizationWrite(change: change, input: input, person: 'alice', base: 'b', id: 'i')),
          throwsA(
            isA<ProjectFileByHand>()
                .having((byHand) => byHand.entry, 'entry', 'repositories:\n  r: {}\n')
                .having((byHand) => byHand.project, 'project', 'p'),
          ),
        );
        expect(asked.last, [...command, '--json']);
      });
    }

    // Harm: a removal, which has nothing to write, reads as refused, or a cut-up entry is committed wrong.
    test('a by-hand answer with no entry is said in its own words, and as nothing changed', () async {
      answer = (_) =>
          (code: 65, out: jsonEncode({'reason': 'by-hand', 'words': 'add this entry: …', 'revision': null}), err: '');
      await expectLater(
        source.apply(
          const OrganizationWrite(
            change: OrganizationChange.removeProjectRepository,
            input: {'project': 'p', 'repository': 'r'},
            person: 'alice',
            base: 'b',
            id: 'i',
          ),
        ),
        throwsA(
          isA<ProjectFileByHand>()
              .having((byHand) => byHand.entry, 'entry', isNull)
              .having((byHand) => byHand.words, 'words', 'Add this entry: …'),
        ),
      );
    });

    // Harm: an older Porelo wrote and signed the change itself; read as refused, asking again commits it twice.
    test('an older Porelo that wrote the change itself is taken as written', () async {
      answer = (_) => says({'revision': '9d0fcc5', 'id': 'org-1', 'again': false, 'of': 'project'});
      await source.apply(
        const OrganizationWrite(
          change: OrganizationChange.addProjectRepository,
          input: {'project': 'p', 'repository': 'r', 'address': 'x'},
          person: 'alice',
          base: '',
          id: '',
        ),
      );
      expect(asked.last, ['project', 'repository', 'add', 'p', 'r', '--upstream', 'x', '--json']);
    });

    // Harm: a first organization cannot be made, or a set-up runs with an id or base the contract does not take.
    test('a write with nothing accepted yet names no base', () async {
      answer = (_) => says({'revision': 'r', 'id': 'i', 'again': false});
      await source.apply(
        const OrganizationWrite(
          change: OrganizationChange.addCard,
          input: {'key': 'SHA256:k', 'login': 'a', 'name': 'A'},
          person: '',
          base: '',
          id: 'i',
        ),
      );
      expect(asked.last, [
        'identity',
        'create',
        '--login',
        'a',
        '--name',
        'A',
        '--key',
        'SHA256:k',
        '--id',
        'i',
        '--json',
      ]);
    });

    // Harm: an unsupported base makes founding fail after an organization was read.
    test('creating fills a repository under an id, and no base', () async {
      answer = (_) => says({'revision': 'r', 'id': 'i', 'again': false, 'address': 'x'});
      await source.apply(
        const OrganizationWrite(
          change: OrganizationChange.createOrganization,
          input: {'address': 'x'},
          person: '',
          base: 'b',
          id: 'i',
        ),
      );
      expect(asked.last, ['org', 'create', 'x', '--id', 'i', '--json']);
    });

    for (final (input, command) in <(Map<String, String>, List<String>)>[
      ({'address': 'x'}, ['setup', '--organization', 'x', '--json']),
      ({'address': 'x', 'replace': 'yes'}, ['setup', '--organization', 'x', '--replace', '--json']),
    ]) {
      // Harm: an unsupported base or id prevents choosing an organization.
      test('choosing runs ${command.join(' ')}', () async {
        answer = (_) => says({'revision': null});
        await source.apply(
          OrganizationWrite(
            change: OrganizationChange.chooseOrganization,
            input: input,
            person: '',
            base: 'b',
            id: 'i',
          ),
        );
        expect(asked.last, command);
      });
    }

    // Harm: a change missing what it needs runs a command that means something else.
    test('a change missing what it needs is refused, and nothing runs', () async {
      await expectLater(asking(OrganizationChange.removeHost, {}), throwsA(isA<OrganizationRefused>()));
      expect(asked, isEmpty);
    });
  });

  // Harm: a machine left without the token the vault holds for it, or a value the window has no need to read.
  test("the vault's token is handed to a host by Porelo, with nothing of it on the window's side", () async {
    answer = (_) => says({'handedOver': true, 'answer': null});
    expect(await source.handTokenTo('build'), isTrue);
    expect(asked.single, ['org', 'host', 'refresh', 'build', '--json']);

    answer = (_) => (code: 69, out: jsonEncode({'reason': 'unavailable', 'words': 'No token is declared.'}), err: '');
    await expectLater(source.handTokenTo('build'), throwsA(isA<OrganizationRefused>()));
  });

  // Harm: a host that waits for no token is said to have refused one, so a hand-over nobody pressed says a problem.
  test('a host refusing a token it does not wait for keeps the exit code that says so', () async {
    answer = (_) =>
        (code: 65, out: jsonEncode({'reason': 'refused-state', 'words': 'no project waits for a token'}), err: '');
    await expectLater(
      source.handTokenTo('build'),
      throwsA(isA<OrganizationRefused>().having((refused) => refused.exitCode, 'exitCode', 65)),
    );
  });
}
