import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_token.dart';

void main() {
  // Harm: a person with no token for a machine is sent to sign in, whose token cannot add the machine's read key.
  test('with no token given, the words name the admin token and where it comes from', () {
    final words = noTokenWords('build', 'GitHub');
    expect(words, contains('Administration: write'));
    expect(words, contains("organization owner's admin token"));
    expect(words, isNot(contains('Central forges')));
  });
}
