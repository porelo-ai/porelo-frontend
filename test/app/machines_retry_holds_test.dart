import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/client/models.dart' show ServiceInfo;
import 'package:porelo_frontend/src/wire/varlink_exception.dart' show VarlinkDisconnected;

import '../features/support/world.dart' show FakeBackend, FakeTunnels;

/// A machine nobody answers for, counting how often it is tried.
class _Silent extends FakeBackend {
  _Silent() : super(const []);

  var opens = 0;

  @override
  Future<ServiceInfo> open() async {
    opens++;
    throw const VarlinkDisconnected('no answer');
  }
}

void main() {
  late _Silent backend;
  late Machines machines;

  Future<void> aWhile() => Future<void>.delayed(const Duration(milliseconds: 120));

  /// Whether the machine is tried again within a while.
  Future<bool> triedAgain() async {
    final before = backend.opens;
    await aWhile();
    return backend.opens > before;
  }

  setUp(() async {
    backend = _Silent();
    machines = Machines(
      Settings(MemorySettingsStore()),
      reach: (_) => backend,
      tunnels: FakeTunnels(),
      retryAfter: const Duration(milliseconds: 5),
    );
    addTearDown(machines.dispose);
  });

  Future<void> watched() async {
    await machines.add(const Machine(name: 'silent', socketPath: '/tmp/porelo-retry-holds.sock'));
    await aWhile();
  }

  // Harm: a window closed while another runs stops that window's automatic reconnects.
  test(
    'the first of two holds given up leaves the retries running, the last pauses them, a new hold resumes',
    () async {
      final first = machines.holdAutomaticRetries();
      final second = machines.holdAutomaticRetries();
      await watched();
      expect(await triedAgain(), isTrue, reason: 'held: tried again');

      first();
      expect(await triedAgain(), isTrue, reason: 'one hold left: still tried again');

      second();
      await aWhile();
      expect(await triedAgain(), isFalse, reason: 'no hold left: paused');

      final third = machines.holdAutomaticRetries();
      expect(await triedAgain(), isTrue, reason: 'held again: resumed');
      third();
    },
  );

  // Harm: a window that gives up its hold twice takes the hold of another with it.
  test('a hold given up twice counts once', () async {
    final first = machines.holdAutomaticRetries();
    final second = machines.holdAutomaticRetries();
    await watched();
    first();
    first();
    expect(await triedAgain(), isTrue, reason: 'the second hold still stands');
    second();
    await aWhile();
    expect(await triedAgain(), isFalse);
  });

  // Harm: a machine added while no window holds the retries is tried on its own.
  test('a machine added while the retries are paused is not retried until a hold is given', () async {
    machines.holdAutomaticRetries()();
    await watched();
    expect(await triedAgain(), isFalse);
    final hold = machines.holdAutomaticRetries();
    expect(await triedAgain(), isTrue);
    hold();
  });
}
