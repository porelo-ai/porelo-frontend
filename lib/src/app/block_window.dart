import 'package:flutter/foundation.dart';
import 'package:porelo_block/porelo_block.dart';

import 'block_host.dart';
import 'machines.dart';
import 'settings.dart';
import 'shell_model.dart';
import 'window_blocks.dart';

/// The building blocks of this window with the host each was given.
class BlockWindow {
  BlockWindow._(this.blocks, this._hosts);

  /// Makes the blocks [make] names, each over a host of its own.
  factory BlockWindow.of(
    List<Block> Function(BlockHost Function(String id) hostOf) make, {
    required Machines machines,
    required ShellModel shell,
    required Settings settings,
    void Function(String words)? log,
  }) {
    final hosts = <String, WindowBlockHost>{};
    final made = make(
      (id) => hosts.putIfAbsent(id, () => WindowBlockHost(id, machines: machines, shell: shell, settings: settings)),
    );
    return BlockWindow._(WindowBlocks(made, log: log), hosts);
  }

  /// The blocks, each call guarded.
  final WindowBlocks blocks;

  final Map<String, WindowBlockHost> _hosts;

  final _refusals = <String, String>{};
  final _levelRefusals = ValueNotifier<List<String>>(const []);
  var _round = 0;
  var _toldAtStart = false;

  /// The line for each block that keeps another level than the one chosen, until a later level is taken; every
  /// window of the application reads the same lines.
  ValueListenable<List<String>> get levelRefusals => _levelRefusals;

  /// Tells every block the [level] the application starts with, once however many windows start; answers what to say
  /// of those that keep another, nothing for a start already told.
  Future<List<String>> tellAtStart(BlockLogLevel level) {
    if (_toldAtStart) return Future.value(const <String>[]);
    _toldAtStart = true;
    return chooseLevel(level);
  }

  /// Tells every block the [level] the person chose; answers what to say of those that keep another. Of two rounds
  /// under way only the latest keeps its answers.
  Future<List<String>> chooseLevel(BlockLogLevel level) async {
    final round = ++_round;
    final lines = <String>[];
    for (final block in blocks.all) {
      final answer = await blocks.askLater<BlockLevelAnswer>(
        block,
        'level',
        const BlockLevelAnswer(null, whyNot: 'it could not be asked'),
        () => block.level(level),
      );
      if (round != _round) return const <String>[];
      if (answer.whyNot case final whyNot?) {
        final line =
            '${blocks.text(block, 'name', blocks.ask(block, 'name', block.id, () => block.name))} keeps its own log level: '
            // Longer than a title: a reason cut short does not say why.
            '${blocks.text(block, 'what it says', whyNot, most: 1000)}';
        _refusals[block.id] = line;
        lines.add(line);
      } else {
        _refusals.remove(block.id);
      }
      _levelRefusals.value = [..._refusals.values];
    }
    return lines;
  }

  /// Told when a block gave other starts it holds back.
  late final Listenable heldChanged = Listenable.merge([for (final host in _hosts.values) host.heldChanged]);

  /// The starts the blocks hold back on [machine], as they gave them last.
  List<BlockHeldStart> heldStarts(String machine) => [for (final host in _hosts.values) ...host.heldStarts(machine)];

  BlockFrame? _frame;

  /// The frame on screen every block is given, or null for none.
  BlockFrame? get frame => _frame;

  /// Gives every block the frame on screen, or takes it away.
  set frame(BlockFrame? frame) {
    _frame = frame;
    for (final host in _hosts.values) {
      host.frame = frame;
    }
  }

  /// Takes [project], removed for every machine, out of what the blocks are told each machine lists, until it is read
  /// again there.
  void projectGone(String project) {
    for (final host in _hosts.values) {
      host.projectGone(project);
    }
  }

  /// Lets go of the blocks, then of their hosts.
  void dispose() {
    for (final block in blocks.all) {
      blocks.ask(block, 'dispose', null, block.dispose);
    }
    for (final host in _hosts.values) {
      host.dispose();
    }
    _levelRefusals.dispose();
  }
}
