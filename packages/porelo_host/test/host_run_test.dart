// Linux only: HostRun protects its state directory with chmod.
@Tags(['linux'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

import 'server_contract_test.dart' show sshKey;

/// A host whose playbook says what [lines] holds, and which keeps every command and input it got.
class ScriptedRemote implements Remote {
  ScriptedRemote(this.lines, {this.playExit = 0, this.uid = '1007', this.uidExit = 0});

  final String uid;
  final int uidExit;

  List<String> lines;
  int playExit;
  final commands = <String>[];
  final inputs = <String>[];
  final users = <String>[];
  String status = '{"persons": []}';
  RemoteResult statusResult = const RemoteResult(0, '');
  final purgeResults = <String, RemoteResult>{};
  final purgeOutput = <String, List<String>>{};

  /// Each command run, with what it was given on standard input, in order.
  final runs = <({String command, String input})>[];

  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String line)? onLine,
  }) async {
    commands.add(command);
    users.add(user);
    if (input != null) inputs.add(input);
    runs.add((command: command, input: input ?? ''));
    if (command == 'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host org status --json') {
      const LineSplitter().convert(status).forEach((line) => onLine?.call(line));
      return statusResult;
    }
    if (command.startsWith(
      'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host person purge ',
    )) {
      final login = command.split(' ').last;
      for (final line in purgeOutput[login] ?? const <String>[]) {
        onLine?.call(line);
      }
      return purgeResults[login] ?? const RemoteResult(0, '');
    }
    if (command == 'id -u') {
      onLine?.call(uid);
      return RemoteResult(uidExit, '');
    }
    if (command.contains('ansible-playbook')) {
      lines.forEach(onLine!);
      return RemoteResult(playExit, '');
    }
    return const RemoteResult(0, '');
  }

  @override
  Future<RemoteResult> copy(String host, String user, String from, String to) async {
    commands.add('copy $from $to');
    users.add(user);
    return const RemoteResult(0, '');
  }
}

void main() {
  late Directory scratch;
  late ScriptedRemote remote;
  late List<Step> steps;
  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('host-run-');
    remote = ScriptedRemote([]);
    steps = [];
  });
  tearDown(() => scratch.delete(recursive: true));
  const server = GivenServer(address: '192.0.2.7', hostKey: sshKey);
  HostRun runner([Remote? transport]) => HostRun(
    server: server,
    remote: transport ?? remote,
    emit: steps.add,
    environment: {'XDG_STATE_HOME': scratch.path, 'LOCALAPPDATA': scratch.path},
  );
  const plan = HostPlan(hostName: 'orchard', publicKey: sshKey);
  Future<int> up(Remote transport) async {
    final collection = await File('${scratch.path}/collection.tar.gz').writeAsBytes([1, 2, 3]);
    return runner(transport).up(
      HostPlan(
        hostName: 'orchard',
        publicKey: sshKey,
        collection: collection.path,
        collectionSha256: sha256.convert([1, 2, 3]).toString(),
      ),
    );
  }

  group('a server without an organization', () {
    Future<int> own({LocalPerson person = const LocalPerson(login: 'rowan', uid: 1000), String? machineFile}) async {
      final collection = await File('${scratch.path}/collection.tar.gz').writeAsBytes([1, 2, 3]);
      return runner().up(
        HostPlan(
          hostName: 'build',
          publicKey: sshKey,
          collection: collection.path,
          collectionSha256: sha256.convert([1, 2, 3]).toString(),
          person: person,
          machineFile: machineFile,
          preparationSettings: const HostPreparationSettings(people: 3, features: ['filter']),
        ),
      );
    }

    // Harm: set up as an organization's server, it is refused, or its people's memory is not shared.
    test('is set up for its first person and the number of people, and ends without a host record', () async {
      expect(await own(), Exit.done);
      final inventory = remote.runs.singleWhere((run) => run.command.endsWith('/inventory.yml')).input;
      final variables = ((jsonDecode(inventory) as Map)['all'] as Map)['vars'] as Map;
      expect(variables['porelo_host_installation'], 'local');
      expect(variables['porelo_host_person'], 'rowan');
      expect(variables['porelo_host_people'], 3);
      expect(variables, isNot(contains('porelo_host_name')), reason: 'the play refuses a name there');
      expect(steps.last.state, StepState.done);
    });

    test('a person that is no login, or an organization beside them, reaches nothing', () async {
      expect(await own(person: const LocalPerson(login: 'rowan x', uid: 1000)), Exit.refused);
      expect(await own(person: const LocalPerson(login: 'root', uid: 0)), Exit.refused);
      expect(await own(machineFile: '${scratch.path}/machine.yml'), Exit.refused);
      expect(remote.commands, isEmpty);
    });
  });

  // Harm: teardown must remove only explicitly confirmed accounts before the play takes Porelo off their server.
  test('only named logins are purged as root before the down play', () async {
    remote.status = jsonEncode({
      'persons': [membership('unseen', admin: true)],
    });
    final run = HostRun(
      server: server,
      remote: remote,
      emit: steps.add,
      environment: {'XDG_STATE_HOME': scratch.path},
      trust: (address, key) async {
        expect((address, key), ('192.0.2.7', sshKey));
        expect(remote.commands, isEmpty);
        remote.commands.add('trust');
      },
    );
    expect(await run.down(plan, purge: ['alice', 'bob', 'alice']), Exit.done);
    final purges = remote.commands
        .where(
          (command) => command.startsWith(
            'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host person purge ',
          ),
        )
        .toList();
    expect(purges, [
      'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host person purge alice',
      'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host person purge bob',
    ]);
    expect(remote.commands.first, 'trust');
    expect(
      remote.commands.indexOf(purges.last),
      lessThan(remote.commands.indexWhere((command) => command.contains('ansible-playbook'))),
    );
    expect(remote.users.toSet(), {'root'});
    expect(remote.commands.any((command) => command.contains('unseen')), isFalse);
  });

  // Harm: a partial purge must not continue deleting accounts or take down the only copy of their data.
  for (final failure in ['stderr', 'stdout', 'ssh']) {
    // Harm: discarding a purge refusal's diagnostics hides why deleting an account could not complete.
    test('a failed purge on $failure keeps its explanation and stops teardown', () async {
      remote.purgeResults['alice'] = RemoteResult(
        failure == 'ssh' ? 255 : 65,
        failure == 'stdout' ? '' : 'alice still has an unreviewed task',
      );
      if (failure == 'stdout') remote.purgeOutput['alice'] = ['alice still has an unreviewed task'];
      expect(await runner().down(plan, purge: ['alice', 'bob']), failure == 'ssh' ? Exit.unreachable : Exit.refused);
      expect(remote.commands, [
        'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host person purge alice',
      ]);
      expect(steps.last.state, StepState.refused);
      expect(steps.last.words, contains('alice'));
      expect(steps.last.words, contains('unreviewed task'));
    });
  }

  // Harm: an unconnected server's holders must be read over its pinned key without changing it.
  test('memberships are read as root over the given pin without any teardown', () async {
    remote.status = jsonEncode({
      'persons': [
        membership('alice', admin: true),
        membership(
          'bob',
          projects: [
            {'project': 'garden', 'role': 'member'},
          ],
        ),
        membership('retired', state: 'purged'),
      ],
    });
    final pins = <(String, String)>[];
    final run = HostRun(
      server: server,
      remote: remote,
      emit: steps.add,
      trust: (address, key) async {
        expect(remote.commands, isEmpty);
        pins.add((address, key));
      },
    );
    expect(await run.memberships(const HostPlan(hostName: 'orchard', publicKey: '')), Exit.done);
    expect(pins, [('192.0.2.7', sshKey)]);
    expect(remote.users, ['root']);
    expect(remote.commands, [
      'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host org status --json',
    ]);
    final status = Step.fromLine(steps.last.toLine())!;
    expect((status.step, status.state), ('org-status', StepState.done));
    final holders = HostMembership.readStatus(status.words!);
    expect(holders.map((holder) => holder.login), ['alice', 'bob']);
    expect(holders.last.projects.single, (project: 'garden', role: 'member'));
  });

  // Harm: locked, pending or purged accounts that still hold memberships must not escape the loss confirmation.
  test('membership holders are selected by their holdings in every known state', () {
    const states = ['active', 'locked', 'pending', 'purged', 'named'];
    final holders = HostMembership.readStatus(
      jsonEncode({
        'persons': [
          for (final state in states) ...[
            membership('$state-admin', state: state, admin: true),
            membership(
              '$state-member',
              state: state,
              projects: [
                {'project': 'garden', 'role': 'member'},
              ],
            ),
            membership('$state-empty', state: state),
          ],
        ],
      }),
    );
    expect(holders.map((holder) => holder.login), [
      for (final state in states) ...['$state-admin', '$state-member'],
    ]);
  });

  // Harm: an unreadable membership registry must keep its explanation instead of appearing empty.
  test('a refused status retains a reason written on standard output', () async {
    remote.statusResult = const RemoteResult(65, '');
    remote.status = 'alice cannot read the membership registry';
    expect(await runner().memberships(plan), Exit.refused);
    expect(steps.last.words, contains('alice'));
    expect(steps.last.words, contains('registry'));
  });

  // Harm: malformed or incomplete status must never authorize teardown as if no memberships existed.
  final malformed = <Object?>[
    null,
    [],
    {},
    {'persons': null},
    {'persons': <String, Object?>{}},
    {
      'persons': [null],
    },
    {
      'persons': [
        {'login': 'alice'},
      ],
    },
    for (final field in ['login', 'state', 'host_admin', 'projects'])
      {
        'persons': [
          {...membership('alice'), field: null},
        ],
      },
    {
      'persons': [
        {...membership('alice'), 'state': 'unknown'},
      ],
    },
    {
      'persons': [
        {...membership('alice'), 'host_admin': 'false'},
      ],
    },
    {
      'persons': [
        membership('alice', projects: [null]),
      ],
    },
    {
      'persons': [
        membership(
          'alice',
          projects: [
            {'project': 'garden'},
          ],
        ),
      ],
    },
    {
      'persons': [
        membership(
          'alice',
          projects: [
            {'project': '', 'role': 'member'},
          ],
        ),
      ],
    },
    {
      'persons': [
        membership(
          'alice',
          projects: [
            {'project': 'garden', 'role': 1},
          ],
        ),
      ],
    },
    {
      'persons': [
        {...membership('alice'), 'purge_on': 1},
      ],
    },
    {
      'persons': [membership('alice'), membership('alice', admin: true)],
    },
    {
      'persons': [membership('alice;id', admin: true)],
    },
    {
      'persons': [membership('alice', admin: true), <String, Object?>{}],
    },
  ];
  for (var i = 0; i < malformed.length + 1; i++) {
    test('malformed membership status $i refuses without changing the server', () async {
      remote.status = i == malformed.length ? 'not JSON' : jsonEncode(malformed[i]);
      expect(await runner().memberships(plan), Exit.refused);
      expect(steps.last.state, StepState.refused);
      expect(steps.where((step) => step.step == 'org-status' && step.state == StepState.done), isEmpty);
      expect(remote.commands, [
        'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host org status --json',
      ]);
    });
  }

  // Harm: a machine out of reach, or one refusing root, must not read as one without holders.
  for (final failure in ['ssh', 'root']) {
    test('membership read refuses safely for $failure', () async {
      remote.statusResult = RemoteResult(failure == 'ssh' ? 255 : 1, 'Permission denied');
      expect(await runner().memberships(plan), failure == 'ssh' ? Exit.unreachable : Exit.refused);
      expect(steps.last.state, StepState.refused);
      expect(steps.where((step) => step.state == StepState.done), isEmpty);
    });
  }

  // Harm: a host whose setup stopped before installing porelo-host is refused with env's last line as its reason,
  // which on uutils env names an option fault, and nothing says porelo-host is missing.
  test('a membership read of a host without porelo-host says it is not installed there', () async {
    remote.statusResult = const RemoteResult(
      127,
      "env: '/usr/sbin/porelo-host': No such file or directory\nenv: use -[v]S to pass options in shebang lines\n",
    );
    final run = HostRun(server: server, remote: remote, emit: steps.add, trust: (_, _) async {});
    expect(await run.memberships(plan), Exit.refused);
    expect(steps.last.state, StepState.refused);
    expect(steps.last.fix, contains('porelo-host is not installed on 192.0.2.7'));
    expect(steps.where((step) => '${step.words}'.contains('-[v]S')), isEmpty);
  });

  // Harm: retrying a refused root login can lock out the administrator.
  test('a refused login is not tried again', () async {
    final transport = _LoginRefusal();
    expect(await up(transport), Exit.unreachable);
    expect(transport.logins, 1);
    expect(steps.last.words, 'Permission denied (publickey).');
  });

  group('a login that answers and exits non-zero', () {
    // Harm: the foo test's refusal, with an empty reason and "could not be reached" for a host that answered.
    test('a cloud image closing root names the command to run, and what it said', () async {
      final transport = _Answering(142, 'Please login as the user "ubuntu" rather than the user "root".');
      await up(transport);
      final last = steps.last;
      expect(last.step, 'ssh');
      expect(last.state, StepState.refused);
      expect(last.fix, contains(rootStillClosed));
      expect(last.fix, isNot(contains('could not be reached')));
      expect(last.words, contains('rather than the user "root"'));
      expect(last.words, contains('142'));
    });

    test('any other answer keeps its words and its code, and does not say unreachable', () async {
      await up(_Answering(1, 'Something on the login said no.'));
      expect(steps.last.fix, isNot(contains('could not be reached')));
      expect(steps.last.words, contains('Something on the login said no.'));
      expect(steps.last.words, contains('exit code 1'));
    });

    test('no reason is ever empty', () async {
      await up(_Answering(1, ''));
      expect(steps.last.fix, isNotEmpty);
      expect(steps.last.words, contains('exit code 1'));
    });
  });

  // Harm: what a person must be told after a success stops at the first reader, which skips a state it does not know.
  test('a note from the play goes out as a note, and ends nothing', () async {
    final said = ScriptedRemote([
      jsonEncode({'v': 1, 'play': 'down', 'task': 'a task', 'state': 'ok', 'msg': ''}),
      jsonEncode({'v': 1, 'state': 'note', 'msg': 'The firewall stays on.'}),
    ]);
    final run = HostRun(
      server: server,
      remote: said,
      emit: steps.add,
      environment: {'XDG_STATE_HOME': scratch.path},
      trust: (_, _) async {},
    );
    expect(await run.down(plan), Exit.done);
    final notes = steps.where((step) => step.state == StepState.note).toList();
    expect(notes.single.words, 'The firewall stays on.');
    expect(Step.fromLine(notes.single.toLine())?.state, StepState.note);
  });

  // Harm: whoever shows the run names a step the machine left out as one it did.
  test('a step the machine skipped is told apart from one it did', () async {
    final said = ScriptedRemote([
      jsonEncode({'v': 1, 'play': 'down', 'task': 'one', 'state': 'ok', 'msg': ''}),
      jsonEncode({'v': 1, 'play': 'down', 'task': 'two', 'state': 'skipped', 'msg': ''}),
    ]);
    final run = HostRun(
      server: server,
      remote: said,
      emit: steps.add,
      environment: {'XDG_STATE_HOME': scratch.path},
      trust: (_, _) async {},
    );
    expect(await run.down(plan), Exit.done);
    final ended = {for (final step in steps.where((step) => step.state == StepState.done)) step.step: step.skipped};
    expect((ended['one'], ended['two']), (false, true));
  });

  // Harm: the last thing a machine says, as it stays with a person after a failed play, never arrives.
  test('a note after a failed task still goes out', () async {
    final said = ScriptedRemote([
      jsonEncode({'v': 1, 'play': 'down', 'task': 'a task', 'state': 'failed', 'msg': 'it failed'}),
      jsonEncode({'v': 1, 'state': 'note', 'msg': 'The firewall stays on.'}),
      'not a line of the collection',
      jsonEncode({'v': 1, 'state': 'waiting', 'needs': 3}),
    ], playExit: 2);
    final run = HostRun(
      server: server,
      remote: said,
      emit: steps.add,
      environment: {'XDG_STATE_HOME': scratch.path},
      trust: (_, _) async {},
    );
    expect(await run.down(plan), Exit.refused);
    expect(steps.where((step) => step.state == StepState.note).single.words, 'The firewall stays on.');
    expect(steps.where((step) => step.state == StepState.refused).first.fix, 'it failed');
  });

  // Harm: a machine whose teardown failed reads as free of Porelo, and its work is taken for saved.
  test('a down play that fails never says that Porelo is off', () async {
    remote.playExit = 65;
    expect(await runner().down(plan), Exit.refused);
    expect((steps.last.step, steps.last.state), ('take-off', StepState.refused));
    expect(steps.where((step) => step.step == 'take-off' && step.state == StepState.done), isEmpty);
  });

  // Harm: a machine can never be left because a take-down asks for a key only its setup needed.
  test('a teardown needs no public key, and confirms itself last', () async {
    expect(await runner().down(const HostPlan(hostName: 'orchard', publicKey: '')), Exit.done);
    expect((steps.last.step, steps.last.state, steps.last.address), ('take-off', StepState.done, '192.0.2.7'));
  });

  // Harm: a person reads ssh's own line, with nothing saying that an install changes the key or what next.
  test('a refused key says what happened and what to do, with ssh\'s line below', () async {
    await up(_WrongKey());
    final said = steps.lastWhere((step) => step.state == StepState.refused);
    expect(said.fix, startsWith(hostKeyNotFiled));
    expect(said.fix, contains('changed nothing'));
    expect(said.words, contains('Host key verification failed'));
  });
}

Map<String, Object?> membership(
  String login, {
  bool admin = false,
  String state = 'active',
  List<Object?> projects = const [],
}) => {'login': login, 'state': state, 'host_admin': admin, 'projects': projects};

class _WrongKey extends ScriptedRemote {
  _WrongKey() : super([]);
  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String)? onLine,
  }) async => const RemoteResult(255, 'Host key verification failed');
}

class _LoginRefusal extends ScriptedRemote {
  _LoginRefusal() : super([]);
  int logins = 0;
  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String)? onLine,
  }) async {
    if (command == 'true' && ++logins == 1) return const RemoteResult(255, 'Permission denied (publickey).');
    return super.run(host, user, command, input: input, onLine: onLine);
  }
}

/// A login that succeeds and then exits [code], saying [said] on standard output.
class _Answering implements Remote {
  _Answering(this.code, this.said);

  final int code;
  final String said;

  /// How often the login was tried.
  int logins = 0;

  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String line)? onLine,
  }) async {
    logins++;
    if (said.isNotEmpty) onLine?.call(said);
    return RemoteResult(code, '');
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
