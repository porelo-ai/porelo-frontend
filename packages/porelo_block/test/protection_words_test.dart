import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';

/// The words for a task its machine says runs or ran with less protection than Porelo's own.
void main() {
  final gate = taskProtectionSentences['gate']!;
  final memory = taskProtectionSentences['memory_limit']!;
  final label = taskProtectionSentences['security_label']!;

  // Harm: a fully protected task is marked as weaker, and the mark is no longer believed where it is true.
  test('of a task that is not weaker nothing is said, whatever else is known of it', () {
    expect(weakerProtectionWords(weaker: false, runtime: 'gvisor', lacks: const ['gate']), isNull);
    expect(weakerProtectionWords(weaker: false, runtime: null, lacks: null), isNull);
  });

  // Harm: only the first of several missing protections is named, and the others are never learned of.
  test('each protection a weaker task lacks is named, under its runtime', () {
    expect(
      weakerProtectionWords(weaker: true, runtime: 'gvisor', lacks: const ['gate', 'memory_limit', 'security_label']),
      'Weaker protection under gVisor: $gate $memory $label',
    );
  });

  // Harm: a task whose machine did not say whether it is weaker passes as fully protected.
  test('a task of which it is not said whether it is weaker reads as weaker', () {
    expect(
      weakerProtectionWords(weaker: null, runtime: 'gvisor', lacks: const ['gate']),
      'Weaker protection under gVisor: $gate',
    );
  });

  // Harm: a task of which nothing is known shows nothing, which reads as protected.
  test('where no runtime is named, no protection is called certain', () {
    const notKnown = 'Its runtime is not known, so no protection is certain.';
    expect(weakerProtectionWords(weaker: null, runtime: null, lacks: null), notKnown);
    expect(weakerProtectionWords(weaker: true, runtime: null, lacks: const ['gate']), notKnown);
  });

  // Harm: a weaker task reads as lacking nothing, since its machine left out what it lacks.
  test('a weaker task that names nothing it lacks is said to have left it out', () {
    for (final lacks in [null, const <String>[]]) {
      expect(
        weakerProtectionWords(weaker: true, runtime: 'gvisor', lacks: lacks),
        'Weaker protection under gVisor: it did not say what is missing, so no protection is certain.',
        reason: 'lacks: $lacks',
      );
    }
  });

  // Harm: a runtime or a protection newer than this build is dropped, and the task reads as better protected.
  test('a runtime and a protection unknown here stand there by their word, a blank one as not named', () {
    expect(
      weakerProtectionWords(weaker: true, runtime: 'kata', lacks: const ['moat', 'gate']),
      'Weaker protection under kata: moat. $gate',
    );
    expect(
      weakerProtectionWords(weaker: true, runtime: ' ', lacks: const ['']),
      'Weaker protection under a runtime the machine did not name: a protection the machine did not name.',
    );
  });

  // Harm: a machine's word forges a line of its own, turns the text around it, or pushes the other words out of sight.
  test("a machine's word stays on one line, written out and cut to 64 characters", () {
    final turned = 'a\nb${String.fromCharCode(0x202e)}c';
    const written = r'a\nb\u{202e}c';
    expect(
      weakerProtectionWords(weaker: true, runtime: turned, lacks: [turned]),
      'Weaker protection under $written: $written.',
    );
    final cut = '${'x' * 64} … cut';
    expect(
      weakerProtectionWords(weaker: true, runtime: 'x' * 65, lacks: ['x' * 65]),
      'Weaker protection under $cut: $cut.',
    );
  });
}
