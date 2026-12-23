import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/telemetry/cleaned_words.dart';

void main() {
  String cleaned(String words) => cleanedWords(words, home: '/srv/people/ada');

  // Harm: a credential or a person's name leaves this computer in a line for the collectors.
  test('a home folder, what an address holds beside its host, and a token are gone', () {
    const run = 'Zm9vYmFyMTIzNDU2Nzg5MGFiY2RlZmdoaWprbG1ub3A';
    expect(
      {
        for (final each in {
          'read /srv/people/ada/notes',
          'read /home/ada/notes',
          r'read C:\Users\ada\notes',
          'at https://ada:$run@forge.example.org:8443/acme/shop?token=$run#x now',
          'at git@forge.example.org:acme/shop.git now',
          'took ghp_abc123',
          'took eyJhbGciOi.eyJzdWIi.c2ln',
          'took $run',
        })
          each: cleaned(each),
      }.values,
      [
        'read ~/notes',
        'read ~/notes',
        r'read ~\notes',
        'at forge.example.org:8443 now',
        'at forge.example.org now',
        'took ***',
        'took ***',
        'took ***',
      ],
    );
  });

  test('a plain sentence stays as it is', () {
    const words = 'The limits of a machine could not be read.';
    expect(cleaned(words), words);
  });
}
