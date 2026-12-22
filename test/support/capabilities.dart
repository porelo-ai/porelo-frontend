import 'package:porelo_contracts_daemon/task_control.dart' show Protection;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_contracts.dart';

/// What a machine says that offers everything and keeps every protection.
final offersEverything = ContractCapabilities(
  functions: {...contractsServed.keys},
  protections: {...Protection.values},
);
