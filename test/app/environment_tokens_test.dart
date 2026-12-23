import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/environment_tokens.dart';
import 'package:porelo_host/porelo_host.dart';

void main() {
  group('the central token', () {
    // Harm: a test instance asks a master password nobody is there to type.
    test('comes from the variable where it is set, even with a file chosen', () {
      final token = centralToken('/home/somebody/secrets.kdbx', {centralTokenVariable: 'x'});
      expect(token, isA<EnvironmentCentralToken>());
      expect((token! as EnvironmentCentralToken).variable, centralTokenVariable);
    });

    test('comes from the chosen file where the variable is empty or absent', () {
      for (final environment in [
        <String, String>{},
        {centralTokenVariable: ''},
      ]) {
        expect(centralToken('/home/somebody/secrets.kdbx', environment), isA<SecretsFile>());
      }
    });

    // Harm: push and pull are offered with nothing to feed them.
    test('has no source where neither is there', () {
      expect(centralToken(null, const {}), isNull);
    });
  });
}
