import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_care.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/emergency_stop.dart';

import '../features/support/world.dart';
import '../support/said.dart';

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
    ('refused', const DaemonRefusal('Busy')),
    ('lost contact', const Disconnected('the tunnel went away')),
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
    final machine = _Told(stopFailure: const Disconnected('the tunnel went away'));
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

  // Harm: after a stop the person believes work that starts by itself starts again, or does not know how it does.
  test('a stop that set its hold says nothing more starts there and how it runs on', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(FakeBackend(const <Task>[]));
    expect(stop.done?.hold?.kind, 'emergency');
    expect(stop.words, startsWith('Nothing was running.'));
    expect(stop.words, contains('Nothing that runs with nobody attending starts on this machine any more'));
    expect(stop.words, contains('your own unattended starts included'));
    expect(stop.howToRecover.join(' '), contains('Let it run on'));
    // The person's own Start of a piece of work by name, attended, is not held.
    expect(stop.howToRecover.join(' '), contains('start again from its row and attend'));
  });

  // Harm: a machine whose helpers outlived the stop is read as fully stopped.
  test('a stop that left helpers running says how many and that they are killed by hand', () async {
    final machine = FakeBackend(const <Task>[])
      ..nextPanic = const Panicked(
        tasks: <PanickedTask>[],
        surviving: <String>['porelo-x-proxy', 'porelo-y-proxy'],
        previewed: false,
      );
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(machine);
    expect(stop.stoppedAll, isFalse);
    expect(stop.words, contains('2 helpers outlived the stop and have to be killed on the machine by hand.'));
  });

  // Harm: one surviving helper is spoken of as many, or the sentence reads wrong to the person ending it.
  test('a stop that left one helper running names it as one', () async {
    final machine = FakeBackend(const <Task>[])
      ..nextPanic = const Panicked(tasks: <PanickedTask>[], surviving: <String>['porelo-x-proxy'], previewed: false);
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(machine);
    expect(stop.words, contains('1 helper outlived the stop and has to be killed on the machine by hand.'));
  });

  // Harm: a helper the machine names only under its task is left out, and the stop reads as clean.
  test('a helper named only under its task counts as one that outlived the stop', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(
      _Answers({
        'tasks': [
          {
            'name': 'porelo-a',
            'helpers': 2,
            'surviving': ['porelo-a-proxy'],
          },
        ],
        'surviving': <String>[],
        'previewed': false,
      }),
    );
    expect(stop.stoppedAll, isFalse);
    expect(stop.done!.allSurviving, ['porelo-a-proxy']);
    expect(stop.words, contains('1 helper outlived the stop'));
  });

  // Harm: a helper named both under its task and in the whole list is counted twice.
  test('a helper named under its task and in the whole list is counted once', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(
      _Answers({
        'tasks': [
          {
            'name': 'porelo-a',
            'helpers': 2,
            'surviving': ['porelo-a-proxy'],
          },
        ],
        'surviving': ['porelo-a-proxy'],
        'previewed': false,
      }),
    );
    expect(stop.done!.allSurviving, ['porelo-a-proxy']);
    expect(stop.words, contains('1 helper outlived the stop'));
  });

  // Harm: a machine that does not say whether helpers outlived the stop is read as one where none did.
  test('a stop whose answer names no survivors at all is refused whole', () {
    final answer = said(contract.PanicAnswer.fromJson).toJson()..remove('surviving');
    expect(() => contract.PanicAnswer.fromJson(answer), throwsA(isA<contract.BrokenAnswer>()));
  });

  // Harm: a machine that answered the stop as a preview, having stopped nothing, is read as fully stopped.
  test('a stop the machine answered as a preview is never said to have stopped all', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(_Answers({'tasks': <Object>[], 'surviving': <String>[], 'previewed': true}));
    expect(stop.stoppedAll, isFalse);
  });

  // Harm: a clean stop is said to have left something running, and the person goes looking for it.
  test('a stop that left no helper running says nothing of survivors', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(FakeBackend(const <Task>[]));
    expect(stop.stoppedAll, isTrue);
    expect(stop.words, isNot(contains('outlived')));
  });

  // Harm: a preview, which attempted nothing, is read as one where everything stopped cleanly.
  test('a preview is never said to have stopped all', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.consider(FakeBackend(const <Task>[]));
    expect(stop.stoppedAll, isFalse);
    expect(stop.words, isEmpty);
  });

  // Harm: a stop whose hold failed is said to hold, and the person relies on it.
  test('a stop whose hold could not be written says work that starts by itself is not held back', () {
    final words = EmergencyStop.holdWords(
      Panicked.from(
        said(contract.PanicAnswer.fromJson, {
          'tasks': <Object>[],
          'surviving': <Object>[],
          'previewed': false,
          'holdFailed': 'disk full',
        }),
      ),
    );
    expect(words, contains('could not write its hold'));
    expect(words, contains('disk full'));
    // Other holds may still stand: a failed write of this one says nothing of them.
    expect(words, isNot(contains('not held back')));
  });

  // Harm: a stop's answer that names no hold is read as one that holds, or as one that holds nothing.
  test('a stop that names no hold says it is not known', () {
    final words = EmergencyStop.holdWords(
      Panicked.from(
        said(contract.PanicAnswer.fromJson, {'tasks': <Object>[], 'surviving': <Object>[], 'previewed': false}),
      ),
    );
    expect(words, contains('did not say'));
  });

  // Harm: a preview on a machine where nothing runs reads as a stop that changes nothing.
  test('a preview with nothing running says the stop would hold every unattended start', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.consider(FakeBackend(const <Task>[]));
    expect(EmergencyStop.holdWords(stop.preview!), contains('nothing that runs with nobody attending starts'));
  });

  // Harm: a stop cut off is said to have stopped nothing, though the machine wrote its hold and may have stopped work.
  test('a stop that lost contact says it is not known what it did', () async {
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    await stop.stopEverything(_Told(stopFailure: const Disconnected('the tunnel went away')));
    expect(stop.problem, contains('It is not known'));
    expect(stop.problem, isNot(contains('Nothing was stopped')));
    expect(stop.problem, isNot(contains('still running')));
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

  // Harm: a slow machine's stop answers into the next dialog, and the person reads another machine as stopped.
  test("a stop that answers after its dialog was put away is not the next dialog's", () async {
    final slow = _Slow();
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    final stopping = stop.stopEverything(slow);
    stop.letItBe();
    await stop.consider(FakeBackend(const <Task>[]));
    final ownPreview = stop.preview;
    expect(ownPreview, isNotNull);
    slow.answer.complete();
    await stopping;
    expect(stop.done, isNull);
    expect(stop.preview, same(ownPreview));
    expect(stop.canStop, isTrue);
  });

  // Harm: a stop put away answers anyway, and the closed dialog's model says something was stopped.
  test('a stop that answers after its dialog was put away leaves nothing on screen', () async {
    final slow = _Slow();
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    final stopping = stop.stopEverything(slow);
    stop.letItBe();
    slow.answer.complete();
    await stopping;
    expect(stop.done, isNull);
    expect(stop.open, isFalse);
  });

  // Harm: an older stop's late answer hides the newer stop's lost contact, and the person reads it as done.
  test("a stop that answers after a newer stop lost contact keeps the newer stop's state", () async {
    final slow = _Slow();
    final stop = EmergencyStop();
    addTearDown(stop.dispose);
    final first = stop.stopEverything(slow);
    await stop.stopEverything(_Told(stopFailure: const Disconnected('the tunnel went away')));
    final lost = stop.problem;
    expect(lost, contains('Lost contact'));
    slow.answer.complete();
    await first;
    expect(stop.problem, lost);
    expect(stop.done, isNull);
    expect(stop.canStop, isTrue);
  });
}

/// A machine whose stop answers exactly [answer], as it came over the wire.
class _Answers extends FakeBackend {
  _Answers(this.answer) : super(const <Task>[]);

  final Map<String, dynamic> answer;

  @override
  Future<Panicked> panic({bool? dryRun}) async => Panicked.from(said(contract.PanicAnswer.fromJson, answer));
}

/// A machine whose preview fails with lost contact only when told to.
class _SlowFailure extends FakeBackend {
  _SlowFailure() : super(const <Task>[]);

  final Completer<void> answer = Completer<void>();

  @override
  Future<Panicked> panic({bool? dryRun}) async {
    await answer.future;
    throw const Disconnected('the tunnel went away');
  }
}
