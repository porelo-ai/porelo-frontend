import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/attention.dart';

/// A task whose agent ended as [endedBy] names it, with the machine's record of the end where it sent one.
Task _ended(String endedBy, {Mode mode = Mode.unattended, AgentEnded? recorded, Activity activity = Activity.ended}) =>
    Task(
      name: 'porelo-checkout-big',
      task: 'big',
      project: 'checkout',
      securityClass: 'guarded',
      state: 'Up 4 minutes',
      running: true,
      helpers: 0,
      mode: mode,
      activity: activity,
      since: '2026-11-10T08:00:00Z',
      agentEnded: recorded,
      endedBy: endedBy,
    );

AgentEnded _recorded(String error, {String source = 'porelo'}) =>
    AgentEnded(at: '2026-11-10T09:00:00Z', finished: false, error: error, source: source);

const _words = {
  'memory_limit': ('limits.memory', 'its memory limit of 8g was reached'),
  'person_memory_limit': (
    'Your memory limit on this machine',
    'the memory limit of this account on the host was reached',
  ),
  'machine_memory': ('The machine had no memory left', 'the machine had no memory left'),
};

void main() {
  // Harm: a person raises the wrong limit, or looks for a fault in the agent.
  for (final MapEntry(key: word, value: (own, machine)) in _words.entries) {
    test('$word says its own bound and the machine\'s words, for a task run alone and one a person works in', () {
      final others = [
        for (final each in _words.entries)
          if (each.key != word) each.value.$1,
      ];
      for (final mode in const [Mode.unattended, Mode.agent]) {
        final task = _ended(word, mode: mode, recorded: _recorded(machine));
        expect(task.endWords, allOf(contains(own), contains('The machine said: $machine.')), reason: '$mode');
        expect(task.endWords, isNot(contains('The agent ended with an error')), reason: '$mode');
        for (final other in others) {
          expect(task.endWords, isNot(contains(other)), reason: '$mode');
        }
      }
      final unrecorded = _ended(word, mode: Mode.agent);
      expect(unrecorded.endWords, contains(own));
      expect(unrecorded.endWords, isNot(contains('The machine said')), reason: 'it said nothing');
      expect(Attention.demandOf(unrecorded, const <Prompt>[]), Demand.ended, reason: 'its word alone needs a person');
    });
  }

  // Harm: a word a later Porelo adds is read as a memory bound, and the person raises a limit nothing reached.
  test('a word the window does not know leaves the end as it reads without it', () {
    final recorded = _recorded('it stopped', source: 'agent');
    expect(_ended('a_later_word', recorded: recorded).endWords, _ended('', recorded: recorded).endWords);
    expect(
      Attention.demandOf(_ended('a_later_word', mode: Mode.agent), const <Prompt>[]),
      Attention.demandOf(_ended('', mode: Mode.agent), const <Prompt>[]),
    );
  });

  // Harm: an old reason is shown for a run that goes now, or an earlier run's words for an end by memory.
  test('an end by memory is not said of the run that goes now, nor in the words of an earlier end', () {
    final again = _ended(
      'memory_limit',
      recorded: _recorded('its memory limit of 8g was reached'),
      activity: Activity.working,
    );
    expect(again.endedForMemory, isFalse);
    expect(Attention.demandOf(again, const <Prompt>[]), Demand.working);

    final earlier = _ended(
      'memory_limit',
      mode: Mode.agent,
      recorded: _recorded('no credits left', source: 'provider'),
    );
    expect(earlier.endedForMemory, isTrue);
    expect(earlier.endWords, isNot(contains('no credits left')));

    final finishedBefore = _ended(
      'memory_limit',
      mode: Mode.agent,
      recorded: const AgentEnded(at: '2026-11-10T07:00:00Z', finished: true, error: 'all done', source: 'porelo'),
    );
    expect(finishedBefore.endWords, isNot(contains('all done')));
  });

  // Harm: the task is removed with work in it that nobody was told of.
  test('an end by memory still says how many changed files never reached the gate', () {
    const recorded = AgentEnded(
      at: '2026-11-10T09:00:00Z',
      finished: false,
      error: 'its memory limit of 8g was reached',
      source: 'porelo',
      unpushed: 3,
    );
    expect(_ended('memory_limit', recorded: recorded).endWords, contains('3 changed files never reached the gate'));
  });
}
