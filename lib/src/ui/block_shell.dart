import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';

import '../app/agent_sign_in.dart';
import '../app/block_window.dart';
import '../app/fleet_backend.dart';
import '../app/window_log.dart';
import '../wire/limit_factors.dart';
import '../app/commands.dart';
import '../app/machines.dart';
import '../app/settings.dart';
import '../app/shell_model.dart';
import '../app/window_blocks.dart';
import 'block_element.dart';
import 'block_sign_in.dart';
import 'page_explanation.dart';
import 'shell_rail.dart';
import 'start_parts.dart' show onLightFields;
import 'start_review_view.dart';
import 'start_work_view.dart' show StartAgentChoice;
import 'tokens.dart';
import 'wizard.dart';

/// What the shell draws of the building blocks, none of which it knows by function.
class BlockShell {
  /// Takes the blocks, the machines they are asked for and where a page's `i` is kept.
  BlockShell(this._window, this._machines, this._settings);

  final BlockWindow _window;
  final Machines _machines;
  final Settings _settings;

  WindowBlocks get _blocks => _window.blocks;

  Iterable<String?> get _places => [null, for (final machine in _machines.all) machine.name];

  /// What the rail is drawn anew for, also for a machine added after the window started: while anything listens it
  /// follows the machines and takes the rows' changes of each anew when the list changes.
  late final Listenable railChanges = _RailChanges(_machines, _railChangesNow);

  Listenable _railChangesNow() => Listenable.merge([
    for (final block in _blocks.all)
      for (final machine in _places) _blocks.listen(block, 'entries', () => block.entries(machine)),
  ]);

  /// The rows of each block.
  List<RailBlock> get rows => [
    for (final block in _blocks.all)
      for (final machine in _places)
        if (_entries(block, machine) case final entries when entries.isNotEmpty)
          (block: block.id, machine: machine, entries: entries),
  ];

  List<BlockEntry> _entries(Block block, String? machine) {
    final seen = <String>{};
    return [
      for (final entry in _blocks.atMost(
        block,
        'entries',
        _blocks.read(block, 'entries', const <BlockEntry>[], () => block.entries(machine)),
        blockMost,
      ))
        // Two rows of one place would be one row twice in the tree.
        if (seen.add(entry.place))
          BlockEntry(
            id: entry.id,
            place: entry.place,
            label: _blocks.text(block, 'a label', entry.label),
            icon: entry.icon,
            parent: entry.parent,
            count: entry.count,
            // Words for a count that is not there would be said of nothing.
            countWords: switch ((entry.count, entry.countWords)) {
              (_?, final words?) => _blocks.text(block, 'what a count counts', words),
              _ => null,
            },
            startsOpen: entry.startsOpen,
            badge: switch (entry.badge) {
              final badge? => _blocks.text(block, 'a badge', badge, most: 20),
              null => null,
            },
          ),
    ];
  }

  /// The rows whose branch is unfolded at the start.
  Iterable<String> get openAtStart => [
    for (final row in rows)
      for (final entry in row.entries)
        if (entry.startsOpen) ShellPlace.blockKey(row.block, row.machine, entry.place),
  ];

  /// The place whose row stands for [place]: itself where it has a row, else the nearest place above it that has one.
  ShellPlace rowPlace(ShellPlace place) {
    if (place.section != Section.block) return place;
    final known = {
      for (final row in rows)
        for (final entry in row.entries) ShellPlace.blockKey(row.block, row.machine, entry.place),
    };
    ShellPlace? at = place;
    for (var steps = 0; at != null && steps < 10; steps++) {
      if (known.contains(at.key)) return at;
      at = above(at);
    }
    return place;
  }

  /// The keys of the rows the row of [place] stands under, the outermost first; null while no row is of that place.
  List<String>? rowsAbove(ShellPlace place) {
    for (final row in rows) {
      if (row.block != place.block || row.machine != place.blockPlace?.machine) continue;
      var at = row.entries.where((entry) => entry.place == place.blockPlace?.place).firstOrNull;
      if (at == null) continue;
      final seen = <String>{};
      final keys = <String>[];
      while (at != null && seen.add(at.id)) {
        final parent = at.parent;
        at = parent == null ? null : row.entries.where((entry) => entry.id == parent).firstOrNull;
        if (at != null) keys.insert(0, ShellPlace.blockKey(row.block, row.machine, at.place));
      }
      return keys;
    }
    return null;
  }

  /// The title of [place], the block's name where it gives none.
  String title(ShellPlace place) {
    final block = _named(place);
    if (block == null) return Section.block.label;
    final title = _blocks.ask(block, 'title', '', () => block.title(place.blockPlace!));
    final named = _blocks.text(block, 'title', title);
    return named.isNotEmpty
        ? named
        : _blocks.text(block, 'name', _blocks.ask(block, 'name', block.id, () => block.name));
  }

  Block? _named(ShellPlace place) =>
      place.block == null || place.blockPlace == null ? null : _blocks.named(place.block!);

  /// Carries a page's words across a block's own pages, so they stay as open as the person left them.
  final _noteKeys = <String, GlobalKey>{};

  /// The page at [place].
  Widget page(ShellPlace place) {
    final block = _named(place);
    if (block == null) return const Center(child: Text('This window has no such page.'));
    final id = 'block ${block.id}';
    final help = _blocks.ask(block, 'help', const <BlockHelp>[], () => block.help);
    return BlockElement(
      key: ValueKey('block ${block.id}'),
      blocks: _blocks,
      block: block,
      what: 'page',
      builder: (context) => block.page(
        place.blockPlace!,
        BlockPageFrame(
          note: help.isEmpty
              ? const SizedBox.shrink()
              : PageExplanation(
                  key: _noteKeys.putIfAbsent(block.id, GlobalKey.new),
                  id: id,
                  settings: _settings,
                  parts: [for (final each in help) (title: each.title, words: each.words)],
                ),
          help: help.isEmpty ? const SizedBox.shrink() : PageExplanationButton(id: id, settings: _settings),
        ),
      ),
    );
  }

  /// The place Back leads to from [place], or null.
  ShellPlace? above(ShellPlace place) {
    final block = _named(place);
    if (block == null) return null;
    final above = _blocks.ask<BlockPlace?>(block, 'above', null, () => block.above(place.blockPlace!));
    return above == null ? null : ShellPlace(Section.block, block: block.id, blockPlace: above);
  }

  /// The finder's commands of every block.
  List<Command> get commands => [
    for (final block in _blocks.all)
      for (final machine in _places)
        if (_blocks.text(block, 'name', _blocks.ask(block, 'name', block.id, () => block.name)) case final name)
          for (final command in _blocks.atMost(
            block,
            'commands',
            _blocks.ask(block, 'commands', const <BlockCommand>[], () => block.commands(machine)),
            blockCommandsMost,
          ))
            Command(
              id: 'block ${block.id} ${machine ?? ''} ${command.id}',
              label: _blocks.text(block, 'a command', command.label),
              group: name,
              home: Home.openedView,
              unavailable: command.unavailable,
              run: () => unawaited(_blocks.askLater(block, 'command ${command.id}', null, command.run)),
            ),
  ];

  /// Told when what a block says of itself changes, its log files among it.
  late final aboutChanges = Listenable.merge([
    for (final block in _blocks.all) _blocks.listen(block, 'about', () => block.about),
  ]);

  /// What each block says in About, drawn anew as it changes.
  Widget get about => ListenableBuilder(
    listenable: aboutChanges,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final block in _blocks.all)
          for (final line in _blocks.atMost(
            block,
            'about',
            _blocks.read(block, 'about', const <String>[], () => block.about),
            20,
          ))
            Text(_blocks.text(block, 'a line of About', line)),
      ],
    ),
  );

  /// The log files of every block, with its name.
  List<(String name, String path)> get logFiles => [
    for (final block in _blocks.all)
      for (final path in _blocks.ask(block, 'logFiles', const <String>[], () => block.logFiles))
        (_blocks.text(block, 'name', _blocks.ask(block, 'name', block.id, () => block.name)), path),
  ];

  /// The line for each block that keeps another level than the one chosen, until a later level is taken.
  List<String> get levelRefusals => _window.levelRefusals.value;

  /// Tells every block the [level] the person chose; answers what to say of those that keep another.
  Future<List<String>> chooseLevel(BlockLogLevel level) => _window.chooseLevel(level);

  /// Whether leaving [place] would ask; a block that cannot say is asked.
  bool asksToLeave(ShellPlace place) {
    final block = _named(place);
    return block != null && _asks(block);
  }

  bool _asks(Block block) => _blocks.ask(block, 'asksToLeave', true, () => block.asksToLeave);

  /// Whether [place] may be left, asked of its block; null where it failed to say.
  Future<bool?> mayLeave(BuildContext context, ShellPlace place) async {
    final block = _named(place);
    return block == null || !_asks(block) ? true : await _mayLeave(context, block);
  }

  Future<bool?> _mayLeave(BuildContext context, Block block, {bool closing = false}) =>
      _blocks.askLater<bool?>(block, 'mayLeave', null, () => block.mayLeave(context, closing: closing));

  /// Whether every block agrees that the window closes; null where one failed to say and none refused.
  Future<bool?> mayClose(BuildContext context) async {
    bool? agreed = true;
    for (final block in _blocks.all) {
      if (!_asks(block)) continue;
      if (!context.mounted) return false;
      switch (await _mayLeave(context, block, closing: true)) {
        case false:
          return false;
        case null:
          agreed = null;
        case true:
      }
    }
    return agreed;
  }

  /// Reads every block again.
  Future<void> refresh() =>
      Future.wait([for (final block in _blocks.all) _blocks.askLater<void>(block, 'refresh', null, block.refresh)]);

  /// Tells every block that [project] on [machine] was removed; answers what to tell the person.
  Future<List<String>> forget(String machine, String project) async => [
    for (final block in _blocks.all)
      if (await _blocks.askLater<String?>(block, 'forgetProject', null, () => block.forgetProject(machine, project))
          case final words?)
        _blocks.text(block, 'what it says', words),
  ];
}

/// Shows the [steps] of the block [id] in the window's own wizard frame. What the block's functions throw stays with
/// their step, so the frame's own way out is never lost.
Future<bool> showBlockWizard(
  BuildContext context, {
  required WindowBlocks blocks,
  required String id,
  required String title,
  required List<BlockWizardStep> steps,
  required Listenable changes,
  required String Function() startLabel,
  required Future<bool> Function() start,
  required bool Function() canCancel,
  String Function()? head,
  WidgetBuilder? lead,
}) async {
  final block = blocks.named(id);
  if (block == null) return false;
  // As they are now: a block that changes its list later would show answers whose checks never ran.
  final asked = List.of(steps);
  String label() => blocks.text(block, 'a label', blocks.ask(block, 'startLabel', 'Start', startLabel));
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => Wizard(
          title: blocks.text(block, 'title', title),
          // Drawn as the window's own start of work. What the head or the lead throws stays with the block, as a step's
          // does.
          marksSteps: true,
          namesTheReview: true,
          head: switch (head) {
            final head? => () => blocks.text(block, 'head', blocks.ask(block, 'head', '', head)),
            null => null,
          },
          reviewWords: 'Check it before it starts. To change something, click its step above.',
          review: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.normal,
            children: [
              if (lead != null) BlockElement(blocks: blocks, block: block, what: 'lead', builder: lead),
              ReviewedStep(
                answers: [
                  for (final step in asked)
                    (
                      asked: step.title,
                      answer: blocks
                          .ask(block, 'summary', const ['This step could not be read.'], step.summary)
                          .join('\n'),
                    ),
                ],
                whole: {for (final step in asked) step.title},
              ),
            ],
          ),
          leaveWords: 'Cancel',
          action: label(),
          actionWords: label,
          changes: blocks.listen(block, 'changes', () => changes),
          start: () => blocks.askLater(block, 'start', false, start),
          canLeave: () => blocks.ask(block, 'canCancel', true, canCancel),
          steps: [
            for (final step in asked)
              WizardStep(
                title: step.title,
                words: step.words,
                panel: (context) => onLightFields(
                  context,
                  (_) => BlockElement(blocks: blocks, block: block, what: step.title, builder: step.panel),
                ),
                check: () => blocks.ask(block, 'check', 'This step could not be checked.', step.check),
                saysAlready: AgentSignInForBlock.boxSays,
                summary: () => blocks.ask(block, 'summary', const ['This step could not be read.'], step.summary),
                shown: () => blocks.ask(block, 'shown', true, step.shown),
              ),
          ],
        ),
      ) ??
      false;
}

/// Whether this computer's vault stands open once [unlock] ended: never from its end alone, only as [open] answers.
Future<bool> openedVaultHere(Future<void> Function() unlock, Future<bool> Function() open) async {
  try {
    await unlock();
  } on Object catch (error) {
    windowLog.warn(
      'This computer\'s vault was not opened for a building block: $error',
      sent: 'The vault was not opened for a building block.',
      error: error,
    );
    return false;
  }
  return open();
}

/// The agents [machine] offers a start, each with the models its provider lists there.
///
/// Each says its sign-in as the backend [on] answers last said it, [machines] telling when that may be another one than
/// [backend], as after the machine was opened anew.
Future<BlockAgents> blockAgentsOn(
  FleetBackend backend,
  Machine machine, {
  FleetBackend? Function()? on,
  Listenable? machines,
  Duration modelsWait = const Duration(seconds: 10),
}) async {
  final AgentsOnTheMachine listed;
  final since = SignInsSaid.by(backend).turn;
  try {
    listed = await backend.agentsOn();
  } on DaemonRefusal catch (error) {
    throw BlockRefusal(error.name, '$error', parameters: error.parameters, notOffered: error.isMethodNotFound);
  } on FeatureNotSupported catch (error) {
    throw BlockRefusal('FeatureNotSupported', '$error', notOffered: true);
  }
  Agent now(Agent agent) {
    final current = on?.call() ?? backend;
    // Whatever another backend said came after this list.
    return SignInsSaid.by(current).of(agent, since: identical(current, backend) ? since : 0);
  }

  Widget choice(Agent agent) => ListenableBuilder(
    listenable: Listenable.merge([machines]),
    builder: (context, _) => ListenableBuilder(
      listenable: SignInsSaid.by(on?.call() ?? backend),
      builder: (context, _) => StartAgentChoice(agent: now(agent)),
    ),
  );
  final wait = serviceWait(modelsWait, machine: machine.name);
  final agents = await Future.wait([
    for (final agent in listed.agents)
      _blockAgent(backend, agent, machine.name, wait, choice: choice(agent), now: () => now(agent)),
  ]);
  return BlockAgents(agents, {for (final each in listed.failures.entries) each.key: each.value});
}

Future<BlockAgent> _blockAgent(
  FleetBackend backend,
  Agent agent,
  String machine,
  Duration wait, {
  required Widget choice,
  required Agent Function() now,
}) async {
  final name = agent.label.isEmpty ? agent.name : agent.label;
  var models = const <BlockModel>[];
  String? why;
  if (agent.foundProvider.isNotEmpty) {
    try {
      final offered = await backend.modelsOn(agent.foundProvider, agent: agent.name).timeout(wait);
      models = [for (final model in offered.models) BlockModel(model.id, label: model.label)];
    } on FeatureNotSupported {
      // An older machine lists no models: the model is typed.
    } on Object catch (error) {
      final reason = switch (error) {
        TimeoutException() => 'it did not answer within ${wait.inSeconds} s',
        DaemonRefusal(:final parameters) when parameters['reason'] is String && parameters['reason'] != '' =>
          parameters['reason'] as String,
        _ => '$error',
      };
      windowLog.warn(
        'The models of ${agent.name} could not be listed, so its model is typed: $reason',
        machine: machine,
        sent: 'The models of an agent could not be listed.',
        error: error,
      );
      why = 'The models of $name could not be listed on $machine: $reason. Type the model.';
    }
  }
  return _ListedAgent(
    agent.name,
    choice: choice,
    label: agent.label.isEmpty ? null : StartAgentChoice.named(agent),
    notReady: () => now().found == 'NOT_SIGNED_IN'
        ? '$name is not signed in on $machine; its row under Agents on that machine signs it in.'
        : null,
    models: models,
    modelsWhy: why,
    efforts: agent.efforts,
  );
}

/// An agent whose sign-in is read when a block asks, so its choice and the reason below it never say two things.
class _ListedAgent extends BlockAgent {
  const _ListedAgent(
    super.name, {
    required super.choice,
    required this.notReady,
    super.label,
    super.models,
    super.modelsWhy,
    super.efforts,
  });

  final String? Function() notReady;

  @override
  String? get unready => notReady();
}

/// What changes the rail: the merge [_make] makes, made anew when the list of machines changes.
class _RailChanges implements Listenable {
  _RailChanges(this._machines, this._make);

  final Machines _machines;
  final Listenable Function() _make;
  final _listeners = <VoidCallback>[];
  Listenable? _merged;
  List<String> _known = const [];

  @override
  void addListener(VoidCallback listener) {
    _listeners.add(listener);
    if (_listeners.length != 1) return;
    _known = _names();
    _machines.addListener(_machinesChanged);
    _follow();
  }

  @override
  void removeListener(VoidCallback listener) {
    if (!_listeners.remove(listener) || _listeners.isNotEmpty) return;
    _machines.removeListener(_machinesChanged);
    _merged?.removeListener(_tell);
    _merged = null;
  }

  List<String> _names() => [for (final machine in _machines.all) machine.name];

  void _follow() {
    _merged?.removeListener(_tell);
    _merged = _make()..addListener(_tell);
  }

  void _machinesChanged() {
    final names = _names();
    if (_known.length == names.length &&
        [for (var at = 0; at < names.length; at++) _known[at] == names[at]].every((same) => same)) {
      return;
    }
    _known = names;
    _follow();
    _tell();
  }

  void _tell() {
    for (final listener in [..._listeners]) {
      if (_listeners.contains(listener)) listener();
    }
  }
}
