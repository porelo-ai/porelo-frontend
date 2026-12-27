import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/forge_uses.dart';

void main() {
  // Harm: a forge is said not to offer git, where the machine was only never asked what it has.
  test('what a forge offers is not known while the adapters are not read', () {
    final offers = forgeOffers('forge.example.org', named: ['forge'], adapters: const <AdapterInfo>[]);
    expect(offers.values, everyElement(isNull));
  });
}
