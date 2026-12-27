import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

/// A machine whose socket has not answered yet, as a backend refuses every call until then.
class _NotOpenYet implements ManagesConnections {
  @override
  Future<VaultState> credentials() async => throw StateError('open() has not answered yet');

  @override
  Future<List<AdapterInfo>> adapters() async => throw StateError('open() has not answered yet');

  @override
  Future<CredentialForgotten> credentialForget(String id) async => throw StateError('open() has not answered yet');

  @override
  Future<void> credentialRemove(String name) async {}

  @override
  Future<CredentialDeclared> credentialDeclare({
    required String id,
    required CredentialInstance instance,
    CredentialException? exception,
    CredentialHolder holder = CredentialHolder.person,
    String? account,
    required String kind,
    Map<String, String>? parameters,
    String? source,
    String? location,
    String? fromFile,
    bool? dryRun,
  }) async => throw StateError('open() has not answered yet');
}

void main() {
  // Found on the console: asked before the machine answered, an unhandled error.
  test('connections asked of a machine that has not answered yet say so, and throw nothing', () async {
    final connections = Connections();

    await connections.lookAt(_NotOpenYet(), 'new');

    expect(connections.problem, 'The machine has not answered yet. Ask again once it does.');
    expect(connections.busy, isFalse);
  });
}
