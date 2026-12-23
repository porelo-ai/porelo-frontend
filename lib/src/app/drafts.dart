import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import '../telemetry/apart.dart';
import 'desk.dart';
import 'fleet_backend.dart';
import 'shown_text.dart';
import 'svg_guard.dart' show startsAsRaster;

/// Renders a drawing's bytes to a PNG of the window's own, or throws where it may not be drawn.
typedef DrawingAsPng = Future<Uint8List> Function(Uint8List drawing, {int? width, int? height});

/// The most drafts of one task listed: Porelo keeps at most this many per task.
const mostDraftsOfATask = 100;

/// The most bytes of a draft read for its preview alone; a larger one is read when it is opened.
const mostPreviewBytes = 4 * 1024 * 1024;

/// The most characters of the machine's words shown in a refusal.
const _mostRefusalCharacters = 300;

/// One draft's bytes as this window holds them: read and checked, or why not.
class DraftCopy {
  const DraftCopy._({this.bytes, this.problem});

  /// Its bytes, read and checked against what the machine named and against its kind; null where they were not.
  final Uint8List? bytes;

  /// Why it cannot be shown or opened, in words; null where nothing went wrong.
  final String? problem;
}

/// The drafts one task showed its person, as its machine's `Shown` watch tells them, newest first.
///
/// **Only the machine says what is listed**: nothing a task wrote anywhere else makes an entry. A draft opens as a
/// copy fetched through the machine, checked against its size and digest and its bytes against its kind, kept in a
/// folder only this account reads and named by the window alone, `<task>-<number>.<kind>`; a drawing opens as a PNG
/// the window rendered from it.
class TaskDrafts extends ChangeNotifier {
  /// Takes where the task runs and how a drawing is rendered; [onDesk] is the computer's unless a test gives its own.
  TaskDrafts({
    required this.backend,
    required this.machine,
    required this.task,
    required this.drawingAsPng,
    this.onDesk,
  });

  /// The machine's connection.
  final FleetBackend backend;

  /// The machine's name, as the window shows it.
  final String machine;

  /// The task's name on its machine.
  final String task;

  /// How a drawing becomes the PNG that is opened in its place.
  final DrawingAsPng drawingAsPng;

  /// Where copies are kept and how they are opened; null for the computer's own.
  final Desk? onDesk;

  Desk get _onDesk => onDesk ?? desk;

  final _drafts = <ShownDraft>[];
  final _copies = <int, DraftCopy>{};
  final _reads = <int, Future<DraftCopy>>{};
  final _opens = <int, Future<String?>>{};
  final _opening = <int, String>{};
  StreamSubscription<ShownChange>? _watching;
  bool _disposed = false;

  /// Counts each start over, so an answer for a watch given up is dropped.
  int _generation = 0;

  /// Names each copy's file while it is written, so no two writes ever share one.
  int _writes = 0;

  /// The drafts listed, newest first.
  List<ShownDraft> get drafts => List<ShownDraft>.unmodifiable(_drafts);

  /// Why the drafts stopped being followed, in words; null while they are followed.
  String? stopped;

  /// Whether the machine has no `Shown`: the list is not there at all, rather than empty.
  bool unsupported = false;

  /// [number]'s bytes as held here, or null where they are not read yet or are being read.
  DraftCopy? copyOf(int number) => _copies[number];

  /// Whether [number]'s bytes are being read.
  bool readingOf(int number) => _reads.containsKey(number);

  /// Why [number] did not open, in words; null where it opened or nobody tried.
  String? openingProblemOf(int number) => _opening[number];

  /// Whether [draft] is small enough to be read for its preview alone.
  static bool previewed(ShownDraft draft) => draft.known && draft.size <= mostPreviewBytes;

  /// Follows the task's drafts, from the first the machine keeps.
  void start() => _follow();

  /// Asks the machine for its drafts anew, keeping the bytes read well of those it still keeps; one whose read failed
  /// is read again when it is asked for.
  void _follow() {
    final generation = ++_generation;
    unawaited(_watching?.cancel());
    _copies.removeWhere((_, copy) => copy.problem != null);
    stopped = null;
    unsupported = false;
    try {
      final shown = offeredBy(backend, PoreloFunction.taskReports)
          ? backend.shown(task)
          : Stream<ShownChange>.error(const FeatureNotSupported('Shown'));
      _watching = shown.listenApart(
        (change) => _take(change, generation),
        onError: (Object error) => _end(error, generation),
        onDone: () => _end(null, generation),
        cancelOnError: true,
      );
    } on Object catch (error) {
      _end(error, generation);
    }
  }

  bool _lists(int number) => _drafts.any((kept) => kept.number == number);

  void _take(ShownChange change, int generation) {
    if (generation != _generation) return;
    if (change.whole) {
      final kept = {for (final draft in change.drafts) draft.number};
      for (final draft in List<ShownDraft>.of(_drafts)) {
        if (!kept.contains(draft.number)) _forget(draft.number);
      }
      _drafts.clear();
    }
    for (final draft in change.drafts) {
      _drafts.removeWhere((kept) => kept.number == draft.number);
      if (draft.dropped) {
        _forget(draft.number);
        continue;
      }
      final at = _drafts.indexWhere((kept) => kept.number < draft.number);
      _drafts.insert(at < 0 ? _drafts.length : at, draft);
    }
    while (_drafts.length > mostDraftsOfATask) {
      _forget(_drafts.removeLast().number);
    }
    _changed();
  }

  /// Lets [number] go: its bytes held here and its copy, which the machine no longer keeps either.
  void _forget(int number) {
    _copies.remove(number);
    _opening.remove(number);
    _removeCopies(number: number);
  }

  void _end(Object? error, int generation) {
    if (generation != _generation) return;
    _watching = null;
    switch (error) {
      case FeatureNotSupported():
        unsupported = true;
      case null:
        stopped = 'The machine stopped sending its drafts.';
      default:
        stopped = draftRefusalWords(error);
    }
    _changed();
  }

  /// Reads [draft]'s bytes once, for its preview or its opening: a second ask while it is read takes the same answer,
  /// and one after a failed read reads again.
  Future<DraftCopy> fetch(ShownDraft draft) {
    final held = _copies[draft.number];
    if (held != null && held.problem == null) return Future<DraftCopy>.value(held);
    return _reads[draft.number] ??= _read(draft);
  }

  Future<DraftCopy> _read(ShownDraft draft) async {
    // No word to the listeners here: a preview asks while its row is built, and [readingOf] says it already.
    _copies.remove(draft.number);
    DraftCopy read;
    try {
      final bytes = await backend.shownContent(task, draft);
      read = draft.kind == 'svg' || startsAsRaster(draft.kind, bytes)
          ? DraftCopy._(bytes: bytes)
          : DraftCopy._(problem: 'Not opened: its bytes are not a ${draft.kind.toUpperCase()} picture.');
    } on Object catch (error) {
      read = DraftCopy._(problem: draftRefusalWords(error));
    }
    _reads.remove(draft.number);
    // Kept while the draft is still listed, also across a list read anew; one pushed out meanwhile is let go.
    if (!_disposed && _lists(draft.number)) _copies[draft.number] = read;
    _changed();
    return read;
  }

  /// Opens [draft] in the person's own image viewer, as a copy kept to this account under the window's own name; a
  /// drawing as the PNG the window rendered from it. Answers why not, or null once the viewer took it. A second ask
  /// while it opens takes the same answer, so a double click opens it once.
  Future<String?> open(ShownDraft draft) => _opens[draft.number] ??= _openOnce(draft);

  Future<String?> _openOnce(ShownDraft draft) async {
    final String? problem;
    try {
      problem = await _open(draft);
    } finally {
      _opens.remove(draft.number);
    }
    if (_disposed) return problem;
    if (problem == null) {
      _opening.remove(draft.number);
    } else if (_lists(draft.number)) {
      _opening[draft.number] = problem;
    }
    _changed();
    return problem;
  }

  Future<String?> _open(ShownDraft draft) async {
    if (!draft.known) return 'This window does not open a picture of the kind ${_said(draft.kind)}.';
    _opening.remove(draft.number);
    final copy = await fetch(draft);
    final bytes = copy.bytes;
    if (bytes == null) return copy.problem ?? 'It could not be read.';
    final Uint8List written;
    final String kind;
    if (draft.kind == 'svg') {
      try {
        written = await drawingAsPng(bytes, width: draft.width, height: draft.height);
      } on Object catch (error) {
        return 'Not opened: it cannot be drawn here. ${_said(error is FormatException ? error.message : '$error')}';
      }
      kind = 'png';
    } else {
      written = bytes;
      kind = draft.kind;
    }
    if (!_stillHere(draft)) return 'Not opened: the machine no longer keeps it.';
    final String path;
    try {
      path = await _keep(draft.number, kind, written);
    } on Object catch (error) {
      return 'Not opened: its copy could not be kept here. ${_said('$error')}';
    }
    // The draft may have gone while the copy was written: then nothing of it stays, and nothing opens.
    if (!_stillHere(draft)) {
      _deleteQuietly(File(path));
      return 'Not opened: the machine no longer keeps it.';
    }
    return _onDesk.openFile(path);
  }

  bool _stillHere(ShownDraft draft) => !_disposed && _lists(draft.number);

  /// The folder this task's copies are kept in.
  String get folder => draftFolder(machine, task, on: _onDesk);

  /// The name the window gives draft [number] of [kind]; never the task's own.
  String fileNameOf(int number, String kind) => '${fileNamePart(task)}-$number.$kind';

  /// Writes [bytes] as [number]'s copy, with every folder on the way and the file this account's alone, and answers
  /// its path. Written beside it under a name of its own and renamed over, so the viewer never meets half a picture.
  Future<String> _keep(int number, String kind, Uint8List bytes) async {
    var at = _onDesk.cache;
    for (final part in <String>['drafts', fileNamePart(machine), fileNamePart(task)]) {
      at = _onDesk.join(<String>[at, part]);
      final folder = Directory(at);
      if (!folder.existsSync()) folder.createSync(recursive: true);
      await _onDesk.keepPrivate(at, directory: true);
    }
    final path = _onDesk.join(<String>[at, fileNameOf(number, kind)]);
    final part = File('$path.${++_writes}.part');
    // Made empty and kept private before the picture goes in, so no other account reads it on the way. Written at
    // once rather than awaited: a draft is bounded, and its copy is never half there when the viewer is asked.
    part.writeAsBytesSync(const <int>[], flush: true);
    try {
      await _onDesk.keepPrivate(part.path);
      part.writeAsBytesSync(bytes, flush: true);
      part.renameSync(path);
    } on Object {
      _deleteQuietly(part);
      rethrow;
    }
    return path;
  }

  /// Removes [number]'s copies, and any it left half written.
  void _removeCopies({required int number}) {
    try {
      final at = Directory(folder);
      if (!at.existsSync()) return;
      final prefix = '${fileNamePart(task)}-$number.';
      for (final entry in at.listSync(followLinks: false)) {
        if (entry is File && entry.uri.pathSegments.last.startsWith(prefix)) _deleteQuietly(entry);
      }
    } on FileSystemException {
      // A copy left behind is the task's own picture in this account's folder; the task's removal takes it.
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_watching?.cancel());
    _watching = null;
    super.dispose();
  }
}

void _deleteQuietly(File file) {
  try {
    if (file.existsSync()) file.deleteSync();
  } on FileSystemException {
    // A copy left behind is the task's own picture in this account's folder; the task's removal takes it.
  }
}

/// The folder [task]'s copies on [machine] are kept in; [on] is the computer's desk unless a test gives its own.
String draftFolder(String machine, String task, {Desk? on}) {
  final at = on ?? desk;
  return at.join(<String>[at.cache, 'drafts', fileNamePart(machine), fileNamePart(task)]);
}

/// Removes every copy of [task]'s drafts on [machine] this window kept, once the task is gone; [on] is the computer's
/// desk unless a test gives its own.
void removeDraftCopies(String machine, String task, {Desk? on}) {
  try {
    final folder = Directory(draftFolder(machine, task, on: on));
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  } on FileSystemException {
    // A copy left behind is the task's own picture in this account's folder; the next removal takes it.
  }
}

/// [name] as one part of a file name: what is not a letter, digit, dot, dash or underscore becomes an underscore, it
/// never starts with a dot or dash, and it is at most 100 characters. Where anything was changed, a digest of the whole
/// name follows, so two names never share one folder.
String fileNamePart(String name) {
  var part = name.replaceAll(RegExp('[^A-Za-z0-9._-]'), '_');
  if (part.length > 100) part = part.substring(0, 100);
  if (part.isEmpty || part.startsWith('.') || part.startsWith('-')) part = '_$part';
  if (part == name) return part;
  return '$part-${crypto.sha256.convert(utf8.encode(name)).toString().substring(0, 12)}';
}

/// Why a draft or the drafts could not be read, in words, the machine's own on one line.
String draftRefusalWords(Object error) => switch (error) {
  FeatureNotSupported() => 'This machine\'s Porelo does not hand drafts out; it needs a newer Porelo.',
  DraftDiffers(:final what) => 'Not opened: what arrived is not what the machine named, as $what.',
  DaemonRefusal(name: 'NoSuchDraft') => 'The machine no longer keeps it.',
  DaemonRefusal(:final name) => 'The machine refused: ${_said(name)}.',
  UnreadableAnswer(:final message) ||
  FormatException(:final message) => 'The machine answered what this window cannot read: ${_said(message)}.',
  Disconnected(:final message) => 'Lost contact with the machine: ${_said(message)}',
  _ => _said('$error'),
};

String _said(String words) => oneLineShown(words, most: _mostRefusalCharacters);
