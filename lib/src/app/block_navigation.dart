import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;

import 'shell_model.dart';

/// What happens before the window leaves a building block's page or closes: the block is asked whether it may be left,
/// a block that does not answer is put to the person, and the row of a block's place is unfolded once it has one. The
/// state of a question under way lives here, across calls.
class BlockNavigation {
  /// Constructor taking where the window is, whether it has blocks, how a block's page is asked and the person told
  /// when it does not answer, how a place's row is found, and whether the window is still open.
  BlockNavigation({
    required this.shell,
    required this.hasBlocks,
    required this.asksToLeave,
    required this.mayLeave,
    required this.mayClose,
    required this.askToLeaveAnyway,
    required this.rowsAbove,
    required this.open,
  });

  /// Where the window is, read when it is asked.
  final ShellModel Function() shell;

  /// Whether the window has any building blocks.
  final bool Function() hasBlocks;

  /// Whether the block of [ShellPlace] asks before its page is left.
  final bool Function(ShellPlace place) asksToLeave;

  /// Asks the block of [ShellPlace] whether its page may be left; null where it did not answer.
  final Future<bool?> Function(ShellPlace place) mayLeave;

  /// Asks every block whether the window may close; null where one did not answer.
  final Future<bool?> Function() mayClose;

  /// Puts to the person that a block gave no answer, for leaving a page or for closing the window.
  final Future<bool> Function({required bool closing}) askToLeaveAnyway;

  /// The rows a place's row stands under, or null while it has none.
  final List<String>? Function(ShellPlace place) rowsAbove;

  /// Whether the window is still open.
  final bool Function() open;

  /// The leave question under way, or null; only its own answer counts.
  Object? _leave;
  bool _leaveAnyway = false;
  bool _leaveApproved = false;

  /// The block's place whose row was unfolded last.
  String? _revealedPlace;

  /// How many rows stood above the one unfolded last.
  int _revealedUnder = 0;

  /// Asks the block whose page is shown before anything but another place of it takes its place; false while it asks,
  /// and [resume] goes on once the block allowed it.
  bool beforeNavigation(Section destination, VoidCallback resume, {String? block}) {
    final here = shell().place;
    if (hasBlocks() &&
        !_leaveApproved &&
        here.section == Section.block &&
        !(destination == Section.block && block == here.block) &&
        asksToLeave(here)) {
      unawaited(_askTheBlock(here, resume));
      return false;
    }
    return true;
  }

  Future<void> _askTheBlock(ShellPlace here, VoidCallback resume) async {
    final left = await _mayLeaveBlocks(() => mayLeave(here), closing: false);
    // The person may have gone elsewhere meanwhile: a late answer moves nobody.
    if (!left || !open() || shell().place.key != here.key) return;
    _leaveApproved = true;
    try {
      resume();
    } finally {
      _leaveApproved = false;
    }
  }

  /// Asks every block before the window closes.
  Future<bool> confirmBlocks() async => !hasBlocks() || await _mayLeaveBlocks(mayClose, closing: true);

  /// What [ask] answers, or the person where it failed to answer, or has not answered as they try again: a block that
  /// cannot answer loses nothing by itself and holds nobody for ever.
  Future<bool> _mayLeaveBlocks(Future<bool?> Function() ask, {required bool closing}) async {
    if (_leave != null) return _askAnyway(closing: closing);
    final mine = _leave = Object();
    bool? answer;
    try {
      answer = await ask();
    } finally {
      // One overtaken by the window's own question says nothing any more.
      if (!identical(_leave, mine)) answer = false;
      if (identical(_leave, mine)) _leave = null;
    }
    if (!open()) return false;
    return answer ?? await _askAnyway(closing: closing);
  }

  Future<bool> _askAnyway({required bool closing}) async {
    if (_leaveAnyway) return false;
    _leaveAnyway = true;
    _leave = null;
    try {
      return await askToLeaveAnyway(closing: closing);
    } finally {
      _leaveAnyway = false;
    }
  }

  /// Unfolds what the row of a block's place newly opened stands under, once it has a row; the fold the person makes
  /// while there then stands.
  void revealTheBlocksRow() {
    final place = shell().place;
    if (place.section != Section.block) {
      _revealedPlace = null;
      return;
    }
    final above = rowsAbove(place);
    if (above == null) return;
    // A row above stands for the place until its own row is there, which another block's change can come before.
    if (_revealedPlace == place.key && above.length <= _revealedUnder) return;
    _revealedPlace = place.key;
    _revealedUnder = above.length;
    shell().unfold(above);
  }
}
