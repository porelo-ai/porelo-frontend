import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'shown_text.dart';

/// A step of the path line: what it is called and the folder it leads to.
typedef FolderStep = ({String name, String path});

/// A folder of the machine work runs on, being chosen: a checkout in it, or the folder that stands open.
///
/// **Only the folder opened is read**, each call on a connection of its own that closes as soon as the person goes
/// elsewhere; what it answers after that lands nowhere.
class FolderChoice extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking what the machine is asked over, what it is called, and whether a checkout is chosen rather
  /// than the open folder.
  FolderChoice(this._sources, {required this.machineName, required this.ofACheckout});

  final SourcesApi _sources;

  /// The machine, as the person reads it.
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

  /// The row the keyboard is on, by its path.
  String? at;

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
    final house = home;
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
  String? get usable => ofACheckout ? checkout?.path : (listed ? path : null);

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
    final names = <String>{};
    try {
      while (true) {
        final page = await _sources.folder(
          path: folder,
          hidden: hidden,
          from: from == 0 ? null : from,
          left: left.future,
        );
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
        }
        // The folder is read anew for each page, so one that changed meanwhile can come twice.
        entries = List<FolderEntry>.unmodifiable(<FolderEntry>[
          ...entries,
          for (final each in page.entries)
            if (names.add(each.path)) each,
        ]);
        final next = page.next;
        reading = next != null;
        notifyListeners();
        if (next == null) return;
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

  /// Shows hidden folders or not, reading the open folder again; the checkout chosen stays.
  Future<void> showHidden({required bool shown}) async {
    hidden = shown;
    final (was, read, why) = (chosen, checkout, checkoutProblem);
    final reads = _open(path);
    if (was != null) {
      chosen = was;
      checkout = read;
      checkoutProblem = why;
      if (read == null && why == null) choose(was);
    }
    notifyListeners();
    await reads;
  }

  /// Moves the keyboard to the row of [row]; a checkout is chosen with it once the keys rest.
  void moveTo(String row) {
    at = row;
    _resting?.cancel();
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

  /// Presses the row of [row]: a folder opens, a checkout is chosen where one is looked for, and one nobody may enter
  /// does neither.
  void press(String row) {
    final entry = _entryAt(row);
    if (entry == null || !entry.readable) return;
    at = row;
    if (ofACheckout && entry.checkout) {
      choose(row);
    } else {
      unawaited(_open(row));
    }
  }

  FolderEntry? _entryAt(String row) => entries.where((each) => each.path == row).firstOrNull;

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
      final said = await _sources.checkout(folder, left: left.future);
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
    chosen = null;
    checkout = null;
    checkoutProblem = null;
  }

  static bool _didNotAnswer(Object error) => error is Disconnected && error is! UnreadableAnswer;

  String _whyNot(Object error, String? folder) {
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
