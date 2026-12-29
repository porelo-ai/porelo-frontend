import 'package:porelo_frontend/client.dart';

import 'shown_address.dart' show withoutAddressSecrets;
import 'shown_text.dart' show lineWhole;

/// The cause named by the machine, without guessing from its free text.
enum HeldCause {
  /// The filter requires a decision.
  filter,

  /// Every message requires a decision.
  everyMessage,

  /// The message arrived from another machine.
  outside,

  /// The cause is absent or not recognized by this window.
  unknown,
}

/// The machine's cause and what it says of it.
class HeldReason {
  /// Keeps both independent of the raw answer.
  const HeldReason(this.cause, this.findings);

  /// The recognized cause, or unknown.
  final HeldCause cause;

  /// Each in the machine's order.
  final List<HeldExplanation> findings;

  /// The short sentences made safe to show, an equal one once; never empty, so that a missing one is seen.
  List<String> get sentences {
    final said = <String>{
      for (final each in findings)
        if (each.summary.trim().isNotEmpty) lineWhole(withoutAddressSecrets(each.summary)),
    };
    return said.isEmpty ? const ['Why it waits was not said.'] : [...said];
  }
}

/// Reads the machine's cause; a word this window does not know stays unknown.
HeldReason heldReasonFrom({required String cause, required List<HeldExplanation> findings}) =>
    HeldReason(switch (cause) {
      'filter' => HeldCause.filter,
      'every-message' => HeldCause.everyMessage,
      'outside' => HeldCause.outside,
      // Only the filter's findings carry an ID, so one is never taken for less.
      _ when findings.any((each) => each.ruleId.isNotEmpty) => HeldCause.filter,
      _ => HeldCause.unknown,
    }, findings);

/// Why a listed message waits.
HeldReason heldReasonForMessage(HeldMessage message) =>
    heldReasonFrom(cause: message.cause, findings: message.explanations);

/// Why the message that was read waits.
HeldReason heldReasonForRead(HeldMessageRead read) => heldReasonFrom(cause: read.cause, findings: read.explanations);

/// The display choices that must agree between the row and dialog.
class HeldMessageChoice {
  /// Keeps the heading, warning and safe default together.
  const HeldMessageChoice({
    required this.title,
    required this.state,
    this.warningTitle,
    this.refuseHighlighted = false,
  });

  /// The dialog heading before a completed decision or a retained read.
  final String title;

  /// The row's state, still the raw standing unless the filter requires attention.
  final String state;

  /// The red box's title, or null for a plain sentence.
  final String? warningTitle;

  /// Whether the rightmost filled button refuses, including the Enter default.
  final bool refuseHighlighted;
}

/// Selects presentation from structured evidence only; an unknown cause cannot weaken a refusal.
HeldMessageChoice heldMessageChoice({required String standing, required HeldCause cause, required String direction}) {
  if (standing == 'refused-by-filter') {
    return const HeldMessageChoice(
      title: 'The filter stopped this message',
      state: 'Stopped by the filter',
      warningTitle: 'Why the filter stopped it',
      refuseHighlighted: true,
    );
  }
  final title = switch (direction) {
    'in' => 'Should this task get the message?',
    'out' => 'Should this message be sent?',
    _ => 'Should this message be released?',
  };
  if (cause == HeldCause.filter) {
    return HeldMessageChoice(
      title: title,
      state: direction == 'in' && standing == 'held' ? 'Stopped by the filter' : standing,
      warningTitle: direction == 'in' ? 'Why the filter stopped it' : 'The filter warns about it',
      refuseHighlighted: true,
    );
  }
  return HeldMessageChoice(title: title, state: standing);
}
