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
    final underWay = <(String, String)>{};
    final made = make(
      (id) => hosts.putIfAbsent(
        id,
        () => WindowBlockHost(id, machines: machines, shell: shell, settings: settings, startsUnderWay: underWay),
      ),
    );
    return BlockWindow._(WindowBlocks(made, log: log), hosts);
  }

  /// The blocks, each call guarded.
  final WindowBlocks blocks;

  final Map<String, WindowBlockHost> _hosts;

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
  }
}
