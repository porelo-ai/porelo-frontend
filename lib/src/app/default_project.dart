import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'machines.dart';
import 'shell_model.dart';

/// What `default` holds on each machine, as the page of `default` shows it, and taking a repository out of it. The
/// state lives here across redraws.
class DefaultProject {
  /// Constructor taking the machines watched and the window's place, and the window's ways to take a repository out of
  /// `default` through a machine's backend and say what came of it, to say a thing on a machine, to say a machine is
  /// not watched yet, to redraw, and whether the window is still open.
  DefaultProject({
    required this.machines,
    required this.shell,
    required this.takeOut,
    required this.say,
    required this.notWatchedYet,
    required this.changed,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is, which what `default` holds is read for.
  final ShellModel shell;

  /// Takes the repository named out of `default` on the machine named, through its backend, and answers in words what
  /// came of it.
  final Future<String> Function(FleetBackend backend, String machine, String repository) takeOut;

  /// Says words in the status line of a machine.
  final void Function(String words, {Machine? on}) say;

  /// Says [Machine] is not watched yet, so nothing is done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Redraws what shows `default`.
  final VoidCallback changed;

  /// Whether the window is still open.
  final bool Function() open;

  final _inDefault = <String, List<DefaultRepository>?>{};
  ShellPlace? _at;

  /// The machines, by name, a repository is being taken out of `default` on: one at a time, as the dialog does.
  final taking = <String>{};

  /// What `default` holds on [machine], read once its page is drawn at this place, and again after each removal.
  List<DefaultRepository>? on(Machine machine) {
    if (!identical(_at, shell.place)) {
      _at = shell.place;
      _inDefault.clear();
    }
    if (!_inDefault.containsKey(machine.name)) {
      _inDefault[machine.name] = null;
      unawaited(_read(machine));
    }
    return _inDefault[machine.name];
  }

  Future<void> _read(Machine machine) async {
    final at = _at;
    try {
      final backend = machines.watching(machine)?.backend;
      if (backend == null || !offeredBy(backend, PoreloFunction.projects)) return;
      final found = await backend.defaultRepositories();
      if (open() && identical(at, _at)) {
        _inDefault[machine.name] = found;
        changed();
      }
    } on Object catch (error) {
      // Each row says its upstream alone, as the machine's list of projects gives it; read again when the page is
      // opened again or a repository is taken out.
      if (open() && identical(at, _at)) {
        say('${machine.name} did not say what default holds: $error', on: machine);
      }
    }
  }

  /// Takes [repository] out of `default` on [machine] from its row, says what that came to, and reads again.
  Future<void> takeOutOfDefault(Machine machine, String repository) async {
    // A second one while the first runs would answer "not in default any more" over the first one's words.
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    if (!taking.add(machine.name)) return;
    changed();
    String said;
    try {
      said = await takeOut(fleet.backend, machine.name, repository);
    } on Exception catch (error) {
      said = '$repository could not be taken out of default on ${machine.name}: $error';
    } finally {
      taking.remove(machine.name);
      if (open()) changed();
    }
    await _read(machine);
    // Refreshed first: a refresh announces itself, and the answer should be said last.
    await fleet.refresh();
    fleet.say(said);
  }
}
