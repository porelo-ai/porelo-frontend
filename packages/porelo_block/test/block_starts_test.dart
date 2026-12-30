import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';

void main() {
  BlockStart at(String step, {String text = '', String waitingOn = '', int? secondsLeft}) => BlockStart(
    id: 's1',
    project: 'billing',
    step: BlockStartStep(step, text: text, waitingOn: waitingOn),
    secondsLeft: secondsLeft,
  );

  // Harm: a step of a newer machine reads as nothing, or a wait hides what is waited on.
  test('a step unknown here is said in the machine\'s words, and a wait names what it waits on', () {
    expect(startStepWords(at('CHECKOUT'), readOnly: true), 'Getting the repositories, read only');
    expect(startStepWords(at('POLISHING', text: 'Polishing the task')), 'Polishing the task');
    expect(startStepWords(at('POLISHING')), 'Starting');
    expect(startStepWords(const BlockStart(id: 's1', project: 'billing')), 'Starting');
    expect(
      startStepWords(at('CONVERSATION', waitingOn: 'the homeserver')),
      'Joining the conversation, waits on the homeserver',
    );
    expect(startStepWords(at('IMAGE', waitingOn: 'podman build')), 'Preparing the image');
  });

  // Harm: a time nobody measured is shown as one, or as 0.
  test('no time is said where the machine gives none', () {
    expect(startTimeLeftWords(at('IMAGE')), isNull);
    expect(startTimeLeftWords(at('IMAGE', secondsLeft: 0)), 'less than a minute left');
    expect(startTimeLeftWords(at('IMAGE', secondsLeft: 60)), 'about 1 minute left');
    expect(startTimeLeftWords(at('IMAGE', secondsLeft: 119)), 'about 2 minutes left');
  });

  test('the stand-in stops the start named and leaves the others', () async {
    final host = FakeBlockHost();
    expect(host.starts('box').value, isNull);
    host.starts('box').value = const [BlockStart(id: 'a', project: 'p'), BlockStart(id: 'b', project: 'p')];
    await host.stopStart('box', 'a');
    expect(host.starts('box').value!.single.id, 'b');
    expect(host.stoppedStarts, [('box', 'a')]);
  });
}
