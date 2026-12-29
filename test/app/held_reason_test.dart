import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/held_reason.dart';

void main() {
  // Harm: an unknown cause could erase an existing refusal or choose delivery as its default answer.
  test('a refused standing keeps its warning and refusal for every cause and direction', () {
    for (final (raw, expected) in [
      ('', HeldCause.unknown),
      ('filter', HeldCause.filter),
      ('every-message', HeldCause.everyMessage),
      ('outside', HeldCause.outside),
      ('new-cause', HeldCause.unknown),
    ]) {
      for (final direction in ['', 'in', 'out', 'new-direction']) {
        final reason = heldReasonFrom(
          cause: raw,
          findings: const [HeldExplanation(summary: 'Machine sentence')],
        );
        expect(reason.cause, expected, reason: 'standing must not manufacture or change a recognized cause');
        final choice = heldMessageChoice(standing: 'refused-by-filter', cause: reason.cause, direction: direction);
        expect(choice.refuseHighlighted, isTrue, reason: 'unknown fields must not permit default delivery');
        expect(choice.warningTitle, isNotNull, reason: 'a refusal must never look unsuspicious');
        expect(choice.state, 'Stopped by the filter', reason: 'the row must retain the refusal warning');
      }
    }
  });

  // Harm: a held filter finding could lose its warning or make Enter deliver it.
  test('held filter findings keep a safe default and distinguish arrivals from outgoing warnings', () {
    for (final direction in ['in', 'out']) {
      final choice = heldMessageChoice(standing: 'held', cause: HeldCause.filter, direction: direction);
      expect(choice.refuseHighlighted, isTrue, reason: 'Enter must refuse a held filter finding');
      expect(
        choice.warningTitle,
        direction == 'in' ? 'Why the filter stopped it' : 'The filter warns about it',
        reason: 'the warning must preserve whether delivery to the task or sending is being decided',
      );
      expect(
        choice.title,
        direction == 'in' ? 'Should this task get the message?' : 'Should this message be sent?',
        reason: 'a local receipt must not be presented as outgoing delivery',
      );
      expect(
        choice.state,
        direction == 'in' ? 'Stopped by the filter' : 'held',
        reason: 'an outgoing warning must retain its held state',
      );
    }
  });

  // Harm: a cause a newer machine names would hide the filter's finding and let Enter release the message.
  test('a finding with an ID is the filter\'s, whatever cause the machine names', () {
    for (final raw in ['', 'new-cause']) {
      final reason = heldReasonFrom(
        cause: raw,
        findings: const [HeldExplanation(ruleId: 'CLOUD_KEY', summary: 'It looks like an access key ID.')],
      );
      final choice = heldMessageChoice(standing: 'held', cause: reason.cause, direction: 'out');
      expect(choice.refuseHighlighted, isTrue, reason: 'Enter must not release a message with a finding');
      expect(choice.warningTitle, isNotNull, reason: 'the finding must stand in the warning');
    }
  });

  // Harm: a standing this window does not know would make a message the filter stopped look like any other.
  test('a filter finding keeps its warning under a standing this window does not know', () {
    final choice = heldMessageChoice(standing: 'new-standing', cause: HeldCause.filter, direction: 'out');
    expect(choice.warningTitle, isNotNull);
    expect(choice.refuseHighlighted, isTrue);
    expect(choice.state, 'new-standing', reason: 'the row says the standing as the machine names it');
  });

  // Harm: an absent or future cause could be interpreted as a known filter finding or a different delivery path.
  test('other held causes preserve the existing release choice without inventing a warning', () {
    for (final cause in [HeldCause.everyMessage, HeldCause.outside, HeldCause.unknown]) {
      for (final direction in ['', 'in', 'out']) {
        final choice = heldMessageChoice(standing: 'held', cause: cause, direction: direction);
        expect(choice.refuseHighlighted, isFalse, reason: 'only structured filter evidence changes the default');
        expect(choice.warningTitle, isNull, reason: 'unknown evidence must not become a known filter cause');
        expect(choice.state, 'held', reason: 'the window must preserve the machine standing');
      }
    }
  });
}
