import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/emergency_stop.dart';

import '../features/support/world.dart';

/// A machine that answers what stopping would do only when told to.
class _Slow extends FakeBackend {
  _Slow() : super(const <Task>[]);

  final Completer<void> answer = Completer<void>();

  @override
  Future<Panicked> panic({bool? dryRun}) async {
    await answer.future;
    return super.panic(dryRun: dryRun);
  }
}

/// A machine whose preview and stop each answer as told: a failure thrown, or the fake's own answer.
class _Told extends FakeBackend {
  _Told({this.preview, this.stopFailure}) : super(const <Task>[]);

  Object? preview;
  Object? stopFailure;
  int stopsAsked = 0;

  @override
  Future<Panicked> panic({bool? dryRun}) async {
    if (dryRun != true) stopsAsked++;
    final failure = dryRun == true ? preview : stopFailure;
    if (failure != null) throw failure;
    return super.panic(dryRun: dryRun);
  }
}

void main() {
  // Harm: a person who needs the stop cannot press it, because the machine could not say what it would stop.
  for (final (label, failure) in <(String, Object)>[
    ('refused', const VarlinkException('org.fuin.porelo.Tasks1.Busy')),
    ('lost contact', const VarlinkDisconnected('the tunnel went away')),
  ]) {
    test('a preview that $label leaves the stop open, and says nothing was asked to stop', () async {
      final stop = EmergencyStop();
      addTearDown(stop.dispose);
      await stop.consider(_Told(preview: failure));
      expect(stop.canStop, isTrue);
      expect(stop.previewFailed, isTrue);
      expect(stop.problem, isNot(contains('Nothing was stopped')));
    });
  }

  // Harm: a stop that failed once can never be tried again from the dialog.
  test('a stop that failed leaves it open again, and a later stop goes through', () async {
    final machine = _Told(stopFailure: const VarlinkDisconnected('the tunnel went away'));
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.consider(machine);
    await stop.stopEverything(machine);
    expect(stop.canStop, isTrue);
    expect(stop.done, isNull);
    machine.stopFailure = null;
    await stop.stopEverything(machine);
    expect(stop.done, isNotNull);
    expect(stop.canStop, isFalse);
    expect(machine.stopsAsked, 2);
  });

  // Harm: a button offered that can do nothing at the one moment somebody needs it.
  test('a machine without the call offers no stop', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.consider(_Told(preview: const FeatureNotSupported('Panic')));
    expect(stop.canStop, isFalse);
    expect(stop.problem, isNotNull);
  });

  // Harm: a late preview wipes the stop's answer, and the person reads that nothing was stopped.
  test("a preview's answer that comes after the stop's own changes nothing", () async {
    final slow = _Slow();
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    final previewing = stop.consider(slow);
    await stop.stopEverything(FakeBackend(const <Task>[]));
    final done = stop.done;
    expect(done, isNotNull);
    slow.answer.complete();
    await previewing;
    expect(stop.done, same(done));
    expect(stop.preview, isNull);
  });

  test('a dialog put away before the machine answered hears nothing afterwards', () async {
    // "Leave it" on a slow machine disposes the model while its question is still out.
    final machine = _Slow();
    final stop = EmergencyStop();
    final asking = stop.consider(machine);

    stop.dispose();
    machine.answer.complete();

    await expectLater(asking, completes);
  });

  // Harm: one machine without the call hides the stop on the next machine the same dialog is opened for.
  test('a machine without the call does not keep the stop from another machine', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.consider(_Told(preview: const FeatureNotSupported('Panic')));
    stop.letItBe();
    await stop.consider(FakeBackend(const <Task>[]));
    expect(stop.canStop, isTrue);
  });

  // Harm: a late preview ends the wait of a stop still out, and a second press sends a second stop.
  test('a preview that ends while the stop is out keeps the stop waiting', () async {
    final preview = _Slow();
    final slowStop = _Slow();
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    final previewing = stop.consider(preview);
    final stopping = stop.stopEverything(slowStop);
    preview.answer.complete();
    await previewing;
    expect(stop.busy, isTrue);
    expect(stop.canStop, isFalse);
    slowStop.answer.complete();
    await stopping;
    expect(stop.done, isNotNull);
  });

  // Harm: a late preview's failure is read as the stop's, and the person believes nothing was stopped.
  test("a preview's failure after the stop answered changes nothing", () async {
    final failing = _SlowFailure();
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    final previewing = stop.consider(failing);
    await stop.stopEverything(FakeBackend(const <Task>[]));
    failing.answer.complete();
    await previewing;
    expect(stop.problem, isNull);
    expect(stop.done, isNotNull);
  });

  // Harm: a slow preview of the machine left behind is shown as the next machine's.
  test("a preview of a machine put away is not the next machine's", () async {
    final slow = _Slow();
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    final previewing = stop.consider(slow);
    stop.letItBe();
    slow.answer.complete();
    await previewing;
    expect(stop.preview, isNull);
  });
}

/// A machine whose preview fails with lost contact only when told to.
class _SlowFailure extends FakeBackend {
  _SlowFailure() : super(const <Task>[]);

  final Completer<void> answer = Completer<void>();

  @override
  Future<Panicked> panic({bool? dryRun}) async {
    await answer.future;
    throw const VarlinkDisconnected('the tunnel went away');
  }
}
