import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/root_there.dart' show ToRoot;

import '../support/install_stand_in.dart';

void main() {
  // Harm: a person closes the window, and its parts are installed later by a run no window can find again.
  test('one closed while the script runs starts none of the parts', () async {
    final adding = AddMachine()..wantAgent('porelo-agent-pi', wanted: true);
    addTearDown(adding.dispose);
    var parts = 0;
    final machine = InstallStandIn()..parts = (say) async => parts++;
    machine.setup
      ..prints([], 0)
      ..held = Completer<void>();
    final install = machine.onMachine(adding, login: 'rowan', toRoot: ToRoot.sudo, password: () => '');
    final going = install.goOn();
    await pumpEventQueue();
    expect(machine.setup.followedFrom, hasLength(1));
    install.dispose();
    machine.setup.held!.complete();
    await going;
    expect(parts, 0);
  });
}
