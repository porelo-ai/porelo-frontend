import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

void main() {
  // Harm: a window closed on the vault's old page opens somewhere else, as if nothing had been saved.
  test("a place saved on the vault's own page comes back on the credentials it became part of", () {
    expect(MachineSection.kept('vault'), MachineSection.credentials);
    expect(MachineSection.kept('health'), MachineSection.health);
    expect(MachineSection.kept('no such page'), isNull);
    expect(MachineSection.kept(null), isNull);
  });
}
