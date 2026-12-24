import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/narrowing.dart';

void main() {
  // Harm: a person who took two names back reads of one, and believes the other is still open.
  test('taking two names back says of both what became of new connections', () {
    final narrowing = Narrowing();
    addTearDown(narrowing.dispose);
    narrowing.applied = const Narrowed(
      outcome: WidenOutcome.narrowed,
      closes: <String>['files.example.test', 'cdn.example.test'],
      persisted: false,
      detail: '',
    );

    expect(
      narrowing.words,
      'Taken back: files.example.test, cdn.example.test. New connections to these names are refused, '
      'unless another granted name covers them; running ones go on.',
    );
  });
}
