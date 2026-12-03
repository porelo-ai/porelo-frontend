import 'package:flutter/widgets.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart' show Task;

import 'block_panels.dart';
import 'machines.dart';
import 'window_blocks.dart';

/// What the building blocks say of tasks. Each block is asked once for a task and again only after its own `tasks`
/// spoke, so a list drawn often asks nobody.
class BlockTasks extends ChangeNotifier {
  /// Follows what [blocks] say of tasks; its panels say whether a block can bring the row of an end it reports.
  BlockTasks(this.blocks, this._panels) {
    for (final block in blocks.all) {
      final about = _About();
      _about[block] = about;
      void spoke() {
        if (about.asking) {
          // One that speaks each time it is asked would be asked without end.
          if (about.restless) return;
          about
            ..clear()
            ..spokeMeanwhile = true;
          return;
        }
        about
          ..restless = false
          ..clear();
        _tell();
      }

      final tasks = blocks.listen(block, 'tasks', () => block.tasks, atOnce: true)..addListener(spoke);
      _stop.add(() => tasks.removeListener(spoke));
    }
  }

  /// The window's blocks, each call guarded.
  final WindowBlocks blocks;

  final BlockPanels _panels;
  final _about = <Block, _About>{};
  final _stop = <VoidCallback>[];
  bool _disposed = false;

  void _tell() => WindowBlocks.afterBuild(() {
    if (!_disposed) notifyListeners();
  });

  /// The most tasks one block's answers are kept for; past it they are asked anew.
  static const _most = 2000;

  /// How a block is told of [task] on [machine], so no machine's task is taken for another's.
  static BlockTask named(Machine machine, Task task) =>
      BlockTask(machine: machine.name, project: task.project, name: task.name);

  T _ask<T>(Block block, Map<BlockTask, T> kept, BlockTask task, String what, T otherwise, T Function() call) {
    if (kept.containsKey(task)) return kept[task] as T;
    final about = _about[block]!;
    if (kept.length >= _most) kept.clear();
    // Asked from within another question, the outer one hears what is said meanwhile.
    if (about.asking) return blocks.ask(block, what, otherwise, call);
    about
      ..asking = true
      ..spokeMeanwhile = false;
    var answer = otherwise;
    var changed = false;
    try {
      answer = blocks.ask(block, what, otherwise, call);
      if (about.spokeMeanwhile) {
        about.spokeMeanwhile = false;
        answer = blocks.ask(block, what, otherwise, call);
        if (about.spokeMeanwhile) {
          about.restless = true;
          answer = otherwise;
          blocks.failed(block, what, 'the answer changes each time it is asked for');
        }
        changed = true;
      }
    } finally {
      about.asking = false;
    }
    kept[task] = answer;
    if (changed) _tell();
    return answer;
  }

  /// The elements [task] carries at [slot], each with its block.
  List<(Block, WidgetBuilder)> at(BlockSlot slot, BlockTask task) => [
    for (final MapEntry(key: block, value: about) in _about.entries)
      if (_ask(
            block,
            about.decorations,
            task,
            'decorate',
            const <BlockSlot, WidgetBuilder>{},
            () => Map.of(block.decorate(task)),
          )[slot]
          case final builder?)
        (block, builder),
  ];

  /// Whether [task] may push as the first block that knows says, or null where none does.
  bool? mayPush(BlockTask task) {
    for (final MapEntry(key: block, value: about) in _about.entries) {
      final said = _ask<bool?>(block, about.mayPush, task, 'taskFacts', null, () => block.taskFacts(task)?.mayPush);
      if (said != null) return said;
    }
    return null;
  }

  /// Whether a block reports [task]'s end itself. One whose panels cannot be read now cannot bring the row, so the
  /// window says the end: an end said twice is settled twice, one said nowhere is lost.
  bool reportsEnd(BlockTask task) => _about.entries.any(
    (each) =>
        _panels.readWhole(each.key) &&
        _ask(
          each.key,
          each.value.reports,
          task,
          'reports',
          const <BlockReported>{},
          () => Set.of(each.key.reports(task)),
        ).contains(BlockReported.end),
  );

  @override
  void dispose() {
    _disposed = true;
    for (final stop in _stop) {
      stop();
    }
    super.dispose();
  }
}

class _About {
  bool asking = false;
  bool spokeMeanwhile = false;

  /// Whether it spoke even when asked anew, so what it says while asked is no longer heard.
  bool restless = false;
  final decorations = <BlockTask, Map<BlockSlot, WidgetBuilder>>{};
  final mayPush = <BlockTask, bool?>{};
  final reports = <BlockTask, Set<BlockReported>>{};

  void clear() {
    decorations.clear();
    mayPush.clear();
    reports.clear();
  }
}
