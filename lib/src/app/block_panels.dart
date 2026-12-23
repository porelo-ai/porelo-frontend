import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:porelo_block/porelo_block.dart';

import 'window_blocks.dart';

/// A panel of a building block as it was last read whole.
@immutable
class BlockPanelRow {
  /// Takes the block, its panel and what was read of it.
  const BlockPanelRow({
    required this.block,
    required this.panel,
    required this.id,
    required this.machine,
    required this.since,
    required this.urgency,
    required this.title,
    this.project,
  });

  /// Whose panel it is.
  final Block block;

  /// The panel, which draws itself and answers a search.
  final BlockPanel panel;

  /// Names the row among every block's.
  final String id;

  /// The machine's id.
  final String machine;

  /// Since when it waits.
  final DateTime since;

  /// How much it may interrupt.
  final BlockUrgency urgency;

  /// Its title, on one line.
  final String title;

  /// The project on [machine] it is about, or null for none.
  final String? project;
}

/// The panels the building blocks bring into Needs you.
///
/// **A list that cannot be read is unknown, never empty**: the rows last read stay until a read that says the whole
/// list, and only that one says a row is gone.
class BlockPanels extends ChangeNotifier {
  /// Follows the panels of [blocks].
  BlockPanels(this.blocks) {
    for (final block in blocks.all) {
      void read() => _read(block);
      final panels = blocks.listen(block, 'panels', () => block.panels, atOnce: true)..addListener(read);
      _stop.add(() => panels.removeListener(read));
      _read(block);
    }
  }

  /// The window's blocks, each call guarded.
  final WindowBlocks blocks;

  final _stop = <VoidCallback>[];
  final _rows = <Block, List<BlockPanelRow>>{};
  final _whole = <Block>{};
  final _reading = <Block>{};
  final _spokeMeanwhile = <Block>{};
  bool _disposed = false;

  /// The id of the row of [panel] of [block]; no two blocks share one.
  static String rowId(String block, String panel) => 'block ${jsonEncode([block, panel])}';

  /// Every row, as last read: the most urgent first, then the longest waiting, then by machine.
  List<BlockPanelRow> get rows => [for (final each in _rows.values) ...each]..sort(_order);

  /// Whether the list of [block] was read whole now.
  bool readWhole(Block block) => _whole.contains(block);

  /// The names of the blocks whose list was not read whole now.
  List<String> get unread => [
    for (final block in blocks.all)
      if (!_whole.contains(block)) blocks.text(block, 'name', blocks.ask(block, 'name', block.id, () => block.name)),
  ];

  static const _urgencies = [
    BlockUrgency.waiting,
    BlockUrgency.finishedBadly,
    BlockUrgency.finishedWell,
    BlockUrgency.answered,
  ];

  static int _order(BlockPanelRow a, BlockPanelRow b) {
    final byUrgency = _urgencies.indexOf(a.urgency).compareTo(_urgencies.indexOf(b.urgency));
    if (byUrgency != 0) return byUrgency;
    final byTime = a.since.compareTo(b.since);
    if (byTime != 0) return byTime;
    final byMachine = a.machine.compareTo(b.machine);
    return byMachine != 0 ? byMachine : a.id.compareTo(b.id);
  }

  void _read(Block block) {
    if (!_reading.add(block)) {
      _spokeMeanwhile.add(block);
      return;
    }
    try {
      _take(block);
      if (_spokeMeanwhile.remove(block)) {
        // Once more and no further: a block that speaks each time it is asked would be asked without end.
        _take(block);
        if (_spokeMeanwhile.remove(block)) {
          _whole.remove(block);
          blocks.failed(block, 'panels', 'the list changes each time it is read');
        }
      }
    } finally {
      _reading.remove(block);
      _spokeMeanwhile.remove(block);
    }
    WindowBlocks.afterBuild(() {
      if (!_disposed) notifyListeners();
    });
  }

  void _take(Block block) {
    _whole.remove(block);
    final said = blocks.ask<List<BlockPanel>?>(block, 'panels', null, () => List.of(block.panels.value));
    if (said == null) return;
    var whole = said.length <= blockMost;
    final before = {for (final each in _rows[block] ?? const <BlockPanelRow>[]) each.id: each};
    final rows = <String, BlockPanelRow>{};
    for (final panel in blocks.atMost(block, 'panels', said, blockMost)) {
      final id = blocks.ask<String?>(block, 'the id of a panel', null, () => rowId(block.id, panel.id));
      if (id == null) {
        whole = false;
        continue;
      }
      if (rows.containsKey(id)) {
        blocks.failed(block, 'panels', 'two panels of one id, of which the first is shown');
        whole = false;
        continue;
      }
      final row = blocks.ask<BlockPanelRow?>(
        block,
        'a panel',
        null,
        () => BlockPanelRow(
          block: block,
          panel: panel,
          id: id,
          machine: panel.machine,
          since: panel.since,
          urgency: panel.urgency,
          title: blocks.text(block, 'the title of a panel', panel.title),
          project: switch (panel.project) {
            final project? when project.trim().isNotEmpty => blocks.text(block, 'the project of a panel', project),
            _ => null,
          },
        ),
      );
      if (row == null) whole = false;
      if (row ?? before[id] case final kept?) rows[id] = kept;
    }
    if (whole) {
      _whole.add(block);
    } else {
      // What this read does not name is unknown, so it stays: a whole list's worth, so that a fault cannot grow on.
      for (final each in before.values) {
        if (rows.length >= 2 * blockMost) break;
        rows.putIfAbsent(each.id, () => each);
      }
    }
    _rows[block] = List.unmodifiable(rows.values);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final stop in _stop) {
      stop();
    }
    super.dispose();
  }
}
