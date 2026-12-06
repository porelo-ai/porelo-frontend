import 'package:flutter/widgets.dart';

import 'block.dart';
import 'block_types.dart';

/// A block that answers what its test gave it and keeps what it was told.
class FakeBlock implements Block {
  /// Takes its id and name.
  FakeBlock({this.id = 'fake', this.name = 'Fake'});

  @override
  final String id;

  @override
  final String name;

  final _entries = <String?, ValueNotifier<List<BlockEntry>>>{};

  /// The rows under [machine] or at the top, changed by the test.
  @override
  ValueNotifier<List<BlockEntry>> entries(String? machine) =>
      _entries.putIfAbsent(machine, () => ValueNotifier(const []));

  /// Draws a page; by default its place as text.
  Widget Function(BlockPlace place, BlockPageFrame frame) pages = (place, frame) => Text('page ${place.place}');

  @override
  Widget page(BlockPlace place, BlockPageFrame frame) => pages(place, frame);

  @override
  List<BlockHelp> help = const [];

  /// Titles a page; by default its place.
  String Function(BlockPlace place) titles = (place) => place.place;

  @override
  String title(BlockPlace place) => titles(place);

  /// Leads back from a page; by default nowhere.
  BlockPlace? Function(BlockPlace place) aboves = (place) => null;

  @override
  BlockPlace? above(BlockPlace place) => aboves(place);

  @override
  final ValueNotifier<List<BlockPanel>> panels = ValueNotifier(const []);

  /// Raised by the test after it changed [decorations], [facts] or [reported].
  @override
  final ValueNotifier<int> tasks = ValueNotifier(0);

  /// The elements of each task.
  final decorations = <BlockTask, Map<BlockSlot, WidgetBuilder>>{};

  @override
  Map<BlockSlot, WidgetBuilder> decorate(BlockTask task) => decorations[task] ?? const {};

  /// What is known of each task.
  final facts = <BlockTask, BlockTaskFacts>{};

  @override
  BlockTaskFacts? taskFacts(BlockTask task) => facts[task];

  /// What is reported of each task.
  final reported = <BlockTask, Set<BlockReported>>{};

  @override
  Set<BlockReported> reports(BlockTask task) => reported[task] ?? const {};

  /// The finder's commands on each machine.
  final commandsOn = <String?, List<BlockCommand>>{};

  @override
  List<BlockCommand> commands(String? machine) => commandsOn[machine] ?? const [];

  @override
  final ValueNotifier<List<String>> about = ValueNotifier(const []);

  @override
  List<String> logFiles = const [];

  /// The levels it was told, in order.
  final levels = <BlockLogLevel>[];

  /// Answers a level; by default it is taken.
  BlockLevelAnswer Function(BlockLogLevel level) leveling = BlockLevelAnswer.new;

  @override
  Future<BlockLevelAnswer> level(BlockLogLevel level) async {
    levels.add(level);
    return leveling(level);
  }

  @override
  bool asksToLeave = false;

  /// Answers the leave question.
  Future<bool> Function(BuildContext context) leaving = (context) async => true;

  /// Whether each leave question was asked for the window closing, in order.
  final closings = <bool>[];

  @override
  Future<bool> mayLeave(BuildContext context, {bool closing = false}) {
    closings.add(closing);
    return leaving(context);
  }

  /// The projects it was told to forget, in order.
  final forgotten = <(String machine, String project)>[];

  /// What it answers to [forgetProject].
  String? forgetWords;

  @override
  Future<String?> forgetProject(String machine, String project) async {
    forgotten.add((machine, project));
    return forgetWords;
  }

  /// How often it was told to read again.
  int refreshed = 0;

  @override
  Future<void> refresh() async => refreshed++;

  /// Whether it was let go of.
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    for (final each in _entries.values) {
      each.dispose();
    }
    panels.dispose();
    tasks.dispose();
    about.dispose();
  }
}

/// A panel with the fields its test gave it.
class FakePanel implements BlockPanel {
  /// Takes its fields and how it is drawn.
  FakePanel({
    required this.id,
    required this.machine,
    required this.since,
    required this.title,
    required this.builder,
    this.urgency = BlockUrgency.waiting,
    this.project,
    this.resolvedBuilder,
  });

  @override
  final String id;
  @override
  final String machine;
  @override
  final DateTime since;
  @override
  final BlockUrgency urgency;
  @override
  final String title;
  @override
  final String? project;

  /// Draws it.
  final WidgetBuilder builder;

  /// Draws it resolved.
  final WidgetBuilder? resolvedBuilder;

  @override
  bool matches(String query) => title.toLowerCase().contains(query.toLowerCase());

  @override
  Widget build(BuildContext context) => builder(context);

  @override
  Widget? resolved(BuildContext context) => resolvedBuilder?.call(context);
}
