import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart' show Project;
import 'package:porelo_frontend/src/app/host_page_token.dart';
import 'package:porelo_frontend/src/app/host_progress.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';

import '../support/organization_fixtures.dart';
import '../support/said.dart' as answers;

void main() {
  late _Press press;
  setUp(() => press = _Press());
  tearDown(() => press.connection.dispose());

  // Harm: the machine is asked twice after its token, counting a second root login against it.
  test('a new word heard during giving is read without another ask', () async {
    press.give = () async {
      await press.connection.progress('build');
      return null;
    };
    final answer = await press.run();
    expect(press.calls, ['give', 'progress build', 'giving ended', 'asked', 'read']);
    expect((answer.read, answer.connectionAttempted, answer.words), (HostTokenRead.heard, false, null));
    expect(press.shown, same(press.connection.heardAsSaid('build')));
  });

  // Harm: a read completed by tokenTaken is repeated, or its refusal is overwritten with a passing second ask.
  for (final refused in [false, true]) {
    test('the token step owns its ${refused ? 'refused' : 'successful'} read', () async {
      press.give = () async {
        if (refused) press.connection.refuseNext = const OrganizationRefused('status refused');
        try {
          await press.connection.tokenTaken('build');
        } on OrganizationRefused {
          // The token step's caller leaves its read refusal for the page.
        }
        return null;
      };
      final answer = await press.run();
      expect(press.calls, ['give', 'progress build', 'giving ended', 'asked', if (!refused) 'read']);
      expect(
        (answer.read, answer.connectionAttempted, answer.words),
        (HostTokenRead.tokenTaken, false, refused ? 'status refused' : null),
      );
      expect(press.connection.asked, ['progress build']);
    });
  }

  // Harm: why the token step's own read failed is shown to someone whose Machine Admin role was taken meanwhile.
  test('a token read refusal belongs only to the current Machine Admin', () async {
    press.give = () async {
      press.admin = false;
      press.connection.refuseNext = const OrganizationRefused('status refused');
      try {
        await press.connection.tokenTaken('build');
      } on OrganizationRefused {
        // The page decides whether this refusal is still theirs to read.
      }
      return null;
    };
    final answer = await press.run();
    expect(press.calls, ['give', 'progress build', 'giving ended', 'asked']);
    expect((answer.read, answer.words), (HostTokenRead.tokenTaken, null));
    expect(press.shown, isNull);
  });

  // Harm: a moved machine inherits the token step's refusal for the old address and is never asked anew.
  test('a machine changed during giving is asked instead of using the old token read', () async {
    press.give = () async {
      press.connection.refuseNext = const OrganizationRefused('old machine refused');
      try {
        await press.connection.tokenTaken('build');
      } on OrganizationRefused {
        // The refusal belongs to the previous address.
      }
      press.machine = 'new address';
      return null;
    };
    final answer = await press.run();
    expect(press.calls, ['give', 'progress build', 'giving ended', 'asked', 'read', 'progress build']);
    expect((answer.read, answer.words), (HostTokenRead.asked, null));
    expect(press.shown, same(press.connection.heardAsSaid('build')));
  });

  // Harm: the page treats an old word, or one reconciled with a daemon list, as a fresh answer after the token.
  test('an unchanged word is followed by the page own ask', () async {
    await press.connection.progress('build');
    press.calls.clear();
    final answer = await press.run();
    expect(press.calls, ['give', 'giving ended', 'asked', 'read', 'progress build']);
    expect((answer.read, answer.connectionAttempted, answer.words), (HostTokenRead.asked, false, null));
    expect(press.shown, same(press.connection.heardAsSaid('build')));
  });

  // Harm: a daemon list reconciled into an old word is taken for a new word from the machine after the token.
  test('a reconciled daemon list does not replace the page own ask after giving', () async {
    press.connection.hostProgress = const HostProgress(
      projects: [HostProjectProgress(project: 'demo', state: 'waiting-for-token')],
    );
    await press.connection.progress('build');
    final listedAt = press.connection.heardAsSaid('build')!.heardAt!.add(const Duration(minutes: 1));
    press.connection.listedOn = (_) => (
      projects: [
        Project.from(answers.said(contract.Project.fromJson, const {'name': 'demo', 'hostState': 'carried'})),
      ],
      at: listedAt,
    );
    expect(press.connection.heard('build'), isNot(same(press.connection.heardAsSaid('build'))));
    press.calls.clear();
    final answer = await press.run();
    expect(press.calls, ['give', 'giving ended', 'asked', 'read', 'progress build']);
    expect((answer.read, answer.words), (HostTokenRead.asked, null));
  });

  // Harm: an ask refused after giving reads as a good empty state, or its refusal disappears while connecting.
  for (final connectRefused in [false, true]) {
    test('a failed page read survives connection ${connectRefused ? 'refusal' : 'success'}', () async {
      press.waits = true;
      press.give = () async {
        press.waits = false;
        press.connection.refuseNext = const OrganizationRefused('read refused');
        if (connectRefused) press.connection.refuseNextConnect = const OrganizationRefused('connect refused');
        return null;
      };
      final answer = await press.run();
      expect(press.calls, ['give', 'giving ended', 'asked', 'read', 'progress build', 'act', 'connect build']);
      expect(
        (answer.read, answer.connectionAttempted, answer.words),
        (HostTokenRead.asked, true, connectRefused ? 'connect refused' : 'read refused'),
      );
      expect(press.shown, isNull);
    });
  }

  // Harm: cancelling a token press logs in as root unnecessarily or loses the reason no token was given.
  for (final admin in [false, true]) {
    for (final asked in [false, true]) {
      test('no token with admin=$admin and asked=$asked only reads an unasked connected machine', () async {
        press.admin = admin;
        press.asked = asked;
        press.give = () async => 'no token';
        final answer = await press.run();
        final reads = admin && !asked;
        expect(press.calls, [
          'give',
          'giving ended',
          if (reads) ...['asked', 'read', 'progress build'],
        ]);
        expect(
          (answer.read, answer.connectionAttempted, answer.words),
          (reads ? HostTokenRead.asked : HostTokenRead.none, false, 'no token'),
        );
      });
    }
  }

  // Harm: a token dialog connected and read the host but gave no token, and the page never takes that fresh word.
  test('no token still takes a word heard during the press', () async {
    press.asked = true;
    press.give = () async {
      await press.connection.progress('build');
      return 'no token';
    };
    final answer = await press.run();
    expect(press.calls, ['give', 'progress build', 'giving ended', 'read']);
    expect((answer.read, answer.words), (HostTokenRead.heard, 'no token'));
    expect(press.shown, same(press.connection.heardAsSaid('build')));
  });

  // Harm: a refusal of the read after a cancelled press hides why there was no token.
  test('the giving refusal takes precedence over the page read refusal', () async {
    press.give = () async {
      press.connection.refuseNext = const OrganizationRefused('read refused');
      return 'no token';
    };
    final answer = await press.run();
    expect(press.calls, ['give', 'giving ended', 'asked', 'read', 'progress build']);
    expect((answer.read, answer.words), (HostTokenRead.asked, 'no token'));
    expect(press.shown, isNull);
  });

  // Harm: a cancelled press asks a disconnected machine, or a first token fails to raise the newly possible connection.
  for (final given in [false, true]) {
    test(
      'a disconnected machine is ${given ? 'connected after its first token' : 'left alone without a token'}',
      () async {
        press.connection.hosts.clear();
        press.waits = true;
        press.give = () async {
          press.waits = !given;
          return given ? null : 'no token';
        };
        final answer = await press.run();
        expect(press.calls, [
          'give',
          'giving ended',
          if (given) ...['act', 'connect build'],
        ]);
        expect(
          (answer.read, answer.connectionAttempted, answer.words),
          (HostTokenRead.none, given, given ? null : 'no token'),
        );
        expect(press.shown, isNull);
      },
    );
  }

  // Harm: an absent connections owner is treated as a successful read or asked after it went away.
  test('no connections owner returns the giving refusal without further work', () async {
    press.hasConnections = false;
    press.give = () async => 'no token';
    final answer = await press.run();
    expect(press.calls, ['give', 'giving ended']);
    expect((answer.read, answer.connectionAttempted, answer.words), (HostTokenRead.none, false, 'no token'));
  });

  // Harm: an exceptional token step leaves the page busy forever or starts a read after failure.
  test('an exception frees the giving state and propagates without any read', () async {
    press.give = () async => throw StateError('give failed');
    await expectLater(press.run(), throwsStateError);
    expect(press.calls, ['give', 'giving ended']);
    expect(press.shown, isNull);
  });

  // Harm: a disposed page causes a new read or connection after an awaited step.
  for (final step in ['give', 'read', 'connect']) {
    test('leaving at $step prevents subsequent callbacks and connection work', () async {
      press.waits = true;
      press.give = () async {
        if (step == 'give') press.there = false;
        press.waits = false;
        return null;
      };
      if (step == 'read') press.afterRead = () => press.there = false;
      if (step == 'connect') press.afterAct = () => press.there = false;
      final answer = await press.run();
      expect(press.calls, [
        'give',
        'giving ended',
        if (step != 'give') ...['asked', 'read', 'progress build'],
        if (step == 'connect') ...['act', 'connect build'],
      ]);
      expect(answer.connectionAttempted, step == 'connect');
    });
  }

  // Harm: two overlapping asks shown out of order replace a newer machine or role's answer with an older one.
  test('the read callback can discard a stale read without another ask', () async {
    press.afterRead = () => press.machine = 'moved';
    final answer = await press.run();
    expect(press.calls, ['give', 'giving ended', 'asked', 'read', 'progress build']);
    expect((answer.read, answer.words), (HostTokenRead.asked, null));
    expect(press.shown, isNull);
  });
}

class _Press {
  _Press() {
    connection = _Connections(calls);
  }

  final calls = <String>[];
  late final _Connections connection;
  bool there = true;
  bool admin = true;
  bool asked = false;
  bool waits = false;
  bool hasConnections = true;
  Object? machine = 'original';
  HostProgress? shown;
  Future<String?> Function() give = () async => null;
  void Function()? afterRead;
  void Function()? afterAct;

  Future<HostPageTokenAnswer> run() => const HostPageToken().giveToken(
    host: 'build',
    connections: () => hasConnections ? connection : null,
    stillThere: () => there,
    waitsForToken: () => waits,
    machine: () => machine,
    isAdmin: () => admin,
    askedProgress: () => asked,
    markAsked: () {
      calls.add('asked');
      asked = true;
    },
    give: () async {
      calls.add('give');
      try {
        return await give();
      } finally {
        calls.add('giving ended');
      }
    },
    read: (ask) async {
      calls.add('read');
      final before = machine;
      try {
        final said = await ask();
        afterRead?.call();
        if (there && admin && before == machine) shown = said;
        return null;
      } on OrganizationRefused catch (refused) {
        afterRead?.call();
        return there && admin && before == machine ? refused.words : null;
      }
    },
    act: (action) async {
      calls.add('act');
      try {
        await action();
        afterAct?.call();
        return null;
      } on OrganizationRefused catch (refused) {
        afterAct?.call();
        return refused.words;
      }
    },
  );
}

class _Connections extends FixtureConnections {
  _Connections(this.calls) : super(['build']) {
    clock = () => DateTime.utc(2030);
  }
  final List<String> calls;

  @override
  Future<HostProgress> progress(String host) {
    calls.add('progress $host');
    return super.progress(host);
  }

  @override
  Future<void> connect(String host) {
    calls.add('connect $host');
    return super.connect(host);
  }
}
