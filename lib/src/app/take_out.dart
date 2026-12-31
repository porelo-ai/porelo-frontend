import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:porelo_block/porelo_block.dart' show BlockRefusal, whyNotFileName;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show HostFileWriter, HostFilesRefused;

import '../wire/limit_factors.dart';
import 'chosen_path.dart';
import 'fleet_backend.dart';
import 'hand_in.dart' show HandingIn;
import 'lost_contact.dart';
import 'quiet_after_dispose.dart';
import 'shown_text.dart';

/// Where a file is saved, and whether the person agreed that one standing there is replaced.
typedef SavePlace = ({String path, bool replace});

/// Taking a file out of a task to this computer, the counterpart of [HandingIn]: one at a time in the whole window.
class TakingOut extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking how the unfinished file is written.
  TakingOut({HostFileWriter? writer}) : _writer = writer ?? HostFileWriter();

  final HostFileWriter _writer;

  /// The download that keeps every other one out, from the press on.
  FileDownload? _going;

  /// Why no file of [of] on the machine behind [on] can be downloaded, or null when one can.
  String? whyNot(Task? of, FleetBackend? on) {
    if (of == null) return 'no work is selected';
    final going = _going;
    if (going == null) return null;
    return going._isOf(of, on)
        ? 'a file of it is being downloaded already'
        : 'a file of other work is being downloaded already';
  }

  /// The download whose parts come in from [task] on the machine behind [on], or null where none does.
  FileDownload? comingFrom(Task task, FleetBackend? on) => switch (_going) {
    final going? when going._saving && going._isOf(task, on) => going,
    _ => null,
  };

  /// A download of a file of [task] on the machine behind [backend], as long as [still] says that this machine is the
  /// one watched, and [runNow], the run its machine lists under the task's name, is no other one than [task]'s; null says
  /// nothing of it. It keeps no other out before it begins.
  FileDownload of(FleetBackend backend, Task task, {bool Function()? still, String? Function()? runNow}) =>
      FileDownload._(this, backend, task, still ?? () => true, runNow ?? () => null);
}

/// What a download makes beside the chosen place, until the file is moved there.
class _Parts {
  Directory? own;
  File? unfinished;
  RandomAccessFile? out;

  /// Removes it, and answers the path of its folder where that is still there: anything else in it is not the download's.
  Future<String?> clear() async {
    for (final step in [() => out?.close(), () => unfinished?.delete(), () => own?.delete()]) {
      try {
        await step();
      } on FileSystemException {
        // Said below, where something is left; a disk that went away took it along.
      }
    }
    final made = own;
    return made != null && made.existsSync() ? made.path : null;
  }
}

/// One file on its way out of a task. It belongs to the task and the machine it was begun on, whichever is selected.
class FileDownload {
  FileDownload._(this._all, this._backend, this._task, this._still, this._runNow);

  static const _older = 'The Porelo on this machine gives no file out of a task yet; it needs a newer Porelo.';
  static const _notWatched = 'The machine is not watched any more as it was.';

  /// The most bytes of one part.
  static const mostOfAPart = 2 * 1024 * 1024;

  final TakingOut _all;
  final FleetBackend _backend;
  final Task _task;
  final bool Function() _still;
  final String? Function() _runNow;

  /// Why nothing more is asked for, written or put in its place, or null while it goes on: the yes was for this task on
  /// this machine.
  String? _whyOver() {
    if (!_still()) return _notWatched;
    if ((_runNow(), _task.run) case (final now?, final its?) when now != its) return _noTask(_task.shown);
    return null;
  }

  static String _noTask(String task) => '$task is not on this machine any more.';

  String _path = '';
  FilePart? _first;
  bool _saving = false;

  /// Counts the presses, so that the answer to one given up is not taken for the next one's.
  int _press = 0;

  /// The name to propose for saving.
  String get name => nameFor(_first?.name ?? '');

  /// Bytes written here so far.
  int get received => _received;
  int _received = 0;

  /// The whole file's size, once the first part said it.
  int get bytes => _first?.bytes ?? 0;

  bool _isOf(Task task, FleetBackend? on) =>
      identical(_backend, on) && _task.name == task.name && _task.run == task.run;

  /// Asks for the first part of the file at [path]: the person's yes to the reminder, for this file alone. Answers why
  /// not, or null once it is there. It keeps every other download out from here on, until it refuses or is given up.
  Future<String?> begin(String path) async {
    if (_all.whyNot(_task, _backend) case final why?) return 'Not begun: $why.';
    final backend = _backend;
    if (backend is! GivesFilesOut) return _older;
    _all._going = this;
    final press = ++_press;
    _path = path;
    _first = null;
    _all.notifyListeners();
    var why = _whyOver();
    try {
      if (why == null) {
        final first = await (backend as GivesFilesOut).takeOut(_task.name, path: path, accepted: true, offset: 0);
        why = _whyOver() ?? _whyNotFirst(first);
        if (press == _press && why == null) _first = first;
      }
    } on DaemonRefusal catch (refusal) {
      why = wordsFor(refusal, _task.shown);
    } on Disconnected catch (ex) {
      why = '${lostContact(ex)}.';
    } on FormatException catch (ex) {
      why = _unreadable(ex.message);
    } on FeatureNotSupported {
      why = _older;
    }
    if (press != _press) return 'Given up.';
    if (why != null) giveUp();
    return why;
  }

  /// Lets go of what was begun, and any other download may begin. What the machine still answers lands nowhere.
  void giveUp() {
    _press++;
    _first = null;
    _saving = false;
    if (!identical(_all._going, this)) return;
    _all._going = null;
    _all.notifyListeners();
  }

  /// Writes the file begun to [place] and answers what came of it, in words.
  ///
  /// The parts go into a folder of this download's own beside the chosen place, of a random name and closed to every
  /// other account, and the file is moved to its place only once its size and its SHA-256 are the ones first named.
  Future<String> save(SavePlace place) async {
    _saving = true;
    _received = 0;
    _all.notifyListeners();
    final parts = _Parts();
    String? left;
    final String said;
    try {
      said = await _saveInto(parts, place, _first!);
    } finally {
      left = await parts.clear();
      giveUp();
    }
    return left == null ? said : '$said Its folder ${lineWhole(left)} could not be removed.';
  }

  Future<String> _saveInto(_Parts parts, SavePlace place, FilePart first) async {
    final (path: to, :replace) = place;
    try {
      final own = await _all._writer.createPrivateTemporary(File(to).absolute.parent, prefix: '.porelo-download-');
      parts.own = own;
      final into = File(p.join(own.path, 'unfinished'));
      await into.create(exclusive: true);
      parts.unfinished = into;
      final out = parts.out = await into.open(mode: FileMode.writeOnly);
      await _write(into, out, first);
      var lost = 0;
      while (_received < first.bytes) {
        if (_whyOver() case final why?) return 'Not saved: $why';
        final FilePart next;
        try {
          next = await (_backend as GivesFilesOut).takeOut(
            _task.name,
            path: _path,
            accepted: true,
            offset: _received,
            copy: first.copy,
          );
        } on UnreadableAnswer {
          rethrow;
        } on Disconnected {
          if (++lost >= retryTries(HandingIn.mostLostInARow)) rethrow;
          continue;
        }
        lost = 0;
        if (_whyOver() case final why?) return 'Not saved: $why';
        if (_whyNotNext(next, first) case final why?) throw FormatException(why);
        await _write(into, out, next);
      }
      await out.flush();
      await out.close();
      parts.out = null;
      _letTheCopyGo(first);
      final sha256 = (await crypto.sha256.bind(into.openRead()).first).toString();
      if (sha256 != first.sha256) {
        return 'Not saved: what arrived is not the file the machine named. Download it again.';
      }
      if (_whyOver() case final why?) return 'Not saved: $why';
      if (await _move(into, to, replace: replace) case final why?) return 'Not saved: $why';
      parts.unfinished = null;
      return 'Saved ${lineWhole(name)} as ${lineWhole(to)}.';
    } on DaemonRefusal catch (refusal) {
      return 'Not saved: ${wordsFor(refusal, _task.shown)}';
    } on Disconnected catch (ex) {
      return 'Not saved: ${lostContact(ex)}.';
    } on FormatException catch (ex) {
      return 'Not saved: ${_unreadable(ex.message)}';
    } on FeatureNotSupported {
      return 'Not saved: $_older';
    } on BlockRefusal catch (refusal) {
      return 'Not saved: ${refusal.words}';
    } on HostFilesRefused catch (refusal) {
      return 'Not saved: ${lineWhole(refusal.message)}';
    } on FileSystemException catch (ex) {
      return 'Not saved: ${lineWhole(to)} cannot be written: ${ex.osError?.message ?? ex.message}.';
    }
  }

  Future<void> _write(File into, RandomAccessFile out, FilePart part) async {
    await _all._writer.writeBytes(into, out, part.part);
    _received += part.part.length;
    _all.notifyListeners();
  }

  /// Moves the [whole] file to [to] and answers why not, or null. A file that stands there goes only where the person
  /// agreed to it.
  Future<String?> _move(File whole, String to, {required bool replace}) async {
    final inTheWay =
        '${lineWhole(to)} is there now, and was not when you chose it. It was left as it is. Download the file again.';
    if (replace) {
      // Refused where something else than a file stands there by now.
      wouldReplaceAFile(to);
      await whole.rename(to);
      return null;
    }
    try {
      // The move itself refuses a file that stands there, so none that came meanwhile is lost.
      await _all._writer.publish(whole, File(to));
      return null;
    } on HostFilesRefused catch (refused) {
      if (refused.inTheWay) return inTheWay;
    }
    // Some file systems, a network's among them, know no such move. What remains there: a file made between this look
    // and the move is replaced.
    if (await FileSystemEntity.type(to, followLinks: false) != FileSystemEntityType.notFound) return inTheWay;
    await whole.rename(to);
    return null;
  }

  /// Tells the machine that its copy is not needed any more. It drops the copy by itself after a while, so nothing is
  /// said where this does not reach it.
  void _letTheCopyGo(FilePart first) => unawaited(
    (_backend as GivesFilesOut)
        .takeOut(_task.name, path: _path, accepted: true, offset: first.bytes, copy: first.copy)
        .then<void>((_) {}, onError: (Object _) {}),
  );

  /// Why [first] begins no file, in words, or null where it does.
  String? _whyNotFirst(FilePart first) {
    if (first.copy.isEmpty) return _unreadable('the file came without its copy');
    if (first.bytes < 0) return _unreadable('the file came without its size');
    if (!_sha256.hasMatch(first.sha256)) return _unreadable('the file came without its SHA-256');
    if (_task.takeOutLimit case final limit? when first.bytes > limit) return tooLarge(first.bytes, limit);
    if (_whyNotPart(first, at: 0, of: first.bytes) case final why?) return _unreadable(why);
    return null;
  }

  /// Why [next] does not go on where the file [first] began is, or null where it does.
  String? _whyNotNext(FilePart next, FilePart first) {
    if (next.copy != first.copy) return 'the part is of another copy';
    if (next.bytes != first.bytes || next.sha256 != first.sha256) return 'the part is of another file';
    return _whyNotPart(next, at: _received, of: first.bytes);
  }

  static String? _whyNotPart(FilePart part, {required int at, required int of}) {
    if (part.offset != at) return 'the part starts at ${part.offset} and not at $at';
    final length = part.part.length;
    if (length > mostOfAPart) return 'the part is larger than one may be';
    if (at + length > of) return 'the parts are more than the file has';
    if (length == 0 && at < of) return 'the part is empty and the file goes on';
    return null;
  }

  static final _sha256 = RegExp(r'^[0-9a-f]{64}$');

  static String _unreadable(String why) => 'The machine answered what this window cannot read: $why.';

  /// The name proposed for a file the machine calls [said]: its last part alone, never a path.
  static String nameFor(String said) {
    final last = said.split(RegExp(r'[\\/]')).last;
    return whyNotFileName(last) == null && lineWhole(last) == last ? last : 'download';
  }

  /// That a file of [bytes] is over the [limit] of its project.
  static String tooLarge(int bytes, int limit) =>
      'The file has ${HandingIn.inWords(bytes)}, and at most ${HandingIn.inWords(limit)} can be downloaded. '
      'A larger limit is set in the project file.';

  /// A refusal in words that say what to do about it.
  static String wordsFor(DaemonRefusal refusal, String task) {
    final said = refusal.parameters;
    return switch (refusal.name) {
      'NoSuchPath' => 'It is not there any more.',
      'NotAPlainFile' => 'It is no plain file. Only a plain file can be downloaded.',
      'NoSuchTask' => _noTask(task),
      'NotRunning' => '$task is not running, and the machine gives nothing out of it now.',
      'FileTooLarge' => switch ((said['bytes'], said['limit'])) {
        (final int bytes, final int limit) => tooLarge(bytes, limit),
        _ => 'The file is larger than its project lets one be downloaded. A larger limit is set in the project file.',
      },
      'CopyGone' => 'The machine does not have its copy of the file any more. Download it again.',
      'ReminderNotAccepted' => 'The machine did not take the yes to the reminder. Download it again.',
      'FolderRefused' => 'Its folder cannot be read any more.',
      final other => 'Refused: ${lineShownWithin(other, 80)}.',
    };
  }
}
