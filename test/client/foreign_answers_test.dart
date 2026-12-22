// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// Something answers in good form, but not what the contract says.
void main() {
  late MockDaemon daemon;
  late Backend backend;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
    backend = Backend(socketPath: daemon.socketPath, label: 'orchard');
  });

  // Harm: the machine stays "Connecting" for good, with nothing said and nothing tried again.
  test('a server of other contracts is said as one this build does not understand', () async {
    daemon.fails('Info', 'MethodNotFound', const {'method': 'TaskControl/Info'});
    await expectLater(PoreloClient.connect(backend), throwsStateError);

    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    await model.connect();
    expect(model.reachability, Reachability.incompatible);
  });

  // Harm: an identity whose answer cannot be read is taken for a machine that is away, and asked for again and again.
  test('a host identity whose answer is not the contract\'s is refused as malformed', () async {
    daemon.method('HostIdentityRead', (_) => {'identity': 7});
    final client = await PoreloClient.connect(backend);
    await expectLater(
      client.hostIdentityRead('orchard'),
      throwsA(isA<HostIdentityRefused>().having((each) => each.name, 'name', HostIdentityRefused.malformed)),
    );
  });

  // Harm: one answer that cannot be read takes the whole machine and its running work off the screen.
  test('a machine whose vault answer cannot be read stays connected with its tasks', () async {
    daemon
      ..method('Projects', (_) => {'projects': <Object?>[]})
      ..method(
        'List',
        (_) => said(contract.ListAnswer.fromJson, {
          'tasks': [
            {'name': 'porelo-orchard-mend', 'conversation': 'c1'},
          ],
        }).toJson(),
      )
      ..method('Credentials', (_) => {'credentials': 'none'});
    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    await model.connect();
    expect(model.reachability, Reachability.connected);
    expect(model.tasks, hasLength(1));
  });
}
