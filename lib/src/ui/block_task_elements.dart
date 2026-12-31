import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';

import '../app/block_tasks.dart';
import 'block_element.dart';
import 'tokens.dart';

/// What the building blocks put at [slot] of [task], none where nothing does.
List<Widget> blockTaskElements(BlockTasks? tasks, BlockTask? task, BlockSlot slot) => [
  if ((tasks, task) case (final tasks?, final task?))
    for (final (block, builder) in tasks.at(slot, task))
      ConstrainedBox(
        key: ValueKey(('block element', block.id, slot, task)),
        constraints: BoxConstraints(
          maxHeight: slot == BlockSlot.terminalBar ? Sizes.blockTerminalBar : Sizes.blockLine,
        ),
        child: BlockElement(blocks: tasks.blocks, block: block, what: '${slot.name} of ${task.name}', builder: builder),
      ),
];

/// The elements at the end of a task's row, held to their share of it; null where there are none.
Widget? blockTaskTrailing(BlockTasks? tasks, BlockTask? task) =>
    switch (blockTaskElements(tasks, task, BlockSlot.rowTrailing)) {
      [] => null,
      final elements => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Sizes.blockTrailing),
        child: Column(mainAxisSize: MainAxisSize.min, children: elements),
      ),
    };
