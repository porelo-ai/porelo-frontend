import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/block_panels.dart';
import 'package:porelo_frontend/src/app/notifications.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/window_blocks.dart';

import '../features/support/world.dart' show RecordingNotifier;

FakePanel _panel(String id, {String? project, BlockUrgency urgency = BlockUrgency.waiting}) => FakePanel(
  id: id,
  machine: 'box',
  since: DateTime.utc(2026),
  title: 'Title $id',
  urgency: urgency,
  project: project,
  builder: (_) => const SizedBox.shrink(),
);

/// One run of the window: its settings read from [store], its notices and a block's panels.
class _Run {
  _Run._(this.notifier, this.notifications, this.block, this.panels, this.stop);

  static Future<_Run> start(SettingsStore store, List<BlockPanel> standing, {Set<String> muted = const {}}) async {
    final settings = Settings(store);
    await settings.load();
    final notifier = RecordingNotifier();
    final notifications = Notifications(notifier, settings);
    await notifications.load();
    for (final project in muted) {
      await notifications.setMuted(project, muted: true);
    }
    final block = FakeBlock()..panels.value = standing;
    final panels = BlockPanels(WindowBlocks([block]));
    final stop = notifications.watchBlockPanels(panels, open: (_) {});
    await pumpEventQueue();
    return _Run._(notifier, notifications, block, panels, stop);
  }

  final RecordingNotifier notifier;
  final Notifications notifications;
  final FakeBlock block;
  final BlockPanels panels;
  final VoidCallback stop;

  List<String> get titles => [for (final each in notifier.raised) each.title];

  Future<void> end() async {
    stop();
    panels.dispose();
    notifications.dispose();
    block.dispose();
    await pumpEventQueue();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Harm: every start of the window raises again what the person was told of and still knows waits.
  test('a panel still standing raises nothing at a new start of the window', () async {
    final store = MemorySettingsStore();
    final first = await _Run.start(store, [_panel('a', project: 'demo')]);
    expect(first.titles, ['Title a']);
    await first.end();
    final second = await _Run.start(store, [_panel('a', project: 'demo')]);
    expect(second.titles, isEmpty);
    await second.end();
  });

  // Harm: a panel that grew more urgent, or came back after it was gone, says nothing because it was said before.
  test('a new urgency and a panel come back are raised once more', () async {
    final store = MemorySettingsStore();
    final first = await _Run.start(store, [_panel('a')]);
    await first.end();
    final second = await _Run.start(store, [_panel('a', urgency: BlockUrgency.finishedBadly)]);
    expect(second.titles, ['Title a']);
    await second.end();
    final third = await _Run.start(store, const []);
    await third.end();
    final fourth = await _Run.start(store, [_panel('a', urgency: BlockUrgency.finishedBadly)]);
    expect(fourth.titles, ['Title a'], reason: 'a row gone is forgotten');
    await fourth.end();
  });

  // Harm: a deputy's answer interrupts the person, or the item it answered asks anew and nobody is told.
  test('an answered panel raises nothing, also at a new start, and one that waits again is raised', () async {
    final store = MemorySettingsStore();
    final first = await _Run.start(store, [_panel('a')]);
    first.block.panels.value = [_panel('a', urgency: BlockUrgency.answered)];
    await pumpEventQueue();
    expect(first.titles, ['Title a']);
    await first.end();
    final second = await _Run.start(store, [_panel('a', urgency: BlockUrgency.answered)]);
    expect(second.titles, isEmpty);
    second.block.panels.value = [_panel('a')];
    await pumpEventQueue();
    expect(second.titles, ['Title a']);
    await second.end();
  });

  // Harm: a project the person turned off still interrupts them through a block's panel.
  test("a panel of a muted project raises nothing, one of another or of none still does", () async {
    final run = await _Run.start(
      store(),
      [_panel('muted', project: 'quiet'), _panel('loud', project: 'demo'), _panel('none')],
      muted: {'quiet'},
    );
    expect(run.titles, unorderedEquals(['Title loud', 'Title none']));
    expect(run.notifier.raised.firstWhere((each) => each.title == 'Title loud').project, 'demo');
    await run.end();
  });
}

SettingsStore store() => MemorySettingsStore();
