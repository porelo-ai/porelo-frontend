import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/block_panels.dart';
import 'package:porelo_frontend/src/app/block_tasks.dart';
import 'package:porelo_frontend/src/app/window_blocks.dart';

/// A block that speaks each time it is asked, [most] times at the most so that a fault ends.
class _Speaking extends FakeBlock {
  int asked = 0;
  static const most = 50;

  @override
  Map<BlockSlot, WidgetBuilder> decorate(BlockTask task) {
    if (asked++ < most) tasks.value++;
    return const {};
  }
}

class _SpeakingPanel extends FakePanel {
  _SpeakingPanel(this._panels)
    : super(id: 'a', machine: 'm', since: DateTime.utc(2026), title: 'A', builder: (_) => const Text(''));

  final ValueNotifier<List<BlockPanel>> _panels;
  int asked = 0;

  @override
  String get title {
    if (asked++ < _Speaking.most) _panels.value = List.of(_panels.value);
    return 'A';
  }
}

FakePanel _panel(String id) =>
    FakePanel(id: id, machine: 'm', since: DateTime.utc(2026), title: id, builder: (_) => const Text(''));

/// Reports an end once, and takes it back while it is asked.
class _TakingBack extends FakeBlock {
  int asked = 0;

  @override
  Set<BlockReported> reports(BlockTask task) {
    if (asked++ > 0) return const {};
    tasks.value++;
    return const {BlockReported.end};
  }
}

/// Puts another list in the place of its own while its title is read.
class _Replacing extends FakePanel {
  _Replacing(this._panels, this._by)
    : super(id: 'a', machine: 'm', since: DateTime.utc(2026), title: 'A', builder: (_) => const Text(''));

  final ValueNotifier<List<BlockPanel>> _panels;
  final List<BlockPanel> _by;

  @override
  String get title {
    _panels.value = _by;
    return 'A';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const task = BlockTask(machine: 'm', project: 'p', name: 't');

  // Harm: a block that speaks while it is asked is asked without end, and the window hangs.
  test('a block that speaks while it is asked for a task is asked once more and then no longer', () {
    final block = _Speaking();
    final blocks = WindowBlocks([block]);
    final panels = BlockPanels(blocks);
    final tasks = BlockTasks(blocks, panels);
    tasks.addListener(() => tasks.at(BlockSlot.rowLine, task));
    tasks.at(BlockSlot.rowLine, task);
    expect(block.asked, 2);
    tasks.dispose();
    panels.dispose();
  });

  test('a block that speaks while its panels are read is read once more and is then unknown', () {
    final block = FakeBlock();
    final panel = _SpeakingPanel(block.panels);
    block.panels.value = [panel];
    final panels = BlockPanels(WindowBlocks([block]));
    expect(panel.asked, 2);
    expect(panels.rows.single.title, 'A');
    expect(panels.readWhole(block), isFalse);
    panels.dispose();
  });

  // Harm: an end a block took back while it was asked stays hidden from the person.
  test('what a block changed while it was asked is asked anew, and told', () {
    final block = _TakingBack();
    final blocks = WindowBlocks([block]);
    final panels = BlockPanels(blocks);
    final tasks = BlockTasks(blocks, panels);
    var told = 0;
    tasks.addListener(() => told++);
    expect(tasks.reportsEnd(task), isFalse);
    expect(tasks.reportsEnd(task), isFalse);
    expect(told, 1);
    expect(block.asked, 2);
    tasks.dispose();
    panels.dispose();
  });

  // Harm: a decision waits that no list of this window shows, or one that is gone stays to be answered.
  test('a list published while its panels are read is the one shown', () {
    final block = FakeBlock();
    final later = _panel('later');
    block.panels.value = [
      _Replacing(block.panels, [later]),
    ];
    final panels = BlockPanels(WindowBlocks([block]));
    expect(panels.rows.map((row) => row.title), ['later']);
    expect(panels.readWhole(block), isTrue);
    panels.dispose();
  });

  group('a list that is not whole', () {
    // Harm: decisions nobody took leave Needs you for a list that could not be taken whole.
    test('drops no row it was shown, though it fills all the window takes', () {
      final block = FakeBlock();
      block.panels.value = [_panel('a'), _panel('b')];
      final panels = BlockPanels(WindowBlocks([block]));
      block.panels.value = [for (var i = 0; i <= blockMost; i++) _panel('new $i')];
      expect(panels.rows.map((row) => row.title), containsAll(['a', 'b']));
      for (var round = 0; round < 5; round++) {
        block.panels.value = [for (var i = 0; i <= blockMost; i++) _panel('$round $i')];
      }
      expect(panels.rows.length, lessThanOrEqualTo(2 * blockMost));
      panels.dispose();
    });

    // Harm: a decision is said to be resolved because another took its place by mistake.
    test('is one that names an id twice', () {
      final block = FakeBlock();
      block.panels.value = [_panel('a'), _panel('b')];
      final panels = BlockPanels(WindowBlocks([block], log: (_) {}));
      block.panels.value = [_panel('a'), _panel('a')];
      expect(panels.rows.map((row) => row.title), ['a', 'b']);
      expect(panels.readWhole(block), isFalse);
      panels.dispose();
    });
  });

  // Harm: a widget of a block that speaks as it is built breaks the page around it.
  testWidgets('a block that speaks while a page is built is heard after it', (tester) async {
    final block = FakeBlock();
    final blocks = WindowBlocks([block]);
    final panels = BlockPanels(blocks);
    final tasks = BlockTasks(blocks, panels);
    final rail = blocks.listen(block, 'tasks', () => block.tasks);
    final heard = Listenable.merge([panels, tasks, rail]);
    var said = false;
    var builds = 0;
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: heard,
        builder: (_, _) {
          builds++;
          return Builder(
            builder: (_) {
              if (!said) {
                said = true;
                block.tasks.value++;
                block.panels.value = [_panel('a')];
              }
              return const SizedBox();
            },
          );
        },
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.pump();
    expect(builds, 2);
    expect(panels.rows.single.title, 'a');
    await tester.pumpWidget(const SizedBox());
    tasks.dispose();
    panels.dispose();
  });

  // Harm: a window that went away is called after its frame.
  testWidgets('a block that speaks while the window goes reaches nothing disposed', (tester) async {
    final block = FakeBlock();
    final blocks = WindowBlocks([block]);
    final panels = BlockPanels(blocks);
    final tasks = BlockTasks(blocks, panels);
    await tester.pumpWidget(
      Builder(
        builder: (_) {
          block.tasks.value++;
          block.panels.value = [_panel('a')];
          tasks.dispose();
          panels.dispose();
          return const SizedBox();
        },
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // Harm: a block's panel whose id holds another's name takes the place of that block's panel.
  test('no two blocks share a row id, whatever their ids hold', () {
    expect(BlockPanels.rowId('a/b', 'c'), isNot(BlockPanels.rowId('a', 'b/c')));
    expect(BlockPanels.rowId('a", "b', 'c'), isNot(BlockPanels.rowId('a', 'b", "c')));
  });
}
