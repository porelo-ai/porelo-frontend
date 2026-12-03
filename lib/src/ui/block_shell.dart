import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';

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
import 'page_explanation.dart';
import 'shell_rail.dart';
import 'start_work_view.dart' show StartAgentChoice;
import 'wizard.dart';

/// The most rows, counts, commands and lines of one block the window takes.
const blockMost = 100;

/// What the shell draws of the building blocks, none of which it knows by function.
class BlockShell {
  /// Takes the blocks, the machines they are asked for and where a page's `i` is kept.
  BlockShell(this._window, this._machines, this._settings);

  final BlockWindow _window;
  final Machines _machines;
  final Settings _settings;

  WindowBlocks get _blocks => _window.blocks;

  Iterable<String?> get _places => [null, for (final machine in _machines.all) machine.name];

  /// What the rail is drawn anew for.
  Listenable get railChanges => Listenable.merge([
    for (final block in _blocks.all) ...[
      _blocks.listen(block, 'badges', () => block.badges),
      for (final machine in _places) _blocks.listen(block, 'entries', () => block.entries(machine)),
    ],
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
            badge: switch (entry.badge) {
              final badge? => _blocks.text(block, 'a badge', badge, most: 20),
              null => null,
            },
          ),
    ];
  }

  /// The counts beside Needs you.
  List<(String, BlockBadge)> get badges => [
    for (final block in _blocks.all)
      for (final badge in _blocks.atMost(
        block,
        'badges',
        _blocks.read(block, 'badges', const <BlockBadge>[], () => block.badges),
        3,
      ))
        (block.id, badge),
  ];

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

  /// The page at [place].
  Widget page(ShellPlace place) {
    final block = _named(place);
    if (block == null) return const Center(child: Text('This window has no such page.'));
    final id = 'block ${block.id}';
    final help = _blocks.ask(block, 'help', const <BlockHelp>[], () => block.help);
    return BlockElement(
      key: ValueKey(id),
      blocks: _blocks,
      block: block,
      what: 'page',
      builder: (context) => block.page(
        place.blockPlace!,
        BlockPageFrame(
          note: help.isEmpty
              ? const SizedBox.shrink()
              : PageExplanation(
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
        for (final command in _blocks.atMost(
          block,
          'commands',
          _blocks.ask(block, 'commands', const <BlockCommand>[], () => block.commands(machine)),
          blockMost,
        ))
          Command(
            id: 'block ${block.id} ${machine ?? ''} ${command.id}',
            label: _blocks.text(block, 'a command', command.label),
            group: _blocks.text(block, 'name', _blocks.ask(block, 'name', block.id, () => block.name)),
            home: Home.openedView,
            unavailable: command.unavailable,
            run: () => unawaited(_blocks.askLater(block, 'command ${command.id}', null, command.run)),
          ),
  ];

  /// What each block says in About, drawn anew as it changes.
  Widget get about => ListenableBuilder(
    listenable: Listenable.merge([for (final block in _blocks.all) _blocks.listen(block, 'about', () => block.about)]),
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

  /// Tells every block the [level] the person chose; answers what to say of those that keep another.
  Future<List<String>> chooseLevel(BlockLogLevel level) async => [
    for (final block in _blocks.all)
      if (await _blocks.askLater<BlockLevelAnswer>(
            block,
            'level',
            const BlockLevelAnswer(null, whyNot: 'it could not be asked'),
            () => block.level(level),
          )
          case BlockLevelAnswer(:final whyNot?))
        '${_blocks.text(block, 'name', _blocks.ask(block, 'name', block.id, () => block.name))} keeps its own log level: '
            '${_blocks.text(block, 'what it says', whyNot)}',
  ];

  /// Whether leaving [place] would ask.
  bool asksToLeave(ShellPlace place) {
    final block = _named(place);
    return block != null && _blocks.ask(block, 'asksToLeave', false, () => block.asksToLeave);
  }

  /// Whether [place] may be left, asked of its block. One that fails keeps the person where they are.
  Future<bool> mayLeave(BuildContext context, ShellPlace place) async {
    final block = _named(place);
    return block == null || await _blocks.askLater(block, 'mayLeave', false, () => block.mayLeave(context));
  }

  /// Whether every block agrees that the window closes.
  Future<bool> mayClose(BuildContext context) async {
    for (final block in _blocks.all) {
      if (!_blocks.ask(block, 'asksToLeave', false, () => block.asksToLeave)) continue;
      if (!context.mounted) return false;
      // One that cannot ask must not keep the window open for ever.
      if (!await _blocks.askLater(block, 'mayLeave', true, () => block.mayLeave(context))) return false;
    }
    return true;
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

/// Shows a block's [steps] in the window's own wizard frame.
Future<bool> showBlockWizard(
  BuildContext context, {
  required String title,
  required List<BlockWizardStep> steps,
  required Listenable changes,
  required String Function() startLabel,
  required Future<bool> Function() start,
  required bool Function() canCancel,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Wizard(
        title: title,
        action: startLabel(),
        actionWords: startLabel,
        changes: changes,
        start: start,
        canLeave: canCancel,
        steps: [
          for (final step in steps)
            WizardStep(
              title: step.title,
              words: step.words,
              panel: step.panel,
              check: step.check,
              summary: step.summary,
              shown: step.shown,
            ),
        ],
      ),
    ) ??
    false;

/// The agents [machine] offers a start, each with the models its provider lists there.
Future<BlockAgents> blockAgentsOn(FleetBackend backend, Machine machine) async {
  final AgentsOnTheMachine listed;
  try {
    listed = await backend.agentsOn();
  } on VarlinkException catch (error) {
    throw BlockRefusal(error.simpleName, '$error', parameters: error.parameters, notOffered: error.isMethodNotFound);
  } on FeatureNotSupported catch (error) {
    throw BlockRefusal('FeatureNotSupported', '$error', notOffered: true);
  }
  final wait = serviceWait(const Duration(seconds: 10), machine: machine.name);
  final agents = await Future.wait([
    for (final agent in listed.agents) _blockAgent(backend, agent, machine.name, wait),
  ]);
  return BlockAgents(agents, {for (final each in listed.failures.entries) each.key: each.value});
}

Future<BlockAgent> _blockAgent(FleetBackend backend, Agent agent, String machine, Duration wait) async {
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
        VarlinkException(:final parameters) when parameters['reason'] is String && parameters['reason'] != '' =>
          parameters['reason'] as String,
        _ => '$error',
      };
      windowLog.warn(
        'The models of ${agent.name} could not be listed, so its model is typed: $reason',
        machine: machine,
      );
      why = 'The models of $name could not be listed on $machine: $reason. Type the model.';
    }
  }
  return BlockAgent(
    agent.name,
    choice: StartAgentChoice(agent: agent),
    unready: agent.found == 'NOT_SIGNED_IN'
        ? '$name is not signed in on $machine; its row under Agents on that machine signs it in.'
        : null,
    models: models,
    modelsWhy: why,
    efforts: agent.efforts,
  );
}
