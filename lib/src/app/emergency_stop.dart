import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';

/// Cutting every form of access at once, for the moment somebody knows something is wrong and
/// does not yet know what.
///
/// **Speed is the whole feature.** Anything that takes more than one action is not an emergency
/// stop — so this is one call, reached from a button that is always on screen, from the finder and
/// from the keyboard.
///
/// And it **stops without removing**. Every workspace, log and unpushed commit survives, and
/// `Start` brings a task back with the work it had. What this reports is therefore *what
/// survived*, never what was cleared away: somebody who read it as a cleanup would spend an
/// afternoon looking for work that is exactly where they left it.
class EmergencyStop extends ChangeNotifier {
  /// What it would stop, asked for before anything is stopped.
  Panicked? preview;

  /// What it did.
  Panicked? done;

  /// Whether the machine is being asked right now.
  bool busy = false;

  /// Why it could not be done, in words.
  String? problem;

  /// Whether the last question was the preview and it failed: what would stop is not known, and the stop stays open.
  bool previewFailed = false;

  /// Whether the machine lacks the call: nothing here can stop it.
  bool unsupported = false;

  /// Whether the stop can be pressed: not while the machine is asked, not after its answer, not where it lacks the call.
  bool get canStop => !busy && done == null && !unsupported;

  /// Counts the stops asked for and the times it was put away, so a preview or stop that answers after either changes nothing.
  int _stops = 0;

  /// Whether anything is on screen about it.
  bool get open => preview != null || done != null || problem != null;

  bool _disposed = false;

  /// Asks what would be stopped, stopping nothing.
  ///
  /// Shown before the button that does it. This is the most consequential action in the product
  /// and the one most likely to be pressed by somebody who is not sure — so what it would do is
  /// the thing they agree to.
  Future<void> consider(FleetBackend backend) async {
    done = null;
    final stopsBefore = _stops;
    await _asking(preview: true, stopsBefore: stopsBefore, () async {
      final answer = await backend.panic(dryRun: true);
      if (_stops == stopsBefore) preview = answer;
    });
  }

  /// Stops everything.
  ///
  /// An answer that comes after the stop was put away, or after a newer stop was asked, changes nothing: the window
  /// keeps one of these for every machine, so a slow machine's answer would otherwise land in the next dialog.
  Future<void> stopEverything(FleetBackend backend) async {
    final mine = ++_stops;
    await _asking(preview: false, stopsBefore: mine, () async {
      final answer = await backend.panic();
      if (_stops != mine) return;
      done = answer;
      preview = null;
    });
  }

  /// Puts what is on screen away.
  void letItBe() {
    _stops++;
    busy = false;
    preview = null;
    done = null;
    problem = null;
    previewFailed = false;
    unsupported = false;
    notifyListeners();
  }

  /// What to say about what it did: what stopped, and what the stop's hold keeps back from now on.
  ///
  /// *"the N that were running"*, never *"N of M"*: a task that was already stopped is not in the
  /// answer at all, so a total would be one this call never saw — and somebody reading *"3 of 7"*
  /// goes looking for what happened to the other four.
  String get words {
    final result = done;
    if (result == null) return '';
    final work = switch (result.stopped) {
      0 => 'Nothing was running.',
      1 => 'Stopped the one that was running.',
      final many => 'Stopped the $many that were running.',
    };
    final survivors = switch (result.allSurviving.length) {
      0 when !result.survivingSaid => ' The machine did not say whether any helper outlived the stop.',
      0 => '',
      1 => ' 1 helper outlived the stop and has to be killed on the machine by hand.',
      final many => ' $many helpers outlived the stop and have to be killed on the machine by hand.',
    };
    return '$work Nothing was removed. ${holdWords(result)}$survivors';
  }

  /// Whether the stop answered, said which helpers outlived it, and none did; never true of a preview, which attempted
  /// nothing, nor of an answer that names no survivors at all.
  bool get stoppedAll {
    final result = done;
    return result != null && !result.previewed && result.survivingSaid && result.allSurviving.isEmpty;
  }

  /// What the stop's hold keeps back, as [result] said it; a preview says what the stop would hold.
  ///
  /// A machine that names neither the hold nor why it failed is not said to hold anything, nor to hold nothing.
  static String holdWords(Panicked result) {
    if (result.holdFailed case final why?) {
      // Only this stop's own hold failed: another hold, such as a restart's, may still stand, and is not said here.
      return result.previewed
          ? 'The stop could not write its hold here: $why'
          : 'The stop could not write its hold, so it holds nothing back by itself: $why';
    }
    if (result.previewed) {
      return result.hold == null
          ? 'From then on nothing that runs with nobody attending starts on this machine, your own unattended starts '
                'included, until you let it run on.'
          : 'An earlier stop already holds back everything that runs with nobody attending here; it goes on holding.';
    }
    return result.hold == null
        ? 'This machine did not say whether it holds back work that starts by itself.'
        : 'Nothing that runs with nobody attending starts on this machine any more, your own unattended starts '
              'included, until you let it run on from its page.';
  }

  /// The way back, named rather than left to be worked out.
  ///
  /// Recovery is `Start`, and it is possible precisely because nothing was removed. The steps are
  /// named because somebody reading this has just had a bad minute.
  List<String> get howToRecover => <String>[
    'Find what went wrong. Every log is where it was.',
    if (done?.hold != null) ...[
      'Once you know, press Let it run on on the machine\'s page: until then nothing that runs with nobody attending '
          'starts there.',
      'Work you start again from its row and attend in its terminal still starts meanwhile — it comes back with the '
          'workspace, the branch and the commits it had.',
    ] else
      'Start each piece of work again from its row — it comes back with the workspace, '
          'the branch and the commits it had.',
    'Anything that was waiting at the gate is still waiting there.',
  ];

  /// Asks the machine; [preview] says which question it is, and a failure of one asked before a later stop is dropped.
  Future<void> _asking(Future<void> Function() ask, {required bool preview, required int stopsBefore}) async {
    busy = true;
    problem = null;
    previewFailed = false;
    unsupported = false;
    notifyListeners();
    String? failed;
    var lacks = false;
    try {
      await ask();
    } on VarlinkException catch (refusal) {
      failed = 'Refused: ${refusal.simpleName}.';
    } on VarlinkDisconnected catch (ex) {
      failed = preview
          ? 'Lost contact with the machine: ${ex.message}. Nothing was asked to stop.'
          // The machine writes its hold before it stops anything, so a stop cut off may have held and stopped some.
          : 'Lost contact with the machine: ${ex.message}. It is not known what was stopped or whether work that '
                "starts by itself is held back; the machine's page says once it answers again.";
    } on FeatureNotSupported catch (ex) {
      // A backend older than `Panic`. Saying so beats a button that quietly does nothing at the
      // one moment somebody needs it to do everything.
      lacks = true;
      failed = '$ex';
    } finally {
      // A preview's answer after a stop was asked, or after it was put away, changes nothing: the stop still out
      // keeps it waiting, and what the stop said stands.
      if (_stops == stopsBefore) {
        if (failed != null) {
          problem = failed;
          unsupported = lacks;
          previewFailed = preview && !lacks;
        }
        busy = false;
      }
      // A dialog put away while a slow machine was still answering has already disposed this.
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
