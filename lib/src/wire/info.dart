import 'package:porelo_contracts_daemon/task_control.dart';

import 'daemon_connection.dart';
import 'traced_transport.dart';

/// What the daemon at the far end of [connection] says it is, whole within [within]; the connection is closed after it.
/// [machine] is the name of the machine it is on, by which a trace says where the call went.
///
/// Throws a [ContractError] or a [BrokenAnswer] where something answered that is no daemon of these contracts, and a
/// `Disconnected` where nothing did.
Future<InfoAnswer> askInfo(DaemonConnection connection, {required Duration within, required String machine}) async {
  final traced = TracedTransport(_Over(connection, within), machine);
  try {
    final answer = await TaskControlClient(traced).info(const InfoRequest());
    traced.answered();
    return answer;
  } on Object catch (error) {
    traced.failed(error);
    rethrow;
  } finally {
    connection.close();
  }
}

/// Whether [contracts], as `Info` names them, are a Porelo's this window can talk to. No version is compared.
bool isPorelo(Iterable<String> contracts) => contracts.contains(TaskControlContract.name);

/// One call over a connection that is there already.
class _Over implements Transport {
  const _Over(this._connection, this._within);

  final DaemonConnection _connection;
  final Duration _within;

  @override
  Future<WireResponse> send(WireRequest request) async {
    final answer = await _connection.send(
      request.method,
      request.target,
      headers: request.headers,
      body: request.body ?? const [],
      within: _within,
    );
    return WireResponse(answer.status, {'content-type': ?answer.contentType}, answer.body);
  }
}
