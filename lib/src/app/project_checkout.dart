import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'default_sources.dart' show readCheckoutHere;
import 'quiet_after_dispose.dart';
import 'run_here.dart';
import 'start_work.dart';

/// A checkout on this computer that a start in a project goes out from: it names the project's repository it is of, and
/// the branch the work starts at.
class ProjectCheckout extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking the start, and how a checkout is picked and read here.
  ProjectCheckout(this._starting, {required this._pickAFolder, this._runGit = runHere}) {
    _starting.addListener(_follow);
    _follow();
  }

  final StartWork _starting;
  final Future<String?> Function() _pickAFolder;
  final RunHere _runGit;

  /// The project what is kept here belongs to.
  String? _of;

  /// Whether the repository is named by a checkout, rather than chosen among the project's.
  bool shown = false;

  /// The checkout's folder; null while none was picked.
  String? folder;

  /// What git said of it; null where it could not read it.
  CheckoutHere? checkout;

  /// Whether the checkout is being read.
  bool busy = false;

  /// Why the checkout names no repository of the project, in words.
  String? problem;

  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    _starting.removeListener(_follow);
    super.dispose();
  }

  /// Another project begins anew, on the checkout that led to it where one did.
  void _follow() {
    final project = _starting.project?.name;
    if (project == _of) return;
    _of = project;
    shown = false;
    folder = null;
    checkout = null;
    problem = null;
    final here = _starting.checkout;
    final named = here == null || here.path.isEmpty || _starting.inANewCheckout ? null : _repositoryOf(here);
    if (named != null && (_starting.repository ?? named) == named) {
      shown = true;
      folder = here!.path;
      checkout = here;
      if (_starting.repository == null && _starting.offeredRepositories.length > 1) _starting.startFrom(here, named);
    }
    notifyListeners();
  }

  /// The one repository of the project [here] is a checkout of, as the machine itself matches it; null where none is, or
  /// more than one could be.
  String? _repositoryOf(CheckoutHere here) {
    final project = _starting.project;
    if (project == null || project.name == defaultProject) return null;
    final offered = _starting.offeredRepositories;
    final states = project.repositoryStates.where((each) => offered.contains(each.name));
    final same = <String>[
      for (final each in states)
        if (sameAddress(each.upstream, here.origin) || sameAddress(each.upstream, here.path)) each.name,
    ];
    if (same.length == 1) return same.single;
    if (same.isNotEmpty || !here.namedTheProject) return null;
    final itself = states.where(
      (each) => each.upstream.isEmpty && (project.workRepositories.length == 1 || each.name == project.name),
    );
    return itself.length == 1 ? itself.single.name : null;
  }

  /// Why the first step cannot be left, or null where the checkout does not hold it.
  String? get whyNot => !shown
      ? null
      : busy
      ? 'Wait until the checkout is read.'
      : folder == null
      ? 'Choose a checkout on this computer.'
      : problem;

  /// Lets a checkout name the repository.
  void show() {
    if (shown || busy) return;
    shown = true;
    if (_starting.inANewCheckout) unawaited(_starting.chooseWay(StartWay.oneRepository));
    _take();
  }

  /// Leaves the choice to the project's own list, or to another way.
  void hide({bool another = false}) {
    if (!shown || busy) return;
    shown = false;
    if (!another) {
      _starting.dropTheRepository();
      final offered = _starting.offeredRepositories;
      if (offered.length == 1) _starting.chooseRepository(offered.single);
    }
    notifyListeners();
  }

  /// Asks for a checkout of this computer and takes the repository it is of.
  Future<void> pick() async {
    if (busy) return;
    final picked = await _pickAFolder();
    if (picked == null || _gone) return;
    final project = _of;
    busy = true;
    folder = picked;
    checkout = null;
    problem = null;
    _starting.dropTheRepository();
    notifyListeners();
    final read = await readCheckoutHere(_runGit, picked);
    if (_gone) return;
    busy = false;
    if (project != _of) return notifyListeners();
    checkout = read;
    _take();
  }

  void _take() {
    problem = null;
    final here = checkout;
    final named = here == null ? null : _repositoryOf(here);
    if (here != null && named != null) {
      _starting.startFrom(here, named);
    } else {
      _starting.dropTheRepository();
      if (folder != null) {
        problem = here == null
            ? 'Git could not read this checkout here.'
            : 'This checkout is of none of the project’s repositories. Change the project above to work on it.';
      }
    }
    notifyListeners();
  }
}
