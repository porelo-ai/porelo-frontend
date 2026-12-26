import 'package:flutter/material.dart';

import '../app/lima.dart';

/// The steps that make a Lima VM and set Porelo up in one.
class LimaSteps extends StatefulWidget {
  /// Constructor taking what a ready VM does and, for a test, Lima, the record and the channel.
  const LimaSteps({required this.onReady, this.lima, this.record, this.snapshots, super.key});

  /// Told the name of the VM with a Porelo that answers, or null while there is none.
  final ValueChanged<String?> onReady;

  /// Lima on this Mac; null for `limactl` itself.
  final Lima? lima;

  /// Records a line that ran on this Mac or in the VM, and what it answered.
  final void Function(String vm, String line, String said)? record;

  /// Whether Porelo is installed from `snapshots` rather than `releases`; the window's own channel when null.
  final bool? snapshots;

  @override
  State<LimaSteps> createState() => _LimaStepsState();
}

class _LimaStepsState extends State<LimaSteps> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
