import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_planning/porelo_planning.dart' show PlanningBlock;

/// The building blocks compiled into the window, each made over the host the window gives it: the one place that names
/// any.
List<Block> makeBlocks(BlockHost Function(String id) hostOf) => [PlanningBlock(hostOf('planning'))];
