import 'package:porelo_frontend/client.dart';

import 'shown_address.dart';

/// Where work goes, in words: said here once, and taken by every screen that says it.
abstract final class TargetWords {
  /// Said where the machine names no target.
  static const notKnown = 'The machine did not say where it goes.';

  /// The place alone, as a button and a title name it: the checkout's path or the forge's address.
  static String place(WorkTarget target) => switch (target.kind) {
    WorkTarget.checkout => saidShown(target.address),
    WorkTarget.sources => 'each repository’s own address',
    _ => addressInShort(target.address),
  };

  /// Where it goes and what is left to the person, as one line; [machine] is where a checkout lies.
  static String line(WorkTarget? target, {required String machine}) => switch (target) {
    null => notKnown,
    WorkTarget(kind: WorkTarget.checkout, :final branch) =>
      'Into the checkout ${place(target)} on ${saidShown(machine)}${_as(branch)}. You push it from there.',
    WorkTarget(kind: WorkTarget.sources) => 'To ${place(target)}.',
    WorkTarget(:final branch) => 'To ${place(target)}${branch.isEmpty ? '' : ', onto ${saidShown(branch)}'}.',
  };

  /// What came of an approval of [subject] into the checkout [target], onto the [branch] the machine named. The branch
  /// and the checkout come first, since the status line cuts what is long.
  static String arrived(
    WorkTarget target, {
    required String branch,
    required String machine,
    required String subject,
  }) =>
      '${branch.isEmpty ? 'The work' : saidShown(branch)} is in the checkout ${place(target)} on '
      '${saidShown(machine)}. Push it from there: ${saidShown(subject)}.';

  static String _as(String branch) => branch.isEmpty ? '' : ' as ${saidShown(branch)}';
}
