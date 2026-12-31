import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'shown_text.dart';

/// A step of the path line: what it is called and the folder it leads to.
typedef FolderStep = ({String name, String path});

/// Reads one page of one folder.
typedef ReadsFolder = Future<FolderListing> Function({String? path, bool hidden, int? from, Future<void>? left});

/// A folder of the machine work runs on, being chosen: a checkout in it, or the folder that stands open.
///
/// **Only the folder opened is read**, each call on a connection of its own that closes as soon as the person goes
/// elsewhere; what it answers after that lands nowhere.
class FolderChoice extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking what the machine is asked over, what it is called, and whether a checkout is chosen rather
  /// than the open folder.
  FolderChoice(SourcesApi sources, {required this.machineName, required this.ofACheckout})
    : _sources = sources,
      _folder = sources.folder,
      limit = null,
      ofAFile = false;

  /// Constructor for a file of the task called [machineName], whose folders [_folder] reads and whose files may have
  /// [limit] bytes; null where that is not known.
  FolderChoice.ofATask(this._folder, {required this.machineName, this.limit})
    : _sources = null,
      ofACheckout = false,
      ofAFile = true;

  /// What a checkout is read over; null where none is chosen.
  final SourcesApi? _sources;
  final ReadsFolder _folder;

  /// Whether a file is chosen, in a task rather than on a machine.
  final bool ofAFile;

  /// The most bytes a file may have to be used; null where nothing is held back.
  final int? limit;

  /// The machine, or the task whose files these are, as the person reads it.
  final String machineName;

  /// Whether a checkout is chosen; else the open folder is.
  final bool ofACheckout;

  /// How long typing rests before a typed path is opened, and the arrow keys before a checkout is asked about.
  static const rests = Duration(milliseconds: 400);

  /// The folder open; null for the home while the machine has not said where that is.
  String? path;

  /// The home of the account on the machine; null while the machine has not said it.
  String? home;

  /// The folders in the open one, as far as they were read.
  List<FolderEntry> entries = const <FolderEntry>[];

  /// Whether the open folder is still being read: what is not in [entries] yet may still come.
  bool reading = false;

  /// The most entries of one folder of a task that are read: an agent decides how many lie there.
  static const mostOfATask = 10000;

  /// Whether the open folder holds more than [mostOfATask].
  bool more = false;

  /// Whether the machine listed the open folder.
  bool listed = false;

  /// Why the open folder cannot be shown, in words; null where it is.
  String? problem;

  /// Whether [problem] is that the machine did not answer.
  bool silent = false;

  /// What the folders shown are narrowed by, or a path being typed.
  String filter = '';

  /// Why the path typed was not opened, in words.
  String? typedProblem;

  /// Whether hidden folders are shown.
  bool hidden = false;

  /// The row the keyboard is on, by its [FolderEntry.row].
  String? at;

  /// The file chosen, also one that is [tooLarge]; it stays while the open folder is read again for hidden ones.
  FolderEntry? file;

  /// Whether the file chosen has more bytes than [limit] allows.
  bool get tooLarge => switch ((file?.bytes, limit)) {
    (final bytes?, final most?) => bytes > most,
    _ => false,
  };

  /// The checkout chosen, by its path.
  String? chosen;

  /// What the machine said of [chosen]; null while it has not, or where it refused.
  CheckoutReading? checkout;

  /// Why [chosen] cannot be used, in words.
  String? checkoutProblem;

  Completer<void>? _left;
  Completer<void>? _typedLeft;
  Completer<void>? _checkoutLeft;
  Timer? _resting;

  /// The folders shown: those whose name holds [filter], which a path being typed narrows by nothing.
  List<FolderEntry> get shown {
    final looked = filter.trim().toLowerCase();
    if (looked.isEmpty || _typesAPath) return entries;
    return <FolderEntry>[
      for (final each in entries)
        if (each.name.toLowerCase().contains(looked)) each,
    ];
  }

  bool get _typesAPath => filter.trimLeft().startsWith('/');

  /// The way to the open folder: from the home where it lies in it, else from the machine's root.
  List<FolderStep> get steps {
    final open = path;
    // A task has no home of the person's: its path is shown from the root.
    final house = ofAFile ? null : home;
    if (ofAFile && open == null) return const <FolderStep>[(name: '/', path: '/')];
    if (open == null || open == house) return <FolderStep>[(name: 'Home', path: house ?? '')];
    final within = house != null && open.startsWith(house == '/' ? '/' : '$house/');
    final start = within ? house : '/';
    var at = start;
    return <FolderStep>[
      (name: within ? 'Home' : '/', path: start),
      for (final part in open.substring(start.length).split('/'))
        if (part.isNotEmpty) (name: folderShown(part), path: at = at == '/' ? '/$part' : '$at/$part'),
    ];
  }

  /// The folder that is used as things stand; null while nothing can be.
  String? get usable => ofAFile
      ? (tooLarge ? null : file?.path)
      : ofACheckout
      ? checkout?.path
      : (listed ? path : null);

  /// Opens [folder]; the account's home for null.
  Future<void> open(String? folder) => _open(folder);

  /// Reads the open folder again.
  Future<void> again() => _open(path);

  Future<void> _open(String? folder, {bool typed = false}) async {
    _resting?.cancel();
    final left = Completer<void>();
    bool gone() => left.isCompleted;
    _end(_typedLeft);
    if (typed) {
      _typedLeft = left;
    } else {
      _end(_left);
      _left = left;
      filter = '';
      typedProblem = null;
      _turnTo(folder);
    }
    var known = !typed;
    var from = 0;
    var received = 0;
    final names = <String>{};
    try {
      while (true) {
        final page = await _folder(path: folder, hidden: hidden, from: from == 0 ? null : from, left: left.future);
        if (gone()) return;
        if (from == 0) {
          if (!known) {
            // Only now is the open folder left: a path that leads nowhere keeps it.
            _end(_left);
            _left = left;
            _typedLeft = null;
            // The field is the folder's again once the typed one stands open; typed again, it stays as it is.
            if (page.path != path) filter = '';
            typedProblem = null;
            _turnTo(page.path);
            known = true;
          }
          path = page.path;
          home = page.home;
          listed = true;
          if (ofACheckout && page.checkout) choose(page.path);
        } else if (page.path != path) {
          throw const FormatException('the list goes on with another folder');
        }
        // A machine's folder is read to its end; of a task's, what arrives counts, also what comes twice.
        final room = ofAFile ? mostOfATask - received : page.entries.length;
        // The folder is read anew for each page, so one that changed meanwhile can come twice.
        entries = List<FolderEntry>.unmodifiable(<FolderEntry>[
          ...entries,
          for (final (index, each) in page.entries.take(room).indexed)
            if (each.path == null) each.at(received + index) else if (names.add(each.row)) each,
        ]);
        received += page.entries.length;
        final next = page.next;
        more = ofAFile && (page.entries.length > room || (next != null && received >= mostOfATask));
        reading = next != null && !more;
        notifyListeners();
        if (next == null || more) return;
        from = next;
      }
    } on Object catch (error) {
      if (gone()) return;
      if (!known) {
        typedProblem = _whyNot(error, folder);
      } else {
        problem = _whyNot(error, folder);
        silent = _didNotAnswer(error);
        listed = false;
        entries = const <FolderEntry>[];
        _letGoOfTheCheckout();
        reading = false;
      }
      notifyListeners();
    }
  }

  static void _end(Completer<void>? call) {
    if (call != null && !call.isCompleted) call.complete();
  }

  /// [folder] is what stands open from now on, nothing of it read yet.
  void _turnTo(String? folder) {
    path = folder;
    entries = const <FolderEntry>[];
    listed = false;
    more = false;
    reading = true;
    problem = null;
    silent = false;
    at = null;
    _letGoOfTheCheckout();
    notifyListeners();
  }

  /// Takes what was typed: text that begins with `/` opens that path once the typing rests, anything else narrows the
  /// folders shown.
  void type(String typed) {
    filter = typed;
    typedProblem = null;
    _resting?.cancel();
    _end(_typedLeft);
    if (_typesAPath) _resting = Timer(rests, openTyped);
    notifyListeners();
  }

  /// Opens the path typed at once.
  void openTyped() {
    if (_typesAPath) unawaited(_open(filter.trim(), typed: true));
  }

  /// Shows hidden folders or not, reading the open folder again; the checkout or the file chosen stays.
  Future<void> showHidden({required bool shown}) async {
    hidden = shown;
    final (was, read, why) = (chosen, checkout, checkoutProblem);
    final kept = file;
    final reads = _open(path);
    file = kept;
    if (was != null) {
      chosen = was;
      checkout = read;
      checkoutProblem = why;
      if (read == null && why == null) choose(was);
    }
    notifyListeners();
    await reads;
  }

  /// Moves the keyboard to the row of [row]; a file is chosen with it, a checkout once the keys rest.
  void moveTo(String row) {
    at = row;
    _resting?.cancel();
    if (ofAFile) {
      final entry = _entryAt(row);
      file = entry != null && entry.usable && entry.kind == FolderEntryKind.file ? entry : null;
    }
    if (ofACheckout) {
      if (row != chosen) {
        _letGoOfTheCheckout();
        if (_entryAt(row)?.checkout ?? false) chosen = row;
      }
      // A key at the end of the list comes here again with the same row, which is still to be asked about.
      if (chosen == row && (_checkoutLeft?.isCompleted ?? true)) _resting = Timer(rests, () => choose(row));
    }
    notifyListeners();
  }

  /// Presses the row of [row]: a folder opens, a file or a checkout is chosen where one is looked for, and what nobody
  /// may read does neither.
  void press(String row) {
    final entry = _entryAt(row);
    if (entry == null || !entry.usable) return;
    at = row;
    if (entry.kind == FolderEntryKind.file) {
      file = entry;
      notifyListeners();
    } else if (ofACheckout && entry.checkout) {
      choose(row);
    } else {
      unawaited(_open(row));
    }
  }

  FolderEntry? _entryAt(String row) => entries.where((each) => each.row == row).firstOrNull;

  /// Chooses the checkout at [folder] and asks the machine which branch it is on and where it comes from.
  void choose(String folder) {
    _resting?.cancel();
    _letGoOfTheCheckout();
    chosen = folder;
    notifyListeners();
    unawaited(_read(folder));
  }

  Future<void> _read(String folder) async {
    final left = _checkoutLeft = Completer<void>();
    try {
      final said = await _sources!.checkout(folder, left: left.future);
      if (left.isCompleted) return;
      checkout = said;
    } on Object catch (error) {
      if (left.isCompleted) return;
      checkoutProblem = _whyNot(error, folder);
    }
    notifyListeners();
  }

  void _letGoOfTheCheckout() {
    _end(_checkoutLeft);
    file = null;
    chosen = null;
    checkout = null;
    checkoutProblem = null;
  }

  static bool _didNotAnswer(Object error) => error is Disconnected && error is! UnreadableAnswer;

  String _whyNot(Object error, String? folder) {
    if (ofAFile) return _whyNotInATask(error, folder);
    final where = folder == null ? 'The home there' : folderShown(folder);
    return switch (error) {
      FolderRefused(reason: 'NOT_THERE') => '$where is not there on $machineName.',
      FolderRefused(reason: 'NO_FOLDER') => '$where is no folder.',
      FolderRefused(reason: 'NO_ACCESS') => '$where cannot be opened by your account on $machineName.',
      FolderRefused(reason: 'NO_CHECKOUT') => '$where is no git checkout of your account.',
      FeatureNotSupported() => '$machineName runs a Porelo that does not show its folders yet. Update Porelo there.',
      UnreadableAnswer(:final message) => '$machineName answered with something this window cannot read: $message.',
      Disconnected() => '$machineName does not answer now.',
      DaemonRefusal(:final parameters, :final name) =>
        '$machineName refused it: ${saidShown('${parameters['message'] ?? parameters['reason'] ?? name}')}.',
      FormatException(:final message) => '$machineName answered with something this window cannot read: $message.',
      _ => '$machineName could not answer: ${saidShown('$error')}',
    };
  }

  String _whyNotInATask(Object error, String? folder) {
    final where = folder == null ? 'Its working folder' : folderShown(folder);
    return switch (error) {
      FolderRefused(reason: 'NOT_THERE') => '$where is not there in $machineName.',
      FolderRefused(reason: 'NO_FOLDER') => '$where is no folder.',
      FolderRefused(reason: 'NO_ACCESS') => '$where cannot be opened in $machineName.',
      DaemonRefusal(name: 'NoSuchTask') => '$machineName is not on this machine any more.',
      FeatureNotSupported() => 'The Porelo on its machine does not show the files of a task yet. Update Porelo there.',
      UnreadableAnswer(:final message) || FormatException(:final message) =>
        'Its machine answered with something this window cannot read: ${saidShown(message)}.',
      Disconnected() => 'Its machine does not answer now.',
      DaemonRefusal(:final name) => 'Its machine refused it: ${saidShown(name)}.',
      _ => 'Its machine could not answer: ${saidShown('$error')}',
    };
  }

  @override
  void dispose() {
    _resting?.cancel();
    _end(_left);
    _end(_typedLeft);
    _end(_checkoutLeft);
    super.dispose();
  }
}

/// A folder's name or path as it is shown: on one line, with every character that would hide or forge something
/// written out. No part of it is left out, as it would be of an address.
String folderShown(String name) => lineShownWithin(name, name.length * _longestWrittenOut);

/// The length of the longest character written out, `\u{10ffff}`.
const _longestWrittenOut = 10;
