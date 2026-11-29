import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_give_up.dart';
import 'package:porelo_frontend/src/app/host_access.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart' show FakeBackend;
import '../support/host_process.dart';
import '../support/host_organization.dart';
import '../support/signed_host.dart';

const _rental = HostUpRecord(
  scalewayProject: 'provider',
  host: 'lane',
  hostName: 'orchard',
  publicKey: '/keys/person.pub',
);
const _kept = HostUpRecord(hostName: 'orchard', host: 'lane', givenAddress: '203.0.113.7', givenHostKey: hostKey);
const _first = Machine(name: 'first', socketPath: '/unused-first', kind: 'host', hostProject: 'lane');
const _second = Machine(name: 'second', socketPath: '/unused-second', kind: 'host', hostProject: 'lane');
const _other = Machine(name: 'other', socketPath: '/unused-other', kind: 'host', hostProject: 'other');

void main() {
  late List<String> calls;
  late _Settings settings;
  late _Machines machines;
  late HostProcess process;
  late bool there;
  late List<String> arguments;
  late HostGiveBackAnswer? shown;

  setUp(() async {
    calls = [];
    there = true;
    shown = null;
    settings = _Settings(calls);
    await settings.rememberHostUp('lane', _rental);
    machines = _Machines(settings, calls);
    await machines.add(_first);
    await machines.add(_second);
    await machines.add(_other);
    process = HostProcess();
    addTearDown(() {
      machines.dispose();
      machines.tunnels.dispose();
      settings.dispose();
    });
  });

  Future<HostGiveBackAnswer> give({
    HostUpRecord record = _rental,
    HostRuns? owner,
    HostAccess? access,
    Future<void>? holdReads,
    bool leaveWhenAnswered = false,
    bool recordConfirmed = false,
    bool anyway = false,
    List<host.HostMembership> holders = const [],
    Future<String?> Function(String)? remove,
    Duration? limit,
    bool startFails = false,
  }) async {
    if (record != _rental) await settings.rememberHostUp('lane', record);
    return HostGiveBack(clock: () => DateTime.utc(2030)).giveBack(
      project: 'lane',
      record: record,
      machines: machines,
      settings: settings,
      owner: owner,
      access: access,
      stillThere: () => there,
      showSession: (value) {
        calls.add('session');
        addTearDown(value.dispose);
      },
      start: (_, args) async {
        calls.add('down');
        arguments = args;
        if (startFails) throw StateError('cannot start');
        return process;
      },
      answered: (answer) {
        calls.add('answered');
        shown = answer;
        if (leaveWhenAnswered) there = false;
      },
      onConfirmed: recordConfirmed ? () => calls.add('confirmed') : null,
      readHolders: () async {
        calls.add('holders');
        await holdReads;
      },
      readCentral: () async {
        calls.add('central');
        await holdReads;
      },
      removeFromOrganization: remove,
      removalLimit: limit,
      anyway: anyway,
      holders: holders,
    );
  }

  void end({bool confirmed = true, int? code, String? words}) {
    if (words != null) process.words(words);
    process.line(host.Step('give-back', confirmed ? host.StepState.done : host.StepState.refused));
    process.end(code ?? (confirmed ? 0 : 65));
  }

  // Harm: a returned host stays listed, or one of its machines is left behind while another host is forgotten.
  test('confirmed down forgets recovery, removes the host, then forgets each matching machine', () async {
    final running = give(
      remove: (name) async {
        calls.add('remove $name');
        return null;
      },
    );
    end();
    final answer = await running;
    expect(calls, ['session', 'down', 'recovery', 'remove orchard', 'forget first', 'forget second', 'answered']);
    expect(arguments, ['down', ..._rental.giveBackArguments('lane')]);
    expect(settings.hostUp('lane'), isNull);
    expect(machines.all, contains(_other));
    expect(machines.all, isNot(contains(anyOf(_first, _second))));
    expect((answer.confirmed, answer.givenBack, answer.rental, answer.problem), (true, true, true, null));
    expect(shown?.givenBack, isTrue);
  });

  // Harm: an owner's retained recovery and left-behind warning outlive a successful organization removal.
  test('the owner confirms down and clears its left-behind warning after removal', () async {
    final owner = _Runs(machines, calls);
    addTearDown(owner.dispose);
    final running = give(
      owner: owner,
      remove: (name) async {
        calls.add('remove $name');
        return null;
      },
    );
    end();
    final answer = await running;
    expect(calls, [
      'session',
      'down',
      'confirm',
      'recovery',
      'remove orchard',
      'left cleared',
      'forget first',
      'forget second',
      'answered',
    ]);
    expect((answer.confirmed, answer.givenBack, answer.problem), (true, true, null));
    expect(settings.hostUp('lane'), isNull);
  });

  // Harm: a stale organization entry is hidden without removal, or remains warned about after successful removal.
  for (final remove in [false, true]) {
    test('a left-behind card is ${remove ? 'cleared after removal' : 'reported without removal'}', () async {
      final access = _Access(calls);
      addTearDown(access.dispose);
      final running = give(
        access: access,
        remove: remove
            ? (name) async {
                calls.add('remove $name');
                return null;
              }
            : null,
      );
      end();
      final answer = await running;
      expect(calls, [
        'session',
        'down',
        'left lane',
        'recovery',
        if (remove) 'remove orchard',
        'forget first',
        'forget second',
        'answered',
      ]);
      expect((answer.confirmed, answer.givenBack), (true, true));
      expect(answer.problem, remove ? isNull : contains('organization still names lane'));
      expect(settings.hostUp('lane'), isNull);
    });
  }

  // Harm: a failed owner confirmation is mistaken for an unconfirmed provider return.
  test('an owner confirmation save failure keeps billing ended and reports cleanup failure', () async {
    final owner = _Runs(machines, calls);
    addTearDown(owner.dispose);
    settings.refuses = true;
    final running = give(owner: owner);
    end();
    final answer = await running;
    expect(calls, ['session', 'down', 'confirm', 'recovery', 'answered']);
    expect((answer.confirmed, answer.givenBack), (true, false));
    expect(answer.problem, contains('Billing has ended'));
    expect(settings.hostUp('lane'), _rental);
    expect(machines.all, containsAll([_first, _second]));
  });

  // Harm: stalled safety reads trap Close after down already failed.
  test('a failed down answers before either safety read completes', () async {
    final held = Completer<void>();
    final running = give(holdReads: held.future);
    end(confirmed: false);
    final answer = await running;
    expect(calls, ['session', 'down', 'answered', 'holders', 'central']);
    expect((answer.confirmed, answer.givenBack), (false, false));
    expect(shown?.problem, answer.problem);
    held.complete();
  });

  // Harm: a window closed as its answer is shown still starts the safety reads.
  test('leaving in the answer starts no read', () async {
    final running = give(leaveWhenAnswered: true);
    end(confirmed: false);
    final answer = await running;
    expect(calls, ['session', 'down', 'answered']);
    expect((answer.confirmed, answer.givenBack), (false, false));
    expect(settings.hostUp('lane'), _rental);
  });

  // Harm: the window shows a rental as still billed after the provider confirmed its return.
  test('a confirmed down is told before its record is forgotten, a refused one never', () async {
    for (final confirmed in [true, false]) {
      calls.clear();
      process = HostProcess();
      final running = give(recordConfirmed: true);
      end(confirmed: confirmed);
      await running;
      expect(
        calls,
        confirmed
            ? ['session', 'down', 'confirmed', 'recovery', 'forget first', 'forget second', 'answered']
            : ['session', 'down', 'answered', 'holders', 'central'],
      );
    }
  });

  // Harm: a refused down discards recovery or removes a machine still billed, or leaves stale holders authorizing purge.
  for (final (name, confirmed, code, words) in [
    ('refused', false, 65, null),
    ('failed after confirmation line', true, 65, null),
    ('wrong admin key', false, 255, 'Permission denied (publickey).'),
  ]) {
    test('$name keeps recovery and machines, and starts both reads after the answer', () async {
      final running = give(
        remove: (_) async {
          calls.add('remove');
          return null;
        },
      );
      end(confirmed: confirmed, code: code, words: words);
      final answer = await running;
      expect(calls, ['session', 'down', 'answered', 'holders', 'central']);
      expect((answer.confirmed, answer.givenBack), (false, false));
      expect(answer.problem, contains(words == null ? 'stays billed' : 'not a key'));
      expect(settings.hostUp('lane'), _rental);
      expect(machines.all, containsAll([_first, _second, _other]));
    });
  }

  // Harm: an exit code alone is taken for a confirmed return.
  test('exit zero without confirmation keeps all recovery', () async {
    final running = give();
    process.end(0);
    final answer = await running;
    expect(calls, ['session', 'down', 'answered', 'holders', 'central']);
    expect((answer.confirmed, answer.givenBack), (false, false));
    expect(settings.hostUp('lane'), _rental);
    expect(machines.all, containsAll([_first, _second]));
  });

  // Harm: a command that cannot start loses the recovery record or skips the fresh safety reads.
  test('a start exception retains recovery and reads again', () async {
    final answer = await give(startFails: true);
    expect(calls, ['session', 'down', 'answered', 'holders', 'central']);
    expect((answer.confirmed, answer.givenBack), (false, false));
    expect(settings.hostUp('lane'), _rental);
    process.end(1);
  });

  // Harm: an uncertain removal is hidden, or a slow one holds Close indefinitely.
  for (final failure in ['refused', 'exception', 'timeout']) {
    test('removal $failure is reported while all local machines are forgotten', () async {
      final later = Completer<String?>();
      final running = give(
        limit: const Duration(milliseconds: 1),
        remove: (name) {
          calls.add('remove $name');
          if (failure == 'exception') throw Exception('forge unavailable');
          return failure == 'timeout' ? later.future : Future.value('forge refused');
        },
      );
      end();
      final answer = await running;
      expect(calls, ['session', 'down', 'recovery', 'remove orchard', 'forget first', 'forget second', 'answered']);
      expect((answer.confirmed, answer.givenBack), (true, true));
      expect(answer.problem, contains("stays on the organization's list"));
      expect(answer.problem, contains(failure == 'timeout' ? 'may still go through' : 'forge'));
      expect(machines.all, isNot(contains(_first)));
      expect(machines.all, isNot(contains(_second)));
      later.complete(null);
      await Future<void>.value();
      expect(shown?.problem, answer.problem);
      expect(calls.where((call) => call.startsWith('remove')), ['remove orchard']);
    });
  }

  // Harm: a cleanup error is shown as billing continuing or as a machine forgotten when it remains.
  for (final rental in [true, false]) {
    for (final failure in ['recovery', 'first', 'second']) {
      test('$failure cleanup failure preserves confirmed ${rental ? 'return' : 'take-off'}', () async {
        settings.refuses = failure == 'recovery';
        machines.refuses = failure;
        final running = give(record: rental ? _rental : _kept);
        end();
        final answer = await running;
        expect(calls, [
          'session',
          'down',
          'recovery',
          if (failure != 'recovery') 'forget first',
          if (failure == 'second') 'forget second',
          'answered',
        ]);
        expect((answer.confirmed, answer.givenBack, answer.rental), (true, false, rental));
        expect(answer.problem, contains(rental ? 'Billing has ended' : 'Porelo was taken off'));
        expect(machines.all, contains(_second));
        expect(machines.all.contains(_first), failure != 'second');
      });
    }
  }

  // Harm: a kept machine's failed take-off is confused with a billed rental.
  test('a refused take-off retains the machine and its recovery', () async {
    final running = give(record: _kept);
    end(confirmed: false);
    final answer = await running;
    expect(calls, ['session', 'down', 'answered', 'holders', 'central']);
    expect((answer.confirmed, answer.givenBack, answer.rental), (false, false, false));
    expect(answer.problem, contains('machine and recovery data were kept'));
    expect(settings.hostUp('lane'), _kept);
    expect(machines.all, containsAll([_first, _second]));
  });

  // Harm: a window closed while a confirmed down is cleaned up leaves the host listed and its machines behind.
  for (final step in ['down', 'recovery', 'remove', 'first']) {
    test('leaving at $step still forgets the host and its machines, and shows nothing', () async {
      if (step == 'recovery') settings.afterForget = () => there = false;
      if (step == 'first') machines.afterForget = () => there = false;
      final running = give(
        recordConfirmed: true,
        remove: (_) async {
          calls.add('remove');
          if (step == 'remove') there = false;
          return null;
        },
      );
      if (step == 'down') there = false;
      end();
      final answer = await running;
      expect(calls, [
        'session',
        'down',
        if (step != 'down') 'confirmed',
        'recovery',
        'remove',
        'forget first',
        'forget second',
      ]);
      expect(shown, isNull);
      expect((answer.confirmed, answer.givenBack, answer.problem), (true, true, null));
      expect(settings.hostUp('lane'), isNull);
      expect(machines.all, isNot(contains(anyOf(_first, _second))));
    });
  }

  // Harm: a window closed while a refused down runs starts the safety reads on a page that is gone.
  test('leaving during a refused down shows nothing and reads nothing', () async {
    final running = give();
    there = false;
    end(confirmed: false);
    final answer = await running;
    expect(calls, ['session', 'down']);
    expect(shown, isNull);
    expect((answer.confirmed, answer.givenBack), (false, false));
    expect(settings.hostUp('lane'), _rental);
    expect(machines.all, containsAll([_first, _second]));
  });

  // Harm: forcing a return silently purges holders, or an ordinary return purges an active holder.
  for (final anyway in [false, true]) {
    test('anyway=$anyway purges only the confirmed eligible holders', () async {
      final holders = host.HostMembership.readStatus(
        jsonEncode({
          'persons': [
            {'login': 'active', 'state': 'active', 'host_admin': true, 'projects': <Object>[]},
            {
              'login': 'locked',
              'state': 'locked',
              'host_admin': false,
              'projects': <Object>[],
              'purge_on': '2000-01-01',
            },
          ],
        }),
      );
      final running = give(anyway: anyway, holders: holders);
      end();
      final answer = await running;
      expect(arguments, [
        'down',
        ..._rental.giveBackArguments('lane'),
        if (anyway) '--give-back-anyway' else ...['--purge', 'locked'],
      ]);
      expect(calls, ['session', 'down', 'recovery', 'forget first', 'forget second', 'answered']);
      expect((answer.confirmed, answer.givenBack), (true, true));
    });
  }
}

class _Settings extends Settings {
  _Settings(this.calls) : super(MemorySettingsStore());
  final List<String> calls;
  bool refuses = false;
  void Function()? afterForget;

  @override
  Future<void> forgetHostUp(String project) async {
    calls.add('recovery');
    if (refuses) throw StateError('cannot save');
    await super.forgetHostUp(project);
    afterForget?.call();
  }
}

class _Machines extends Machines {
  _Machines(super.settings, this.calls) : super(reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
  final List<String> calls;
  String? refuses;
  void Function()? afterForget;

  @override
  Future<void> forget(Machine machine) async {
    calls.add('forget ${machine.name}');
    if (refuses == machine.name) throw StateError('cannot forget');
    await super.forget(machine);
    afterForget?.call();
  }
}

class _Runs extends HostRuns {
  _Runs(super.machines, this.calls);
  final List<String> calls;

  @override
  Future<String?> confirmDown(String project, HostSession session) async {
    calls.add('confirm');
    return super.confirmDown(project, session);
  }

  @override
  void forgetLeftBehind(String project) {
    calls.add('left cleared');
    super.forgetLeftBehind(project);
  }
}

class _Access extends HostAccess {
  _Access(this.calls) : super(source: HostFixture(), identity: () => null, scratch: '/unused');
  final List<String> calls;

  @override
  String? cardLeftBehind(String host) {
    calls.add('left $host');
    return 'The organization still names $host.';
  }
}
