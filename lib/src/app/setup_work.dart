import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'machine_setup.dart';

/// The current phase of a long action, with transferred bytes where they can be counted.
typedef SetupProgress = ({String phase, int? done, int? total});

/// Work on a machine, one action at a time: what is being done now, and what the last action said.
///
/// **Held apart from the screen**, so a page can be left and come back to without losing a word.
abstract class SetupWork extends ChangeNotifier {
  /// What is being done right now, in words, or null when nothing is.
  String? doing;

  /// The phase of [doing], with bytes moved and the total when it is known.
  SetupProgress? progress;

  Timer? _progressTimer;
  bool _disposed = false;

  /// What the last action said, and whether it was a refusal.
  String? said;

  /// Whether [said] is a refusal, said in the error's colour.
  bool saidIsBad = false;

  /// Whether an action is running: the steps wait for it.
  bool get busy => doing != null;

  /// Something was set from outside an action: drawn again.
  void changed() => notifyListeners();

  /// Called when an action ended, for what is kept of the work.
  @protected
  void ended() {}

  /// Says the phase the running action is in.
  @protected
  void showProgress(String phase, {int? done, int? total}) {
    if (_disposed) return;
    progress = (phase: phase, done: done, total: total);
    _progressTimer ??= Timer(const Duration(milliseconds: 250), () {
      _progressTimer = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _progressTimer?.cancel();
    super.dispose();
  }

  /// Runs one action, saying what it is doing while it does, and what it did or why it could not.
  @protected
  Future<void> during(String what, Future<String?> Function() action, {bool namePhase = false}) async {
    // Left while an earlier question was still out.
    if (_disposed) return;
    doing = what;
    progress = null;
    said = null;
    notifyListeners();
    String? result;
    var bad = false;
    try {
      result = await action();
    } on MachineSetupFailed catch (ex) {
      result = ex.message;
      bad = true;
    } on Exception catch (ex) {
      // Anything else still ends with words rather than a step busy for ever. What a file or
      // process error says names paths and programs, never a key's contents.
      result = 'That did not work: $ex';
      bad = true;
    }
    final phase = progress?.phase;
    _progressTimer?.cancel();
    _progressTimer = null;
    doing = null;
    progress = null;
    said = bad && namePhase && phase != null ? '$phase: $result' : result;
    saidIsBad = bad;
    if (!_disposed) notifyListeners();
    ended();
  }
}

/// What a program printed on both streams.
String both(ProcessResult result) =>
    <String>['${result.stdout}'.trim(), '${result.stderr}'.trim()].where((each) => each.isNotEmpty).join('\n');
