import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'branch_review.dart';
import 'checkout_subtrees.dart' show whyNotAnAddress;
import 'fleet_backend.dart';
import 'lost_contact.dart';
import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'start_work.dart';

/// Where the one repository of a start in Default is named.
enum DefaultPlace {
  /// A checkout on the machine.
  checkout,

  /// One worked on before, which Default holds.
  before,

  /// Its address, typed or picked at a forge.
  address,
}

/// What a start in Default needs of the window around it.
class DefaultStart {
  /// Constructor taking the machine's name, how it is read again, and where words go once the form is gone.
  const DefaultStart({
    required this.machineName,
    required this.readAgain,
    required this.say,
    this.thisComputer = false,
    this.inAVmOfThisMac = false,
    this.pickAtAForge,
    this.called,
  });

  /// What a person calls the task whose container is named; null where the machine's tasks are not known.
  final String Function(String container)? called;

  /// The machine, as the person reads it.
  final String machineName;

  /// Reads the machine again and answers Default as it then lists it, or null where it lists none.
  final Future<Project?> Function() readAgain;

  /// Says words where the form is gone.
  final void Function(String words) say;

  /// Whether the machine is this computer.
  final bool thisComputer;

  /// Whether the machine is a Lima VM of this Mac, to which the Mac's own folders are closed.
  final bool inAVmOfThisMac;

  /// Lets the person pick a repository at a forge of this window, and answers its address.
  final Future<String?> Function()? pickAtAForge;
}

/// Takes [name] out of `default` on [machine], called [machineName], and says what that came to, in the words the
/// dialog of default's repositories and their rows share.
///
/// Refused while a task of default works on it, which is said as not taken out, the task as [called] says.
Future<({String words, bool refused, bool keys})> takeOutOfDefault(
  FleetBackend machine,
  String machineName,
  String name, {
  String Function(String container)? called,
}) async {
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
  } on DaemonRefusal catch (refusal) {
    final tasks = [
      for (final task in refusal.parameters['tasks'] as List<dynamic>? ?? const [])
        called?.call('$task') ?? taskNameShown(['$task']),
    ];
    return (
      // Gone already is no refusal: what was asked for is so.
      refused: refusal.name != 'NoSuchDefaultRepository',
      keys: false,
      words: switch (refusal.name) {
        'DefaultRepositoryInUse' =>
          'Tasks of default still work on $name: '
              '${tasks.join(', ')}. It stays in default until '
              'they are removed.',
        'NoSuchDefaultRepository' => '$name was not in default any more.',
        _ => '$machineName refused it: ${refusal.parameters['message'] ?? refusal.name}.',
      },
    );
  }
}

// What is chosen: a checkout, an address, or the entry Default holds, whose address is then what it was shown with.
typedef _Choice = ({String? address, String? name, String? held, CheckoutHere? checkout});

/// The one repository a start in Default works on, chosen on the form's first step.
///
/// **Nothing is put into Default while a person chooses**: [settle] does it once they go on, and what it put in goes
/// out again unless the work started.
class DefaultSources extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking the start it chooses for, the window's part, the question of a first start, and how a checkout
  /// is chosen on the machine, which says its branch and its origin.
  DefaultSources(this._starting, this._window, {required this._ask, required this._chooseACheckout})
    : _machine = _starting.openedOn! {
    _starting.addListener(_followTheBranch);
    if (_starting.hasDefaultRepository(_machine)) place = DefaultPlace.before;
    // A review that did not start opens the form again on its checkout.
    if (_starting.reviewedCheckout case final here?) {
      folder = here.path;
      checkout = here;
      _followTheBranch();
    }
  }

  final StartWork _starting;
  final DefaultStart _window;
  final FleetBackend _machine;
  final Future<bool?> Function(FirstStart first) _ask;
  final Future<CheckoutReading?> Function() _chooseACheckout;

  /// The machine, as the person reads it.
  String get machineName => _window.machineName;

  /// Whether the machine is this computer.
  bool get thisComputer => _window.thisComputer;

  /// Whether the machine is a Lima VM of this Mac.
  bool get inAVmOfThisMac => _window.inAVmOfThisMac;

  /// Whether a repository can be picked at a forge of this window.
  bool get picksAtAForge => _window.pickAtAForge != null;

  /// Where the repository is named.
  late DefaultPlace place = _starting.readsFolders ? DefaultPlace.checkout : DefaultPlace.before;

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

  /// The checkout chosen on the machine, by its folder.
  String? folder;

  /// What the machine said of [folder]; null while none is chosen.
  CheckoutHere? checkout;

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

  /// What [_ours] was entered by: the address sent, or the checkout's path.
  String? _oursBy;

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
        // Entered by itself, never by its origin: approved work goes back into it.
        final here = checkout;
        return here == null ? null : (address: null, name: named, held: null, checkout: here);
    }
  }

  /// Whether the repository on screen is the one the start was given.
  bool get settled => _settled != null && _settled == _choice && _starting.repository == _settledAs && _inDefault;

  /// Whether the start goes on one repository of Default, which another way or another project is not.
  bool get _inDefault => !_starting.inANewCheckout && _starting.startsIn == defaultProject;

  /// Why the first step cannot be left, or null where it can.
  String? get whyNot {
    if (busy) return 'Wait for $machineName to answer.';
    // The machine takes a review from the checkout itself, which is put into Default for work alone.
    if (pullRequest != null) return _starting.repositoryProblem;
    if (settled) return _starting.repositoryProblem;
    if (_choice != null) return null;
    return switch (place) {
      DefaultPlace.before => 'Choose a repository worked on before.',
      DefaultPlace.address => 'Give its address, as git reaches it.',
      DefaultPlace.checkout => 'Choose a checkout on $machineName.',
    };
  }

  /// Chooses where the repository is named.
  void choosePlace(DefaultPlace chosen) => _change(() {
    if (chosen != place) _starting.online = false;
    _starting.review(null);
    place = chosen;
  });

  /// Chooses the repository called [chosen] among those Default holds.
  void chooseHeld(String chosen) {
    if (busy) return;
    _change(() {
      if (chosen != held) _starting.online = false;
      held = chosen;
    });
    unawaited(_readTheHeldCheckout());
  }

  /// Chooses the repository the form was opened for, and none where its checkout is gone.
  Future<void> _chooseTheOpened(String chosen) async {
    if (busy) return;
    // The window's choice, not the person's: leaving the form untouched asks about nothing.
    held = chosen;
    _followTheBranch();
    _follow();
    notifyListeners();
    final at = _heldCheckout?.upstream;
    if (at == null) return;
    await _asking(_readTheHeldCheckout);
    if (held != chosen || !_heldGone.contains(at)) return;
    problem = _heldNotRead[at];
    held = null;
    _follow();
    notifyListeners();
  }

  /// The entry chosen among [repositories] where it is a checkout on the machine.
  DefaultRepository? get _heldCheckout => place != DefaultPlace.before
      ? null
      : repositories?.where((each) => each.name == held && each.source == 'CHECKOUT').firstOrNull;

  /// The folder of the checkout the work starts from; null where it starts from an address or none is chosen.
  String? get startsFrom => place == DefaultPlace.checkout ? folder : _heldCheckout?.upstream;

  /// What the machine said of the checkouts of [repositories], by their folder.
  final _heldRead = <String, CheckoutReading>{};

  CheckoutHere? get _heldHere => switch (_heldRead[startsFrom]) {
    null => null,
    final read => CheckoutHere(branch: read.branch, origin: read.origin, central: read.central, path: read.path),
  };

  /// Why the checkout of an entry was not read, by its folder.
  final _heldNotRead = <String, String>{};
  final _heldGone = <String>{};

  /// Where online work from the checkout on screen goes; empty where the machine names no address, null while it said
  /// nothing.
  String? get central => switch (startsFrom) {
    null => null,
    final at => place == DefaultPlace.checkout ? checkout?.central : _heldRead[at]?.central,
  };

  /// Whether guarded or online is chosen for the start: only for one from a checkout on the machine.
  bool get offersTheClass => place == DefaultPlace.checkout ? checkout != null : _heldCheckout != null;

  /// Why [central] is not known, in words; null where it is, or the machine is still asked.
  String? get centralNotRead => place == DefaultPlace.before ? _heldNotRead[startsFrom] : null;

  /// The pull requests open from the branch of the checkout on screen.
  late final BranchReview pullRequests = BranchReview(_machine.sources.openPullRequests)..addListener(_followThePicked);

  /// Takes the picked one as the list has it now: another task may review it again, or none.
  void _followThePicked() {
    final picked = pullRequest;
    final now = pullRequests.rows.where((each) => each.url == picked?.url).firstOrNull;
    if (picked == null || now == null || identical(now, picked)) return;
    final before = online;
    _starting.review(now, of: _starting.reviewedCheckout);
    if (online != before || now.reviewedBy != picked.reviewedBy) _starting.dropTheRepository();
  }

  /// The one picked of [pullRequests], which is reviewed in place of work on its branch; null for that work.
  OpenPullRequest? get pullRequest => _starting.reviewing;

  /// Picks the pull request to be reviewed, or work on the branch with null.
  void pickPullRequest(OpenPullRequest? picked) => _change(() {
    _starting.review(picked, of: checkout);
    // Named to the machine for work alone, and again once that is chosen.
    _settled = null;
    _starting.dropTheRepository();
  });

  /// Chooses the branch the start goes out from.
  void chooseBranch(String branch) {
    final here = checkout;
    if (here == null || branch == here.branch) return;
    _change(() {
      _starting.review(null);
      checkout = CheckoutHere(branch: branch, origin: here.origin, central: here.central, path: here.path);
    });
  }

  /// Whether the work goes to the central forge at once, without a review, or the review is an online one.
  bool get online => _starting.online;

  /// The class the task that reviews [pullRequest] again keeps, guarded or online; null where none does or it is not
  /// known.
  String? get reviewersClass => _starting.reviewersClass;

  /// What a person calls [task] of Default, which reviewed a pull request.
  String reviewerShown(String task) => _starting.reviewerShown(task);

  /// Chooses whether the work goes to the central forge at once, or the review is online; the machine is asked anew
  /// what that takes. A review needs no central forge, and one by a task that is there keeps its class.
  void goOnline({required bool chosen}) {
    if (busy || chosen == online || reviewersClass != null) return;
    if (pullRequest == null && chosen && (central ?? '').isEmpty) return;
    _change(() {
      _starting.online = chosen;
      _settled = null;
      _starting.dropTheRepository();
    });
  }

  /// Asks the machine where online work from the entry chosen would go.
  Future<void> _readTheHeldCheckout() async {
    final at = _heldCheckout?.upstream;
    if (at == null || _heldRead.containsKey(at)) return;
    _heldNotRead.remove(at);
    _heldGone.remove(at);
    try {
      final read = await _machine.sources.checkout(at);
      if (_left || !_inDefault || _starting.openedOn != _machine) return;
      _heldRead[at] = read;
    } on Object catch (error) {
      if (_left || !_inDefault || _starting.openedOn != _machine) return;
      final gone = switch (error) {
        FolderRefused(reason: 'NO_ACCESS') => false,
        FolderRefused() || DaemonRefusal(name: 'NoSuchCheckout') => true,
        _ => false,
      };
      _heldNotRead[at] = switch (error) {
        FolderRefused(reason: 'NO_ACCESS') => '${saidShown(at)} cannot be opened by your account on $machineName.',
        FolderRefused() ||
        DaemonRefusal(name: 'NoSuchCheckout') => '$machineName finds no checkout in ${saidShown(at)} any more.',
        _ => _whyNot(error),
      };
      if (gone) _heldGone.add(at);
    }
    notifyListeners();
  }

  /// Takes what was typed as the address.
  void typeAddress(String typed) => _change(() => address = typed);

  /// Takes what was typed as the name its tasks use.
  void callIt(String typed) => _change(() => name = typed);

  void _change(void Function() change) {
    if (busy) return;
    _starting.givenByThePerson = true;
    change();
    _followTheBranch();
    _follow();
    notifyListeners();
  }

  /// Whether pull requests can be open from the checkout: it names a forge, as its origin or as the one of its own
  /// settings.
  bool get hasPullRequests =>
      checkout?.branch != null && ((checkout?.origin ?? '').isNotEmpty || (checkout?.central ?? '').isNotEmpty);

  /// Reads them only while the start is one in Default, so another project keeps no answer of this one's.
  void _followTheBranch() => place == DefaultPlace.checkout && _inDefault && hasPullRequests
      ? pullRequests.follow(folder, checkout?.branch)
      : pullRequests.follow(null, null);

  @override
  void dispose() {
    _starting.removeListener(_followTheBranch);
    pullRequests.dispose();
    super.dispose();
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
    if (reading || _left) return;
    reading = true;
    notRead = null;
    notifyListeners();
    try {
      final found = await _machine.defaultRepositories();
      if (_left || !_inDefault || _starting.openedOn != _machine) return;
      // Read anew meanwhile by what the person did, that is the later answer.
      repositories ??= found;
      final chosen = _starting.takeDefaultRepository(_machine);
      if (chosen != null) {
        place = DefaultPlace.before;
        if (repositories!.any((each) => each.name == chosen)) {
          await _chooseTheOpened(chosen);
        } else {
          _saidOf = place;
          problem = '$chosen is not in Default any more as it was shown. Choose again.';
          notifyListeners();
        }
      }
    } on Object catch (error) {
      if (!_left) notRead = _whyNot(error);
    } finally {
      reading = false;
      notifyListeners();
    }
  }

  String _whyNot(Object error) => switch (error) {
    DaemonRefusal(name: 'NoSuchCheckout') =>
      '$machineName finds no checkout in ${saidShown(startsFrom ?? '')} any more. Choose it again.',
    DaemonRefusal(name: 'InvalidParameter', parameters: {'parameter': 'checkout'}) =>
      'The checkout in ${saidShown(startsFrom ?? '')} holds no commit yet, so no work can start from it. Commit there '
          'first.',
    DaemonRefusal(:final parameters, :final name) => '$machineName refused it: ${parameters['message'] ?? name}.',
    FeatureNotSupported() => '$machineName runs a Porelo with no default project yet. Update Porelo there.',
    final Disconnected lost => lostContact(lost, machineName),
    _ => '$machineName could not answer: ${saidShown('$error')}',
  };

  /// Takes [repository] out of Default.
  Future<void> takeOut(DefaultRepository repository) => _asking(() async {
    final done = await takeOutOfDefault(_machine, machineName, repository.name, called: _window.called);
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

  /// Asks for a checkout of the machine, and whether a `porelo.yml` is written for one nothing is configured in.
  /// **The start stays in Default, on the checkout itself, whatever project its repository belongs to.**
  Future<void> pickACheckout() async {
    if (busy) return;
    final picked = await _chooseACheckout();
    if (picked == null || _left) return;
    await _asking(() async {
      _starting.givenByThePerson = true;
      if (picked.path != folder) _starting.online = false;
      _starting.review(null);
      notes = const <String>[];
      folder = picked.path;
      // On no branch none is named, and the machine's choice is said where the work starts.
      checkout = CheckoutHere(branch: picked.branch, origin: picked.origin, central: picked.central, path: picked.path);
      // Read again it may name no address any more, and then nothing can go there.
      if (picked.central.isEmpty) _starting.online = false;
      // Chosen anew, the same checkout is read again too.
      pullRequests.follow(null, null);
      _followTheBranch();
      _follow();
      try {
        await _askAboutItsSettings(picked.path);
      } on DaemonRefusal catch (refusal) {
        if (refusal.name != 'FirstStartRefused') rethrow;
        problem = refusal.parameters['detail'] as String? ?? refusal.name;
      } on FeatureNotSupported {
        said =
            '$machineName runs a Porelo that does not ask about a checkout yet, so this start uses Porelo’s own '
            'settings.';
      }
    });
  }

  /// Asks the machine what it knows of [folder], and the person only whether a new `porelo.yml` is written, whose yes
  /// stays in Default.
  Future<void> _askAboutItsSettings(String folder) async {
    final first = await _machine.firstStart(folder);
    if (_left) return;
    // A question shows them itself.
    if (!first.asks) notes = [...first.problems, ...first.notes];
    if (first.asks) {
      if (await _ask(first) == true && !_left) {
        await _machine.confirmFirstStart(folder, first.hash);
      } else {
        said = 'Nothing was written or kept, and the next start in this checkout asks again.';
      }
    } else if (first.outcome == 'NO_PLUGIN') {
      said = 'No plugin on $machineName can read this checkout, so this start uses Porelo’s own settings.';
    }
  }

  /// Gives the start the repository on screen, put into Default where it is not there yet; answers whether it has it.
  Future<bool> settle() async {
    final choice = _choice;
    if (choice == null || busy || _left) return false;
    if (pullRequest != null) {
      if (_ours != null) await _asking(_takeBack);
      // What was missing may be there by now.
      if (_starting.reviewCannotBeOnline) await _asking(_starting.askAgain);
      return !_left;
    }
    final path = choice.checkout?.path;
    // An address may have been confirmed since, so a checkout is named again each time the step is left.
    if (settled && path == null && !online) return true;
    await _asking(() async {
      _settled = null;
      if (choice.held == null && path == null) {
        if (whyNotAnAddress(choice.address!) case final refused?) {
          problem = refused;
          return;
        }
      }
      // Chosen again in another way, what this form put in stays, and stays its own.
      final again = choice.held == null ? _oursBy == (path ?? choice.address) : _ours?.name == choice.held;
      if (_ours != null && !again) await _takeBack();
      final there = repositories = await _machine.defaultRepositories();
      final DefaultRepository taken;
      if (choice.held case final held?) {
        final still = there.where((each) => each.name == held && each.upstream == choice.address).firstOrNull;
        // Its name may stand for another repository by now.
        if (still == null) {
          problem = '$held is not in Default any more as it was shown. Choose again.';
          return;
        }
        // Named by its folder again, the entry takes over what was confirmed for the checkout's subtrees.
        if (online && still.source == 'CHECKOUT') await _machine.addToDefault(checkout: still.upstream);
        taken = still;
      } else {
        final entered = await _enter(choice, there);
        if (entered == null) return;
        taken = entered;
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
      final from = choice.checkout ?? (online ? _heldHere : null);
      _starting.takeInDefault(project, taken.name, checkout: from?.putInAs(taken.name));
    });
    return settled && !_left;
  }

  /// Has the machine enter [choice], where Default held [there] before; null where [problem] says why it did not. One
  /// the machine knew already is answered as it stands, and is not this form's to take out.
  Future<DefaultRepository?> _enter(_Choice choice, List<DefaultRepository> there) async {
    final by = choice.checkout?.path ?? choice.address!;
    bool isNew(DefaultRepository entry) => there.every((before) => before.name != entry.name);
    try {
      final entered = await _machine.addToDefault(
        upstream: choice.address,
        checkout: choice.checkout?.path,
        name: choice.name,
      );
      if (isNew(entered)) {
        _takeAsOurs(entered, by);
        repositories = <DefaultRepository>[...there, entered];
      }
      return entered;
    } on Disconnected catch (lost) {
      problem = '${lostContact(lost, machineName)} Whether it put the repository into Default is not known.';
      return null;
    } on DaemonRefusal catch (refused) {
      // It may have put the repository in and only then failed to keep the addresses: then this form did that.
      try {
        final now = repositories = await _machine.defaultRepositories();
        final entered = now.where((each) => each.upstream == by && isNew(each)).firstOrNull;
        if (entered != null) _takeAsOurs(entered, by);
      } on Object {
        problem = '${_whyNot(refused)} Whether it put the repository into Default is not known.';
        return null;
      }
      rethrow;
    }
  }

  void _takeAsOurs(DefaultRepository entered, String by) {
    _ours = entered;
    _oursBy = by;
  }

  /// Keeps what this form put in: work starts on it.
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
      // By its name alone another repository put in under it meanwhile would go.
      final there = (await _machine.defaultRepositories()).where((each) => each.name == ours.name).firstOrNull;
      if (there == null || there.upstream != ours.upstream) return;
      final done = await takeOutOfDefault(_machine, machineName, ours.name, called: _window.called);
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
