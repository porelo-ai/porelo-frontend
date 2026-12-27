import 'dart:io';

import 'package:flutter/foundation.dart';

import '../wire/backend.dart' show NotNow;
import 'machines.dart';
import 'quiet_after_dispose.dart';
import 'run_here.dart' show WorkspaceRefused;
import 'wsl.dart';

/// A requested start or stop of this computer's listed Porelo VM, with its host's answer and output.
class VmLife extends ChangeNotifier with QuietAfterDispose {
  /// Takes the saved machine, its list, the requested action and the operations record.
  VmLife({required this.machines, required this.machine, required this.start, required this.record});

  /// The list that owns the connection and the operation lock.
  final Machines machines;

  /// The saved entry to act on, never a VM chosen from another list.
  final Machine machine;

  /// Whether the person pressed Start rather than Stop.
  final bool start;

  /// Keeps each command with its output and failure, even after the dialog closed.
  final void Function(String line, String said, String? problem) record;

  /// Whether the host or the command is still being waited for.
  bool busy = false;

  /// Whether the requested state was read back from the host.
  bool done = false;

  /// What failed and how to try again, or null where nothing failed.
  String? problem;

  /// What the window is waiting for now, in words apart from the command's output.
  String? now;

  /// The VM's assigned memory, as Lima listed it; absent for WSL and where Lima names none.
  String? memory;

  /// Whether the host read succeeded and a stop can be confirmed.
  bool read = false;

  /// Every line printed by the requested command, in order.
  final List<String> output = [];

  /// The VM's name, or the distribution's, as the host takes it.
  String get name => machine.isLima ? machine.vm : machine.distribution;

  /// The person's word for what is started or stopped.
  String get what => machine.isLima ? 'VM' : 'distribution';

  List<String> get _arguments => machine.isLima
      ? [start ? 'start' : 'stop', name]
      : start
      ? Wsl.runIn(name, const ['true']).sublist(1)
      : ['--terminate', name];

  /// The command as it can be copied into Terminal or PowerShell, without running a shell here.
  String get line {
    String quote(String word) => RegExp(r'^[A-Za-z0-9._/-]+$').hasMatch(word)
        ? word
        : machine.isLima
        ? "'${word.replaceAll("'", "'\\''")}'"
        : "'${word.replaceAll("'", "''")}'";
    return [machine.isLima ? 'limactl' : 'wsl.exe', ..._arguments.map(quote)].join(' ');
  }

  /// Reads the state and memory before the person confirms a stop; no call goes into the guest.
  Future<void> load() async {
    if (busy) return;
    busy = true;
    read = false;
    memory = null;
    problem = null;
    notifyListeners();
    try {
      final state = await machines.readVm(machine);
      memory = state.memory;
      if (!state.running) throw NotNow('The $what is already stopped. Close this dialog to see its page.');
      read = true;
    } on Object catch (error) {
      problem = _words(error);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Runs only after the person's press and verifies the state before releasing the connection lock.
  Future<void> run() async {
    if (busy) return;
    busy = true;
    problem = null;
    now = 'Reading its state…';
    output.clear();
    notifyListeners();
    String? ranLine;
    try {
      await machines.changeVm(machine, () async {
        final before = await machines.readVm(machine);
        if (before.running == start) return;
        now = null;
        notifyListeners();
        void take(String words) {
          output.add(words);
          notifyListeners();
        }

        int code;
        try {
          ranLine = line;
          if (machine.isLima) {
            final program = machines.lima.limactl;
            if (program == null) throw const NotNow('Lima was not found. Check that Lima is installed and try again.');
            code = await machines.lima.live(program, _arguments, onLine: take);
          } else {
            final answer = start ? await machines.wsl.inside(name, const ['true']) : await machines.wsl.terminate(name);
            code = answer.code;
            final said = answer.printed.trimRight();
            if (said.isNotEmpty) take(said);
          }
        } on Object catch (error) {
          take(_words(error));
          rethrow;
        }
        if (code != 0) {
          throw NotNow(
            '$line ended with exit $code. '
            '${output.isEmpty ? '' : '${output.last}\n'}Check the output below, then try again.',
          );
        }
        now = 'Checking whether the $what is ${start ? 'running' : 'stopped'}…';
        notifyListeners();
        final after = await machines.readVm(machine);
        if (after.running != start) {
          throw NotNow(
            'The host still lists the $what as ${after.running ? 'running' : 'stopped'}. '
            'Check the output below, then try again.',
          );
        }
        now = start ? 'Connecting to Porelo…' : 'Reading its stopped state…';
        notifyListeners();
      });
      done = true;
    } on Object catch (error) {
      problem = _words(error);
    } finally {
      if (ranLine case final ran?) record(ran, output.join('\n'), problem);
      busy = false;
      notifyListeners();
    }
  }

  static String _words(Object error) => switch (error) {
    NotNow(:final message) => message,
    WorkspaceRefused(:final words) => words,
    ProcessException(:final message) => 'The command could not start: $message. Check the command below and try again.',
    _ => 'The host could not finish this request: $error. Close this dialog and try again from the machine page.',
  };
}
