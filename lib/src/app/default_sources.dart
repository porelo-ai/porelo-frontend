import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'checkout_subtrees.dart' show whyNotAnAddress;
import 'fleet_backend.dart';
import 'quiet_after_dispose.dart';
import 'run_here.dart';
import 'shown_address.dart';
import 'start_work.dart';

/// Where the one repository of a start in Default is named.
enum DefaultPlace {
  /// A checkout on this computer.
  checkout,

  /// One worked on before, which Default holds.
  before,

  /// Its address, typed or picked at a forge.
  address,
}

/// What a start in Default needs of the window around it.
class DefaultStart {
  /// Constructor taking the machine's name, how it is read again, and the ways out of Default.
  const DefaultStart({
    required this.machineName,
    required this.readAgain,
    required this.startProject,
    required this.say,
    this.thisComputer = false,
    this.pickAtAForge,
  });

  /// The machine, as the person reads it.
  final String machineName;

  /// Reads the machine again and answers Default as it then lists it, or null where it lists none.
  final Future<Project?> Function() readAgain;

  /// Goes on in the project a checkout belongs to, with what its plugins said; answers why it cannot, or null.
  final Future<String?> Function(String project, List<String> notes, CheckoutHere? checkout) startProject;

  /// Says words where the form is gone.
  final void Function(String words) say;

  /// Whether the machine is this computer: only there does a checkout picked here mean anything.
  final bool thisComputer;

  /// Lets the person pick a repository at a forge of this window, and answers its address.
  final Future<String?> Function()? pickAtAForge;
}

/// Takes [name] out of `default` on [machine], called [machineName], and says what that came to, in the words the
/// dialog of default's repositories and their rows share.
///
/// Refused while a task of default works on it, which is said as not taken out.
Future<({String words, bool refused, bool keys})> takeOutOfDefault(
  FleetBackend machine,
  String machineName,
  String name,
) async {
  try {
    final done = await machine.leaveDefault(name);
    return (
      refused: false,
      keys: done.keys.isNotEmpty,
      // A deploy key the machine forgot, its private half with it, still opens the forge.
      words: <String>[
        done.removed
            ? '$name is out of default. Its mirror, and anything waiting in it, stay on $machineName.'
            : '$name was not in default any more.',
        for (final key in done.keys) key.title,
      ].join(' '),
    );
  } on VarlinkException catch (refusal) {
    return (
      // Gone already is no refusal: what was asked for is so.
      refused: refusal.simpleName != 'NoSuchDefaultRepository',
      keys: false,
      words: switch (refusal.simpleName) {
        'DefaultRepositoryInUse' =>
          'Tasks of default still work on $name: '
              '${(refusal.parameters['tasks'] as List<dynamic>? ?? const []).join(', ')}. It stays in default until '
              'they are removed.',
        'NoSuchDefaultRepository' => '$name was not in default any more.',
        _ => '$machineName refused it: ${refusal.parameters['message'] ?? refusal.simpleName}.',
      },
    );
  }
}

/// The branch [folder] on this computer is on and its origin, or null where git cannot read it here.
Future<CheckoutHere?> readCheckoutHere(RunHere runGit, String folder) async {
  try {
    final branch = await runGit('git', const <String>[
      'symbolic-ref',
      '--quiet',
      '--short',
      'HEAD',
    ], inDirectory: folder);
    final origin = await runGit('git', const <String>['remote', 'get-url', 'origin'], inDirectory: folder);
    final on = branch.out.trim();
    // Detached, it is on no branch: none is named, and the machine's choice is said where the work starts.
    return CheckoutHere(
      branch: branch.code == 0 && on.isNotEmpty ? on : null,
      origin: origin.code == 0 ? origin.out.trim() : '',
      path: folder,
    );
  } on Object {
    return null;
  }
}

typedef _Choice = ({String address, String? name, String? held, CheckoutHere? checkout});

/// The one repository a start in Default works on, chosen on the form's first step.
///
/// **Nothing is put into Default while a person chooses**: [settle] does it once they go on, and what it put in goes
/// out again unless the work started.
class DefaultSources extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking the start it chooses for, the window's part, the question of a first start, and how a checkout
  /// is picked and read here.
  DefaultSources(this._starting, this._window, {required this._ask, required this._pickAFolder, this._runGit = runHere})
    : _machine = _starting.openedOn!,
      place = _window.thisComputer ? DefaultPlace.checkout : DefaultPlace.before;

  final StartWork _starting;
  final DefaultStart _window;
  final FleetBackend _machine;
  final Future<bool?> Function(FirstStart first) _ask;
  final Future<String?> Function() _pickAFolder;
  final RunHere _runGit;

  /// The machine, as the person reads it.
  String get machineName => _window.machineName;

  /// Whether a checkout can be picked here.
  bool get thisComputer => _window.thisComputer;

  /// Whether a repository can be picked at a forge of this window.
  bool get picksAtAForge => _window.pickAtAForge != null;

  /// Where the repository is named.
  DefaultPlace place;

  /// What Default holds; null while that was not read.
  List<DefaultRepository>? repositories;

  /// Where what is said last belongs: of a checkout it says nothing of a repository worked on before.
  DefaultPlace? _saidOf;

  /// Whether [problem] and [said] speak of the place on screen.
  bool get speaksOfThis => _saidOf == place;

  /// Why the last thing asked for did not go through, in words.
  String? problem;

  /// What the last thing asked for came to, in words.
  String? said;

  /// What the plugins said of a checkout whose answer asked nothing.
  List<String> notes = const <String>[];

  /// Whether the machine, or a question to the person, is waited for.
  bool busy = false;

  /// The checkout picked here, by its folder.
  String? folder;

  /// What git said of [folder]; null where it could not read it.
  CheckoutHere? checkout;

  /// The address of the checkout's repository: its origin, or what was typed where it names none.
  String checkoutAddress = '';

  /// The address typed or picked at a forge.
  String address = '';

  /// What the tasks name a repository that is new to Default; empty for the machine's own choice.
  String name = '';

  /// The repository chosen among [repositories], by its name.
  String? held;

  _Choice? _settled;
  String? _settledAs;

  /// The repository this form put into Default, until its work starts.
  DefaultRepository? _ours;

  bool _left = false;

  _Choice? get _choice {
    final named = name.trim().isEmpty ? null : name.trim();
    switch (place) {
      case DefaultPlace.before:
        final chosen = repositories?.where((each) => each.name == held).firstOrNull;
        return chosen == null ? null : (address: chosen.upstream, name: null, held: chosen.name, checkout: null);
      case DefaultPlace.address:
        final typed = address.trim();
        return typed.isEmpty ? null : (address: typed, name: named, held: null, checkout: null);
      case DefaultPlace.checkout:
        final typed = checkoutAddress.trim();
        if (folder == null || typed.isEmpty) return null;
        // Only the repository the checkout is of starts from its branch: an address typed over it is another one.
        final here = checkout;
        final same = here != null && (sameAddress(typed, here.origin) || sameAddress(typed, here.path));
        return (address: typed, name: named, held: null, checkout: same ? here : null);
    }
  }

  /// Whether the repository on screen is the one the start was given.
  bool get settled => _settled != null && _settled == _choice && _starting.repository == _settledAs && _inDefault;

  /// Whether the start goes on one repository of Default, which another way or another project is not.
  bool get _inDefault => !_starting.inANewCheckout && _starting.startsIn == defaultProject;

  /// Why the first step cannot be left, or null where it can.
  String? get whyNot {
    if (busy) return 'Wait for $machineName to answer.';
    if (settled) return _starting.repositoryProblem;
    if (_choice != null) return null;
    return switch (place) {
      DefaultPlace.before => 'Choose a repository worked on before.',
      DefaultPlace.address => 'Give its address, as git reaches it.',
      DefaultPlace.checkout when folder == null => 'Choose a checkout on this computer.',
      DefaultPlace.checkout => 'Give the address of the checkout’s repository.',
    };
  }

  /// Chooses where the repository is named.
  void choosePlace(DefaultPlace chosen) => _change(() => place = chosen);

  /// Chooses the repository called [chosen] among those Default holds.
  void chooseHeld(String chosen) => _change(() => held = chosen);

  /// Takes what was typed as the address.
  void typeAddress(String typed) => _change(() => address = typed);

  /// Takes what was typed as the address of the checkout's repository.
  void typeCheckoutAddress(String typed) => _change(() {
    checkoutAddress = typed;
    final here = checkout;
    if (here != null && (sameAddress(typed, here.origin) || sameAddress(typed, here.path))) return;
    // What was said of the checkout's own file says nothing of another repository.
    said = null;
    notes = const <String>[];
  });

  /// Takes what was typed as the name its tasks use.
  void callIt(String typed) => _change(() => name = typed);

  void _change(void Function() change) {
    if (busy) return;
    _starting.givenByThePerson = true;
    change();
    _follow();
    notifyListeners();
  }

  /// The start keeps no repository but the one on screen.
  void _follow() {
    if (_settled != null && !settled) {
      _settled = null;
      _starting.dropTheRepository();
    }
  }

  /// Whether what Default holds is read, which keeps nobody from naming a repository meanwhile.
  bool reading = false;

  /// Why what Default holds was not read, in words.
  String? notRead;

  /// Reads what Default holds.
  Future<void> read() async {
    if (reading) return;
    reading = true;
    notRead = null;
    notifyListeners();
    try {
      final found = await _machine.defaultRepositories();
      // Read anew meanwhile by what the person did, that is the later answer.
      repositories ??= found;
    } on Object catch (error) {
      notRead = _whyNot(error);
    } finally {
      reading = false;
      notifyListeners();
    }
  }

  String _whyNot(Object error) => switch (error) {
    VarlinkException(simpleName: 'NoSuchCheckout') =>
      '$machineName finds no checkout in ${saidShown(folder ?? '')} any more. Choose it again.',
    VarlinkException(simpleName: 'NotThatCheckout', :final parameters) => switch (parameters['origin']) {
      final String origin when origin.isNotEmpty =>
        'The checkout in ${saidShown(folder ?? '')} is now one of another repository, ${addressInShort(origin)}. '
            'Choose it again.',
      _ => 'The checkout in ${saidShown(folder ?? '')} no longer names the repository it is of. Choose it again.',
    },
    VarlinkException(:final parameters, :final simpleName) =>
      '$machineName refused it: ${parameters['message'] ?? simpleName}.',
    FeatureNotSupported() => '$machineName runs a Porelo with no default project yet. Update Porelo there.',
    VarlinkDisconnected(:final message) => 'Lost contact with $machineName: $message',
    _ => '$machineName could not answer: ${saidShown('$error')}',
  };

  /// Takes [repository] out of Default.
  Future<void> takeOut(DefaultRepository repository) => _asking(() async {
    final done = await takeOutOfDefault(_machine, machineName, repository.name);
    if (done.refused) {
      problem = done.words;
    } else {
      said = done.words;
      if (_ours?.name == repository.name) _ours = null;
      if (_starting.repository == repository.name) {
        _settled = null;
        _starting.dropTheRepository();
      }
    }
    repositories = await _machine.defaultRepositories();
    _follow();
  });

  /// Picks a repository at a forge of this window into the address.
  Future<void> pickAtAForge() async {
    final picked = await _window.pickAtAForge?.call();
    if (picked != null && !_left) typeAddress(picked);
  }

  /// Asks for a checkout of this computer, and the question a first start in a terminal asks of it. Anything but a yes
  /// leaves the start in Default, on the checkout's origin.
  Future<void> pickACheckout() async {
    if (busy) return;
    final picked = await _pickAFolder();
    if (picked == null || _left) return;
    await _asking(() async {
      _starting.givenByThePerson = true;
      notes = const <String>[];
      folder = picked;
      checkoutAddress = '';
      checkout = await readCheckoutHere(_runGit, picked);
      _follow();
      final String? project;
      try {
        project = await _projectOf(picked);
      } on VarlinkException catch (refusal) {
        if (refusal.simpleName != 'FirstStartRefused') rethrow;
        final detail = refusal.parameters['detail'] as String? ?? refusal.simpleName;
        problem = _ofTheFile.contains(refusal.parameters['reason']) ? _notTaken(detail) : detail;
        return _takeTheOrigin();
      } on FeatureNotSupported {
        said =
            '$machineName runs a Porelo that does not ask about a checkout yet, so this start uses Porelo’s own '
            'settings.';
        return _takeTheOrigin();
      }
      if (_left) return;
      // A machine that keeps a repository of its own in default wrote its porelo.yml: the work starts there, on the
      // repository the checkout is of, never as a project of its own.
      if (project == null || project == defaultProject) return _takeTheOrigin();
      // What this form put in before is not what the work starts on now.
      await _takeBack();
      if (_left) return;
      final why = await _window.startProject(project, notes, checkout?.naming);
      if (why != null) problem = why;
    });
  }

  /// The refusals that say the file itself cannot be used; the others, a checkout that moved on or is none, do not.
  static const Set<String> _ofTheFile = <String>{'NAME_TAKEN', 'NO_NAME', 'FILE_UNREADABLE'};

  static String _notTaken(String why) => '$why This start uses Porelo’s own settings in Default, not that file.';

  /// The project to start in, or null where this start goes on in Default.
  Future<String?> _projectOf(String folder) async {
    final first = await _machine.firstStart(folder);
    if (_left) return null;
    if (first.asks) {
      // A question with nothing a yes could name is a file not taken. It is a warning: it is the person's own file
      // that is not used, and the start goes on without it.
      if (first.refusal.isNotEmpty || first.hash.isEmpty) {
        notes = first.notes;
        problem = first.refusal.isEmpty
            ? 'The ${first.fileWords} in this checkout was not taken, so this start uses Porelo’s own settings in '
                  'Default, not that file. A start in a terminal in this checkout says why.'
            : _notTaken(first.refusal);
        return null;
      }
      if (await _ask(first) != true || _left) {
        said = 'Nothing was written or kept, and the next start in this checkout asks again.';
        return null;
      }
      return _machine.confirmFirstStart(folder, first.hash);
    }
    notes = first.notes;
    if ((first.outcome == FirstStart.known || first.outcome == FirstStart.notDefault) && first.project.isNotEmpty) {
      return first.project;
    }
    said = switch (first.outcome) {
      'NO_PLUGIN' => 'No plugin on this computer can read this checkout, so this start uses Porelo’s own settings.',
      _ => null,
    };
    return null;
  }

  void _takeTheOrigin() {
    checkoutAddress = checkout?.origin ?? '';
    if (checkout == null) {
      problem ??= 'Git could not read this checkout’s origin here, so name its address below.';
    } else if (checkoutAddress.isEmpty) {
      problem ??= 'This checkout names no origin, so name its address below.';
    } else if (whyNotAnAddress(checkoutAddress) case final refused?) {
      // A password in the origin is neither shown nor sent.
      checkoutAddress = '';
      problem ??= refused;
    }
  }

  /// Gives the start the repository on screen, put into Default where it is not there yet; answers whether it has it.
  Future<bool> settle() async {
    final choice = _choice;
    if (choice == null || busy || _left) return false;
    final path = choice.checkout?.path ?? '';
    final from = path.isEmpty ? null : path;
    // An address may have been confirmed since, so a checkout is named again each time the step is left.
    if (settled && from == null) return true;
    await _asking(() async {
      _settled = null;
      if (choice.held == null) {
        if (whyNotAnAddress(choice.address) case final refused?) {
          problem = refused;
          return;
        }
      }
      var there = await _machine.defaultRepositories();
      DefaultRepository? chosen() => there
          .where((each) => choice.held == null ? each.upstream == choice.address : each.name == choice.held)
          .firstOrNull;
      // Chosen again in another way, what this form put in stays, and stays its own.
      final again = chosen();
      if (_ours != null && (again?.name != _ours!.name || again?.upstream != _ours!.upstream)) {
        await _takeBack();
        there = await _machine.defaultRepositories();
      }
      repositories = there;
      var taken = chosen();
      // Its name may stand for another repository by now.
      if (choice.held != null && taken?.upstream != choice.address) {
        problem = '${choice.held} is not in Default any more as it was shown. Choose again.';
        return;
      }
      if (taken == null) {
        try {
          taken = await _machine.addToDefault(choice.address, name: choice.name, checkout: from);
        } on VarlinkDisconnected catch (lost) {
          problem =
              'Lost contact with $machineName: ${lost.message} Whether it put the repository into Default is not '
              'known.';
          return;
        } on VarlinkException catch (refused) {
          // It may have put the repository in and only then failed to keep the addresses: then this form did that.
          try {
            final now = await _machine.defaultRepositories();
            _ours = now
                .where((each) => each.upstream == choice.address && there.every((before) => before.name != each.name))
                .firstOrNull;
            repositories = now;
          } on Object {
            problem = '${_whyNot(refused)} Whether it put the repository into Default is not known.';
            return;
          }
          rethrow;
        }
        // One the machine knew under another address was there before, and is not this form's to take out.
        final added = taken;
        if (there.every((each) => each.name != added.name)) {
          _ours = added;
          repositories = <DefaultRepository>[...there, added];
        }
      } else if (from != null) {
        // What is kept for the checkout's subtrees is taken over for a repository already there too, before the machine
        // is asked whether work can start: that answer and the start both want their addresses.
        await _machine.addToDefault(taken.upstream, checkout: from);
      }
      if (_left) return;
      final project = await _window.readAgain();
      if (_left) return;
      if (project == null) {
        problem = '$machineName does not list default, so work in it cannot start from here now.';
        return _takeBack();
      }
      _settled = choice;
      _settledAs = taken.name;
      _starting.takeInDefault(project, taken.name, checkout: choice.checkout?.putInAs(taken.name));
    });
    return settled && !_left;
  }

  /// Keeps what this form put in: a job names it, or work starts on it.
  void keep() {
    if (_inDefault && _starting.repository == _ours?.name) _ours = null;
  }

  /// Drops the choice, as the start goes another way, and takes out what this form put in.
  Future<void> drop() => _asking(_takeBack);

  /// The form is gone: what it put in goes out, at once or as soon as the machine has answered.
  Future<void> leave() async {
    _left = true;
    if (!busy) await _takeBack();
  }

  Future<void> _takeBack() async {
    _settled = null;
    final ours = _ours;
    if (ours == null) return;
    _ours = null;
    String? words;
    try {
      // By its name alone another repository put in under it meanwhile would go, or one a project names by now.
      final there = (await _machine.defaultRepositories()).where((each) => each.name == ours.name).firstOrNull;
      if (there == null || there.upstream != ours.upstream || there.claimedBy.isNotEmpty) return;
      final done = await takeOutOfDefault(_machine, machineName, ours.name);
      if (done.refused || done.keys) words = done.words;
      if (_left) unawaited(_window.readAgain());
    } on Object {
      words = '${ours.name} could not be taken out of Default again on $machineName, as it did not answer.';
    }
    if (words != null) _left ? _window.say(words) : said = words;
  }

  Future<void> _asking(Future<void> Function() action) async {
    if (busy) return;
    busy = true;
    _saidOf = place;
    problem = null;
    said = null;
    notifyListeners();
    try {
      await action();
    } on Object catch (error) {
      problem = _whyNot(error);
    } finally {
      busy = false;
      notifyListeners();
      // Left meanwhile, whatever was waited for: what was put in before it, or by it, goes out now.
      if (_left) await _takeBack();
    }
  }
}
