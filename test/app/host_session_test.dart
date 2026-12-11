// A stand-in `porelo-host` is a small `sh`, which only Linux has here.
@Tags(<String>['linux'])
library;

import 'dart:io';
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart' show HostIdentity;
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_host/porelo_host.dart';

import '../support/host_admin.dart' show hostValues;

void main() {
  // Harm: the second up of a first setup, in the same open session, logs in as root, whose login the first token's
  // follow closed; or a second switch names two logins.
  test("a session switched to the admin's login names it once in every later command", () {
    final session = HostSession(executable: '/bin/false', arguments: const ['--host-name', 'orchard']);
    session.enterAs('hana');
    expect(session.arguments, ['--host-name', 'orchard', '--admin-login', 'hana']);
    session.enterAs('hana');
    expect(session.arguments, ['--host-name', 'orchard', '--admin-login', 'hana']);
  });

  // Harm: a shipped build runs an environment-selected executable or work goes to the wrong host.
  test('the host command honors a stand-in only outside release builds', () {
    final shipped = Platform.isWindows
        ? '${File(Platform.resolvedExecutable).parent.path}\\porelo-host.exe'
        : '/usr/lib/porelo-frontend/porelo-host';
    const environment = {'PORELO_HOST_STANDIN': '/walk/porelo-host'};
    expect(poreloHost(environment: environment, release: false), '/walk/porelo-host');
    expect(poreloHost(environment: environment, release: true), shipped);
    expect(poreloHost(environment: const {}, release: false), shipped);
    expect(poreloHost(environment: const {'PORELO_HOST_STANDIN': ''}, release: false), shipped);
  });

  late Directory scratch;
  setUp(() async => scratch = await Directory.systemTemp.createTemp('host-session-'));
  tearDown(() => scratch.delete(recursive: true));

  /// A stand-in `porelo-host` that says [lines], keeps its arguments and its standard input, and ends with [code].
  StartHostCommand saying(List<String> lines, {int code = 0, String words = ''}) =>
      (executable, arguments) => Process.start('sh', <String>[
        '-c',
        'printf "%s\\n" "\$@" > "${scratch.path}/arguments"; cat > "${scratch.path}/input"; '
            '${lines.map((l) => "printf '%s\\n' '$l'; ").join()}'
            'printf "%s" "$words" >&2; exit $code',
        'porelo-host',
        ...arguments,
      ]);

  String kept(String name) => File('${scratch.path}/$name').readAsStringSync();

  // Harm: what the machine says stays there goes unread among its steps, or can arrange the dialog.
  test('a note is kept apart from the steps, once, and shown as plain text', () async {
    const note = '{"step":"note","state":"note","words":"The firewall stays.\\nAll is well."}';
    const other = '{"step":"play","state":"done"}';
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const ['--host-name', 'orchard'],
      start: saying([note, other, note], words: 'note: The firewall stays. All is well.\n'),
    );
    addTearDown(session.dispose);
    await session.down();
    expect(session.notes, ['The firewall stays.?All is well.']);
    expect(session.steps.map((step) => step.step), ['play']);
    expect(session.said, isEmpty);
  });

  // Harm: a machine that keeps saying notes fills the dialog and the memory.
  test('a session keeps only so many notes', () async {
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const ['--host-name', 'orchard'],
      start: saying([for (var each = 0; each < 40; each++) '{"step":"note","state":"note","words":"note $each"}']),
    );
    addTearDown(session.dispose);
    await session.down();
    expect(session.notes, hasLength(HostSession.notesKept));
  });

  // Harm: the machine record stops being the last word of up, the rule that shows it whole.
  test('a note after the machine record is refused, as any line is', () async {
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const ['--host-name', 'orchard'],
      start: saying([
        const Step('up', StepState.done, address: '203.0.113.7', admin: 'root').toLine(),
        jsonEncode({'v': 1, 'state': 'host', 'host': hostValues()}),
        const Step('note', StepState.note, words: 'after').toLine(),
      ]),
    );
    addTearDown(session.dispose);
    await session.up();
    expect(session.state, isNot(HostRunState.done));
    expect(session.notes, isEmpty);
  });

  // Harm: porelo-host's machine record is read as the host's own summary, so its local forwards are filed on the card
  // as the host's ports, or it is refused; or a record of another server is taken for this one.
  test("up takes porelo-host's machine record as it keeps it, and only for its own server", () async {
    final record = PreparedHost.read({
      'address': '203.0.113.7',
      'ssh_host_key': hostValues()['ssh_host_key'],
      'services': [
        {'name': 'forge-web', 'port': 3000, 'opens': 'browser', 'socket': '/run/porelo-forge/web.sock'},
        {'name': 'forge-git', 'port': 3001, 'opens': 'git', 'socket': '/run/porelo-forge/git.sock'},
      ],
    }, hostName: 'orchard');
    HostSession upWith(String name) => HostSession(
      executable: 'porelo-host',
      arguments: ['--host-name', name],
      start: saying([
        const Step('up', StepState.done, address: '203.0.113.7', admin: 'root').toLine(),
        Step('host', StepState.host, host: record).toLine(),
      ]),
    );
    final session = upWith('orchard');
    addTearDown(session.dispose);
    await session.up();
    expect(session.state, HostRunState.done);
    expect(session.preparedHost!.services, PreparedHost.defaultLocalServices);
    expect(session.preparedHost!.hostServices, {
      'forge': {'web_port': 3000, 'git_port': 3001},
    });
    final other = upWith('lemon');
    addTearDown(other.dispose);
    await other.up();
    expect(other.state, isNot(HostRunState.done));
  });

  // Harm: root preparation requests a retired secret stop or resumes an obsolete provisioning path.
  for (final need in ['wireguard', 'forge-certificate', 'drive', 'vault', 'vault-new', '']) {
    test('root preparation refuses the ${need.isEmpty ? 'empty' : need} stop', () async {
      final session = HostSession(
        executable: 'porelo-host',
        arguments: const ['--host-name', 'orchard'],
        start: saying([
          Step(
            'person',
            StepState.waiting,
            needs: [if (need.isNotEmpty) need],
            admin: 'root',
            address: '203.0.113.7',
          ).toLine(),
        ], code: 75),
      );
      addTearDown(session.dispose);
      await session.up();
      expect(session.state, HostRunState.refused);
      expect(session.needs, isEmpty);
      expect(session.preparedHost, isNull);
    });
  }

  // Harm: metadata outside a confirmed up attempt must not make a host ready.
  test('up reads the checked host protocol line after completion without adding a progress step', () async {
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const [],
      start: saying([
        const Step('up', StepState.done, address: '203.0.113.7', admin: 'root').toLine(),
        jsonEncode({'v': 1, 'state': 'host', 'host': hostValues()}),
      ]),
    );
    addTearDown(session.dispose);
    await session.up();
    expect(session.state, HostRunState.done);
    expect(session.preparedHost!.values, hostValues());
    expect(session.steps.map((step) => step.step), ['up']);
  });

  for (final scenario in ['down', 'repeated', 'early', 'later task', 'malformed']) {
    test('the host session refuses $scenario host metadata', () async {
      final host = jsonEncode({'v': 1, 'state': 'host', 'host': hostValues()});
      final done = const Step('up', StepState.done, address: '203.0.113.7').toLine();
      final malformed = hostValues()..remove('address');
      final session = HostSession(
        executable: 'porelo-host',
        arguments: const [],
        start: saying(switch (scenario) {
          'down' => [host],
          'repeated' => [done, host, host],
          'early' => [host, done],
          'later task' => [done, host, const Step('later', StepState.done).toLine()],
          _ => [
            done,
            jsonEncode({'v': 1, 'state': 'host', 'host': malformed}),
          ],
        }),
      );
      addTearDown(session.dispose);
      if (scenario == 'down') {
        await session.down();
      } else {
        await session.up();
      }
      expect(session.state, HostRunState.refused);
      expect(
        session.fix,
        contains(switch (scenario) {
          'down' => 'only from up',
          'repeated' => 'repeated',
          'early' => 'completed up step',
          'later task' => 'last line',
          _ => 'address',
        }),
      );
    });
  }

  test('the steps come in as they are said, each one where it began', () async {
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const <String>['--project', 'demo'],
      start: saying(<String>[
        const Step('rent', StepState.started).toLine(),
        const Step('ssh', StepState.started).toLine(),
        const Step('rent', StepState.done).toLine(),
        const Step('ssh', StepState.done).toLine(),
      ]),
    );

    await session.up();

    expect(session.state, HostRunState.done);
    expect(session.steps.map((s) => '${s.step}:${s.state.name}'), <String>['rent:done', 'ssh:done']);
    expect(kept('arguments'), 'up\n--project\ndemo\n');
  });

  test('75 is the stop, with what the person must give', () async {
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const <String>[],
      start: saying(<String>[
        const Step('person', StepState.waiting, needs: <String>['drive', 'vault-new']).toLine(),
      ], code: 75),
    );

    await session.up();

    expect(session.state, HostRunState.waiting);
    expect(session.needs, <String>['drive', 'vault-new']);
    expect(session.fix, isNull, reason: 'a stop is no refusal');
  });

  // Harm: a secret passes through the interface into provisioning stdin.
  test('every up closes stdin without writing and keeps the stop destination', () async {
    final commands = <List<String>>[];
    final processes = <_RecordingProcess>[];
    const stop = Step(
      'person',
      StepState.waiting,
      needs: ['drive', 'vault-new'],
      address: '203.0.113.7',
      account: 'actual-account',
    );
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const ['--project', 'demo'],
      start: (_, arguments) async {
        commands.add(List.of(arguments));
        final process = _RecordingProcess(
          processes.length < 2 ? stop : const Step('up', StepState.done),
          processes.length < 2 ? Exit.waiting : Exit.done,
        );
        processes.add(process);
        return process;
      },
    );
    addTearDown(session.dispose);
    for (var run = 0; run < 3; run++) {
      await session.up();
      expect(processes.last.bytes, isEmpty, reason: 'up never receives a secret on stdin');
      expect(processes.last.closed, isTrue);
      if (run < 2) {
        expect(session.state, HostRunState.waiting);
        expect(session.address, '203.0.113.7');
        expect(session.account, 'actual-account');
        expect(session.needs, ['drive', 'vault-new']);
      }
    }
    expect(session.state, HostRunState.done);
    expect(commands, List.filled(3, ['up', '--project', 'demo']));
  });

  // Harm: a refusal's own call sent as the user an earlier line of the same attempt named.
  test('a refusal names its user itself, and one that names none leaves none', () async {
    final session = HostSession(
      executable: 'porelo-host',
      arguments: const <String>[],
      start: saying(<String>[
        const Step('person', StepState.waiting, needs: ['vault'], address: '203.0.113.7', admin: 'ubuntu').toLine(),
        const Step('forge', StepState.refused, fix: 'forge-central-token: still to migrate').toLine(),
      ], code: 65),
    );
    await session.up();
    expect(session.fix, startsWith('forge-central-token:'));
    expect(session.admin, isNull);
    expect(session.address, '203.0.113.7', reason: 'the attempt\'s one host');
  });

  test('a refusal keeps the step\'s fix, and an ending with no step keeps the command\'s words', () async {
    final refused = HostSession(
      executable: 'porelo-host',
      arguments: const <String>[],
      start: saying(<String>[
        const Step('vault', StepState.refused, fix: 'the vault was not opened').toLine(),
      ], code: 65),
    );
    await refused.up();
    expect(refused.state, HostRunState.refused);
    expect(refused.fix, 'the vault was not opened');

    final unreachable = HostSession(
      executable: 'porelo-host',
      arguments: const <String>[],
      start: saying(const <String>[], code: 69, words: 'no route to host'),
    );
    await unreachable.up();
    expect(unreachable.state, HostRunState.unreachable);
    expect(unreachable.fix, 'no route to host');
  });

  // Harm: a host command that ends before it read a large identity throws in the window, its own refusal is lost, and
  // the run stays "running" with nothing left to end it.
  test("an input the command did not take leaves its own refusal, and the run ended", () async {
    final process = _BrokenPipeProcess();
    final session = HostSession(executable: 'fake', arguments: const [], start: (_, _) async => process);
    final identity = HostIdentity.read(<String, dynamic>{'host': 'orchard', 'secret': 'x' * 100000});
    final up = session.up(identity: identity);
    process.refuse('porelo-host: the identity is larger than 256 KiB');
    await up;
    expect(session.state, HostRunState.refused);
    expect(session.fix, contains('larger than 256 KiB'));
  });

  test('a command that could not start leaves no run "running"', () async {
    final session = HostSession(
      executable: 'fake',
      arguments: const [],
      start: (_, _) async => throw const ProcessException('fake', [], 'not found'),
    );
    await expectLater(session.up(), throwsA(isA<ProcessException>()));
    expect(session.state, isNot(HostRunState.running));
  });
}

/// A command whose standard input is closed already, as a program that ended before it read it leaves it.
class _BrokenPipeProcess extends Fake implements Process {
  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _exit = Completer<int>();

  void refuse(String words) {
    _err.add(utf8.encode('$words\n'));
    unawaited(_out.close());
    unawaited(_err.close());
    _exit.complete(65);
  }

  @override
  IOSink get stdin => _BrokenSink();
  @override
  Stream<List<int>> get stdout => _out.stream;
  @override
  Stream<List<int>> get stderr => _err.stream;
  @override
  Future<int> get exitCode => _exit.future;
}

class _BrokenSink extends Fake implements IOSink {
  @override
  void add(List<int> data) => throw const SocketException('Broken pipe');
  @override
  Future<void> close() => Future.error(const SocketException('Broken pipe'));
  @override
  Future<void> get done => Future.error(const SocketException('Broken pipe'));
}

class _RecordingProcess extends Fake implements Process {
  _RecordingProcess(Step step, this.code) : output = utf8.encode('${step.toLine()}\n') {
    final input = StreamController<List<int>>();
    input.stream.listen(bytes.addAll, onDone: () => closed = true);
    sink = IOSink(input.sink);
  }
  final int code;
  final List<int> output;
  final bytes = <int>[];
  bool closed = false;
  late final IOSink sink;
  @override
  IOSink get stdin => sink;
  @override
  Stream<List<int>> get stdout => Stream.value(output);
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  Future<int> get exitCode async => code;
}
