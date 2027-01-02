import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart' show StartAgentChoice;
import 'package:porelo_contracts_planner/planner.dart' show Story;
import 'package:porelo_planning/src/block.dart';
import 'package:porelo_planning/src/board.dart';
import 'package:porelo_planning/src/plans.dart';
import 'package:porelo_planning/src/block/block_window.dart';
import 'package:porelo_planning/src/block/block_work.dart';
import 'package:porelo_planning/src/block/block_key_certifier.dart';

import '../features/support/world.dart';

/// The planning screen over [plans] on the window's place, its work and its agents asked through the board's host.
PlanningScreen planningView({required MachinePlans plans}) => PlanningScreen(
  plans: plans,
  host: BlockPlanningHost(
    _PlacedHost(),
    planner: null,
    read: BoardPlace.of,
    open: (project) => BoardPlace(project: project),
  ),
  press: PlanKeys(
    BlockKeyCertifier(World.boardHost, silence: () => const Duration(minutes: 10)),
    machineOf: (source, project) => _machineOf(source, project)?.id,
  ).pressing(runLength: (_) => pressRunLength),
  taskChanges: BlockWork(World.boardHost, _machineOf),
  agents: blockAgents(),
);

/// A window of its own at the place the window stands at, for a screen shown without the window.
class _PlacedHost extends FakeBlockHost {
  _PlacedHost() {
    if (World.shell.place.blockPlace case final place?) go(place);
  }
}

/// A start form alone, outside the window, whose planner starts the tasks and which offers the board's machine's
/// agents.
StoryWork planningStoryWork(ProjectBoard board, Story story, String to) =>
    StoryWork(board, story, to, agentChoices: const _MachinesAgents(), machines: {board: 'this computer'});

class _MachinesAgents implements PlanningAgents {
  const _MachinesAgents();

  @override
  Future<BlockAgents> on(PlannerSource source) async {
    final listed = await World.backendOfPlanning(source).agentsOn();
    return BlockAgents([
      for (final agent in listed.agents) BlockAgent(agent.name, choice: StartAgentChoice(agent: agent)),
    ], listed.failures);
  }

  @override
  AssistantMachine assistantOn(PlannerSource source, String project) => blockAgents().assistantOn(source, project);

  @override
  BlockSignIn? signIn(PlannerSource source) => blockAgents().signIn(source);
}

/// The agents the machine of a source offers, as the block asks the window for them.
PlanningAgents blockAgents() => BlockPlanningAgents(
  World.boardHost,
  World.planningClient,
  project: () => World.boardPlace.project,
  machineOf: _machineOf,
  machineName: () => 'this computer',
);

BlockMachine? _machineOf(PlannerSource source, String? project) =>
    World.boardHost.machines.value.where((machine) => machine.name == source.label).firstOrNull;
