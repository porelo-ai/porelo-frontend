import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart' show StartAgentChoice;
import 'package:porelo_planning/src/planning.dart';
import 'package:porelo_planning/src/block/block_window.dart';

import '../features/support/world.dart';

/// The planning screen over [boards] on the window's place, its work and its agents those of the window's block.
PlanningScreen planningView({required PlanningBoards boards}) => PlanningScreen(
  boards: boards,
  host: BlockPlanningHost(_PlacedHost(), planner: null),
  press: World.planningBlock.keys.pressing(runLength: (_) => pressRunLength),
  taskChanges: World.planningBlock.work,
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
StoryWork planningStoryWork(PlanningBoard board, PlanStory story, String to) =>
    StoryWork(board, story, to, agentChoices: const _MachinesAgents());

class _MachinesAgents implements PlanningAgents {
  const _MachinesAgents();

  @override
  Future<BlockAgents> on(PlanningSource source) async {
    final listed = await World.backendOfPlanning(source).agentsOn();
    return BlockAgents([
      for (final agent in listed.agents) BlockAgent(agent.name, choice: StartAgentChoice(agent: agent)),
    ], listed.failures);
  }
}

/// The agents the machine of a source offers, as the block asks the window for them.
PlanningAgents blockAgents() => BlockPlanningAgents(
  World.planningBlock.host,
  World.planningBlock.client,
  project: () => World.planningPlace.project,
  machineOf: (source, project) =>
      World.planningBlock.host.machines.value.where((machine) => machine.name == source.label).firstOrNull,
);
